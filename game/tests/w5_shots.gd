extends Node
## Wave 5 pictures (vehicles and machines), 1600x900 on the invisible desktop. One kind per run:
##   ./gd shot 120 --resolution 1600x900 -- --no-vsync --no-save --seed=4242 --port=<mine> --test=res://tests/w5_shots.gd --w5=<kind> --out=<abs dir> [--prefix=after] <the world args>
## --w5=bend     a car through a bend seen from outside, wheels steering          --host --map=yard --mode=sandbox --no-ui
## --w5=bendbike the same for the motorcycle and the truck                          --host --map=yard --mode=sandbox --no-ui
## --w5=cart      the pallet cart of the zoo (wheels on any prop) set off by its switch    --host --map=yard --mode=sandbox --no-ui
## --w5=pivot     the pallet cart with its steering input switched on: the wheels at the front swing into the bend   --host --map=yard --mode=sandbox --no-ui
## --w5=factory  press, mill, assembler and belts working                           --host --map=millrace --mode=millrace --no-ui
## --w5=beam     the lit Lighthouse of Millrace                                      --host --map=millrace --mode=millrace --no-ui
## --w5=raft     a raft with people on the sea of the Flood                          --host --map=tidewater --mode=flood --no-ui
## --w5=tab      the Machines tab of the spawn menu                                  --host --map=yard --mode=sandbox
## --w5=prompt   the use prompt while driving and when aiming at a car               --host --map=yard --mode=sandbox
var kind := ""
var out := ""
var prefix := "after"
var w: World
var ui: CanvasLayer
var cam: Camera3D
var fails := 0

func _ready() -> void:
	kind = str(Config.args.get("w5", ""))
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots")))
	prefix = str(Config.args.get("prefix", "after"))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("limit", 110.0))).timeout.connect(func() -> void: print("[w5s] FAIL timeout"); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	var win := get_window()
	win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO; win.size = Vector2i(1600, 900)
	call_deferred("_" + kind)

func _snap(name_: String, frames := 3) -> void:
	for i in frames: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s_%s.png" % [out, prefix, name_])
	print("[w5s] saved %s %dx%d" % [name_, img.get_width(), img.get_height()])

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ingame() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null: await get_tree().process_frame
	if ui != null and "state" in ui:
		while ui.state != "game": await get_tree().process_frame
	w = Game.world

func _camera() -> void:
	cam = Camera3D.new(); cam.far = 500; w.add_child(cam); cam.current = true

func _look(pos: Vector3, at: Vector3, fov := 55.0) -> void:
	cam.fov = fov; cam.position = pos; cam.look_at(at)

func _done() -> void:
	print("[w5s] ", "PASS" if fails == 0 else "FAIL", " ", kind)
	get_tree().quit(0 if fails == 0 else 1)

func _ground_y(x: float, z: float) -> float:
	for y in range(60, 0, -1): if w.voxels.is_solid(Vector3i(floori(x), y, floori(z))): return float(y + 1)
	return 12.0

# --- the bend -----------------------------------------------------------------------------------------------------------------------------
func _bend() -> void: await _bend_of(["vehicle_car_sedan"])
func _bendbike() -> void: await _bend_of(["vehicle_motorcycle", "vehicle_truck_red"])

## A lane of open ground 60 m long and 22 m wide along +X: the first place on a grid over the map where nothing but the floor is in the way.
func _clear_lane() -> Vector3:
	var space := w.get_world_3d().direct_space_state
	for z in range(110, 18, -8):
		for x in range(8, 70, 8):
			var gy := _ground_y(float(x) + 30.0, float(z))
			var shape := BoxShape3D.new(); shape.size = Vector3(60, 3, 22)
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = shape; q.transform = Transform3D(Basis(), Vector3(x + 30.0, gy + 2.2, z)); q.collision_mask = Layers.WORLD | Layers.PROPS
			if space.intersect_shape(q, 1).is_empty() and absf(_ground_y(float(x), float(z)) - gy) < 0.1 and absf(_ground_y(float(x) + 60.0, float(z)) - gy) < 0.1: return Vector3(x, gy, z)
	return Vector3(40, _ground_y(40, 70), 70)

func _bend_of(ids: Array) -> void:
	await _ingame()
	_camera()
	var driver := PlayerInfo.new(); driver.id = 3001; driver.name = "Driver"; driver.ready = true; driver.alive = true
	Game.players[driver.id] = driver
	var lane := _clear_lane()
	print("[w5s] lane ", lane)
	for id: String in ids:
		var d := Registry.prop(id)
		var car := w.props.spawn(id, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(lane.x + 3.0, lane.y + float(d.wheels[0].radius) - float(d.wheels[0].pos[1]) + 0.1, lane.z)), 1)
		await _wait(1.0)
		driver.position = car.global_position + Vector3(0, 3.0, 4)
		w.vehicles.enter(driver, car)
		var home := car.global_transform
		var sheet: Array[Image] = []
		var t := 0.0; var step := 0.0
		# straight, then one left bend, then straight again, at a walking-pace-plus speed so the wheels can be followed. The camera goes along with the
		# car, ahead of it and to its left, but does not turn with it: the car swings round in front of the lens and its front wheels turn
		while t < 4.6:
			var steer := 0.0 if (t < 1.2 or t > 2.9) else 1.0
			w.vehicles._sv_input(3001, [0.55, steer, 0])
			await get_tree().process_frame
			var dt := get_process_delta_time()
			t += dt; step += dt
			var p := car.global_position
			_look(p + Vector3(4.2, 1.9, -7.2), p + Vector3(0.0, 0.5, 0.0), 44.0)
			if t > 0.4 and step >= 0.4 and sheet.size() < 8:
				step = 0.0
				await RenderingServer.frame_post_draw
				sheet.append(get_viewport().get_texture().get_image())
		_sheet(sheet, "bend_%s" % id.trim_prefix("vehicle_"), 4)
		# close to the front wheels: a camera on the car's front left, riding along, while it takes a bend from standstill
		w.vehicles._sv_input(3001, [0.0, 0.0, 2])
		car.linear_velocity = Vector3.ZERO; car.angular_velocity = Vector3.ZERO; car.global_transform = home
		await _wait(0.6)
		t = 0.0; step = 0.0
		var close: Array[Image] = []
		while t < 3.6 and close.size() < 6:
			w.vehicles._sv_input(3001, [0.5, 0.0 if t < 0.6 else 1.0, 0])
			await get_tree().process_frame
			var dt2 := get_process_delta_time()
			t += dt2; step += dt2
			var xf := car.global_transform
			var eye := xf.origin + xf.basis.z * 2.7 + xf.basis.x * 3.0 + Vector3(0, 0.8, 0)
			_look(eye, xf.origin + xf.basis.z * 0.9 + xf.basis.x * 0.7 + Vector3(0, -0.1, 0), 50.0)
			if t > 0.5 and step >= 0.45:
				step = 0.0
				await RenderingServer.frame_post_draw
				close.append(get_viewport().get_texture().get_image())
		_sheet(close, "wheels_%s" % id.trim_prefix("vehicle_"), 3)
		w.vehicles.exit(driver)
		w.props.remove(car.pid)
	_done()

## Contact sheet of `imgs` in `cols` columns, each scaled to 640 wide.
func _sheet(imgs: Array[Image], name_: String, cols: int) -> void:
	if imgs.is_empty(): print("[w5s] no pictures for ", name_); fails += 1; return
	var tw := 640; var th := int(640.0 * imgs[0].get_height() / imgs[0].get_width())
	var rows := ceili(float(imgs.size()) / cols)
	var sheet := Image.create(tw * cols, th * rows, false, Image.FORMAT_RGB8)
	for i in imgs.size():
		var im: Image = imgs[i].duplicate(); im.resize(tw, th, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(im, Rect2i(0, 0, tw, th), Vector2i((i % cols) * tw, (i / cols) * th))
	sheet.save_png("%s/%s_%s.png" % [out, prefix, name_])
	print("[w5s] saved sheet ", name_, " (", imgs.size(), " pictures)")

# --- the factory ----------------------------------------------------------------------------------------------------------------------------
func _setup_line() -> Dictionary:
	await _ingame()
	_camera()
	await _wait(1.5)
	var fm := w.factory
	Config.args["factory_power"] = "off"
	fm.recipe_gate = Callable()
	var sv: Vector3 = w.map.points("starter_vein")[0]
	var gy := int(sv.y) + 3
	var base := Vector3i(int(sv.x) + 10, gy, int(sv.z) - 12)
	for dx in range(-3, 18): for dz in range(-3, 6): for y in range(0, 6):
		w.voxels.set_block(Vector3i(base.x + dx, base.y + y, base.z + dz), 0 if y > 0 else Registry.block_id("concrete"), 0)
	var cell := base + Vector3i(0, 1, 0)
	var press := fm._place("f_press", cell + Vector3i(0, 0, 0), 0.0, 0)
	var mill := fm._place("f_mill", cell + Vector3i(3, 0, 0), 0.0, 0)
	var asm := fm._place("f_assembler", cell + Vector3i(6, 0, 0), 0.0, 0)
	var smelter := fm._place("f_smelter", cell + Vector3i(9, 0, 0), 0.0, 0)
	for i in 14: fm.set_belt(cell + Vector3i(-2 + i, 0, 3), 1, 0)
	for i in 4: fm.machine_of_pid(press.pid).accept("steel")
	fm.machine_of_pid(press.pid).accept("gear")
	for i in 4: fm.machine_of_pid(mill.pid).accept("wheat")
	for i in 6: fm.machine_of_pid(asm.pid).accept("iron_plate")
	for i in 5: fm.machine_of_pid(smelter.pid).accept("iron_ore")
	for i in 5: fm.machine_of_pid(smelter.pid).accept("coal")
	var me: PlayerInfo = Game.players[1]
	me.position = Vector3(base.x + 6, base.y + 2, base.z + 12)
	await _wait(2.2)
	return {"cell": cell, "base": base}

func _factory() -> void:
	var s := await _setup_line()
	var c: Vector3i = s.cell
	var mid := Vector3(c.x + 6.0, c.y + 0.6, c.z + 0.5)
	# an eye-level look along the line and a close one at the press; frames over the stroke
	_look(mid + Vector3(-1.0, 3.2, 9.5), mid + Vector3(0, 0.2, 0), 55.0)
	await _snap("factory_line", 2)
	var press_at := Vector3(c.x + 0.5, c.y + 0.5, c.z + 0.5)
	var seq: Array[Image] = []
	_look(press_at + Vector3(2.4, 1.2, 3.0), press_at + Vector3(0, 0.0, 0), 46.0)
	var t := 0.0
	while seq.size() < 4 and t < 8.0:
		await get_tree().create_timer(0.38).timeout
		t += 0.38
		await RenderingServer.frame_post_draw
		seq.append(get_viewport().get_texture().get_image())
	_sheet(seq, "press_strokes", 2)
	_look(Vector3(c.x + 3.5, c.y + 1.4, c.z + 4.8), Vector3(c.x + 4.0, c.y + 0.0, c.z + 3.0), 48.0)
	await _snap("belt_side", 3)
	_done()

# --- the lighthouse beam --------------------------------------------------------------------------------------------------------------------
func _beam() -> void:
	await _ingame()
	_camera()
	await _wait(3.0)
	var m: Node = w.mode
	(m._client as MlClient).apply({"phase": 5})
	await _wait(1.0)
	_look(Vector3(60, 30, 100), Vector3(42, 34, 60), 58.0)
	await _snap("lighthouse_lit", 4)
	_look(Vector3(22, 33, 56), Vector3(60, 36, 62), 70.0)
	await _snap("beam_side", 4)
	_look(Vector3(30, 36, 64), Vector3(60, 40, 62), 65.0)
	await _wait(1.6)
	await _snap("beam_turning", 4)
	_done()

# --- the raft ---------------------------------------------------------------------------------------------------------------------------------------
func _raft() -> void:
	await _ingame()
	_camera()
	var m := w.mode as FloodMode
	m.solo = true
	m.force_phase(GameMode.Phase.PLAY)
	await _wait(0.5)
	m.round_stage_t = 1e9
	for pr: Prop in w.props.props.values(): pr.freeze = true
	var me: PlayerInfo = Game.players[1]
	var pad := m.pads[m.crew_of(me)]
	m.sea.snap(12)
	var a := w.props.spawn("proto_pallet_large", Transform3D(Basis(), Vector3(pad.x, 13.0, pad.z)), 1)
	var b := w.props.spawn("proto_pallet_large", Transform3D(Basis(), Vector3(pad.x + 3.0, 13.0, pad.z)), 1)
	w.constraints.add("weld", a.pid, b.pid, {"pos": (a.global_position + b.global_position) * 0.5}, 1)
	for i in 3: w.props.spawn("proto_barrel_a", Transform3D(Basis(), Vector3(pad.x + 4.6, 14.0 + i, pad.z + 0.8)), 1)
	await _wait(3.5)
	var lc: LocalController = w.players.local
	lc.place(Vector3(a.global_position.x + 0.8, a.global_position.y + 0.3, a.global_position.z + 0.6), PI, lc.corr_echo)
	me.position = lc.global_position; w.players.server_player(1).reset_motion(me.position)
	lc.bot = {"yaw": PI, "pitch": 0.0}
	await _wait(0.8)
	m.sea.rise_to(14, 2.0)   # the pace of the real flood
	var to_mid := (Vector3(64, pad.y, 64) - pad).normalized()
	var from_water := pad + to_mid * 11.0
	var seq: Array[Image] = []
	for i in 6:
		await _wait(1.3)
		_look(Vector3(from_water.x, a.global_position.y + 2.6, from_water.z), a.global_position + Vector3(1.5, 0.3, 0), 55.0)
		await RenderingServer.frame_post_draw
		seq.append(get_viewport().get_texture().get_image())
	_sheet(seq, "raft_rising", 3)
	await _snap("raft", 2)
	_done()

# --- the spawn menu and the prompt ----------------------------------------------------------------------------------------------------------------
func _tab() -> void:
	await _ingame()
	await _wait(3.0)
	var ui_root := ui
	ui_root.spawn.visible = true
	ui_root.spawn._select("machines")
	await _wait(1.8)
	await _snap("machines_tab", 2)
	_done()

func _prompt() -> void:
	await _ingame()
	await _wait(2.5)
	var me: PlayerInfo = Game.players[1]
	var lc: LocalController = w.players.local
	var gy := _ground_y(64.0, 70.0)
	var car := w.props.spawn("vehicle_car_sedan", Transform3D(Basis(Vector3.UP, PI), Vector3(64.0, gy + 0.8, 62.0)), 1)
	await _wait(1.0)
	w.players.teleport(me, Transform3D(Basis(), Vector3(64.0, gy + 0.05, 66.5)))
	lc.yaw = 0.0; lc.pitch = -0.1
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _wait(1.0)
	await _snap("prompt_aimed", 3)
	w.vehicles.enter(me, car)
	await _wait(1.2)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _snap("prompt_driving", 3)
	_done()

# --- wheels on anything -------------------------------------------------------------------------------------------------------------------------
func _cart() -> void:
	await _ingame()
	_camera()
	var lane := _clear_lane()
	var me: PlayerInfo = Game.players[1]
	var r := w.vehicles.machines.spawn(1, "pallet_cart", Vector3(lane.x + 4.0, lane.y, lane.z), PI * 0.5)
	await _wait(1.8)
	var toggle: Prop = null
	var body: Prop = null
	for pid: int in r.pids:
		var p := w.props.get_prop(pid)
		if p.def_id == "gadget_toggle": toggle = p
		if p.def_id == "proto_pallet_small": body = p
	var g: Gadget = w.logic.gadgets.get(toggle.pid)
	w.logic.set_out(g, "Out", 1.0)
	var seq: Array[Image] = []
	var t := 0.0; var step := 0.0
	while t < 5.0 and seq.size() < 8:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt; step += dt
		var p := body.global_position
		_look(p + Vector3(2.0, 1.3, 3.4), p + Vector3(0.0, 0.2, 0.0), 50.0)
		if t > 0.3 and step >= 0.3:
			step = 0.0
			await RenderingServer.frame_post_draw
			seq.append(get_viewport().get_texture().get_image())
	_sheet(seq, "cart_wheels", 4)
	_done()

## The same cart with a second switch on every wheel's Steer input: wheels on any prop swing their picture into the bend (vehicles/wheel_pivot.gd).
func _pivot() -> void:
	await _ingame()
	_camera()
	var lane := _clear_lane()
	var r := w.vehicles.machines.spawn(1, "pallet_cart", Vector3(lane.x + 4.0, lane.y, lane.z), PI * 0.5)
	await _wait(1.8)
	var toggle: Prop = null
	var body: Prop = null
	var wheels: Array[Prop] = []
	for pid: int in r.pids:
		var p := w.props.get_prop(pid)
		if p.def_id == "gadget_toggle": toggle = p
		if p.def_id == "proto_pallet_small": body = p
		if p.def_id == "gadget_wheel": wheels.append(p)
	var st := w.props.spawn("gadget_toggle", Transform3D(Basis(), body.global_position + Vector3(0, 2.5, 0)), 1)
	for wh: Prop in wheels: w.logic.add_wire(st.pid, "Out", wh.pid, "Steer")
	w.logic.set_out(w.logic.gadgets.get(toggle.pid), "Out", 1.0)
	await _wait(0.6)
	w.logic.set_out(w.logic.gadgets.get(st.pid), "Out", 1.0)
	var seq: Array[Image] = []
	var t := 0.0; var step := 0.0
	while t < 5.0 and seq.size() < 8:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt; step += dt
		var p := body.global_position
		_look(p + Vector3(2.0, 1.6, 3.0), p + Vector3(0.0, 0.2, 0.0), 50.0)
		if t > 0.3 and step >= 0.4:
			step = 0.0
			await RenderingServer.frame_post_draw
			seq.append(get_viewport().get_texture().get_image())
	_sheet(seq, "cart_pivot", 4)
	var a: Array[String] = []
	for wh: Prop in wheels: a.append("%.2f" % w.logic.client.views[wh.pid].pivot.angle)
	print("[w5s] pivot angles ", a)
	_done()
