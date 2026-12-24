class_name McpHttp
extends Node
## Minimal HTTP/1.1 listener for the MCP endpoint. Binds 127.0.0.1 only. Every request is checked in this order before
## its body is read: Host and Origin (403), method (405), path (404), bearer token (401), size (411/413). Connections
## close after one answer, except a subscriptions/listen stream that the Conn keeps open.
signal request(conn: Conn)

const MAX_HEADER := 16384
const MAX_BODY := 262144
const MAX_CONNS := 16
const READ_TIMEOUT := 8.0
const DRAIN_TIME := 1.0
const PATH := "/mcp"

var port := 0
var token_ok: Callable        ## fn(token: String) -> bool
var _server := TCPServer.new()
var _conns: Array[Conn] = []
var _fails: Array[float] = []   ## times of recent wrong tokens

class Conn extends RefCounted:
	var peer: StreamPeerTCP
	var buf := PackedByteArray()
	var head := ""
	var method := ""
	var path := ""
	var headers := {}
	var body := ""
	var want := 0
	var state := 0      ## 0 reading head, 1 reading body, 2 handling, 3 draining, 4 stream open, 5 done
	var born := 0.0
	var closed_at := 0.0

	func header(name: String) -> String: return str(headers.get(name.to_lower(), ""))

	func respond(status: int, payload: String, ctype := "application/json", extra := {}) -> void:
		if state >= 3: return
		var lines := PackedStringArray(["HTTP/1.1 %d %s" % [status, McpHttp.reason(status)], "Content-Type: %s; charset=utf-8" % ctype,
			"Content-Length: %d" % payload.to_utf8_buffer().size(), "Connection: close", "Cache-Control: no-store", "X-Content-Type-Options: nosniff"])
		for k in extra: lines.append("%s: %s" % [k, extra[k]])
		peer.put_data(("\r\n".join(lines) + "\r\n\r\n").to_utf8_buffer() + payload.to_utf8_buffer())
		state = 3; closed_at = Time.get_ticks_msec() / 1000.0

	## Open a request-scoped event stream (subscriptions/listen).
	func begin_stream() -> void:
		peer.put_data("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-store\r\nConnection: keep-alive\r\nX-Accel-Buffering: no\r\nX-Content-Type-Options: nosniff\r\n\r\n".to_utf8_buffer())
		state = 4

	func send_event(v: Variant) -> void:
		if state == 4: peer.put_data(("event: message\ndata: %s\n\n" % JSON.stringify(v)).to_utf8_buffer())

	func comment() -> void:
		if state == 4: peer.put_data(":\n\n".to_utf8_buffer())

	func alive() -> bool:
		return state == 4 and peer.get_status() == StreamPeerTCP.STATUS_CONNECTED

	func close() -> void:
		state = 5
		peer.disconnect_from_host()

static func reason(status: int) -> String:
	return {200: "OK", 202: "Accepted", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden", 404: "Not Found", 405: "Method Not Allowed",
		411: "Length Required", 413: "Payload Too Large", 415: "Unsupported Media Type", 429: "Too Many Requests", 431: "Request Header Fields Too Large",
		503: "Service Unavailable"}.get(status, "Error")

func start(p: int) -> Error:
	stop()
	var err := _server.listen(p, "127.0.0.1")
	if err == OK: port = p if p != 0 else _server.get_local_port()
	return err

func stop() -> void:
	for c in _conns: c.close()
	_conns.clear()
	if _server.is_listening(): _server.stop()
	port = 0

func listening() -> bool: return _server.is_listening()

func _process(_dt: float) -> void:
	if not _server.is_listening(): return
	while _server.is_connection_available():
		var peer := _server.take_connection()
		if _conns.size() >= MAX_CONNS:
			peer.put_data("HTTP/1.1 503 Service Unavailable\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".to_utf8_buffer())
			peer.disconnect_from_host(); continue
		var c := Conn.new(); c.peer = peer; c.born = Time.get_ticks_msec() / 1000.0
		_conns.append(c)
	var now := Time.get_ticks_msec() / 1000.0
	for c in _conns.duplicate():
		c.peer.poll()
		var st: int = c.peer.get_status()
		if st != StreamPeerTCP.STATUS_CONNECTED:
			_drop(c); continue
		match c.state:
			0, 1: _read(c, now)
			3: _drain(c, now)
			4: if now - c.born > 3600.0 or not c.alive(): _drop(c)
			5: _drop(c)

func _drop(c: Conn) -> void:
	c.close(); _conns.erase(c)

func _drain(c: Conn, now: float) -> void:
	var n := c.peer.get_available_bytes()
	if n > 0: c.peer.get_data(n)
	if now - c.closed_at > DRAIN_TIME: _drop(c)

func _read(c: Conn, now: float) -> void:
	if now - c.born > READ_TIMEOUT: c.respond(400, '{"error":"request timed out"}'); return
	var n := c.peer.get_available_bytes()
	if n > 0:
		var r := c.peer.get_partial_data(mini(n, 65536))
		if r[0] != OK: _drop(c); return
		c.buf.append_array(r[1])
	if c.state == 0:
		var end := _find_head_end(c.buf)
		if end < 0:
			if c.buf.size() > MAX_HEADER: c.respond(431, '{"error":"headers too large"}')
			return
		if end > MAX_HEADER: c.respond(431, '{"error":"headers too large"}'); return
		c.head = c.buf.slice(0, end).get_string_from_utf8()
		c.buf = c.buf.slice(end + 4)
		if not _parse_head(c): return
		var gate := _gate(c)
		if gate != 0: return
		c.state = 1
	if c.state == 1:
		if c.buf.size() > c.want and c.want >= 0: c.buf.resize(c.want)
		if c.buf.size() >= c.want:
			c.body = c.buf.get_string_from_utf8()
			c.state = 2
			request.emit(c)

func _find_head_end(b: PackedByteArray) -> int:
	for i in range(0, b.size() - 3):
		if b[i] == 13 and b[i + 1] == 10 and b[i + 2] == 13 and b[i + 3] == 10: return i
	return -1

func _parse_head(c: Conn) -> bool:
	var lines := c.head.split("\r\n")
	var rl := lines[0].split(" ")
	if rl.size() != 3 or not rl[2].begins_with("HTTP/1."): c.respond(400, '{"error":"bad request line"}'); return false
	c.method = rl[0]; c.path = rl[1].split("?")[0]
	if lines.size() > 65: c.respond(431, '{"error":"too many headers"}'); return false
	for i in range(1, lines.size()):
		var k := lines[i].find(":")
		if k <= 0: c.respond(400, '{"error":"bad header"}'); return false
		var name := lines[i].substr(0, k).strip_edges().to_lower()
		if c.headers.has(name) and name in ["host", "origin", "authorization", "content-length"]:
			c.respond(400, '{"error":"duplicate header"}'); return false
		c.headers[name] = lines[i].substr(k + 1).strip_edges()
	return true

## Returns 0 to continue, else the status that was answered.
func _gate(c: Conn) -> int:
	var host := c.header("host").to_lower()
	if not _local_host(host):
		c.respond(403, _err_body(-32600, "Host not allowed")); return 403
	if c.headers.has("origin") and not _local_origin(c.header("origin")):
		c.respond(403, _err_body(-32600, "Origin not allowed")); return 403
	if c.path != PATH: c.respond(404, _err_body(-32601, "Not found")); return 404
	if c.method != "POST": c.respond(405, _err_body(-32600, "Use POST"), "application/json", {"Allow": "POST"}); return 405
	var now := Time.get_ticks_msec() / 1000.0
	_fails = _fails.filter(func(t: float) -> bool: return now - t < 5.0)
	if _fails.size() >= 10: c.respond(429, _err_body(-32600, "Too many wrong tokens, wait a few seconds")); return 429
	var auth := c.header("authorization")
	if not auth.begins_with("Bearer ") or not token_ok.is_valid() or not token_ok.call(auth.substr(7).strip_edges()):
		_fails.append(now)
		c.respond(401, _err_body(-32600, "Missing or wrong bearer token"), "application/json", {"WWW-Authenticate": "Bearer"}); return 401
	var len_s := c.header("content-length")
	if c.headers.has("transfer-encoding"): c.respond(411, _err_body(-32600, "Send Content-Length, chunked bodies are not accepted")); return 411
	if not len_s.is_valid_int() or int(len_s) < 0: c.respond(411, _err_body(-32600, "Content-Length required")); return 411
	c.want = int(len_s)
	if c.want > MAX_BODY: c.respond(413, _err_body(-32600, "Body larger than %d bytes" % MAX_BODY)); return 413
	if not c.header("content-type").to_lower().contains("json"): c.respond(415, _err_body(-32600, "Content-Type must be application/json")); return 415
	return 0

static func _local_host(h: String) -> bool:
	var name := h.substr(0, h.rfind(":")) if h.contains(":") and not h.begins_with("[") else h
	if h.begins_with("["): name = h.substr(0, h.find("]") + 1)
	return name in ["127.0.0.1", "localhost", "[::1]"]

## Browsers send Origin on cross-site requests; only pages served from this computer's loopback may call us.
static func _local_origin(o: String) -> bool:
	var rest := o.to_lower()
	if not (rest.begins_with("http://") or rest.begins_with("https://")): return false
	rest = rest.substr(rest.find("//") + 2)
	var name := rest.substr(0, rest.find("]") + 1) if rest.begins_with("[") else rest.get_slice(":", 0).get_slice("/", 0)
	return name in ["127.0.0.1", "localhost", "[::1]"]

static func _err_body(code: int, msg: String) -> String:
	return JSON.stringify({"jsonrpc": "2.0", "error": {"code": code, "message": msg}})
