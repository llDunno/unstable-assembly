class_name L4Client
extends RefCounted
## Test helper: a tiny MCP-over-HTTP client built on StreamPeerTCP, so hostile requests can be written byte by byte.
const MODERN := "2026-07-28"
var tree: SceneTree
var port := 0
var token := ""
var next_id := 1

func _init(t: SceneTree, p: int, tok: String) -> void:
	tree = t; port = p; token = tok

## Sends raw text and returns {status, headers, body}. `body_bytes` is appended after the head. Waits for the server to close.
func raw(head: String, body: String = "", wait_s := 6.0) -> Dictionary:
	var p := StreamPeerTCP.new()
	if p.connect_to_host("127.0.0.1", port) != OK: return {"status": -1}
	var t0 := Time.get_ticks_msec()
	while p.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() - t0 < 3000:
		p.poll(); await tree.process_frame
	if p.get_status() != StreamPeerTCP.STATUS_CONNECTED: return {"status": -1}
	p.put_data((head + body).to_utf8_buffer())
	var buf := PackedByteArray()
	while Time.get_ticks_msec() - t0 < int(wait_s * 1000.0):
		p.poll()
		var n := p.get_available_bytes()
		if n > 0: buf.append_array(p.get_data(n)[1])
		var st := p.get_status()
		if st != StreamPeerTCP.STATUS_CONNECTED: break
		var s := buf.get_string_from_utf8()
		var he := s.find("\r\n\r\n")
		if he >= 0:
			var cl := 0
			for l in s.substr(0, he).split("\r\n"): if l.to_lower().begins_with("content-length:"): cl = int(l.get_slice(":", 1))
			if buf.size() >= he + 4 + cl and not s.contains("text/event-stream"): break
		await tree.process_frame
	p.disconnect_from_host()
	return parse(buf.get_string_from_utf8())

static func parse(s: String) -> Dictionary:
	var he := s.find("\r\n\r\n")
	if he < 0: return {"status": 0, "headers": {}, "body": s}
	var lines := s.substr(0, he).split("\r\n")
	var h := {}
	for i in range(1, lines.size()): h[lines[i].get_slice(":", 0).to_lower()] = lines[i].substr(lines[i].find(":") + 1).strip_edges()
	return {"status": int(lines[0].get_slice(" ", 1)), "headers": h, "body": s.substr(he + 4), "json": McpJson.parse(s.substr(he + 4))}

func head(extra := {}, body_len := 0, method := "POST", path := "/mcp", with_auth := true) -> String:
	var h := {"Host": "127.0.0.1:%d" % port, "Content-Type": "application/json", "Accept": "application/json, text/event-stream", "Content-Length": str(body_len)}
	if with_auth: h["Authorization"] = "Bearer " + token
	h.merge(extra, true)
	var s := "%s %s HTTP/1.1\r\n" % [method, path]
	for k in h: if h[k] != null: s += "%s: %s\r\n" % [k, h[k]]
	return s + "\r\n"

## A well-formed modern request. Returns {status, headers, body, json}.
func call_rpc(method: String, params := {}, extra := {}) -> Dictionary:
	var id := next_id; next_id += 1
	var p := params.duplicate(true)
	p["_meta"] = {"io.modelcontextprotocol/protocolVersion": MODERN, "io.modelcontextprotocol/clientInfo": {"name": "l4-test", "version": "1"}, "io.modelcontextprotocol/clientCapabilities": {}}
	var body := JSON.stringify({"jsonrpc": "2.0", "id": id, "method": method, "params": p})
	var hd := {"MCP-Protocol-Version": MODERN, "Mcp-Method": method}
	if method == "tools/call": hd["Mcp-Name"] = params.name
	if method == "resources/read": hd["Mcp-Name"] = params.uri
	hd.merge(extra, true)
	return await raw(head(hd, body.to_utf8_buffer().size()), body)

var pace := true   ## wait a little before each tool call so the 10 calls per second limit is not hit

func tool(name: String, args := {}) -> Dictionary:
	if pace: await tree.create_timer(0.13).timeout
	var r := await call_rpc("tools/call", {"name": name, "arguments": args})
	if r.get("json") is Dictionary and r.json.has("result"): return r.json.result
	return {"rpc_error": r.get("json", {}), "status": r.get("status", 0), "isError": true}

## The structured result of a tool call.
func sc(name: String, args := {}) -> Dictionary:
	var r := await tool(name, args)
	return r.get("structuredContent", {"ok": false, "message": "rpc: " + JSON.stringify(r.get("rpc_error", r))})
