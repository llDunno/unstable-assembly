extends Node
## Block preview test with real input events (see int_input.gd). Run through ./gd shot (needs rendering):
##   listen host:  ./gd shot 120 -- --host --port=30052 --no-save --map=meadow --mode=sandbox --no-ui --test=res://tests/f2_cursor.gd
##   as client:    ./gd shot 120 -- --connect=127.0.0.1:30053 --no-save --no-ui --test=res://tests/f2_cursor.gd   (server: ./gd run -- --server --port=30053 --no-save)
## For every probe point: look there with mouse motion, read what the cursor shows, click for real, and compare with what changed.
var ok := true
var local: LocalController
var cursor: BlockCursor
var handler: BlockHandler
var v: VoxelWorld
var gid := 0
var probes := 0
var frames := 0

class FakeBreaker extends ItemHandler:
	var reach_m := 4.0
	func handles(item: String) -> bool: return item == "fake:breaker"
	func breaks_blocks() -> bool: return true
	func reach() -> float: return reach_m

func _ready() -> void:
	get_tree().create_timer(110.0).timeout.connect(func(): print("[f2] FAIL timeout"); get_tree().quit(1))
	await _wait(2.0)
	for i in 80:
		if Game.world and Game.world.players.local and Game.world.players.local.alive: break
		await _wait(0.25)
	await _wait(2.0)
	local = Game.world.players.local if Game.world else null
	_check(local != null and local.alive, "in the world as " + ("host" if Net.is_server() else "client"))
	if local == null: _done(); return
	v = Game.world.voxels
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_tap(KEY_1); await _wait(0.4)
	for h in Game.world.handlers: if h is BlockHandler: handler = h
	_check(handler != null and Game.item() == "block:grass", "grass block selected: " + Game.item())
	cursor = handler.cursor; gid = Registry.block_id("grass")
	await _wait(1.0)
	await _walk_to_border()
	await _settings_checks()
	await _sweep()
	await _bad_cases()
	await _other_items()
	await _hold_repeat()
	await _frame_cost()
	print("[f2] probes ", probes)
	_done()

func _walk_to_border() -> void:
	var p := local.global_position
	var xb := roundi(p.x / 16.0) * 16
	if xb < 8 or xb > v.SIZE.x - 8: xb = 16 if p.x < v.SIZE.x * 0.5 else v.SIZE.x - 16
	var dir := signf(xb - p.x) if absf(xb - p.x) > 0.5 else 1.0
	await _look(local.eye_pos() + Vector3(dir * 10.0, 0.0, 0.0))
	_key(KEY_W, true)
	for i in 120:
		await get_tree().physics_frame
		if absf(local.global_position.x - xb) < 1.6: break
	_key(KEY_W, false); await _wait(0.6)
	print("[f2] standing at ", local.global_position, " chunk border x=", xb)

func _sweep() -> void:
	var p := local.global_position
	var xb := roundi(p.x / 16.0) * 16
	var feet := Vector3i(p.floor())
	var pts: Array[Vector3] = []
	for dx in range(-3, 4):
		for dz in [-3, -2, 2, 3]:
			var x: int = xb + dx - (1 if dx > 0 else 0)
			var z: int = feet.z + int(dz)
			if absi(x - feet.x) < 2 and absi(z - feet.z) < 2: continue
			var top := v.height_at(x, z)
			if top == 0: continue
			for off in [Vector2(0.5, 0.5), Vector2(0.03, 0.5), Vector2(0.97, 0.9)]:
				pts.append(Vector3(x + off.x, top, z + off.y))
	pts.shuffle()
	var border_pts := pts.filter(func(q: Vector3): return int(floorf(q.x)) in [xb - 1, xb])
	var rest := pts.filter(func(q: Vector3): return not (int(floorf(q.x)) in [xb - 1, xb]))
	var list: Array[Vector3] = []
	list.append_array(border_pts.slice(0, 12)); list.append_array(rest.slice(0, 5))
	var n_border := 0
	for q in list:
		if local.eye_pos().distance_to(q) > 5.4: continue
		await _probe(q, xb)
		if int(floorf(q.x)) in [xb - 1, xb]: n_border += 1
	_check(n_border >= 4, "probed %d points on the two cells next to the chunk border (x %d | %d)" % [n_border, xb - 1, xb])

## Look at q, break what the outline shows, place what the ghost shows; compare with what really changed.
func _probe(q: Vector3, xb: int) -> void:
	await _look(q)
	var f_want := cursor.face_wanted; var f := cursor.face_cell; var fn := cursor.face_normal
	var g_want := cursor.ghost_wanted; var g := cursor.ghost_cell; var g_bad := cursor.ghost_bad
	var hit: Dictionary = local.aim().hit
	var col := Vector3i(floori(q.x), floori(q.y - 0.5), floori(q.z))
	var tag := "q=(%.2f %.2f %.2f)" % [q.x, q.y, q.z]
	_check(f_want and f == col and fn == Vector3i.UP, "outline is on the aimed block's top face " + tag + " got " + str(f) + str(fn))
	_check(g_want and not g_bad and g == col + Vector3i.UP, "ghost is in the cell above " + tag + " got " + str(g) + (" bad:" + cursor.ghost_why if g_bad else ""))
	if not f_want: return
	var old := v.get_block(f)
	var before := _snap(f)
	_click(MOUSE_BUTTON_LEFT); await _wait(0.5)
	var d := _diff(before, f)
	_check(v.get_block(f) == 0 and d == [f], "left click broke exactly the outlined block " + str(f) + " changed=" + str(d) + " was " + str(old))
	await _look(q)
	var g2_want := cursor.ghost_wanted; var g2 := cursor.ghost_cell
	_check(g2_want and not cursor.ghost_bad and g2 == f, "after the break the ghost fills the hole " + str(f) + " got " + str(g2) + " hit " + str(local.aim().hit.get("cell")) + str(local.aim().hit.get("normal")) + " from " + str(local.eye_pos()) + " q " + str(q))
	if g2_want and not cursor.ghost_bad:
		before = _snap(g2)
		_click(MOUSE_BUTTON_RIGHT); await _wait(0.5)
		d = _diff(before, g2)
		_check(v.get_block(g2) == gid and d == [g2], "right click placed exactly in the ghost cell " + str(g2) + " changed=" + str(d))
	probes += 1
	# a vertical face: aim at the wall of the next column over (a different chunk when on the border), it must agree too
	var wall := Vector3(q.x, q.y - 0.5, q.z)
	await _look(wall)
	if cursor.face_wanted:
		var f3 := cursor.face_cell; var b3 := _snap(f3)
		_click(MOUSE_BUTTON_LEFT); await _wait(0.5)
		var d3 := _diff(b3, f3)
		_check(d3 == [f3] and v.get_block(f3) == 0, "(inside) outline == broken block " + str(f3) + " changed=" + str(d3))
		await _look(wall)
		if cursor.ghost_wanted and not cursor.ghost_bad:
			var g3 := cursor.ghost_cell; var b4 := _snap(g3)
			_click(MOUSE_BUTTON_RIGHT); await _wait(0.5)
			var d4 := _diff(b4, g3)
			_check(d4 == [g3] and v.get_block(g3) == gid, "(inside) ghost == placed block " + str(g3) + " changed=" + str(d4))
	probes += 1
	hit = {}

func _snap(c: Vector3i) -> Dictionary:
	var s := {}
	for x in range(c.x - 3, c.x + 4): for y in range(c.y - 3, c.y + 4): for z in range(c.z - 3, c.z + 4):
		s[Vector3i(x, y, z)] = v.get_block(Vector3i(x, y, z))
	return s

func _diff(before: Dictionary, _c: Vector3i) -> Array:
	var out := []
	for k: Vector3i in before: if v.get_block(k) != before[k]: out.append(k)
	return out

func _settings_checks() -> void:
	await _look(local.global_position + Vector3(3.0, -0.2, 0.0) + Vector3.UP * 0.0)
	await _look(_ground_point(3.0))
	Config.set_setting("block_preview", 0); await _wait(0.4)
	_check(cursor.ghost_wanted and cursor.face_wanted and cursor._ghost.visible and cursor._face.visible, "setting 0: ghost and outline shown")
	Config.set_setting("block_preview", 1); await _wait(0.4)
	_check(not cursor.ghost_wanted and cursor.face_wanted and not cursor._ghost.visible and cursor._face.visible, "setting 1: outline only")
	Config.set_setting("block_preview", 2); await _wait(0.4)
	_check(not cursor.ghost_wanted and not cursor.face_wanted and not cursor._ghost.visible and not cursor._face.visible, "setting 2: nothing")
	Config.set_setting("block_preview", 0); await _wait(0.4)
	_check(cursor._ghost.visible, "setting back to 0 shows the ghost again")

## A point on top of the ground about `dist` m away (horizontally) that the eye really sees, picked from 16 directions.
func _ground_point(dist: float) -> Vector3:
	var p := local.global_position
	for i in 16:
		var a := TAU * i / 16.0 + 0.3
		var x := floori(p.x + cos(a) * dist); var z := floori(p.z + sin(a) * dist)
		var top := v.height_at(x, z)
		if top == 0 or absi(x - floori(p.x)) + absi(z - floori(p.z)) < 2: continue
		var q := Vector3(x + 0.5, top, z + 0.5)
		var h := Game.world.aim(local.eye_pos(), q - local.eye_pos(), 9.0, Layers.ALL_SOLID, local.exclude_rids())
		if h.get("kind", "") == "block" and h.cell == Vector3i(x, top - 1, z) and Vector3(h.normal).y > 0.9: return q
	return Vector3(p.x + dist, v.height_at(floori(p.x + dist), floori(p.z)), p.z)

func _bad_cases() -> void:
	# too far: the ground about 7.5 m away
	var p := local.global_position
	var fx := 7.5
	var x := floori(p.x - fx); var z := floori(p.z + 0.5)
	await _look(Vector3(x + 0.5, v.height_at(x, z), z + 0.5))
	var dist: float = local.aim().hit.get("dist", 0.0)
	_check(cursor.ghost_wanted and cursor.ghost_bad and cursor.ghost_why == "far" and not cursor.face_wanted, "too far (%.1f m): ghost says cannot (%s), no outline" % [dist, cursor.ghost_why])
	var cell := cursor.ghost_cell; var b := v.get_block(cell)
	_click(MOUSE_BUTTON_RIGHT); await _wait(0.4)
	_click(MOUSE_BUTTON_LEFT); await _wait(0.4)
	_check(v.get_block(cell) == b, "clicks too far away change nothing")
	# inside the player: look straight down
	await _look(local.global_position + Vector3(0.1, -1.0, 0.0))
	_check(cursor.ghost_wanted and cursor.ghost_bad and cursor.ghost_why == "player", "looking at own feet: cannot place (%s)" % cursor.ghost_why)
	var c2 := cursor.ghost_cell
	_click(MOUSE_BUTTON_RIGHT); await _wait(0.4)
	_check(v.get_block(c2) == 0, "and a click does not place inside the player")
	# the pixel look of the cannot ghost: shader params
	var m := cursor._ghost_mat
	_check(float(m.get_shader_parameter("bad")) > 0.9, "cannot ghost uses the hatched look (bad=%.2f)" % float(m.get_shader_parameter("bad")))
	await _shot("cannot")
	# a refusal reported by the server flashes the ghost and keeps the cannot look on that cell
	await _look(_ground_point(3.0))
	var rc := cursor.ghost_cell
	cursor.refused(rc); await _wait(0.1)
	_check(cursor.ghost_bad and cursor.ghost_why == "refused", "a refused cell shows the cannot look")
	await _wait(0.5)

func _other_items() -> void:
	var fake := FakeBreaker.new(); Game.world.add_handler(fake)
	Game.hotbar[7] = "fake:breaker"; Game.hotbar_changed.emit()
	await _look(_ground_point(3.0))
	_tap(KEY_8); await _wait(0.5)
	_check(Game.item() == "fake:breaker" and cursor.face_wanted and not cursor.ghost_wanted, "an item that breaks blocks gets the outline, no ghost")
	await _look(local.eye_pos() + Vector3(0, 10, 0)); 
	_check(not cursor.face_wanted, "no outline when aiming at the sky")
	await _look(_ground_point(3.0)); fake.reach_m = 1.0; await _wait(0.3)
	_check(not cursor.face_wanted, "no outline beyond that item's reach")
	_tap(KEY_5); await _wait(0.5)
	_check(Game.item() == "tool:physgun" and not cursor.face_wanted and not cursor.ghost_wanted, "physgun: no highlight (left click does not break blocks)")
	_tap(KEY_1); await _wait(0.5)
	_check(cursor.ghost_wanted, "block item again: ghost back")

func _hold_repeat() -> void:
	# holding left click on the ground digs down a column, one block every 200 ms
	await _look(_ground_point(1.5))
	var t: Array[int] = []
	var cb := func(_c: Vector3i, _o: int, n: int, by: int): if n == 0 and by == Net.my_id(): t.append(Time.get_ticks_msec())
	v.block_changed.connect(cb)
	_mouse(MOUSE_BUTTON_LEFT, true); await _wait(1.3); _mouse(MOUSE_BUTTON_LEFT, false)
	v.block_changed.disconnect(cb)
	var gaps := []
	for i in range(1, t.size()): gaps.append(t[i] - t[i - 1])
	print("[f2] hold-break gaps ms ", gaps)
	_check(t.size() >= 4 and t.size() <= 8, "holding left click repeats (%d breaks in 1.3 s)" % t.size())
	var even := t.size() > 1
	for g: int in gaps: if absi(g - 200) > 45: even = false
	_check(even, "the repeat is even (about 200 ms)")
	# holding right click against something that cannot be placed: one error sound per 0.6 s at most
	await _look(local.global_position + Vector3(0.1, -1.0, 0.0))
	var plays := []
	var base: int = Sfx._last.get("error", -1)
	_mouse(MOUSE_BUTTON_RIGHT, true)
	for i in 24:
		await _wait(0.05)
		var now: int = Sfx._last.get("error", -1)
		if now != base: plays.append(now); base = now
	_mouse(MOUSE_BUTTON_RIGHT, false)
	print("[f2] error sounds while holding an impossible place for 1.2 s: ", plays.size())
	_check(plays.size() >= 1 and plays.size() <= 3, "a held impossible click does not spam the error sound (%d in 1.2 s)" % plays.size())

func _frame_cost() -> void:
	await _look(_ground_point(3.0))
	var view: BlockView = handler.view
	await _wait(3.0)
	var hit: Dictionary = local.aim().hit
	var t0 := Time.get_ticks_usec()
	for i in 2000: handler.place_problem(hit, true)
	print("[f2] bench place_problem %.2f us" % ((Time.get_ticks_usec() - t0) / 2000.0))
	t0 = Time.get_ticks_usec()
	for i in 2000: BlockHandler.can_break(Game.world, hit, 6.0)
	print("[f2] bench can_break %.2f us" % ((Time.get_ticks_usec() - t0) / 2000.0))
	t0 = Time.get_ticks_usec()
	for i in 2000: local.aim()
	print("[f2] bench aim cached %.2f us" % ((Time.get_ticks_usec() - t0) / 2000.0))
	t0 = Time.get_ticks_usec()
	for i in 2000: cursor._physics_process(0.016)
	print("[f2] bench cursor physics %.2f us" % ((Time.get_ticks_usec() - t0) / 2000.0))
	t0 = Time.get_ticks_usec()
	for i in 2000: cursor._process(0.016)
	print("[f2] bench cursor process %.2f us" % ((Time.get_ticks_usec() - t0) / 2000.0))
	print("[f2] cursor physics %.1f us, process %.1f us" % [cursor._cost_p, cursor._cost_r])
	print("[f2] cost per frame: cursor %.1f us, hand %.1f us" % [cursor.cost_us(), view.cost_us])
	_check(cursor.cost_us() + view.cost_us < 100.0, "script cost under 0.1 ms per frame (%.1f us)" % (cursor.cost_us() + view.cost_us))
	await _shot("ghost")

func _look(p: Vector3) -> void:
	for it in 3:
		var d := (p - local.eye_pos()).normalized()
		var ty := atan2(-d.x, -d.z); var tp := asin(d.y)
		var k := float(Config.setting("sensitivity", 0.25)) * 0.6 * PI / 180.0
		var inv := -1.0 if Config.setting("invert_y", false) else 1.0
		var rel := Vector2(-wrapf(ty - local.yaw, -PI, PI) / k, -(tp - local.pitch) / (k * inv))
		var m := InputEventMouseMotion.new(); m.relative = rel; m.screen_relative = rel; Input.parse_input_event(m)
		await get_tree().physics_frame
	for i in 3: await get_tree().physics_frame
	await get_tree().process_frame
	await _wait(0.12)
	for i in 60:   # a removed block's collider can outlive it by a few frames: wait until the ray sees the voxel data
		var h: Dictionary = local.aim().hit
		if h.is_empty() or v.get_block(h.cell) != 0: break
		await _wait(0.05)
	for i in 60:   # a removed block's collider can outlive it by a few frames: wait until the ray sees the voxel data
		var h: Dictionary = local.aim().hit
		if h.is_empty() or v.get_block(h.cell) != 0: break
		await _wait(0.05)

func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = down; Input.parse_input_event(e)
func _tap(k: Key) -> void: _key(k, true); await _wait(0.06); _key(k, false)
func _mouse(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = b; e.pressed = down; e.position = get_viewport().get_visible_rect().size / 2; Input.parse_input_event(e)
func _click(b: MouseButton) -> void:
	_mouse(b, true); await get_tree().create_timer(0.07).timeout; _mouse(b, false)
func _check(c: bool, n: String) -> void: print("[f2] ", "ok   " if c else "FAIL ", n); ok = ok and c
func _done() -> void: print("[f2] ", "PASS" if ok else "FAIL"); get_tree().quit(0 if ok else 1)
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../deliver"))
	get_viewport().get_texture().get_image().save_png("res://../deliver/f2_%s.png" % n)
