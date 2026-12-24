extends Node
## A Yard saved by BETA 4 (commit 9e399ddb, made with tests/p2y_continue.gd --stage=first on that build; the save is kept in tests/data/beta4_yard) must load and work:
## the shed whole, the door and keypad, the grenade in the hotbar; it has no traffic light table (it came later) and a block put on a crew figure's spot hides him;
## and what Continue shows after a blown shed is the blown shed with the job already ticked and no "Done" toast for it.
## (An earlier version of this test used a save of commit 9fdbdcd8, which already had the crew and the traffic table: that was not a beta 4 save.)
##   tests/rf_yard_old.sh <scratch name> [resolution]      (copies the save into a fresh data folder and runs this test in pictures)
var ui: Node
var ok := true
var w: World
var l: LocalController
var out := ""
const G := 16

func check(c: bool, what: String) -> void:
	print("[rfo] ", "ok   " if c else "FAIL ", what)
	if not c: ok = false
func wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _mouse(down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down; e.position = get_viewport().get_visible_rect().size / 2; Input.parse_input_event(e)
func _aim_at(target: Vector3) -> void:
	var eye: Vector3 = l.global_position + Vector3.UP * (l.height - 0.18)
	var d := target - eye
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
func snap(n: String) -> void:
	await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n]); print("[rfo] picture ", n)
func _in_game() -> bool:
	var t0 := Time.get_ticks_msec()
	while (ui.state != "game" or Game.world == null or Game.world.players.local == null) and Time.get_ticks_msec() - t0 < 60000: await get_tree().process_frame
	return ui.state == "game"
func _toasts() -> Array:
	var o := []
	for p in ui.hud.toasts.get_children(): for c in p.get_children(): if c is Label: o.append((c as Label).text)
	return o

func _ready() -> void:
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../scratch/rfw")))
	get_tree().create_timer(float(Config.args.get("limit", 140))).timeout.connect(func() -> void: print("[rfo] FAIL timeout"); get_tree().quit(1))
	ui = get_tree().get_first_node_in_group("ui_root")
	if not "scratch" in OS.get_user_data_dir(): print("[rfo] FAIL not an isolated data folder"); get_tree().quit(1); return
	_run.call_deferred()

func _run() -> void:
	await wait(2.0)
	check(ui.state == "menu", "the menu is up (%s)" % ui.state)
	ui._continue()
	check(await _in_game(), "Continue loaded the old Yard")
	await wait(3.0)
	w = Game.world; l = w.players.local
	var g: YardGuide = w.get_node("YardGuide")
	check(Yard.shed_wall_cells(w.voxels) == Yard.SHED_WALL_FULL, "the old shed is whole (%d)" % Yard.shed_wall_cells(w.voxels))
	check(not g.done[1], "the shed job is open")
	check(w.props.props.values().any(func(p: Prop) -> bool: return p.def_id == "gadget_door") and w.props.props.values().any(func(p: Prop) -> bool: return p.def_id == "gadget_keypad"), "door and keypad came back with the save")
	check(not _toasts().any(func(t: String) -> bool: return t.contains("Done")), "no Done toast on loading")
	var tl := w.props.props.values().filter(func(p: Prop) -> bool: return is_instance_valid(p) and p.def_id == "gadget_lamp" and Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(Yard.TRAFFIC_AT.x, Yard.TRAFFIC_AT.z)) < 1.6)
	check(tl.is_empty(), "the beta 4 Yard has no traffic light table (%d lamps there): it is not added to a kept world" % tl.size())
	var slot := Game.hotbar.find("weapon:grenade")
	print("[rfo] hotbar after Continue: ", Game.hotbar)
	check(slot >= 0, "the grenade is in the hotbar of the old save too")
	await snap("o1_old_yard_continued")
	Game.select(maxi(slot, 3)); Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	w.players.teleport(Game.me(), Transform3D(Basis(), Yard.GRENADE_SPOT)); await wait(0.8)
	_aim_at(Vector3(Yard.SHED.end.x + 0.3, G + 0.2, Yard.GRENADE_SPOT.z)); await wait(0.3)
	_mouse(true); await wait(0.08); _mouse(false)
	await wait(4.5)
	var gone := Yard.SHED_WALL_FULL - Yard.shed_wall_cells(w.voxels)
	check(gone >= YardGuide.SHED_HOLE and g.done[1], "a thrown grenade made the hole (%d blocks) and the job ticked" % gone)
	check(_toasts().any(func(t: String) -> bool: return t.contains("Blow a hole")), "and the Done toast came once: %s" % str(_toasts()))
	await snap("o2_old_yard_wrecked")
	Game.services._quick_t = Services.QUICK_EVERY - 0.2
	await wait(2.0)
	var left := Yard.shed_wall_cells(w.voxels)
	ui._to_menu(); await wait(1.0)
	ui._continue()
	check(await _in_game(), "Continue after the wrecking")
	await wait(3.0)
	w = Game.world; l = w.players.local; g = w.get_node("YardGuide")
	check(Yard.shed_wall_cells(w.voxels) == left, "Continue shows the shed as it was left: %d wall blocks (%d gone)" % [Yard.shed_wall_cells(w.voxels), Yard.SHED_WALL_FULL - Yard.shed_wall_cells(w.voxels)])
	check(g.done[1], "the shed job shows as done on the wrecked Yard")
	check(not _toasts().any(func(t: String) -> bool: return t.contains("Done")), "without a Done toast: %s" % str(_toasts()))
	check(w.props.props.values().any(func(p: Prop) -> bool: return p.def_id == "gadget_door"), "the door is still there")
	await snap("o3_continue_wrecked")
	print("[rfo] ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)
