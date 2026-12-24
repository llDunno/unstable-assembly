extends Node
## Pictures of the block team (polish wave 4): the held glass cube, the ghost, the outline on the darkest and the lightest block, the
## "cannot" looks, the place pop and the break flash as strips of slowed-down frames. Listen host with rendering (./gd shot):
##   APPDATA=<fresh> ./gd shot 120 -- --host --port=P --no-save --map=meadow --mode=sandbox --no-ui --no-vsync --test=res://tests/pl2_block_shots.gd --out=<prefix>
## Writes deliver/<prefix>_<name>.png. Works on the old code too (it only calls BlockFx.placed / broken and the cursor).
var local: LocalController
var v: VoxelWorld
var cursor: BlockCursor
var out := "pl2b"
var base := Vector3i.ZERO
var fwd := Vector3.FORWARD
var _ground := {}

func _ready() -> void:
	out = Config.args.get("out", "pl2b")
	get_tree().create_timer(110.0).timeout.connect(func(): print("[pl2s] FAIL timeout"); get_tree().quit(1))
	await _wait(2.0)
	for i in 80:
		if Game.world and Game.world.players.local and Game.world.players.local.alive: break
		await _wait(0.25)
	await _wait(2.5)
	local = Game.world.players.local; v = Game.world.voxels
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for h in Game.world.handlers: if h is BlockHandler: cursor = h.cursor
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../deliver"))
	_build_wall()
	await _wait(1.0)
	Game.hotbar[0] = "block:grass"; Game.hotbar[1] = "block:planks"; Game.hotbar[2] = "block:stone"; Game.hotbar[3] = "block:glass"
	Game.hotbar[4] = "block:snow"; Game.hotbar[5] = "block:obsidian"; Game.hotbar[6] = "block:leaves"; Game.hotbar[7] = "block:lamp"
	Game.hotbar_changed.emit()
	# the held glass cube, and the ghost of glass, of the darkest and the lightest block
	for slot in [3, 5, 4]:
		Game.select(slot); await _wait(0.5)
		await _aim_wall_col(2, 0)
		await _shot("ghost_%s" % Game.hotbar[slot].get_slice(":", 1))
	# the outline (outline only setting) on the darkest (obsidian, col 4), the lightest (snow, col 3) and the lamp (col 6)
	Config.set_setting("block_preview", 1)
	for col in [4, 3, 6]:
		Game.select(2); await _wait(0.3)
		await _aim_wall_col(col, 1)
		await _shot("outline_col%d" % col)
	Config.set_setting("block_preview", 0)
	# the cannot looks: too far, inside the player, a block that cannot be placed by hand, and a cell the server refused
	Game.select(1); await _wait(0.3)
	var p := local.global_position - fwd * 4.0
	var x := floori(p.x); var z := floori(p.z)
	var d := (Vector3(x + 0.5, v.height_at(x, z), z + 0.5) - local.eye_pos()).normalized()
	local.yaw = atan2(-d.x, -d.z); local.pitch = asin(d.y)
	await _wait(0.5); await _shot("cannot_far")
	await _look(local.global_position + Vector3(0.1, -1.0, 0.0)); await _wait(0.4); await _shot("cannot_player")
	await _aim_wall_col(2, 0); await _wait(0.3)
	cursor.refused(cursor.ghost_cell); await _wait(0.12); await _shot("cannot_refused")
	await _wait(3.0)
	Game.hotbar[7] = "block:bedrock"; Game.hotbar_changed.emit(); Game.select(7); await _wait(0.4)
	await _aim_wall_col(2, 0); await _wait(0.4); await _shot("cannot_hidden")
	# the ghost steps aside when hurt
	Game.select(2); await _wait(0.4); await _aim_wall_col(2, 0)
	Game.world.combat.local_hurt.emit(10, Vector3.ZERO); await _wait(0.5); await _shot("ghost_aside")
	await _wait(2.5)
	# place and break: the effects themselves, slowed to a tenth so a 120 ms pop spans a dozen frames. Free-standing cells on the ground in
	# front of the player, looked at squarely, so the frames show the effect and nothing else.
	var o := local.global_position + fwd * 3.5
	var gx := floori(o.x); var gz := floori(o.z)
	var gy := v.height_at(gx, gz)
	for pair: Array in [["place", "stone", 0], ["break", "obsidian", 1], ["break_snow", "snow", 1], ["break_red", "red", 1], ["break_glass", "glass", 1]]:
		var cell := Vector3i(gx, gy, gz)
		var id := Registry.block_id(pair[1])
		Game.select(2); await _wait(0.3)
		if pair[2] == 1: v.set_block(cell, id, 0)
		else: v.set_block(cell, 0, 0)
		await _look(Vector3(cell) + Vector3(0.5, 0.5, 0.5)); await _wait(0.5)
		Engine.time_scale = 0.1
		if pair[2] == 1: v.set_block(cell, 0, 0); BlockFx.broken(Game.world, cell, id, false)
		else: v.set_block(cell, id, 0); BlockFx.placed(Game.world, cell, id, false)
		await _frames(pair[0], 10, 8)
		Engine.time_scale = 1.0
		await _wait(1.2)
		v.set_block(cell, 0, 0)
	print("[pl2s] done")
	get_tree().quit(0)

func _look(at: Vector3) -> void:
	var d := (at - local.eye_pos()).normalized()
	local.yaw = atan2(-d.x, -d.z); local.pitch = asin(d.y)
	await _wait(0.3)

func _build_wall() -> void:
	var p := local.global_position
	fwd = -Vector3(sin(local.yaw), 0.0, cos(local.yaw))
	var ids := ["glass", "planks", "stone", "snow", "obsidian", "leaves", "lamp", "sand", "brick"]
	var o := p + fwd * 3.0
	var right := fwd.cross(Vector3.UP)
	for i in ids.size():
		var c := Vector3i((o + right * (i - 4)).floor())
		var ground := v.height_at(c.x, c.z)
		_ground[i] = ground
		for y in 2:
			v.set_block(Vector3i(c.x, ground + y, c.z), Registry.block_id(ids[i]), 0)
	base = Vector3i(o.floor())
	print("[f2s] wall built around ", base, " facing ", fwd)

func _wall_cell(col: int, row: int) -> Vector3i:
	var o := local.global_position + fwd * 3.0
	var right := fwd.cross(Vector3.UP)
	var c := Vector3i((o + right * (col - 4)).floor())
	c.y = _ground[col] + row
	return c

func _aim_wall(slot: int) -> void: await _aim_wall_col(slot, 0)

func _aim_wall_col(col: int, row: int) -> void:
	var c := _wall_cell(col, row)
	var target := Vector3(c) + Vector3(0.5, 0.5, 0.5) + Vector3(-fwd.x, 0, -fwd.z) * 0.5
	var d := (target - local.eye_pos()).normalized()
	local.yaw = atan2(-d.x, -d.z); local.pitch = asin(d.y)
	await _wait(0.5)

func _strip(name: String, col_from: int, col_to: int, frames: int) -> void:
	for i in frames:
		var cc := lerpf(col_from, col_to, float(i) / (frames - 1))
		var c := _wall_cell(0, 0)
		var o := local.global_position + fwd * 3.0
		var right := fwd.cross(Vector3.UP)
		var t := Vector3(o + right * (cc - 4)); t.y = c.y + 0.5
		var d := (t - local.eye_pos()).normalized()
		local.yaw = atan2(-d.x, -d.z); local.pitch = asin(d.y)
		await get_tree().process_frame
		await _shot("%s_%02d" % [name, i])
		await _wait(0.016)

func _frames(name: String, n: int, skip: int) -> void:
	for i in n:
		await _shot("%s_%02d" % [name, i])
		for k in skip: await get_tree().process_frame

func _mouse(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = b; e.pressed = down; e.position = get_viewport().get_visible_rect().size / 2; Input.parse_input_event(e)
func _click_press(b: MouseButton) -> void: _mouse(b, true)
func _click_release(b: MouseButton) -> void: _mouse(b, false)
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../deliver/%s_%s.png" % [out, n])
