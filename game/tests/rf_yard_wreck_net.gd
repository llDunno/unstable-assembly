extends Node
## The Yard's grenade as a client of a server that answers 100 ms late (50 ms each way, every message both ways), on Low graphics. Run through tests/rf_yard_wreck_net.sh.
## The dedicated server puts the player on the patch east of the shed and prints the shed's wall every 2 s; the client (windowed on the invisible desktop, real mouse
## events) throws ten grenades, one a second, at the foot of the wall, and prints what ITS copy of the world shows. The two must end on the same count, the job
## must tick on the server, and the door, keypad and lamp must stand. --lag=<ms of one-way delay> (default 50), --low=0 keeps the graphics level.
const G := 16
var role := ""
var lag := 0.05
var w: World
var l: LocalController
var out := ""
var ok := true

func check(c: bool, what: String) -> void:
	print("[rfwn-", role, "] ", "ok   " if c else "FAIL ", what)
	if not c: ok = false

func wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _mouse(down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down; e.position = Vector2(100, 100); Input.parse_input_event(e)

func _ready() -> void:
	lag = float(Config.args.get("lag", 50)) * 0.001
	role = "srv" if Config.is_dedicated() else "cl"
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../scratch/rfw")))
	if role == "srv":
		for msg: int in Net._server_h.keys():
			var h: Array = Net._server_h[msg]
			var orig: Callable = h[0]
			h[0] = func(peer: int, d: Array) -> void:
				await get_tree().create_timer(lag).timeout
				if orig.is_valid(): orig.call(peer, d)
		_serve.call_deferred()
	else:
		if str(Config.args.get("low", "1")) != "0": Config.set_setting("quality", 0)
		get_tree().create_timer(float(Config.args.get("limit", 100.0))).timeout.connect(func() -> void: print("[rfwn-cl] FAIL timeout"); get_tree().quit(1))
		Game.session_ready.connect(func(): _go.call_deferred(), CONNECT_ONE_SHOT)

func _wall(world: World) -> Array:
	var e := 0
	var s := Yard.SHED
	for y in range(G + 1, G + 5): for z in range(s.position.y + 1, s.end.y - 1): if world.voxels.get_block(Vector3i(s.end.x - 1, y, z)) != 0: e += 1
	return [Yard.shed_wall_cells(world.voxels), e]

func _props_ok(world: World) -> bool:
	var door := false; var keypad := false; var lamp := false
	for p: Prop in world.props.props.values():
		if absf(p.global_position.z - float(Yard.SHED.end.y)) > 1.0: continue
		if p.def_id == "gadget_door": door = true
		elif p.def_id == "gadget_keypad": keypad = true
		elif p.def_id == "gadget_lamp": lamp = true
	return door and keypad and lamp

# --- the server ------------------------------------------------------------------------------------
func _serve() -> void:
	var t := 0.0
	var placed := false
	while t < float(Config.args.get("secs", 80.0)):
		await wait(2.0); t += 2.0
		w = Game.world
		if w == null: continue
		var ps := Game.players.values().filter(func(p: PlayerInfo) -> bool: return p.ready and p.alive)
		if not ps.is_empty() and not placed:
			placed = true
			await wait(1.0)
			w.players.teleport(ps[0], Transform3D(Basis(), Yard.GRENADE_SPOT))
			print("[rfwn-srv] the player stands on the patch; hotbar has grenade: ", ps[0].meta.get("loadout_w", []))
		var guide: YardGuide = w.get_node_or_null("YardGuide")
		var c := _wall(w)
		print("[rfwn-srv] t=%.0f wall cells %d east %d job ticked %s props ok %s" % [t, c[0], c[1], guide != null and guide.done[1], _props_ok(w)])

# --- the client ------------------------------------------------------------------------------------
func _go() -> void:
	await wait(1.5)
	w = Game.world; l = w.players.local
	for msg: int in Net._client_h.keys():
		var orig: Callable = Net._client_h[msg]
		Net._client_h[msg] = func(d: Array) -> void:
			await get_tree().create_timer(lag).timeout
			if orig.is_valid(): orig.call(d)
	print("[rfwn-cl] quality level ", Quality.level(), ", lag one way ", lag * 1000.0, " ms, hotbar ", Game.hotbar)
	var slot := Game.hotbar.find("weapon:grenade")
	check(slot >= 0, "the client's loadout has a grenade (slot %d)" % (slot + 1))
	while Vector2(l.global_position.x - Yard.GRENADE_SPOT.x, l.global_position.z - Yard.GRENADE_SPOT.z).length() > 1.5: await wait(0.3)   # the server puts us there
	await wait(1.0)
	Game.select(slot); Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; await wait(0.5)
	var before := _wall(w)
	print("[rfwn-cl] before: wall cells ", before)
	for i in 10:
		var eye: Vector3 = l.global_position + Vector3.UP * (l.height - 0.18)
		var d := Vector3(Yard.SHED.end.x + 0.3, G + 0.2, Yard.GRENADE_SPOT.z) - eye
		l.yaw = atan2(-d.x, -d.z); l.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
		await wait(0.1)
		_mouse(true); await wait(0.06); _mouse(false)
		await wait(1.0)
		if i == 0 or i == 9:
			await wait(3.0)
			l.yaw = atan2(-(Yard.SHED.end.x - 0.3 - l.global_position.x), -(Yard.GRENADE_SPOT.z - l.global_position.z)); l.pitch = 0.0
			await wait(0.4)
			await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/net_low_throw_%d.png" % [out, i + 1])
	await wait(4.0)
	var after := _wall(w)
	print("[rfwn-cl] after ten throws: wall cells ", after, ", props ok ", _props_ok(w))
	check(after[0] <= Yard.SHED_WALL_FULL - YardGuide.SHED_HOLE, "this client's copy shows a hole of %d blocks" % (Yard.SHED_WALL_FULL - after[0]))
	check(_props_ok(w), "door, keypad and lamp stand")
	print("[rfwn-cl] ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)
