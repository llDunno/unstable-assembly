extends Node
## Integration (V0): pictures of the Machine Zoo's signal-block row. ./gd shot 50 -- --host --map=machine_zoo --port=33792 --no-ui --no-save --test=res://tests/v0_zoo_shot.gd
func _ready() -> void:
	get_tree().create_timer(45.0).timeout.connect(func() -> void: print("[test] FAIL shot timeout"); get_tree().quit(1))
	_run()

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_v0_%s.png" % name)
	print("[shot] saved ", name)

func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	var w := Game.world
	var me: PlayerInfo = Game.players[1]
	var ctl: LocalController = w.players.local
	var zb := w.get_node("ZooBlocks") as ZooBlocks
	var a := zb.cell("lb_and", 0)
	var spot := Transform3D(Basis(), Vector3(a.x + 9.0, 12.05, a.z + 0.5))
	w.players.teleport(me, spot)
	ctl.yaw = PI / 2.0; ctl.pitch = -0.45
	await get_tree().create_timer(1.5).timeout
	await _snap("row_off")
	for c in [zb.cell("lb_and", 0, -3), zb.cell("lb_and", 0, 3), zb.cell("lb_switch_lamp", -3), zb.cell("lb_not", -4)]:
		w.voxels.set_block(c, LbDefs.id_for(LbDefs.SWITCH, 0, true), 0)
	await get_tree().create_timer(2.0).timeout
	await _snap("row_on")
	get_tree().quit(0)
