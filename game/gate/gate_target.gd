class_name GateTarget
extends RefCounted
## Team V6. The destination a Linked Server Gate holds, parsed from the text its owner typed. Two forms exist: a direct
## join code or address (a host and a UDP port), and a relay join code (K7Q-M4D, optionally @relay:port). Everything the
## player is shown comes from parse(), never from the label the gate's owner wrote.
const MAX_TEXT := 40      ## one gadget setting holds at most 40 characters

## {} when the text is no destination. Else {kind: "direct" | "relay", text (normalised), host, port, code, relay, where, line}.
## `where` says in plain words what kind of address it is; `line` is the address as the dialog prints it.
static func parse(text: String) -> Dictionary:
	var t := text.strip_edges()
	if t.is_empty() or t.length() > MAX_TEXT: return {}
	var rj := RelayProto.parse_join(t)
	if not rj.is_empty():
		var relay: String = rj.relay if rj.relay != "" else Services.relay_address()
		var shown: String = RelayProto.pretty(rj.code) + ("@" + rj.relay if rj.relay != "" else "")
		var via := "the join-code service at %s" % relay if relay != "" else "this game's join-code service"
		return {"kind": "relay", "text": shown, "host": "", "port": 0, "code": rj.code, "relay": rj.relay,
			"where": "a server that registered the code %s with %s. Its real address is looked up only when you go; the service sees that you asked." % [RelayProto.pretty(rj.code), via],
			"line": shown}
	var d := JoinCode.parse_target(t)
	if d.is_empty(): return {}
	var host: String = d.host
	var port: int = d.port
	var norm := JoinCode.encode(host, port) if host.is_valid_ip_address() and not t.contains(".") and not t.contains(":") else "%s:%d" % [host, port]
	return {"kind": "direct", "text": norm if norm != "" else t, "host": host, "port": port, "code": "", "relay": "",
		"where": _where(host), "line": "%s port %d" % [host, port]}

static func _where(host: String) -> String:
	if host == "localhost" or host.begins_with("127.") or host == "::1": return "this very computer (a server running next to this game)"
	if host.is_valid_ip_address():
		if Services.is_private_address(host): return "a computer on a private network (your own network or a provider's). Only people on that network can reach it."
		return "a computer on the internet"
	return "the computer named %s on the internet" % host

## The connection data of a parsed target, for Game.join_game / the interface root.
static func is_loopback(t: Dictionary) -> bool:
	var h: String = t.get("host", "")
	return h == "localhost" or h.begins_with("127.") or h == "::1"
