extends Node
## Pictures of the sight of shooting (polish wave 4, team gun). One scene per run, invisible desktop, set APPDATA to a scratch folder first:
## ./gd shot 120 --resolution 1280x720 -- --host --map=flatgrass --mode=sandbox --port=34441 --no-save --no-vsync --test=res://tests/pl2_gun_shots.gd --scene=row --weapons=blaster,shotgun --tag=after
##   scene=row    a shot at a target 8 m away: one full frame before, and at 0.03 0.08 0.15 0.25 0.45 s after the press (--kill=1: a target with 1 hp)
##   scene=cross  the crosshair in each state, a 240 px crop of the middle (--black=1: only the interface, on black; --scale=75|150: interface size)
##   scene=hurt   a hit from the front, the left, behind and the right, at 0.15 s
## Frames are written to scratch/pl2gun/<tag>/<scene>_<name>_<n>.png (full size); tools/pl2_gun_sheet.py puts crops side by side with captions.
const Stub := preload("res://tests/gun_stub.gd")
const MARKS := [0.03, 0.08, 0.15, 0.25, 0.45]
var w: World
var l: LocalController
var tag := "x"
var _real: GameMode

func _ready() -> void:
	tag = str(Config.args.get("tag", "x"))
	get_tree().create_timer(110.0).timeout.connect(func() -> void: print("[pl2_gun] timeout"); get_tree().quit(1))
	await get_tree().create_timer(3.0).timeout
	w = Game.world; l = w.players.local; _real = w.mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	l.bot = {"yaw": 0.0, "pitch": 0.0}
	print("[pl2_gun] window ", DisplayServer.window_get_size(), " viewport ", get_viewport().get_visible_rect().size, " scene ", Config.args.get("scene", "row"))
	await call("_scene_" + str(Config.args.get("scene", "row")))
	get_tree().quit(0)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := "res://../scratch/pl2gun/" + tag
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])

func _save_image(img: Image, name: String) -> void:
	var dir := "res://../scratch/pl2gun/" + tag
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	img.save_png("%s/%s.png" % [dir, name])

func _pick(key: String) -> WeaponHandler:
	Game.set_slot(0, "weapon:" + key); Game.select(0)
	return w.handler_for("weapon:" + key) as WeaponHandler

func _aim_at(p: Vector3) -> void:
	var d := (p - l.cam.global_position).normalized()
	l.bot = {"yaw": atan2(-d.x, -d.z), "pitch": asin(d.y)}

func _target(kind: String, dist: float, hp: float) -> Npc:
	w.npcs.clear()
	var me := l.global_position
	var n := w.npcs.spawn(kind, Vector3(me.x, me.y, me.z - dist), {"idle": true})
	n.max_hp = hp; n.hp = hp
	return n

func _scene_row() -> void:
	var kill := int(Config.args.get("kill", 0)) == 1
	var dist := float(Config.args.get("dist", 8.0))
	for key: String in str(Config.args.get("weapons", "blaster")).split(","):
		var d: Dictionary = WeaponNet.def_key(key)
		var h := _pick(key); await _wait(0.9)
		var melee: bool = d.type == "melee"
		var n := _target("walker", 1.5 if melee else dist, 1.0 if kill else 9999.0)
		await _wait(0.3)
		_aim_at(n.pos + Vector3.UP * (1.1 if not melee else 1.0))
		await _wait(0.5)
		await _save("row_%s_0" % key)
		var frames: Array = []   # every frame for 0.6 s is kept in memory; the ones nearest the marks are written afterwards (writing in the loop costs 130 ms a frame)
		var t0 := Time.get_ticks_msec()
		h._cd = 0.0; h.fire_press(); h.tick(0.016, {}); h.fire_release()
		while (Time.get_ticks_msec() - t0) / 1000.0 < 0.6:
			await RenderingServer.frame_post_draw
			frames.append([(Time.get_ticks_msec() - t0) / 1000.0, get_viewport().get_texture().get_image()])
		for i in MARKS.size():
			var best: Array = frames[0]
			for f: Array in frames: if absf(f[0] - MARKS[i]) < absf(best[0] - MARKS[i]): best = f
			_save_image(best[1], "row_%s_%d" % [key, i + 1])
			print("[pl2_gun] %s frame %d wanted %.2f s got %.3f s (%d frames in 0.6 s)" % [key, i + 1, MARKS[i], best[0], frames.size()])
		await _wait(1.5 if d.type != "thrown" else 3.0)
		w.npcs.clear()

func _scene_cross() -> void:
	var black := int(Config.args.get("black", 0)) == 1
	if black: get_viewport().disable_3d = true
	if Config.args.has("scale"): Config.set_setting("ui_scale", float(Config.args.scale)); Comfort.apply_display()   # --scale=75 or 150: the interface size of the comfort page
	var st := Stub.new(); st.world = w
	var snap := func(name: String) -> void: await _wait(0.45); await _save("cross_" + name)
	var h := _pick("blaster"); await _wait(0.8)
	await snap.call("blaster_idle")
	h = _pick("shotgun"); await _wait(0.8)
	await snap.call("shotgun_idle")
	h._cd = 0.0; h.fire_press(); h.fire_release(); h._cd = 0.8   # just after the shot: ticks short and bloom
	await _wait(0.1); await _save("cross_shotgun_after_shot")
	h = _pick("rifle"); await _wait(0.8)
	await snap.call("rifle_hip")
	h._ads_k = 1.0; h._ads_want = true
	await _wait(0.5); h._ads_k = 1.0
	await _save("cross_rifle_ads")
	h._ads_want = false; h._ads_k = 0.0
	w.mode = st
	h = _pick("blaster"); await _wait(0.8)
	h._wn.state[1] = [4, 20, 12]
	h._on_reload(1, 4.0)
	for p in [25, 50, 75]:
		await _wait(1.0)
		await _save("cross_reload_%d" % p)
	await _wait(1.2)
	h._reload_end = 0.0
	h._wn.state[1] = [0, 0, 12]
	await snap.call("empty")
	h._wn.state[1] = [5, 20, 12]
	st.can = false; st.phase = GameMode.Phase.PLAY
	h._block_t = -99.0
	await snap.call("blocked")
	h._refused_at = Time.get_ticks_msec() / 1000.0
	await _wait(0.05); await _save("cross_blocked_pulse")
	w.mode = _real
	h = _pick("knife"); await _wait(0.8)
	await snap.call("knife_idle")
	Game.set_slot(0, "tool:physgun"); Game.select(0)
	await snap.call("physgun")

func _scene_hurt() -> void:
	_pick("blaster"); await _wait(0.8)
	var cam := w.players.camera()
	var f := -cam.global_basis.z; var r := cam.global_basis.x
	var i := 0
	for src: Vector3 in [f, -r, -f, r]:   # where the shot came from: the front, the left, behind, the right
		w.combat.local_hurt.emit(35, src)
		await _wait(0.15)
		await _save("hurt_%d" % i); i += 1
		await _wait(1.8)

## Every weapon at rest (--aimed=1: aiming in where the weapon has sights), a picture of the view model's size and place.
func _scene_views() -> void:
	var aimed := int(Config.args.get("aimed", 0)) == 1
	for key: String in Registry.weapons:
		var h := _pick(key); await _wait(0.9)
		if aimed:
			if float(h._def.get("zoom", 0)) <= 0.0: continue
			h.set_aim(true); await _wait(0.7)
		await _save("views_%s%s" % [key, "_ads" if aimed else ""])
		h.set_aim(false)

## A shot in the dark and a shot aimed in, every frame for 0.3 s: does the flash cover the target or the marker?
func _scene_flash() -> void:
	w.ping.clock.set_hour(float(Config.args.get("hour", 22.5)))
	for key: String in str(Config.args.get("weapons", "blaster,rifle")).split(","):
		for aim in [false, true]:
			var h := _pick(key); await _wait(0.9)
			if aim and float(h._def.get("zoom", 0)) <= 0.0: continue
			var n := _target("brute", 10.0, 9999.0)   # a fresh target each time: a wounded one walks up to the camera
			await _wait(0.5)
			_aim_at(n.pos + Vector3.UP * 1.1)
			if aim: h.set_aim(true)
			await _wait(0.9)
			var frames: Array = []
			var t0 := Time.get_ticks_msec()
			h._cd = 0.0; h.fire_press(); h.tick(0.016, {}); h.fire_release()
			while (Time.get_ticks_msec() - t0) / 1000.0 < 0.3:
				await RenderingServer.frame_post_draw
				frames.append([(Time.get_ticks_msec() - t0) / 1000.0, get_viewport().get_texture().get_image()])
			for i in mini(frames.size(), 6): _save_image(frames[i][1], "flash_%s%s_%d" % [key, "_ads" if aim else "", i])
			print("[pl2_gun] %s%s: %d frames, first at %.3f s" % [key, " aimed" if aim else "", frames.size(), frames[0][0]])
			h.set_aim(false)
			await _wait(1.0)

## A wall right in front of the face: the long guns must not poke into it (gun.gdshader squeezes their depth).
func _scene_wall() -> void:
	var me := l.global_position
	l.bot = {"yaw": 0.0, "pitch": 0.0}
	await _wait(0.5)
	var cells := []
	for x in range(-2, 3): for y in range(0, 4): cells.append(Vector3i(floori(me.x) + x, floori(me.y) + y, floori(me.z) - 1))   # a stone wall whose face is under a metre from the eye
	w.voxels.set_blocks(cells, int(Config.args.get("block", 3)), 1)
	await _wait(1.5)
	for key in ["repeater", "rifle", "bat", "launcher"]:
		_pick(key); await _wait(0.9)
		await _save("wall_%s" % key)

## The measurement of gate item 41 (tests/gate/gate_response.gd, "a kill against a hit"), repeated on the new marker: the real hit-confirm handler is
## called for a hit, a strong hit and a kill; the pixels of the middle 120 x 120 that change by more than 60 are compared.
func _scene_killdiff() -> void:
	_pick("blaster"); await _wait(0.9)
	var snaps := {}
	for kind: String in ["hit", "strong", "kill"]:
		await _wait(0.8)
		await RenderingServer.frame_post_draw
		var plain := _middle()
		w.combat._cl_hit_confirm([kind == "kill", 70 if kind == "strong" else 10])
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		snaps[kind] = {"base": plain, "img": _middle()}
	var masks := {}
	for k: String in snaps:
		var da: PackedByteArray = snaps[k].base.get_data(); var db: PackedByteArray = snaps[k].img.get_data()
		var m := PackedByteArray()
		var step := 4 if (snaps[k].base as Image).get_format() == Image.FORMAT_RGBA8 else 3
		for i in range(0, mini(da.size(), db.size()) - 2, step): m.append(1 if absi(da[i] - db[i]) + absi(da[i + 1] - db[i + 1]) + absi(da[i + 2] - db[i + 2]) > 60 else 0)
		masks[k] = m
	for pair: Array in [["hit", "kill"], ["hit", "strong"], ["strong", "kill"]]:
		var diff := 0; var on := 0
		for i in (masks[pair[0]] as PackedByteArray).size():
			if masks[pair[0]][i] != masks[pair[1]][i]: diff += 1
		print("[pl2_gun] %s against %s: %d pixels differ" % [pair[0], pair[1], diff])
	for k: String in masks:
		var on := 0
		for v: int in masks[k]: on += v
		print("[pl2_gun] %s marker: %d changed pixels" % [k, on])

func _middle() -> Image:
	var img := get_viewport().get_texture().get_image()
	var c := img.get_size() / 2
	return img.get_region(Rect2i(c.x - 60, c.y - 60, 120, 120))

## A refused shot as the player sees it: the line, the crosshair state, in the real HUD (stand-in modes, tests/gun_stub.gd).
func _scene_refuse() -> void:
	var st := Stub.new(); st.world = w
	var h := _pick("rifle"); await _wait(0.9)
	w.mode = st
	st.only_play = true; st.phase = GameMode.Phase.BUILD
	h._wn.state[5] = [5, 20, 28]
	h._block_t = -99.0
	h.fire_press(); await _wait(0.1); h.fire_release()   # an automatic weapon fires from the handler's tick, so the button is held a moment
	await _wait(0.35); await _save("refuse_phase")
	await _wait(2.8)
	st.only_play = false; st.can = true
	h._why_last = ""; h._block_t = -99.0
	h._on_reload(5, 3.0)
	await _wait(0.4)
	h.fire_press(); await _wait(0.1); h.fire_release()   # an automatic weapon fires from the handler's tick, so the button is held a moment
	await _wait(0.35); await _save("refuse_reloading")
	await _wait(3.2)
	h._wn.state[5] = [0, 0, 28]; h._cd = 0.0
	h.fire_press(); await _wait(0.1); h.fire_release()   # an automatic weapon fires from the handler's tick, so the button is held a moment
	await _wait(0.35); await _save("refuse_dry")
	w.mode = _real

## The reload pose of each gun at half way (the gun must leave the middle of the view free): --weapons=rifle,launcher
func _scene_reload() -> void:
	var st := Stub.new(); st.world = w
	w.mode = st
	for key: String in str(Config.args.get("weapons", "rifle,shotgun,launcher")).split(","):
		var h := _pick(key); await _wait(0.9)
		var id := int(WeaponNet.def_key(key).id)
		h._wn.state[id] = [1, 20, 30]
		h._on_reload(id, 2.0)
		await _wait(1.0)
		await _save("reload_%s" % key)
		await _wait(1.5)
	w.mode = _real
