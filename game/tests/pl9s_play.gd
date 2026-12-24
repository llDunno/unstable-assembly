extends Node
## Polish wave 9 (team surv): a round of one of the survival and suspicion modes played from the player's seat, with pictures at the moments
## a newcomer lives through. Real interface, real host, fake players (ZBots in Last Stand). Needs a window (./gd shot), never a monitor.
##   APPDATA=<fresh folder> ./gd shot 150 --resolution 1920x1080 -- --no-vsync --no-save --seed=4242 --name=Player100 --rule-scale=0.4 \
##        --port=34545 --host --map=bunker --mode=laststand --test=res://tests/pl9s_play.gd --out=<absolute dir> [--pl-prefix=name]
## Pictures: <out>/<prefix>_<moment>.png; the log line "[pl9s] ..." says what was checked and measured.
const SEED := 20261223
var out := ""
var ui: Node
var mode: RoundMode
var saved: Array[String] = []
var fails := 0
var prefix := ""
var values := {}      ## surv.<mode>.<name> = 1 or 0, written to values.surv.<mode>.json for the gate (--out)

func _ready() -> void:
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots/surv")))
	DirAccess.make_dir_recursive_absolute(out)
	prefix = str(Config.args.get("pl-prefix", Config.args.get("mode", "mode")))
	get_tree().create_timer(float(Config.args.get("pl-limit", 140.0))).timeout.connect(func(): print("[pl9s] FAIL timeout, saved ", saved); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[pl9s] FAIL not an isolated data folder"); get_tree().quit(1); return
	Config.settings.set_value("user", "hints_done", true)
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	_fit_window()
	_run.call_deferred()

func _fit_window() -> void:
	var win := get_window()
	win.borderless = true; win.mode = Window.MODE_WINDOWED
	var wh := str(Config.args.get("pl-size", "1920x1080")).split("x")
	win.position = Vector2i.ZERO; win.size = Vector2i(int(wh[0]), int(wh[1]))

func check(ok: bool, what: String, key := "") -> void:
	if not ok: fails += 1
	if key != "": values[key] = 1 if ok else 0
	print("[pl9s] ", "ok   " if ok else "FAIL ", what)

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(name_: String, frames := 3) -> void:
	await _frames(frames)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s_%s.png" % [out, prefix, name_])
	saved.append(name_)
	print("[pl9s] saved %s %dx%d t=%.1f" % [name_, img.get_width(), img.get_height(), Time.get_ticks_msec() / 1000.0])

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

## Put the local player at `pos` looking at `at`.
func _look(pos: Vector3, at: Vector3) -> void:
	var l: LocalController = Game.world.players.local
	Game.world.players.teleport(Game.me(), Transform3D(Basis(), pos))
	var d := at - (pos + Vector3.UP * 1.62)
	l.yaw = atan2(-d.x, -d.z)
	l.pitch = atan2(d.y, Vector2(d.x, d.z).length())

func _aim(at: Vector3) -> void:
	var l: LocalController = Game.world.players.local
	var d := at - (l.global_position + Vector3.UP * 1.62)
	l.yaw = atan2(-d.x, -d.z)
	l.pitch = atan2(d.y, Vector2(d.x, d.z).length())

func _fake_players(n: int) -> Array[PlayerInfo]:
	var names := ["Ada", "Bolt", "Cleo", "Dax", "Eli", "Fay", "Gus", "Hana"]
	var res: Array[PlayerInfo] = []
	for i in n:
		var p := PlayerInfo.new()
		p.id = 3001 + i; p.name = names[i % names.size()]; p.uid = "pl9sbot%d" % i; p.alias = "pl9salias%d" % i; p.ping = 20 + i * 15
		Game.players[p.id] = p
		Game._enter(p)
		res.append(p)
	return res

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null or ui == null or ui.state != "game":
		await get_tree().process_frame
	mode = Game.world.mode as RoundMode
	await _wait(1.2)
	var id := mode.id
	print("[pl9s] mode ", id, " map ", Game.map_id, " window ", get_window().size, " scale ", Config.rule_scale)
	check(ui._no_build_tips(), "the first-run building tips are not shown in this mode", "no_build_tips")
	match id:
		"laststand": await _laststand()
		"lastzone": await _lastzone()
		"deadlands": await _deadlands()
		"traitor": await _traitor()
		"timeloop": await _timeloop()
		_: print("[pl9s] FAIL unknown mode ", id); fails += 1
	var f := FileAccess.open("%s/values.surv.%s.json" % [out, id], FileAccess.WRITE)
	if f != null: f.store_string(JSON.stringify({"surv": {id: values}}, "\t"))
	print("[pl9s] ", "PASS" if fails == 0 else "FAIL", " ", id, " ", saved.size(), " pictures")
	get_tree().quit(0 if fails == 0 else 1)

# --- Last Stand -----------------------------------------------------------------------------------------------------------------
func _laststand() -> void:
	var m: Variant = mode
	var bots := ZBots.new(m); add_child(bots)
	bots.add(2)
	await _until(func(): return m.phase == GameMode.Phase.WARMUP and m.time_left > 0.0, 20.0)
	await _until(func(): return m.phase == GameMode.Phase.WARMUP and m.time_left <= 2.2, 20.0)
	await _snap("countdown", 1)
	await _until(func(): return m.phase == GameMode.Phase.PLAY, 10.0)
	await _wait(0.5); await _snap("intro", 1)
	await _until(func(): return m.sub == "round", 30.0)
	await _wait(0.6); await _snap("round_start", 1)
	var view: Node3D = Game.world.get_node_or_null("ZLsView")
	check(view != null and view._tags.has("switch") and view._tags.has("door:d_hall"), "the tags exist: the switch and the hall door")
	if view != null and view._tags.has("switch"):
		var sw: Node3D = view._tags["switch"]
		check(_gm(sw).texture == Marks.texture(Marks.Kind.GOAL) and sw.visible, "the power switch is a goal diamond and is drawn (through walls)", "switch_diamond")
		var dr: Node3D = view._tags["door:d_hall"]
		check((dr.get_node("M") as Sprite3D).texture == Marks.texture(Marks.Kind.USABLE), "a door tag has the open ring (usable)", "tag_rings")
	# the power switch before the power is on: the diamond and its one small word, never the big tag as well (2.5, 4 and 7 m)
	var swp: Vector3 = m.lay.switch
	var tested := 0; var one_word := true
	for dd: float in [2.5, 4.0, 7.0]:
		var spot: Variant = _clear_spot(swp + Vector3(0, 1.0, 0), dd)
		if spot == null: print("[pl9s] no clear line at ", dd, " m from the switch"); continue
		_look(Vector3(spot.x, swp.y - 0.4, spot.z), swp + Vector3(0, 0.8, 0))
		await _wait(0.6)
		var sw2: Node3D = view._tags["switch"]
		var ok := sw2.visible and not (sw2.get_node("L") as Label3D).visible and (_gm(sw2)).visible
		print("[pl9s] switch at %.1f m: tag %s, big label %s, diamond %s" % [dd, sw2.visible, (sw2.get_node("L") as Label3D).visible, (_gm(sw2)).visible])
		one_word = one_word and ok; tested += 1
		if dd < 5.0: await _snap("switch_%d" % int(dd * 10), 2)
	check(tested >= 2 and one_word, "the power switch shows one small word under its diamond at 2.5, 4 and 7 m (%d tested)" % tested, "switch_one_word")
	# stand at a window of the first room and look out at the zombies that come
	var w: Dictionary = m._open_windows()[0]
	var inside: Vector3 = (w.center as Vector3) - Vector3(w.normal) * 6.0
	_look(Vector3(inside.x, w.center.y - 1.0, inside.z), (w.center as Vector3) + Vector3(w.normal) * 4.0)
	await _wait(1.0); await _snap("window", 2)
	await _wait(5.0); await _aim((w.center as Vector3) + Vector3(w.normal) * 5.0); await _snap("zombies", 2)
	await _until(func(): return m.wz.remaining() <= 3, 40.0)
	await _snap("late_round", 1)
	await _until(func(): return m.sub == "break" or m.phase == GameMode.Phase.END, 60.0)
	await _wait(1.0); await _snap("break", 1)
	# a price tag: stand in front of the first closed door
	for d: Dictionary in m.lay.doors:
		if not m.doors_open.has(d.id):
			_look((d.pos as Vector3) + Vector3(0, -1.0, 1.5), d.pos)
			await _wait(1.0); await _snap("door", 2)
			if view != null and view._tags.has("door:" + str(d.id)):
				check(not (view._tags["door:" + str(d.id)].get_node("L") as Label3D).visible, "at arm's length the big price tag steps aside for the prompt line", "tag_near_hidden")
				var back: Variant = _clear_spot((d.pos as Vector3) + Vector3(0, 0.3, 0), 4.0)   # four metres off, in line of sight: the tag is drawn smaller than one at 7 m
				if back != null:
					_look(Vector3(back.x, d.pos.y - 1.0, back.z), (d.pos as Vector3) + Vector3(0, 0.3, 0))
					await _wait(0.7)
					var lb := view._tags["door:" + str(d.id)].get_node("L") as Label3D
					print("[pl9s] door tag at 4 m: visible ", lb.visible, " pixel size ", lb.pixel_size)
					check(lb.visible and lb.pixel_size < 0.0055, "a price tag four metres off is drawn smaller (%.4f)" % lb.pixel_size, "tag_scaled")
					await _snap("door_far", 1)
			break
	# the power comes on: the diamond goes, the switch is a tag like the others (it is not drawn through walls any more)
	var gsw: Variant = Game.world.logic.gadgets.get(m._switch)
	if gsw != null and view != null:
		Game.world.logic.set_out(gsw, "Out", 1.0)
		var far: Variant = null
		for dd: float in [16.0, 20.0, 24.0]:
			var s2: Variant = _clear_spot(swp + Vector3(0, 1.0, 0), dd, false)
			if s2 != null: far = s2; break
		if far != null: _look(Vector3(far.x, swp.y, far.z), swp)
		await _wait(1.2)
		var sw3: Node3D = view._tags["switch"]
		print("[pl9s] power ", m.power, " diamond ", (_gm(sw3)).visible, " tag ", sw3.visible, " far spot ", far)
		await _snap("switch_on", 1)
		check(m.power and not (_gm(sw3)).visible and not bool(sw3.get_meta("goal", false)), "with the power on the goal diamond is gone and the switch is a plain tag", "switch_done")
		if far != null: check(not sw3.visible, "...and it is not drawn through the walls from far away", "switch_done_hidden")
	# a teammate is down: the chevron and the bound key
	var bot: PlayerInfo = bots.bots[0]
	if bot.alive:
		bots.revive = false   # the test bots would lift a teammate at once
		world_kill(bot)
		var dp: Vector3 = m.pd[bot.id].down_pos
		var ds: Variant = _clear_spot(dp + Vector3(0, 1.0, 0), 3.5)   # a spot with a clear view of the downed player (the old fixed offset stood under a roof)
		if ds != null: _look(Vector3(ds.x, dp.y, ds.z), dp + Vector3(0, 0.8, 0))
		else: _look(dp + Vector3(3.0, 0.3, 2.0), dp + Vector3(0, 0.8, 0))
		await _wait(1.4); await _snap("downed", 2)
		check(view != null and view._down.get_child_count() == 1 and (view._down.get_child(0).get_node("L") as Label3D).text.contains(KeyNames.action("use")), "a downed player: a marker with a chevron and the bound key", "downed_key")
	# end the game: everyone down
	for p: PlayerInfo in m.members(): if p.alive: world_kill(p)
	await _until(func(): return m.phase == GameMode.Phase.END, 20.0)
	await _wait(2.5); await _snap("end", 1)

## A spot `dist` metres from `c` (horizontally) with nothing solid in between (or, `clear` false, any spot at that distance), or null.
func _clear_spot(c: Vector3, dist: float, clear := true) -> Variant:
	var space: PhysicsDirectSpaceState3D = Game.world.get_world_3d().direct_space_state
	for k in 8:
		var a := TAU * k / 8.0
		var p := c + Vector3(cos(a), 0, sin(a)) * dist
		var q := PhysicsRayQueryParameters3D.create(c, p, Layers.WORLD)
		var down := PhysicsRayQueryParameters3D.create(p, p - Vector3(0, 3.0, 0), Layers.WORLD)
		if space.intersect_ray(down).is_empty(): continue   # nothing to stand on
		if not clear or space.intersect_ray(q).is_empty(): return p
	return null

## The goal diamond of the switch tag ("G"; "M" in the version before the ring and the diamond were two sprites).
func _gm(tag: Node3D) -> Sprite3D: return (tag.get_node_or_null("G") if tag.has_node("G") else tag.get_node("M")) as Sprite3D

func world_kill(p: PlayerInfo) -> void: Game.world.players.kill(p, null, "test")

# --- Last Zone ---------------------------------------------------------------------------------------------------------------------
func _lastzone() -> void:
	var m: Variant = mode
	_fake_players(3)
	await _until(func(): return m.phase == GameMode.Phase.WARMUP and m.time_left > 0.0, 20.0)
	await _until(func(): return m.phase != GameMode.Phase.WARMUP or m.time_left <= 2.4, 25.0)
	await _snap("countdown", 1)
	await _until(func(): return m.phase == GameMode.Phase.PLAY and m.started, 12.0)
	await _wait(0.5); await _snap("start", 1)
	await _wait(3.5); await _snap("glide", 1)
	# on the ground by a crate
	var pid := 0
	for k: int in m.crates: if not m.crates[k].supply: pid = k; break
	var pr: Prop = Game.world.props.get_prop(pid)
	if pr != null:
		_look(pr.global_position + Vector3(2.4, 0.3, 1.4), pr.global_position + Vector3(0, 0.6, 0))
		Game.world.players.local.velocity = Vector3.ZERO
		await _wait(1.6); await _snap("crate", 2)
		Game.world.props.remove(pid, true)
		await _wait(0.8); await _snap("loot", 2)
	# the zone: stage 1 begins, then it shrinks
	m.clock = 25.5; await _wait(1.0); await _snap("zone_stage", 1)
	m.clock = 84.0; await _wait(2.5); await _snap("zone_closing", 1)
	m.clock = 128.0; await _wait(1.0)
	# outside the zone, taking damage
	var z: Dictionary = m.zone_now()
	var out_p := Vector3(8.0, 22.0, 8.0)   # a corner: the zone circle covers the middle of the map
	if Vector2(out_p.x, out_p.z).distance_to(z.c) <= z.r: out_p = Vector3(4.0, 22.0, 4.0)
	var y: float = Game.world.map.surface_y(out_p.x, out_p.z)
	_look(Vector3(out_p.x, y + 0.2, out_p.z), Vector3(z.c.x, y + 6.0, z.c.y))
	await _wait(3.0); await _snap("outside", 2)
	var hi: Dictionary = m.hud_info()
	check(str(hi.get("zone_warn", "")).contains("compass") and (hi.markers as Array).any(func(mk: Dictionary) -> bool: return mk.get("name", "") == "Zone"), "outside the zone: a warning with the damage and a compass marker for the zone", "zone_warn")
	# supply drop
	m.clock = 25.0 + 60.0 + 40.0 + 45.0 + 12.5; await _wait(1.5); await _snap("supply", 1)
	# out: spectate
	var me := Game.me()
	var inside := Vector2(m.zone_now().c)
	Game.world.players.teleport(me, Transform3D(Basis(), Vector3(inside.x, Game.world.map.surface_y(inside.x, inside.y) + 1.0, inside.y)))
	await _wait(0.6)
	check(str(m.hud_info().get("zone_warn", "")) == "", "inside the zone no warning", "zone_quiet")
	Game.world.players.kill(me, null, "zone")
	await _wait(3.0); await _snap("spectate", 1)
	# the rest: leave one fake alive
	var alive := m.living() as Array
	for i in alive.size() - 1: Game.world.players.kill(alive[i], null, "test")
	await _until(func(): return m.phase == GameMode.Phase.END, 10.0)
	await _wait(2.5); await _snap("end", 1)

# --- Deadlands ---------------------------------------------------------------------------------------------------------------------
func _deadlands() -> void:
	var m: Variant = mode
	_fake_players(2)
	await _until(func(): return m.phase == GameMode.Phase.WARMUP and m.time_left > 0.0, 20.0)
	await _until(func(): return m.phase != GameMode.Phase.WARMUP or m.time_left <= 2.4, 25.0)
	await _snap("countdown", 1)
	await _until(func(): return m.phase == GameMode.Phase.PLAY and m.started, 12.0)
	await _wait(0.5); await _snap("start", 1)
	await _wait(1.5); await _snap("start2", 1)
	await _wait(5.0); await _snap("play", 1)
	var tp0: Vector3 = Game.world.map.points("truck")[0]
	var sp: Transform3D = m.pick_spawn(Game.me())
	var to_truck := (tp0 - sp.origin) * Vector3(1, 0, 1)
	check((-sp.basis.z).normalized().dot(to_truck.normalized()) > 0.98, "a spawn looks towards the truck", "spawn_faces_goal")
	var hl: Array = m.hud_info().lines
	check(hl.any(func(l: Variant) -> bool: return l is Dictionary and str(l.get("sub", "")) != ""), "the checklist says where the parts are found", "lines_say_where")
	check((m.hud_info().markers as Array).any(func(mk: Dictionary) -> bool: return mk.get("name", "") == "Truck"), "the compass knows the truck", "compass_truck")
	# the truck and what it needs
	var tp: Vector3 = Game.world.map.points("truck")[0]
	_look(tp + Vector3(6.0, 0.3, 5.0), tp + Vector3(0, 1.4, 0))
	await _wait(2.5); await _snap("truck", 2)
	# the craft panel
	var hud: YHud = m.hud
	hud.open_craft(); await _wait(0.8); await _snap("craft", 1); hud.close_craft()
	# food falls: status words
	# dusk and night
	m.clock = 720.0 - 3.0
	await _wait(2.0); await _snap("dusk", 1)
	await _wait(4.0); await _snap("night", 1)
	var pos: Vector3 = Game.world.players.local.global_position
	m.burst_at(pos + Vector3(14, 0, 6), 6)
	await _wait(5.0); await _snap("horde", 1)
	# the end: the radio is heard
	m._win_radio([Game.me()])
	await _until(func(): return m.phase == GameMode.Phase.END, 5.0)
	await _wait(2.5); await _snap("end", 1)

# --- Turncoat ----------------------------------------------------------------------------------------------------------------------
func _traitor() -> void:
	var m: Variant = mode
	var fakes := _fake_players(3)
	await _until(func(): return m.phase == GameMode.Phase.WARMUP and m.time_left > 0.0, 20.0)
	await _until(func(): return m.phase != GameMode.Phase.WARMUP or m.time_left <= 2.4, 25.0)
	await _snap("countdown", 1)
	await _until(func(): return m.phase == GameMode.Phase.PLAY, 12.0)
	await _wait(0.5); await _snap("start", 1)
	await _wait(1.5); await _snap("start2", 1)
	await _wait(6.0); await _snap("play", 1)
	var me := Game.me()
	print("[pl9s] variant ", m.base != null and m.base.variant, " my role ", m.role_of(me), " fakes ", fakes.map(func(p: PlayerInfo): return m.role_of(p)))
	me.meta["role"] = "crew"; m._send_role(me); await _wait(0.5)
	check(not m._shop_btn.visible, "the crew has no Shop button", "crew_no_shop")
	await _snap("crew", 1)
	# the shop of a saboteur
	me.meta["role"] = "saboteur"; me.meta["credits"] = 2; m._send_role(me)
	await _wait(1.0); m.toggle_shop(); await _wait(0.8); await _snap("shop", 1); m.toggle_shop()
	check(m._shop_btn.visible and m._shop_btn.text.contains(KeyNames.action("shop")), "a saboteur's Shop button names its key", "shop_key")
	# a body, found
	var victim: PlayerInfo = fakes[0]
	Game.world.players.kill(victim, fakes[1], "test")
	await _wait(1.0)
	var bpid := 0
	for k: int in m.bodies: bpid = k
	var bp: Prop = Game.world.props.get_prop(bpid)
	if bp != null:
		_look(bp.global_position + Vector3(2.2, 0.0, 1.8), bp.global_position)
		await _wait(1.2); await _snap("body", 2)
		me.meta["role"] = "inspector"; m._send_role(me)
		m.on_use(me, {"kind": "prop", "ref": bpid, "dist": 2.0})
		await _wait(1.0); await _snap("inspect", 1)
	# dead: only the dead can hear you
	Game.world.players.kill(me, null, "test")
	await _wait(2.0); await _snap("dead", 1)
	m.time_up()
	await _until(func(): return m.phase == GameMode.Phase.END, 5.0)
	await _wait(2.5); await _snap("end", 1)

# --- Time Loop Co-op ---------------------------------------------------------------------------------------------------------------
func _timeloop() -> void:
	var m: Variant = mode
	await _until(func(): return m.phase == GameMode.Phase.WARMUP and m.time_left > 0.0, 20.0)
	await _until(func(): return m.phase != GameMode.Phase.WARMUP or m.time_left <= 2.4, 25.0)
	await _snap("countdown", 1)
	await _until(func(): return m.phase == GameMode.Phase.PLAY, 12.0)
	await _wait(0.5); await _snap("start", 1)
	await _wait(1.5); await _snap("start2", 1)
	var r := TlRooms.room(0)
	var spos: Vector3 = Game.world.players.local.global_position
	var plate0: Vector3 = TlRooms.world_pos(0, Vector2(r.controls.A.pos[0], r.controls.A.pos[1]))
	_aim(plate0 + Vector3(0, 0.5, 0))
	await _wait(1.0); await _snap("plate_view", 1)
	var tm: Node = Game.world.get_node_or_null("Marks")
	var nctl := (r.controls as Dictionary).size()
	check(tm != null and tm.get_child_count() == nctl + 1, "a mark for every plate and one for the exit (%d)" % (nctl + 1), "room_marks")
	if tm != null: check((tm.get_child(tm.get_child_count() - 1) as Sprite3D).texture == Marks.texture(Marks.Kind.GOAL), "the exit is a goal diamond", "exit_diamond")
	# loop 1: stand on the plate, then the loop ends
	var plate: Vector3 = TlRooms.world_pos(0, Vector2(r.controls.A.pos[0], r.controls.A.pos[1]))
	Game.world.players.teleport(Game.me(), Transform3D(Basis(), plate + Vector3(0, 0.2, 0)))
	await _wait(1.5); await _snap("plate", 1)
	m.lt = 29.5 * 1.0
	await _wait(1.2); await _snap("loop2", 1)
	var tg: Node = Game.world.get_node_or_null("Ghosts")
	tg.lt = 0.3   # (the test runs at rule scale 0.4: the loop clock of the echo runs faster than the wall clock)
	Game.world.players.teleport(Game.me(), Transform3D(Basis(), TlRooms.start_pos(0, 0)))   # the start pad again: the echo of the last run stands on it
	await _wait(0.8)
	check(tg != null and tg.count() == 1 and not tg._av[0].visible, "an echo that stands at the eye is not drawn", "echo_out_of_eye")
	Game.world.players.teleport(Game.me(), Transform3D(Basis(), TlRooms.start_pos(0, 0) + Vector3(0, 0, 6.0)))
	await _wait(0.8)
	check(tg != null and tg._av[0].visible, "six metres away it is drawn", "echo_drawn")
	# an echo that shares your plate (a metre away, the loop is not young) is seen
	tg.lt = 12.0; await _frames(2)
	var ep: Vector3 = tg._av[0].position
	Game.world.players.teleport(Game.me(), Transform3D(Basis(), ep + Vector3(1.0, 0, 0)))
	_look(ep + Vector3(1.0, 0, 0), ep + Vector3(0, 1.0, 0)); tg.lt = 12.0
	await _frames(3)
	check(tg._av[0].visible, "an echo a metre away, later in the loop, is drawn (the shared plate)", "echo_beside")
	await _snap("echo_beside", 1)
	tg.lt = 12.0; Game.world.players.teleport(Game.me(), Transform3D(Basis(), ep + Vector3(0.2, 0, 0))); await _frames(3)
	check(not tg._av[0].visible, "...but not one that stands in the eye", "echo_in_eye")
	await _wait(1.0)
	# loop 2: the ghost holds the plate, walk to the exit
	var ex: Array = r.exit
	var exit_p: Vector3 = TlRooms.world_pos(0, Vector2((float(ex[0]) + float(ex[2])) * 0.5, (float(ex[1]) + float(ex[3])) * 0.5))
	Game.world.players.teleport(Game.me(), Transform3D(Basis(), exit_p + Vector3(0, 0.2, 0)))
	await _wait(1.0); await _snap("solved", 1)
	await _wait(5.0); await _snap("room2", 1)
	# the end: finish the run
	m._finish()
	await _until(func(): return m.phase == GameMode.Phase.END, 5.0)
	await _wait(2.5); await _snap("end", 1)
