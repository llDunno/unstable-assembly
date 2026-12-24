class_name MasterServer
extends Node
## Server-list service, started with --master. Tiny HTTP/1.1 server:
##   POST /announce  body {name, map, mode, players, max, port, version, password}  (the IP is the sender's)
##   GET  /list      -> {"servers": [{..., ip, age}]}
## Entries expire after `expiry` seconds without a new announce. Each IP may send about 1 request per second.
const MAX_ENTRIES := 500
const MAX_REQUEST := 4096
var port := 24570
var expiry := 90.0
var burst := 20.0              ## requests allowed at once per IP, refilled at 1 per second
var entries := {}              ## "ip:port" -> {info..., ip, seen (seconds)}
var _tcp := TCPServer.new()
var _conns: Array[Dictionary] = []
var _buckets := {}             ## ip -> [tokens, last seen]

func _ready() -> void:
	port = int(Config.sv("master_port", port))
	var err := _tcp.listen(port)
	if err != OK:
		printerr("[master] cannot listen on TCP %d: %s" % [port, error_string(err)])
		if Config.args.has("master"): get_tree().quit(1)
		return
	print("[master] listening on TCP ", port)

func _process(_dt: float) -> void:
	var now := _now()
	while _tcp.is_connection_available():
		var c := _tcp.take_connection()
		_conns.append({"peer": c, "buf": PackedByteArray(), "start": now, "ip": c.get_connected_host()})
	for c in _conns.duplicate():
		var peer: StreamPeerTCP = c.peer
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or now - c.start > 5.0:
			_conns.erase(c); peer.disconnect_from_host(); continue
		var n := peer.get_available_bytes()
		if n > 0: c.buf.append_array(peer.get_data(n)[1])
		if c.buf.size() > MAX_REQUEST:
			_reply(c, 413, {"error": "too large"}); continue
		var req := _parse(c.buf)
		if req.is_empty(): continue
		if not _take(c.ip, now): _reply(c, 429, {"error": "rate limited"}); continue
		_reply(c, req.status, _route(c.ip, req) if req.status == 200 else {"error": "bad request"})
	for k in entries.keys(): if now - entries[k].seen > expiry: entries.erase(k)

func _now() -> float: return Time.get_ticks_msec() / 1000.0

## Returns {} while the request is incomplete.
func _parse(buf: PackedByteArray) -> Dictionary:
	var text := buf.get_string_from_utf8()
	var split := text.find("\r\n\r\n")
	if split < 0: return {}
	var lines := text.substr(0, split).split("\r\n")
	var first := lines[0].split(" ")
	if first.size() < 2: return {"status": 400}
	var length := 0
	for l in lines: if l.to_lower().begins_with("content-length:"): length = int(l.get_slice(":", 1))
	var body_start := text.substr(0, split).to_utf8_buffer().size() + 4
	if buf.size() - body_start < length: return {}
	return {"status": 200, "method": first[0], "path": first[1], "body": buf.slice(body_start, body_start + length).get_string_from_utf8()}

func _route(ip: String, req: Dictionary) -> Dictionary:
	if req.method == "POST" and req.path == "/announce": return _announce(ip, req.body)
	if req.method == "GET" and req.path == "/list": return {"servers": list()}
	return {"error": "not found", "_status": 404}

func _announce(ip: String, body: String) -> Dictionary:
	var j := JSON.new()
	var v = j.data if j.parse(body) == OK else null
	if not v is Dictionary: return {"error": "bad json", "_status": 400}
	for k in ["players", "max", "port"]: if not v.get(k) is float: return {"error": "bad " + k, "_status": 400}
	for k in ["name", "map", "mode"]: if not v.get(k) is String: return {"error": "bad " + k, "_status": 400}
	var p := int(v.port)
	if p < 1 or p > 65535: return {"error": "bad port", "_status": 400}
	var key := "%s:%d" % [ip, p]
	if not entries.has(key) and entries.size() >= MAX_ENTRIES: return {"error": "full", "_status": 503}
	entries[key] = {"name": _clean(v.name, 40), "map": _clean(v.map, 24), "mode": _clean(v.mode, 24),
		"players": clampi(int(v.players), 0, 64), "max": clampi(int(v.max), 1, 64), "port": p, "version": int(v.get("version", 0)),
		"password": bool(v.get("password", false)), "ip": ip, "seen": _now()}
	return {"ok": true}

func _clean(s: String, n: int) -> String:
	var out := ""
	for c in s: if c.unicode_at(0) >= 32: out += c
	return out.strip_edges().substr(0, n)

## Live entries, newest information first, with the age in seconds.
func list() -> Array:
	var now := _now()
	var out := []
	for e in entries.values():
		var d: Dictionary = e.duplicate(); d.age = snappedf(now - d.seen, 0.1); d.erase("seen"); out.append(d)
	out.sort_custom(func(a, b): return a.age < b.age)
	return out

func _reply(c: Dictionary, status: int, body: Dictionary) -> void:
	if body.has("_status"): status = body._status; body.erase("_status")
	var text: String = {200: "OK", 400: "Bad Request", 404: "Not Found", 413: "Payload Too Large", 429: "Too Many Requests", 503: "Service Unavailable"}.get(status, "Error")
	var payload := JSON.stringify(body).to_utf8_buffer()
	var head := "HTTP/1.1 %d %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [status, text, payload.size()]
	var peer: StreamPeerTCP = c.peer
	peer.put_data(head.to_utf8_buffer() + payload)
	peer.poll()
	peer.disconnect_from_host()
	_conns.erase(c)

func _take(ip: String, now: float) -> bool:
	var b: Array = _buckets.get_or_add(ip, [burst, now])
	b[0] = minf(burst, b[0] + (now - b[1])); b[1] = now
	if _buckets.size() > 2000: _buckets.clear()
	if b[0] < 1.0: return false
	b[0] -= 1.0
	return true
