extends Node
## POLISH gate, THE PICTURES FOR THE JUDGE SHEET (docs/polish/JUDGE_SHEET.md): one strip of pictures per item that only a person can judge
## (a few frames of what the item is about, side by side, in the order they happen). One listen-server process in a window of the invisible
## desktop with the real interface, real input events. The pictures are for the person; no verdict is made here.
##   ./gd shot 240 -- --host --map=flatgrass --mode=sandbox --port=P --no-save --no-first-run --no-vsync --pics=<dir> [--part=8,14,...] --test=res://tests/gate/gate_judge.gd
##   (--part=42 needs Barricade: --map=town --mode=barricade)
## Writes <dir>/j<item>.png (and j<item>_grey.png for the colour item). Items: 8 14 16 18 23 26 28 30 31 32 33 35 38 42 44 46 61 87 97 (29 is not made: see the sheet).
var pics := ""
var parts: PackedStringArray = []
var w: World
var l: LocalController
var cam: Camera3D
var _props: Array = []
var _home := Vector3.ZERO
var _saved: Dictionary = {}     ## cell -> block id of ground a scene digs into, put back afterwards
const FRAME_W := 480

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	pics = str(Config.args.get("pics", ""))
	parts = str(Config.args.get("part", "8,14,16,18,23,26,28,30,31,32,33,35,38,44,46,61,87,97")).split(",")   # 29 needs a second player: on a listen host the server drops the beam of an invented holder; 42 needs an ammo mode
	get_tree().create_timer(280.0).timeout.connect(func() -> void: printerr("[gate_judge] timeout"); get_tree().quit(2))
	Game.session_ready.connect(_start, CONNECT_ONE_SHOT)
	if Game.world != null and Game.me() != null and Game.me().alive: _start.call_deferred()

var _started := false
func _start() -> void:
	if _started: return
	_started = true
	await _wait(3.0)
	w = Game.world; l = w.players.local; cam = w.players.camera()
	_home = l.global_position
	Engine.max_fps = 60
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	DirAccess.make_dir_recursive_absolute(pics)
	await _wait(1.0)
	for p: String in parts:
		if p == "": continue
		print("[gate_judge] item ", p)
		await call("_j" + p)
		await _clean()
	print("[gate_judge] RESULT DONE")
	get_tree().quit(0)

# --- helpers -----------------------------------------------------------------------------------------------------------
func _ev(action: String, pressed: bool) -> InputEvent:
	var e: InputEvent = (InputMap.action_get_events(action)[0] as InputEvent).duplicate()
	if e is InputEventKey: e.pressed = pressed
	elif e is InputEventMouseButton: e.pressed = pressed; e.position = get_viewport().get_visible_rect().size / 2.0
	return e

func _send(action: String, pressed: bool) -> void:
	Input.parse_input_event(_ev(action, pressed)); Input.flush_buffered_events()

func _tap(action: String, frames := 4) -> void:
	_send(action, true)
	for i in frames: await get_tree().process_frame
	_send(action, false)

func _aim_at(pt: Vector3) -> void:
	var d := (pt - l.eye_pos()).normalized()
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(d.y)

func _slot(item: String) -> void:
	Game.set_slot(0, item); Game.select(0)
	await _wait(0.9)

func _spawn(def: String, pos: Vector3, frozen := true) -> Prop:
	var p := w.props.spawn(def, Transform3D(Basis(), pos), 1, frozen)
	_props.append(p)
	await _wait(0.4)
	return p

func _ahead(dist: float, side := 0.0, dy := -0.5) -> Vector3:
	var b := Basis.from_euler(Vector3(0, l.yaw, 0))
	return l.eye_pos() + b * Vector3(side, dy, -dist)

func _clean() -> void:
	_send("primary", false); _send("secondary", false)
	l.bot = {}
	l.third = false
	for p: Prop in _props: if is_instance_valid(p): w.props.remove(p.pid)
	_props.clear()
	for c: Vector3i in _blocks: w.voxels.set_block(c, 0)
	_blocks.clear()
	for c: Vector3i in _saved: w.voxels.set_block(c, _saved[c])
	_saved.clear()
	l.global_position = _home; l.velocity = Vector3.ZERO
	Game.me().health = 100
	l.yaw = 0.0; l.pitch = 0.0
	await _wait(0.5)

var _blocks: Array = []
## Remembers the blocks of a box of cells so that a scene may dig into them.
func _remember(c: Vector3i, r := 2, down := 3) -> void:
	for x in range(-r, r + 1):
		for y in range(-down, 2):
			for z in range(-r, r + 1):
				var k := c + Vector3i(x, y, z)
				if not _saved.has(k): _saved[k] = w.voxels.get_block(k)
func _block(c: Vector3i, key: String) -> void:
	if not _saved.has(c): _saved[c] = w.voxels.get_block(c)      # a cell that was ground is ground again afterwards
	w.voxels.set_block(c, Registry.block_id(key)); _blocks.append(c)

func _shot(crop := Rect2i()) -> Image:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if crop.size != Vector2i.ZERO: img = img.get_region(crop)
	return img

func _centre(half_w: int, half_h: int) -> Rect2i:
	var s := get_viewport().get_visible_rect().size
	return Rect2i(int(s.x) / 2 - half_w, int(s.y) / 2 - half_h, half_w * 2, half_h * 2)

## n pictures, the first now, then one every `gap` seconds.
func _row(n: int, gap: float, crop := Rect2i()) -> Array:
	var out: Array = []
	for i in n:
		if i > 0: await _wait(gap)
		out.append(await _shot(crop))
	return out

func _save(imgs: Array, name: String, cols := 3, width := FRAME_W, grey := false) -> void:
	var tiles: Array = []
	for im: Image in imgs:
		var c: Image = im.duplicate()
		c.resize(width, maxi(1, int(float(width) * c.get_height() / c.get_width())), Image.INTERPOLATE_BILINEAR)
		if grey: c.convert(Image.FORMAT_L8); c.convert(Image.FORMAT_RGB8)
		tiles.append(c)
	var tw: int = tiles[0].get_width(); var th: int = tiles[0].get_height()
	var rows := int(ceil(float(tiles.size()) / cols))
	var gap := 6
	var sheet := Image.create_empty(cols * tw + (cols + 1) * gap, rows * th + (rows + 1) * gap, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.1, 0.1, 0.12))
	for i in tiles.size():
		var t: Image = tiles[i]
		sheet.blit_rect(t, Rect2i(Vector2i.ZERO, t.get_size()), Vector2i(gap + (i % cols) * (tw + gap), gap + (i / cols) * (th + gap)))
	sheet.save_png(pics.path_join(name + ".png"))
	print("[gate_judge] wrote ", name, ".png (", tiles.size(), " pictures)")

# --- 8: the wheel while holding ---------------------------------------------------------------------------------------------
func _j8() -> void:
	await _slot("tool:physgun")
	var box := await _spawn("proto_box_a", _ahead(3.5), true)
	_aim_at(box.global_position); await _wait(0.4)
	_send("primary", true); await _wait(1.0)
	var c := _centre(330, 190)
	var imgs: Array = [await _shot(c)]
	for k in 5:
		_send("wheel_up", true); await _wait(0.12)
		imgs.append(await _shot(c))
	_send("primary", false)
	_save(imgs, "j8", 3, 480)

# --- 14: the crosshair while a gun cools down ----------------------------------------------------------------------------------
func _j14() -> void:
	await _slot("tool:gravgun")
	var box := await _spawn("proto_box_a", _ahead(4.5, 0.0, -0.9), true)
	box.freeze = false; box.user_frozen = false
	await _wait(1.2)                                         # it falls and settles
	_aim_at(box.global_position); await _wait(0.6)
	var c := _centre(100, 100)
	var imgs: Array = [await _shot(c)]
	_send("primary", true)
	for i in 5:
		await _wait(0.07 if i == 0 else 0.1)
		imgs.append(await _shot(c))
		if i == 1: _send("primary", false)
	_save(imgs, "j14", 6, 200)

# --- 16: the second click of a two-click tool -----------------------------------------------------------------------------------
func _j16() -> void:
	await _slot("tool:weld")
	var a := await _spawn("proto_box_a", _ahead(3.5, -1.3), true)
	var b := await _spawn("proto_box_a", _ahead(3.5, 1.5), true)
	_aim_at(a.global_position); await _wait(0.5)
	var imgs: Array = [await _shot()]                      # aiming at the first object, before any click
	await _tap("primary"); await _wait(0.4)
	imgs.append(await _shot())                              # the first click: the object is marked
	l.yaw -= 0.5; l.pitch = -0.1; await _wait(0.5)
	imgs.append(await _shot())                              # aiming elsewhere: a live line to the aim
	_aim_at(b.global_position); await _wait(0.5)
	imgs.append(await _shot())                              # aiming at the second object
	_save(imgs, "j16", 2, 560)

# --- 18: the target of the remover and of the paint ---------------------------------------------------------------------------------
func _j18() -> void:
	var a := await _spawn("proto_box_a", _ahead(2.8), true)
	var imgs: Array = []
	for tool: String in ["remover", "paint"]:
		await _slot("tool:" + tool)
		_aim_at(a.global_position); await _wait(0.6)
		imgs.append(await _shot(_centre(300, 170)))
	l.pitch = 1.0; await _wait(0.5)
	imgs.append(await _shot(_centre(300, 170)))            # aiming at the sky: nothing is outlined
	_save(imgs, "j18", 3, 480)

# --- 23: the physgun at nothing ----------------------------------------------------------------------------------------------------------
func _j23() -> void:
	await _slot("tool:physgun")
	l.pitch = 0.5; await _wait(0.4)
	var imgs: Array = [await _shot()]
	_send("primary", true)
	for i in 7:
		if i >= 4: await _wait(0.12)
		imgs.append(await _shot())
	_send("primary", false)
	_save(imgs, "j23", 4, 400)

# --- 26: a prop pushed against a wall -----------------------------------------------------------------------------------------------------
func _j26() -> void:
	await _slot("tool:physgun")
	var o := l.global_position
	for y in 4:
		for x in range(-4, 5): _block(Vector3i(floori(o.x) + x, floori(o.y) + y, floori(o.z) - 8), "stone")
	await _wait(0.6)
	var box := await _spawn("proto_box_a", _ahead(4.0), true)
	_aim_at(box.global_position); await _wait(0.4)
	_send("primary", true); await _wait(0.8)
	l.pitch = 0.0
	for i in 12: _send("wheel_up", true); await get_tree().process_frame
	var imgs: Array = []
	for i in 6:
		await _wait(0.25)
		imgs.append(await _shot())
	_send("primary", false)
	_save(imgs, "j26", 3)

# --- 28: the punt ------------------------------------------------------------------------------------------------------------------------------
func _j28() -> void:
	await _slot("tool:gravgun")
	var box := await _spawn("proto_box_a", _ahead(4.0, 0.0, -0.9), true)
	box.freeze = false; box.user_frozen = false
	await _wait(1.2)
	_aim_at(box.global_position); await _wait(0.6)
	var imgs: Array = [await _shot()]
	_send("primary", true)
	for i in 5:
		await _wait(0.05 if i < 3 else 0.15)
		imgs.append(await _shot())
		if i == 1: _send("primary", false)
	_save(imgs, "j28", 3)

# --- 29: the beam of somebody else ------------------------------------------------------------------------------------------------------------------
func _j29() -> void:
	var info := PlayerInfo.new(); info.id = 77; info.name = "Other"; info.alive = true; info.ready = true; Game.players[77] = info
	var rp := RemotePlayer.new(77); w.players.add_child(rp)
	rp.reset(l.global_position + Basis.from_euler(Vector3(0, l.yaw, 0)) * Vector3(1.5, 0, -6.0), PI, true)
	rp.flags = PMsg.F_GROUND | PMsg.F_ALIVE
	var box := await _spawn("proto_box_a", _ahead(9.0, -2.5, -0.4), true)
	box.held_by = 77; box.held_kind = "physgun"
	w.tools._cl_held([box.pid, 77, Vector3.ZERO, "physgun"])        # what the server tells everybody when somebody grabs
	await _wait(0.8)
	var imgs: Array = [await _shot()]
	_aim_at(rp.global_position + Vector3(0, 1.0, 0)); await _wait(0.5)
	imgs.append(await _shot())
	imgs.append(await _shot(_centre(300, 170)))
	box.held_by = 0
	w.tools.beams.clear(box.pid)
	rp.queue_free(); Game.players.erase(77)
	_save(imgs, "j29", 3)

# --- 30 31 32 33: the ghost and the outline of blocks -------------------------------------------------------------------------------------------------
func _j30() -> void:
	await _slot("block:planks")
	l.yaw = 0.0; l.pitch = -0.55; await _wait(0.8)
	var imgs: Array = [await _shot()]
	l.yaw = 0.7; await _wait(0.5)
	imgs.append(await _shot())
	l.yaw = -0.7; l.pitch = -0.35; await _wait(0.5)
	imgs.append(await _shot())
	_save(imgs, "j30", 3)

func _j31() -> void:
	await _slot("block:stone")
	var o := l.global_position
	var imgs: Array = []
	for key: String in ["black", "obsidian", "snow", "white"]:
		var c := Vector3i(floori(o.x), floori(o.y), floori(o.z) - 3)
		_block(c, key)
		await _wait(0.4)
		_aim_at(Vector3(c) + Vector3(0.5, 1.0, 0.5)); await _wait(0.6)   # the top face: its outline is the one to read
		imgs.append(await _shot(_centre(280, 160)))
		w.voxels.set_block(c, int(_saved.get(c, 0))); _blocks.clear()
		await _wait(0.2)
	_save(imgs, "j31", 2, 480)

func _j32() -> void:
	await _slot("block:planks")
	var o := l.global_position
	var imgs: Array = []
	var why := []
	var bh := w.handler_for("block:planks") as BlockHandler
	var c := Vector3i(floori(o.x), floori(o.y), floori(o.z) - 3)
	_block(c, "stone"); await _wait(0.4)
	_aim_at(Vector3(c) + Vector3(0.5, 1.0, 0.5)); await _wait(0.8)         # the top of a block: the cell above it is free
	imgs.append(await _shot(_centre(300, 170))); why.append(bh.cursor.ghost_why)
	# a block right next to the body, looked at from the side: the cell the ghost wants is the one the body stands in (the camera is put behind the body to see it)
	var east := Vector3i(floori(o.x) + 1, floori(o.y), floori(o.z))
	_block(east, "stone"); await _wait(0.4)
	_aim_at(Vector3(east) + Vector3(0.0, 0.5, 0.5)); await _wait(0.8)
	l.third = true; await _wait(0.8)
	imgs.append(await _shot(_centre(150, 100))); why.append(bh.cursor.ghost_why)   # close: the far view of the whole screen hid the ghost
	l.third = false
	# a block beyond the reach (7.5 m) but near enough for the ghost to be shown
	l.yaw = 0.0; l.pitch = -0.05
	var far := Vector3i(floori(o.x), floori(o.y), floori(o.z) - 8)
	_block(far, "stone"); await _wait(0.4)
	_aim_at(Vector3(far) + Vector3(0.5, 1.0, 0.5)); await _wait(0.8)
	imgs.append(await _shot(_centre(120, 70))); why.append(bh.cursor.ghost_why)
	print("[gate_judge] 32: ghost problems seen (empty = a ghost that can be filled): ", why)
	_save(imgs, "j32", 3, 480)

func _j33() -> void:
	await _slot("block:planks")
	var o := l.global_position
	var c := Vector3i(floori(o.x), floori(o.y), floori(o.z) - 3)
	_block(c, "stone")
	await _wait(0.4)
	var imgs: Array = []
	for s: float in [0.0, 0.8, -0.8]:
		_aim_at(Vector3(c) + Vector3(0.5, 0.5, 0.5)); l.yaw += s * 0.3; await _wait(0.7)
		imgs.append(await _shot(_centre(280, 160)))
	_save(imgs, "j33", 3, 480)

# --- 35: a block placed and a block broken -----------------------------------------------------------------------------------------------------------------
func _j35() -> void:
	await _slot("block:planks")
	l.yaw = 0.0; l.pitch = -0.55; await _wait(0.6)
	var hit := w.aim(l.eye_pos(), -cam.global_transform.basis.z, 6.0, Layers.WORLD)
	if hit.has("cell"): _remember(hit.cell)
	var imgs: Array = [await _shot(_centre(280, 160))]
	_send("secondary", true); await _wait(0.15); _send("secondary", false)
	for gap: float in [0.03, 0.04, 0.05, 0.1]:
		await _wait(gap)
		imgs.append(await _shot(_centre(280, 160)))
	if hit.has("place"): _blocks.append(hit.place)
	# now the block that was just put is broken with the left button
	await _wait(0.8)
	_send("primary", true); await _wait(0.1); _send("primary", false)    # one break, not a dig through the floor
	for gap: float in [0.0, 0.05, 0.08, 0.15, 0.3]:
		await _wait(gap)
		imgs.append(await _shot(_centre(280, 160)))
	_save(imgs, "j35", 3, 400)

# --- 38: the ghost while sprinting and when hurt -----------------------------------------------------------------------------------------------------------------
func _j38() -> void:
	await _slot("block:planks")
	l.yaw = 0.0; l.pitch = -0.5; await _wait(0.8)
	var imgs: Array = [await _shot(_centre(280, 160))]
	l.bot = {"move": Vector2(0, -1), "sprint": true, "yaw": 0.0, "pitch": -0.5}
	await _wait(0.8)
	imgs.append(await _shot(_centre(280, 160)))
	l.bot = {}
	await _wait(1.2)
	w.combat._cl_damage([20, Vector3(0, 0, 1)])
	await _wait(0.25)
	imgs.append(await _shot(_centre(280, 160)))
	await _wait(1.2)
	imgs.append(await _shot(_centre(280, 160)))
	_save(imgs, "j38", 2, 480)

# --- 42 (Barricade): a reload ----------------------------------------------------------------------------------------------------------------------------------------
func _j42() -> void:
	if not w.mode.uses_ammo(): print("[gate_judge] 42 needs an ammo mode"); return
	await _slot("weapon:blaster")
	l.pitch = 0.9
	await _tap("primary"); await _wait(0.7)
	var imgs: Array = [await _shot()]
	await _tap("reload")
	for i in 5:
		await _wait(0.2)
		imgs.append(await _shot())
	_save(imgs, "j42", 3)

# --- 44: the crosshair of a gun ----------------------------------------------------------------------------------------------------------------------------------------------
func _j44() -> void:
	var imgs: Array = []
	var c := _centre(70, 70)
	await _slot("weapon:smg")
	l.pitch = 0.0; await _wait(0.5)
	imgs.append(await _shot(c))                              # standing still
	l.bot = {"move": Vector2(0, -1), "sprint": true, "yaw": l.yaw, "pitch": 0.0}; await _wait(0.8)
	imgs.append(await _shot(c))                              # running
	l.bot = {}; await _wait(0.8)
	_send("primary", true); await _wait(0.5)
	imgs.append(await _shot(c))                              # firing without a stop
	_send("primary", false); await _wait(0.6)
	await _slot("weapon:rifle")
	imgs.append(await _shot(c))                              # another gun, at rest
	_send("aim_down", true); await _wait(0.7)
	imgs.append(await _shot(c))                              # aiming down the sights
	_send("aim_down", false)
	_save(imgs, "j44", 5, 200)

# --- 46: the first gun, after a shot -------------------------------------------------------------------------------------------------------------------------------------------
func _j46() -> void:
	await _slot("weapon:blaster")
	l.pitch = 0.3; await _wait(0.5)
	var imgs: Array = [await _shot()]
	_send("primary", true)
	await get_tree().process_frame; await get_tree().process_frame
	_send("primary", false)
	for gap: float in [0.0, 0.04, 0.06, 0.12, 0.3]:
		await _wait(gap)
		imgs.append(await _shot())
	_save(imgs, "j46", 3)

# --- 61: the camera behind the body, close to walls ------------------------------------------------------------------------------------------------------------------------------
func _j61() -> void:
	# a room open on one side, 2 m wide: the camera behind the body is always pressed against a wall (a long wall behind, a short one at each side). The frames look out of
	# the room, along each side wall, and across the long wall: where the camera would pass through a wall, the grass or the other side of the brick would show.
	var o := l.global_position
	for y in 4:
		for x in range(-2, 3): _block(Vector3i(floori(o.x) + x, floori(o.y) + y, floori(o.z) + 2), "brick")
		for z in range(-1, 3):
			_block(Vector3i(floori(o.x) - 2, floori(o.y) + y, floori(o.z) + z), "brick"); _block(Vector3i(floori(o.x) + 2, floori(o.y) + y, floori(o.z) + z), "brick")
	await _wait(0.6)
	l.third = true
	var imgs: Array = []
	for yaw: float in [0.0, 0.7, -0.7, PI * 0.5, -PI * 0.5, PI]:
		l.yaw = yaw; l.pitch = -0.15; await _wait(0.9)
		imgs.append(await _shot())
	_save(imgs, "j61", 3)

# --- 87: the F3 overlay ----------------------------------------------------------------------------------------------------------------------------------------------------------------
func _j87() -> void:
	var ui := get_tree().get_first_node_in_group("ui_root")
	ui.net.visible = true
	await _wait(0.8)
	var s := get_viewport().get_visible_rect().size
	var imgs: Array = [await _shot(Rect2i(int(s.x) - 420, 60, 420, 260))]
	ui.net.visible = false
	_save(imgs, "j87", 1, 420)

# --- 97: colour alone ------------------------------------------------------------------------------------------------------------------------------------------------------------------------
func _j97() -> void:
	var imgs: Array = []
	var c := _centre(110, 110)
	await _slot("tool:gravgun")
	var own := await _spawn("proto_box_a", _ahead(5.0, -2.0), true)
	var far := await _spawn("proto_box_a", _ahead(13.0, 2.0), true)
	var frz := await _spawn("proto_box_a", _ahead(4.0, 2.0), true)
	for target: Prop in [own, far, frz]:
		_aim_at(target.global_position); await _wait(0.7)
		imgs.append(await _shot(c))                           # what a click would do: ring shapes of three answers
	l.pitch = 1.0; await _wait(0.6)
	imgs.append(await _shot(c))
	l.pitch = 0.0
	for killed: bool in [false, true]:
		w.combat._cl_hit_confirm([killed, 10]); await _wait(0.05)
		imgs.append(await _shot(c))                           # a hit and a kill
		await _wait(0.6)
	await _slot("block:planks")
	l.pitch = -0.5; await _wait(0.8)
	imgs.append(await _shot(c))                               # a ghost that can be filled
	l.pitch = -1.45; await _wait(0.8)
	imgs.append(await _shot(c))                               # one that cannot
	_save(imgs, "j97", 5, 220)
	_save(imgs, "j97_grey", 5, 220, true)
