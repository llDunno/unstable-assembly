extends Node
## Pictures of the four variants (listen host, real rendering, with the HUD). PNGs land in <work>/shots/v4_<name>.png.
## ./gd shot 100 -- --host --no-save --port=33730 --rule-scale=0.05 --map=wasteland --mode=lastzone --lastzone_variant=1 --scene=ground --test=res://tests/v4_shots.gd
var _cam: Camera3D
var _dir := ""
var w: World
var mode: Node

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 95))).timeout.connect(func() -> void: print("[v4_shots] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _physics_process(_dt: float) -> void:
	var me: PlayerInfo = Game.players.get(1)
	if me != null and me.alive and me.health < 9000: me.health = 9999   # the camera is free, the player is only here so that the round goes on

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/v4_%s.png" % [_dir, name_])
	print("[v4_shots] ", name_)

func _look(pos: Vector3, at: Vector3, fov := 75.0) -> void:
	_cam.fov = fov; _cam.global_position = pos; _cam.look_at(at)

func _join(n: int) -> Array[PlayerInfo]:
	var out: Array[PlayerInfo] = []
	for i in n:
		var p := PlayerInfo.new()
		p.id = 3601 + i; p.name = "Crew%d" % i; p.uid = "sh%d" % i
		Game.players[p.id] = p; Game._enter(p); out.append(p)
	return out

func _run() -> void:
	while Game.world == null or Game.world.mode == null: await get_tree().process_frame
	w = Game.world; mode = w.mode
	await _wait(2.0)
	_cam = Camera3D.new(); _cam.far = 500; w.add_child(_cam); _cam.current = true
	_dir = ProjectSettings.globalize_path("res://../shots")
	DirAccess.make_dir_recursive_absolute(_dir)
	match str(Config.args.get("scene", "ground")):
		"ground": await _ground()
		"grid": await _grid()
		"base": await _base()
		"truck": await _truck()
	print("[v4_shots] done")
	get_tree().quit(0)

func _ground() -> void:
	while mode.phase != GameMode.Phase.PLAY or not mode.started: await get_tree().process_frame
	for p: PlayerInfo in Game.players.values(): mode.common.glide.erase(p.id)
	var me: PlayerInfo = Game.players[1]
	w.players.teleport(me, Transform3D(Basis(), Vector3(64, w.map.surface_y(64, 64) + 2.0, 64)))
	await _wait(1.0)
	await _wait(26.0)   # time runs five times faster: the first ring is going
	print("[v4_shots] removed ", mode.ground.removed, " columns, zone ", mode.zone_r)
	_look(Vector3(16, 48, 16), Vector3(64, 14, 64), 80.0)   # from where the corner of the map used to be, over the empty space, at the island
	await _snap("ground_island")
	_look(Vector3(40, 70, 40), Vector3(8, 12, 8), 85.0)   # straight down at the corner that is gone
	await _snap("ground_corner")

func _grid() -> void:
	while mode.phase != GameMode.Phase.PLAY: await get_tree().process_frame
	mode.sub_t = 9999.0
	var g: V4Grid = mode.grid
	await _wait(1.0)
	var sw: Gadget = w.logic.gadgets[mode._switch]
	w.logic.set_out(sw, "Out", 1.0)
	w.sim.advance(2.0)
	await _wait(1.5)
	var me: PlayerInfo = Game.players[1]
	w.players.teleport(me, Transform3D(Basis(), Vector3(50, 10, 64)))
	_look(Vector3(44.5, 11.2, 64.0), Vector3(66, 12.6, 61.0), 80.0)
	await _snap("grid_lit")
	# cut the trunk of the hall in the middle and the feed of the mess hall
	for i in [4, 5]: w.props.damage(w.props.get_prop(g.slots[3 + i].pid), 9999.0, 0)
	var first_mess := -1
	for s: Dictionary in g.slots: if s.room == "mess" and s.up >= 0 and g.slots[s.up].room == "hall": first_mess = s.idx
	w.props.damage(w.props.get_prop(g.slots[first_mess].pid), 9999.0, 0)
	w.sim.advance(2.0)
	await _wait(1.5)
	_look(Vector3(44.5, 11.2, 64.0), Vector3(66, 12.6, 61.0), 80.0)
	await _snap("grid_cut")
	w.players.teleport(me, Transform3D(Basis(), Vector3(64, 10, 75)))
	_look(Vector3(58.0, 11.3, 71.5), Vector3(66, 11.0, 78.0), 85.0)
	await _snap("grid_dark_mess")
	# a chewer in the hall
	var n := w.npcs.spawn("walker", Vector3(52, 10, 64), {"hp": 90.0, "breaks": true, "target": "players"})
	if n != null: mode.grid.add_chewer(n); mode.mark_dirty()
	await _wait(0.8)
	_look(Vector3(60, 11.6, 66.5), Vector3(51, 11.0, 63.0), 70.0)
	await _snap("grid_chewer")

func _base() -> void:
	var crew := _join(3)
	while mode.phase != GameMode.Phase.PLAY: await get_tree().process_frame
	await _wait(1.0)
	var b: V4Base = mode.base
	w.sim.advance(2.0)
	var me: PlayerInfo = Game.players[1]
	w.players.teleport(me, Transform3D(Basis(), Vector3(60, 10, 64.5)))
	_look(Vector3(84.0, 11.4, 62.0), Vector3(60, 11.0, 64.0), 80.0)
	await _snap("base_hall")
	_look(Vector3(81.0, 11.4, 72.5), Vector3(84.0, 10.8, 80.4), 70.0)
	await _snap("base_console")
	me.meta["role"] = "saboteur"   # the host sits at the console: the panel is the real one of V4BaseView
	w.players.teleport(me, Transform3D(Basis(), b.console_at + Vector3(-1.0, 0.1, -1.0)))
	await _wait(0.4)
	b.send_console(me)
	await _wait(0.6)
	_look(Vector3(81.0, 11.4, 72.5), Vector3(84.0, 10.8, 80.4), 70.0)
	await _snap("base_console_panel")
	var view := w.find_child("V4BaseView", true, false)
	var esc := InputEventAction.new(); esc.action = "menu"; esc.pressed = true
	view._input(esc)
	print("[v4_shots] panel open after Esc: ", view._open)
	me.meta["role"] = "crew"
	b.last_act = -99.0
	b._run("lights")
	b.until["lights"] = b.clock + 9999.0   # this picture is about the dark (the real duration is 20 s, here the clock is scaled)
	w.sim.advance(2.0)
	await _wait(1.2)
	_look(Vector3(84.0, 11.4, 62.0), Vector3(60, 11.0, 64.0), 80.0)
	await _snap("base_lights_out")
	b.on_use(me, {"kind": "prop", "ref": b.grid.slots[b.grid.breaker_slot].pid})
	b.last_act = -99.0; b.ready_at.clear()
	b._run("turrets")
	w.sim.advance(2.0)
	await _wait(1.2)
	_look(Vector3(59.0, 12.5, 66.0), Vector3(47.5, 11.3, 61.4), 62.0)
	await _snap("base_turret")
	b.last_act = -99.0
	b._run("doors")
	await _wait(0.8)
	_look(Vector3(60.0, 11.6, 66.0), Vector3(63, 11.0, 69.0), 70.0)
	await _snap("base_doors")

func _truck() -> void:
	var t: V4Truck = mode.truck
	var me: PlayerInfo = Game.players[1]
	mode.tune.set_key("setup_s", 14)
	while mode.phase != GameMode.Phase.BUILD: await get_tree().process_frame
	for i in 6: w.props.spawn("proto_box_a", Transform3D(Basis(), t.prop.global_transform * Vector3(-1.2 + (i % 3) * 1.2, -0.3 + (i / 3) * 0.4, -4.0)), 1, true)
	for i in 3: w.props.spawn("dungeon_barrier" if Registry.has_prop("dungeon_barrier") else "proto_box_a", Transform3D(Basis(), t.prop.global_transform * Vector3(-1.2 + i * 1.2, -0.3, -2.6)), 1, true)
	await _wait(2.0)
	_look(t.prop.global_transform * Vector3(7.0, 3.2, -9.0), t.prop.global_transform * Vector3(0, -0.6, -0.5), 70.0)
	await _snap("truck_still")
	while mode.sub != "wave": await get_tree().process_frame
	await _wait(8.0)
	_look(t.prop.global_transform * Vector3(-8.0, 3.0, -8.5), t.prop.global_transform * Vector3(0, -0.4, -0.5), 75.0)
	await _snap("truck_rolling")
	await _wait(14.0)
	_look(t.prop.global_transform * Vector3(9.0, 2.6, -2.0), t.prop.global_transform * Vector3(0, -0.4, 0.0), 75.0)
	await _snap("truck_zombies")
