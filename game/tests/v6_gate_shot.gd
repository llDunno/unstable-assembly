extends Node
## Team V6: pictures of a server gate and of the question it asks. Run: ./gd shot 40 -- --host --map=meadow --port=33761 --no-ui --no-save --test=res://tests/v6_gate_shot.gd
## Writes shot_gate_a.png (the gate) and shot_gate_b.png (the dialog) next to the project.
func _ready() -> void:
	await get_tree().create_timer(3.0).timeout
	var w := Game.world
	var me: PlayerInfo = Game.players[1]
	var ctl: LocalController = w.players.local
	var at: Vector3 = me.position
	var fwd := Vector3(0, 0, -1)
	var gp := Vector3(at.x, at.y + 1.7, at.z - 5.5)
	var pr := w.props.spawn("gadget_gate", Transform3D(Basis(), gp), 0, true)
	var g: Gadget = w.logic.gadgets[pr.pid]
	g.cfg["code"] = "203.0.113.9:24565"; g.cfg["label"] = "Frosty Lab"
	w.logic.gates._sync_labels(w.logic.gates.gates())
	ctl.yaw = 0.0; ctl.pitch = 0.0
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png("res://../shot_gate_a.png")
	w.logic.gates.offer(1, g, 5000.0)
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png("res://../shot_gate_b.png")
	get_tree().quit(0)
