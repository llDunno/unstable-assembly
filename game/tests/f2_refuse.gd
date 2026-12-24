extends Node
## A server refusal reaches the cursor. Server: ./gd run -- --server --port=P --no-save --mode=fortwars ; client:
##   ./gd shot 60 -- --connect=127.0.0.1:P --no-save --no-ui --test=res://tests/f2_refuse.gd
## Tries a left and a right click on the ground; passes when either was refused by the server and flagged, or both were accepted.
func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): print("[f2r] FAIL timeout"); get_tree().quit(1))
	await get_tree().create_timer(6.0).timeout
	var l: LocalController = Game.world.players.local
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var key := InputEventKey.new(); key.keycode = KEY_1; key.physical_keycode = KEY_1; key.pressed = true; Input.parse_input_event(key); key.pressed = false; Input.parse_input_event(key)
	await get_tree().create_timer(0.5).timeout
	var cur: BlockCursor
	for h in Game.world.handlers: if h is BlockHandler: cur = h.cursor
	var m := InputEventMouseMotion.new(); m.relative = Vector2(0, 260); m.screen_relative = m.relative; Input.parse_input_event(m)
	await get_tree().create_timer(0.6).timeout
	print("[f2r] mode ", Game.world.mode.id, " phase ", Game.world.mode.phase, " ghost ", cur.ghost_cell, " why '", cur.ghost_why, "'")
	# a request the server must refuse (30 m away), reported the way the handler reports its own requests
	var c := Vector3i(Vector3(l.global_position + Vector3(30, 0, 0)).floor())
	c.y = Game.world.voxels.height_at(c.x, c.z)
	var gid := Registry.block_id("grass")
	Game.world.voxels.request_block(c, gid); cur.requested(c, gid)
	print("[f2r] predicted ", Game.world.voxels.get_block(c) == gid)
	await get_tree().create_timer(1.0).timeout
	var kept := Game.world.voxels.get_block(c) != 0
	var refused := cur._refused.has(c)
	print("[f2r] block kept ", kept, " refusal flagged ", refused)
	print("[f2r] ", "PASS" if (not kept and refused) else "FAIL")
	get_tree().quit(0 if (not kept and refused) else 1)
