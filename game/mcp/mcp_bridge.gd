class_name McpBridge
extends Node
## stdio relay for AI programs that only start local subprocesses:  game --headless --quiet -- --mcp-bridge [--port=24580]
## The token comes from the environment variable BLOCKYARD_MCP_TOKEN (never from the command line, which other programs
## can read). It reads newline-delimited JSON-RPC from standard input, POSTs each message to the running game's MCP
## endpoint on 127.0.0.1 and writes the answers to standard output, one JSON message per line. Nothing else is written
## to standard output; diagnostics go to standard error. Exits when standard input closes.
const MAX_LINE := 1048576

var _lines: Array[String] = []
var _mutex := Mutex.new()
var _thread := Thread.new()
var _eof := false
var _jobs: Array[Dictionary] = []
var _port := 24580
var _token := ""
var _quit_at := 0.0

func _ready() -> void:
	Engine.print_to_stdout = true   # --quiet (no start-up banner on standard output) also silences print(); the relay needs it
	_port = int(Config.args.get("port", 24580))
	_token = OS.get_environment("BLOCKYARD_MCP_TOKEN")
	if _token == "": printerr("[mcp-bridge] set BLOCKYARD_MCP_TOKEN to the token from the game's AI access settings")
	_thread.start(_read_stdin)

func _exit_tree() -> void:
	if _thread.is_started() and _eof: _thread.wait_to_finish()

func _read_stdin() -> void:
	while true:
		var s := OS.read_string_from_stdin(MAX_LINE)
		if s == "":
			_mutex.lock(); _eof = true; _mutex.unlock(); return
		s = s.strip_edges()
		if s == "": continue
		_mutex.lock(); _lines.append(s); _mutex.unlock()

func _process(_dt: float) -> void:
	_mutex.lock()
	var batch := _lines.duplicate()
	_lines.clear()
	var eof := _eof
	_mutex.unlock()
	for l in batch: _start(l)
	for j in _jobs.duplicate(): _pump(j)
	if eof and _lines.is_empty():
		var streaming := _jobs.any(func(j: Dictionary) -> bool: return j.stream)
		if _jobs.is_empty() or streaming:
			if _quit_at == 0.0: _quit_at = Time.get_ticks_msec() / 1000.0 + (0.2 if streaming else 0.0)
			if Time.get_ticks_msec() / 1000.0 >= _quit_at: get_tree().quit()

func _start(line: String) -> void:
	var msg: Variant = McpJson.parse(line)
	if not msg is Dictionary:
		_out({"jsonrpc": "2.0", "id": null, "error": {"code": -32700, "message": "Parse error"}}); return
	if msg.get("method") == "notifications/cancelled" and msg.get("params") is Dictionary:
		for j in _jobs.duplicate():
			if j.id == msg.params.get("requestId"): (j.peer as StreamPeerTCP).disconnect_from_host(); _jobs.erase(j)
		return
	var headers := ["Host: 127.0.0.1:%d" % _port, "Content-Type: application/json", "Accept: application/json, text/event-stream", "Authorization: Bearer " + _token, "Connection: close"]
	var params: Dictionary = msg.get("params", {}) if msg.get("params") is Dictionary else {}
	var meta: Dictionary = params.get("_meta", {}) if params.get("_meta") is Dictionary else {}
	var ver := str(meta.get(McpRpc.META_VERSION, ""))
	if ver != "":
		headers.append("MCP-Protocol-Version: " + ver)
		headers.append("Mcp-Method: " + str(msg.get("method", "")))
		var nm := str(params.get("name", params.get("uri", "")))
		if msg.get("method") in ["tools/call", "resources/read"]: headers.append("Mcp-Name: " + _header_value(nm))
	var id: Variant = msg.get("id")
	if id is float and is_finite(id) and id == floorf(id) and absf(id) < 9.0e15: id = int(id)
	var payload := line.to_utf8_buffer()
	headers.append("Content-Length: %d" % payload.size())
	var peer := StreamPeerTCP.new()
	var job := {"peer": peer, "id": id, "has_id": msg.has("id"), "req": ("POST /mcp HTTP/1.1\r\n" + "\r\n".join(headers) + "\r\n\r\n").to_utf8_buffer() + payload,
		"sent": false, "buf": PackedByteArray(), "code": 0, "stream": false, "head_done": false, "want": 0, "sse": "", "t0": Time.get_ticks_msec()}
	if peer.connect_to_host("127.0.0.1", _port) != OK: _fail(job, "cannot reach the game"); return
	_jobs.append(job)

static func _header_value(v: String) -> String:
	var plain := v.length() > 0
	for c in v: if c.unicode_at(0) < 33 or c.unicode_at(0) > 126: plain = false
	if v.begins_with("=?base64?"): plain = false
	return v if plain else "=?base64?%s?=" % Marshalls.utf8_to_base64(v)

func _pump(j: Dictionary) -> void:
	var peer: StreamPeerTCP = j.peer
	peer.poll()
	var st := peer.get_status()
	if st == StreamPeerTCP.STATUS_CONNECTING: 
		if Time.get_ticks_msec() - int(j.t0) > 5000: _fail(j, "cannot reach the game on port %d" % _port)
		return
	if st == StreamPeerTCP.STATUS_ERROR or (st == StreamPeerTCP.STATUS_NONE and not j.sent):
		_fail(j, "cannot reach the game on port %d (is AI access switched on, and is the player in a game?)" % _port); return
	if not j.sent:
		j.sent = true
		peer.put_data(j.req)
	var n := peer.get_available_bytes()
	if n > 0: j.buf.append_array(peer.get_data(n)[1])
	if not j.head_done:
		var text: String = (j.buf as PackedByteArray).get_string_from_utf8()
		var he := text.find("\r\n\r\n")
		if he >= 0:
			j.head_done = true
			var lines := text.substr(0, he).split("\r\n")
			j.code = int(lines[0].get_slice(" ", 1))
			for l in lines: 
				var low: String = l.to_lower()
				if low.begins_with("content-length:"): j.want = int(l.get_slice(":", 1))
				if low.begins_with("content-type:") and low.contains("text/event-stream"): j.stream = true
			j.buf = (j.buf as PackedByteArray).slice(text.substr(0, he + 4).to_utf8_buffer().size())
	if j.head_done:
		if j.stream:
			if j.buf.size() > 0: _sse(j, (j.buf as PackedByteArray).get_string_from_utf8()); j.buf = PackedByteArray()
			if st != StreamPeerTCP.STATUS_CONNECTED: _jobs.erase(j)
		elif j.buf.size() >= j.want or st != StreamPeerTCP.STATUS_CONNECTED: _finish(j)
	elif st != StreamPeerTCP.STATUS_CONNECTED: _fail(j, "the game closed the connection")
	elif Time.get_ticks_msec() - int(j.t0) > 120000: _fail(j, "timed out")

func _sse(j: Dictionary, text: String) -> void:
	j.sse += text
	while j.sse.contains("\n\n"):
		var ev: String = j.sse.get_slice("\n\n", 0)
		j.sse = j.sse.substr(ev.length() + 2)
		for l in ev.split("\n"): if l.begins_with("data:"): _out_line(l.substr(5).strip_edges())

func _finish(j: Dictionary) -> void:
	_jobs.erase(j)
	(j.peer as StreamPeerTCP).disconnect_from_host()
	var code: int = j.get("code", 0)
	var text: String = (j.buf as PackedByteArray).get_string_from_utf8()
	if code == 202 or (text == "" and not j.has_id): return
	var v: Variant = McpJson.parse(text)
	if v is Dictionary and (v.has("result") or v.has("error")):
		if j.has_id and v.get("id") == null:   # transport-level refusals (401, 403, 413...) carry no id: add it and the HTTP code
			v["id"] = j.id
			if v.has("error") and code >= 400: v.error["message"] = "HTTP %d: %s" % [code, v.error.get("message", "")]
		_out_line(JSON.stringify(v))
	elif j.has_id: _out({"jsonrpc": "2.0", "id": j.id, "error": {"code": -32000, "message": "The game answered HTTP %d" % code}})

func _fail(j: Dictionary, msg: String) -> void:
	_jobs.erase(j)
	if j.peer != null: (j.peer as StreamPeerTCP).disconnect_from_host()
	printerr("[mcp-bridge] ", msg)
	if j.has_id: _out({"jsonrpc": "2.0", "id": j.id, "error": {"code": -32000, "message": msg}})

func _out(v: Variant) -> void: _out_line(JSON.stringify(v))
func _out_line(s: String) -> void: print(s)
