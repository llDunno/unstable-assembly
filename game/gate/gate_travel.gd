class_name GateTravel
extends RefCounted
## Team V6. Leaving this server through a gate (or coming back). It runs only when the player pressed the button of a
## GateDialog. The new connection starts with an empty password, and the identity proof the handshake signs is made for the
## address that is being dialled (core/identity.gd), so nothing of this server is carried along. Only what every join
## sends goes to the new server: the player's name and skin.
static var came_from := {}      ## {text, name}: the server the player left through a gate; empty after any disconnect

## The text that reaches this server again: its join code, or host:port when it was joined by name. "" when there is none.
static func here_text() -> String:
	if Net.is_server(): return ""
	var c := Game.services.join_code()
	if c != "": return c
	var rt: Dictionary = Game.services.remote_target
	if not rt.is_empty(): return "%s:%d" % [rt.host, int(rt.port)]
	var peer := (Net.multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1) if Net.multiplayer.multiplayer_peer is ENetMultiplayerPeer else null
	if peer != null and peer.get_remote_address() != "": return "%s:%d" % [peer.get_remote_address(), peer.get_remote_port()]
	return ""

## The remembered way back as a parsed target, or {}.
static func way_back() -> Dictionary:
	return GateTarget.parse(str(came_from.get("text", ""))) if not came_from.is_empty() else {}

static func clear(_reason := "") -> void: came_from = {}

## Connects to `target` (a GateTarget.parse() result). `back` is remembered for the way back (use {} when going back).
static func go(tree: SceneTree, target: Dictionary, back: Dictionary) -> void:
	came_from = back
	var ui := tree.get_first_node_in_group("ui_root")
	if target.kind == "relay":
		if ui != null: ui.connect_with_code(target.code, target.relay, "")
		else: Game.services.join_with_code(target.code, target.relay, "")
	elif ui != null: ui.connect_to(target.host, target.port, "", "")
	else:
		Game.services.remote_target = {"host": target.host, "port": target.port}
		Game.join_game(target.host, target.port, "")
