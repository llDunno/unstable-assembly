class_name ThrustInput
extends Node
## Team P2. Client: while the thrust action (F) is held and the mouse is captured, the server fires this player's thrusters.
## The server side (PropNet.THRUST, ConstraintManager._thruster) always existed; nothing on the client ever sent the key.
var _on := false

func _process(_dt: float) -> void:
	var w: World = get_parent().world if get_parent() != null else null
	var l: LocalController = w.players.local if w != null and w.players != null else null
	var want := Input.is_action_pressed("thrust") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and l != null and l.alive
	if want != _on:
		_on = want
		Net.to_server(PropNet.THRUST, [want])

func _exit_tree() -> void:
	if _on and Net.active: Net.to_server(PropNet.THRUST, [false])
