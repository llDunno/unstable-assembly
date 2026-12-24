class_name McpRpc
extends RefCounted
## JSON-RPC layer of the MCP server, revision 2026-07-28 (stateless: every request carries its version in `_meta`
## and in the MCP-Protocol-Version header; no sessions, no GET stream). Older handshake clients (2025-03-26 to
## 2025-11-25) are served too: `initialize` is answered, no session id is ever minted. The host object supplies
## the content: server_info(), instructions(), tool_list(), call_tool(name, args), resource_list(),
## resource_templates(), resource_read(uri) and the signal `changed(kind, uri)` for subscriptions.
const MODERN := "2026-07-28"
const LEGACY := ["2025-11-25", "2025-06-18", "2025-03-26"]
const META_VERSION := "io.modelcontextprotocol/protocolVersion"
const META_SERVER := "io.modelcontextprotocol/serverInfo"
const META_SUB := "io.modelcontextprotocol/subscriptionId"
const E_PARSE := -32700
const E_REQUEST := -32600
const E_METHOD := -32601
const E_PARAMS := -32602
const E_HEADER := -32020
const E_VERSION := -32022

var host: Object
var _listeners: Array = []   ## {conn, id, filter}

static func error_body(id: Variant, code: int, msg: String, data: Variant = null) -> String:
	var e := {"code": code, "message": msg}
	if data != null: e["data"] = data
	return JSON.stringify({"jsonrpc": "2.0", "id": id, "error": e})

static func _decode_name(v: String) -> String:
	if v.begins_with("=?base64?") and v.ends_with("?="):
		return Marshalls.base64_to_raw(v.substr(9, v.length() - 11)).get_string_from_utf8()
	return v

func supported_versions() -> Array: return [MODERN] + LEGACY

## Answers one HTTP request (a coroutine: tools may wait for the player).
func handle(c: McpHttp.Conn) -> void:
	var parsed: Variant = McpJson.parse(c.body)
	if not parsed is Dictionary:
		c.respond(400, error_body(null, E_PARSE if not parsed is Array else E_REQUEST, "Send exactly one JSON-RPC object per POST")); return
	var msg: Dictionary = parsed
	var id: Variant = msg.get("id")
	if id is float and is_finite(id) and id == floorf(id) and absf(id) < 9.0e15: id = int(id)
	var is_request := msg.has("id") and (id is String or id is float or id is int)
	if str(msg.get("jsonrpc", "")) != "2.0" or not msg.get("method") is String:
		c.respond(400, error_body(id if is_request else null, E_REQUEST, "Not a JSON-RPC 2.0 request")); return
	var method: String = msg.method
	var params: Dictionary = msg.params if msg.get("params") is Dictionary else {}
	var ver := c.header("mcp-protocol-version")
	var modern := ver == MODERN
	if ver != "" and not modern and ver not in LEGACY:
		c.respond(400, error_body(id, E_VERSION, "Unsupported protocol version", {"supported": supported_versions(), "requested": ver})); return
	if not is_request:
		if method.begins_with("notifications/"): c.respond(202, "", "application/json"); return
		c.respond(400, error_body(null, E_REQUEST, "A request needs an id")); return
	if modern:
		var meta: Dictionary = params.get("_meta", {}) if params.get("_meta") is Dictionary else {}
		if str(meta.get(META_VERSION, "")) != MODERN:
			c.respond(400, error_body(id, E_HEADER, "Header mismatch: _meta %s must equal the MCP-Protocol-Version header" % META_VERSION)); return
		if c.header("mcp-method") != method:
			c.respond(400, error_body(id, E_HEADER, "Header mismatch: Mcp-Method must be '%s'" % method)); return
		if method == "tools/call" or method == "resources/read":
			var body_name := str(params.get("name", "")) if method == "tools/call" else str(params.get("uri", ""))
			if _decode_name(c.header("mcp-name")) != body_name:
				c.respond(400, error_body(id, E_HEADER, "Header mismatch: Mcp-Name must equal the request's name or uri")); return
	match method:
		"initialize":
			var want := str(params.get("protocolVersion", ""))
			var use: String = want if want in LEGACY else LEGACY[0]
			_ok(c, id, {"protocolVersion": use, "capabilities": _capabilities(), "serverInfo": host.server_info(), "instructions": host.instructions()}, false)
		"ping": _ok(c, id, {}, modern)
		"server/discover":
			var r := {"supportedVersions": [MODERN], "capabilities": _capabilities(), "instructions": host.instructions(), "ttlMs": 5000, "cacheScope": "private",
				"_meta": {META_SERVER: host.server_info()}}
			_ok(c, id, r, true)
		"tools/list": _ok(c, id, {"tools": host.tool_list(), "ttlMs": 1000, "cacheScope": "private"}, modern)
		"tools/call":
			if not params.get("name") is String: c.respond(200, error_body(id, E_PARAMS, "tools/call needs a tool name")); return
			var args: Variant = params.get("arguments", {})
			if not args is Dictionary: c.respond(200, error_body(id, E_PARAMS, "arguments must be an object")); return
			if not host.has_tool(params.name): c.respond(200, error_body(id, E_PARAMS, "Unknown tool: %s" % McpText.clean(params.name, 80))); return
			var res: Dictionary = await host.call_tool(params.name, args)
			if c.state >= 3: return   # the client went away
			_ok(c, id, res, modern)
		"resources/list": _ok(c, id, {"resources": host.resource_list(), "ttlMs": 1000, "cacheScope": "private"}, modern)
		"resources/templates/list": _ok(c, id, {"resourceTemplates": host.resource_templates(), "ttlMs": 5000, "cacheScope": "private"}, modern)
		"resources/read":
			var uri := str(params.get("uri", ""))
			var contents: Variant = await host.resource_read(uri)
			if contents == null: c.respond(200, error_body(id, E_PARAMS, "Resource not found", {"uri": McpText.clean(uri, 120)})); return
			_ok(c, id, {"contents": contents, "ttlMs": 0, "cacheScope": "private"}, modern)
		"subscriptions/listen":
			if not modern: c.respond(404, error_body(id, E_METHOD, "subscriptions/listen needs protocol %s" % MODERN)); return
			_listen(c, id, params)
		_: c.respond(404, error_body(id, E_METHOD, "Method not found: %s" % McpText.clean(method, 60)))

func _capabilities() -> Dictionary:
	return {"tools": {"listChanged": true}, "resources": {"subscribe": true, "listChanged": false}}

func _ok(c: McpHttp.Conn, id: Variant, result: Dictionary, modern: bool) -> void:
	if modern and not result.has("resultType"): result = result.duplicate(); result["resultType"] = "complete"
	c.respond(200, JSON.stringify({"jsonrpc": "2.0", "id": id, "result": result}))

# --- subscriptions/listen: an event stream that stays open --------------------------------------
func _listen(c: McpHttp.Conn, id: Variant, params: Dictionary) -> void:
	var f: Dictionary = params.get("notifications", {}) if params.get("notifications") is Dictionary else {}
	var agreed := {}
	if f.get("toolsListChanged", false) == true: agreed["toolsListChanged"] = true
	var uris: Array = []
	if f.get("resourceSubscriptions") is Array:
		for u in f.resourceSubscriptions:
			if u is String and uris.size() < 16 and host.is_resource(u): uris.append(u)
		agreed["resourceSubscriptions"] = uris
	c.begin_stream()
	c.send_event({"jsonrpc": "2.0", "method": "notifications/subscriptions/acknowledged", "params": {"_meta": {META_SUB: id}, "notifications": agreed}})
	_listeners.append({"conn": c, "id": id, "filter": agreed})

## Called by the host when the tool list or a subscribed resource changed.
func notify(kind: String, uri := "") -> void:
	for l in _listeners.duplicate():
		var c: McpHttp.Conn = l.conn
		if not c.alive(): _listeners.erase(l); continue
		if kind == "tools" and l.filter.get("toolsListChanged", false):
			c.send_event({"jsonrpc": "2.0", "method": "notifications/tools/list_changed", "params": {"_meta": {META_SUB: l.id}}})
		elif kind == "resource" and uri in l.filter.get("resourceSubscriptions", []):
			c.send_event({"jsonrpc": "2.0", "method": "notifications/resources/updated", "params": {"_meta": {META_SUB: l.id}, "uri": uri}})

func keepalive() -> void:
	for l in _listeners.duplicate():
		if not l.conn.alive(): _listeners.erase(l)
		else: l.conn.comment()

## Server shutdown: finish every stream the way the specification asks.
func end_streams() -> void:
	for l in _listeners:
		if l.conn.alive():
			l.conn.send_event({"jsonrpc": "2.0", "id": l.id, "result": {"resultType": "complete", "_meta": {META_SUB: l.id}}})
			l.conn.close()
	_listeners.clear()
