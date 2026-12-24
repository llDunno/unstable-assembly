extends Node
## The Yard crew trial (docs/plans/LIFE.md step 1) and the machines of step 3, in a hosted Yard with the real player at the spawn.
##   APPDATA=<fresh folder in scratch/> ./gd shot 120 --resolution 1920x1080 -- --host --map=yard --port=35701 --no-save --no-ui --beacon=false \
##        --test=res://tests/rf_yard_crew.gd --out=<absolute dir with forward slashes>
## Checks: four figures, drawn by the client only (nothing in Game.players, no body, no collision), standing on the ground, out of step with each other,
## away from the pads and machines; a wave when the player comes close; one switch turns them off; the lamp counter counts alone until pressed;
## the traffic light runs. Pictures: the spawn view and each figure close up.
var out := ""
var ok := true
var w: World
var l: LocalController
var crew: YardCrew

func _ready() -> void:
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../scratch/rf")))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("limit", 110.0))).timeout.connect(func() -> void: print("[rf] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func check(c: bool, what: String) -> void:
	print("[rf] ", "ok   " if c else "FAIL ", what)
	if not c: ok = false

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var p := "%s/%s.png" % [out, name_]
	get_viewport().get_texture().get_image().save_png(p)
	print("[rf] picture ", name_)

func _run() -> void:
	await wait(1.0)
	if Net.is_dedicated():   # a dedicated server draws nothing: no crew node at all, and the chips run all the same
		while Game.world == null: await get_tree().process_frame
		await wait(3.0)
		check(Game.world.find_children("YardCrew", "", true, false).is_empty(), "a dedicated server builds no crew")
		check(Game.players.size() == 0, "and has no players (%d)" % Game.players.size())
		print("[rf] ", "PASS" if ok else "FAIL")
		get_tree().quit(0 if ok else 1)
		return
	while Game.world == null or Game.world.players.local == null: await get_tree().process_frame
	w = Game.world; l = w.players.local
	await wait(2.0)
	crew = w.get_node("Decor/YardCrew") if w.has_node("Decor/YardCrew") else null
	if crew == null:
		for n in w.find_children("YardCrew", "", true, false): crew = n
	check(crew != null, "the crew node exists in the world's decor")
	if crew == null: get_tree().quit(1); return
	var cnt := crew.figures.size()
	check(cnt == 4, "four figures (%d)" % cnt)
	check(Game.players.size() == 1, "nobody but the player is in Game.players (%d)" % Game.players.size())
	check(not crew.find_children("*", "CollisionObject3D", true, false).size() > 0, "no collision body anywhere in the crew")
	check(crew.find_children("*", "CollisionShape3D", true, false).is_empty(), "no collision shape")
	check(not crew.is_in_group("players"), "not in group players")
	# --- the spawn view
	print("[rf] spawn at ", l.global_position, " yaw ", l.yaw, " fov ", l.cam.fov if l.get("cam") != null else "?")
	await snap("a_spawn_view")
	var vis := 0
	var cam := get_viewport().get_camera_3d()
	for f: YardCrew.Figure in crew.figures:
		var head := f.root.global_position + Vector3(0, 1.5, 0)
		var on := not cam.is_position_behind(head) and cam.get_viewport().get_visible_rect().has_point(cam.unproject_position(head))
		var px := absf(cam.unproject_position(f.root.global_position).y - cam.unproject_position(head).y)
		print("[rf] figure at ", f.at, " on screen ", on, " body height ", int(px * 1.2), " px at ", int(cam.global_position.distance_to(head)), " m")
		if on and px * 1.2 > 60.0: vis += 1
	check(vis >= 1, "at least one figure is on the screen from the spawn and at least 60 px tall (%d)" % vis)
	# --- seen from every spawn point of the ring (nothing in the way: the stack, the pins, the car, the sign)
	var space := w.get_world_3d().direct_space_state
	var f1: YardCrew.Figure = crew.figures[0]
	for xf: Transform3D in w.map.spawns(0):
		var eye := xf.origin + Vector3(0, 1.6, 0)
		var clear := 0
		for h in [0.6, 1.1, 1.6]:
			var q := PhysicsRayQueryParameters3D.create(eye, f1.root.global_position + Vector3(0, h, 0))
			q.exclude = [l.get_rid()]
			var hit := space.intersect_ray(q)
			if hit.is_empty() or (hit.position as Vector3).distance_to(eye) < 3.0 or (hit.position as Vector3).distance_to(f1.root.global_position + Vector3(0, h, 0)) < 0.4: clear += 1   # a hit within 3 m of the eye is the player's own held block
			else: print("[rf]   blocked at height ", h, " by ", hit.collider, " at ", hit.position)
		print("[rf] from spawn point ", xf.origin, " figure 1 seen at ", clear, " of 3 heights")
		check(clear >= 2, "figure 1 is not hidden from the spawn point %s (%d of 3 heights in the open)" % [xf.origin, clear])
	# --- on the ground
	for f: YardCrew.Figure in crew.figures:
		var sk: Skeleton3D = f.avatar._skel
		var lo := 1.0e9
		for b in ["foot_l", "foot_r"]:
			var i := sk.find_bone(b)
			if i >= 0: lo = minf(lo, (sk.global_transform * sk.get_bone_global_pose(i)).origin.y)
		print("[rf] figure at ", f.at, " lowest foot bone y ", snappedf(lo, 0.001), " ground ", crew.ground)
		check(lo > crew.ground - 0.02 and lo < crew.ground + 0.14, "feet on the ground, not floating or sunk (bone %.3f above)" % (lo - crew.ground))
		check(absf(f.root.global_position.y - crew.ground) < 0.001, "the figure's origin is at ground level")
	# --- out of step
	var sigs := []
	for f: YardCrew.Figure in crew.figures:
		var sk: Skeleton3D = f.avatar._skel
		var i := sk.find_bone("spine_03")
		sigs.append(sk.get_bone_pose_rotation(i))
	var distinct := true
	for a in sigs.size():
		for b in range(a + 1, sigs.size()):
			if (sigs[a] as Quaternion).angle_to(sigs[b]) < 0.002: distinct = false
	check(distinct, "the four figures hold different poses at one moment")
	var skews := crew.figures.map(func(f: YardCrew.Figure) -> float: return f.skew)
	var dist_skew := true
	for a in skews.size():
		for b in range(a + 1, skews.size()):
			if absf(skews[a] - skews[b]) < 0.2: dist_skew = false
	check(dist_skew, "every figure starts its loop at its own time " + str(skews))
	# --- away from pads, lessons, toys, machines
	var pad := Rect2(Yard.PAD.position - Vector2(2, 2), Yard.PAD.size + Vector2(4, 4))
	var toys := Rect2(54.5, 52.5, 20.0, 7.0).grow(1.5)
	for f: YardCrew.Figure in crew.figures:
		var p := Vector2(f.at.x, f.at.z)
		check(not pad.has_point(p), "figure %s is clear of the BUILD HERE pad" % p)
		check(not toys.has_point(p), "figure %s is clear of the toys" % p)
		check(p.distance_to(Vector2(Yard.LESSON_AT.x, Yard.LESSON_AT.z)) > 5.0, "figure %s is clear of the lessons board" % p)
		check(p.distance_to(Vector2(Yard.CENTRE.x, Yard.CENTRE.y)) > Yard.SPAWN_R + 6.0, "figure %s is clear of the spawn ring" % p)
		check(p.distance_to(Vector2(Yard.DOOR_X + 0.5, Yard.SHED.end.y + 1.0)) > 4.0, "figure %s is clear of the shed door" % p)
		check(not (p.x > Yard.CAT_AT.x - 4 and p.y > Yard.CAT_AT.z - 4 and p.y < Yard.CAT_AT.z + 8 ), "figure %s is clear of the catapult" % p)
		var near := 99.0
		for pr: Prop in w.props.props.values():
			near = minf(near, Vector2(pr.global_position.x, pr.global_position.z).distance_to(p))
		check(near > 0.9, "no prop within 0.9 m of figure %s (%.2f)" % [p, near])
		var vx := w.voxels.get_block(Vector3i(int(floorf(f.at.x)), int(crew.ground), int(floorf(f.at.z))))
		var vy := w.voxels.get_block(Vector3i(int(floorf(f.at.x)), int(crew.ground) + 1, int(floorf(f.at.z))))
		check(vx == 0 and vy == 0, "the voxels at the figure's body are empty (%d %d)" % [vx, vy])
	# --- the board
	for f: YardCrew.Figure in crew.figures:
		var texts := f.tag.find_children("*", "Label3D", true, false).map(func(n: Label3D) -> String: return n.text)
		check(texts == ["YARD CREW"], "board text " + str(texts))
		check(not f.avatar._tag.visible, "no player-style name tag over the figure")
	# --- machines
	await _machines()
	# --- the wave
	await _wave()
	# --- close-ups
	await _closeups()
	# --- a grenade at the feet, and the same after Continue
	await _crater()
	# --- the switch
	Config.set_setting("yard_crew", false)
	await wait(0.3)
	check(not crew.visible, "setting yard_crew off hides the crew")
	await snap("z_switched_off")
	Config.set_setting("yard_crew", true)
	await wait(0.3)
	check(crew.visible, "setting yard_crew on shows the crew again")
	print("[rf] ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)

func _chip(tag_def: String, near: Vector3) -> Gadget:
	var best: Gadget = null
	var bd := 99.0
	for pid: int in w.logic.gadgets:
		var g: Gadget = w.logic.gadgets[pid]
		var pr := w.props.get_prop(pid)
		if g.kind == tag_def and pr != null and pr.global_position.distance_to(near) < bd: bd = pr.global_position.distance_to(near); best = g
	return best

func _machines() -> void:
	var counter := _chip("chip", Yard.COUNTER_AT)
	var tl := _chip("chip", Yard.TRAFFIC_AT)
	check(counter != null and tl != null, "both chips exist")
	var n0 := str(counter.outs.get("Text", "")) if counter != null else ""
	await wait(4.5)
	var n1 := str(counter.outs.get("Text", ""))
	print("[rf] counter text ", n0, " -> ", n1)
	check(n1 != n0 and n1 != "", "the lamp counter counted without anybody touching it")
	var seen := {}
	var lamps := []   # the three lamps of the traffic light, west to east: their GadgetViews
	for pr: Prop in w.props.props.values():
		if pr.def_id == "gadget_lamp" and Vector2(pr.global_position.x, pr.global_position.z).distance_to(Vector2(Yard.TRAFFIC_AT.x, Yard.TRAFFIC_AT.z)) < 1.6:
			lamps.append(pr.find_children("*", "GadgetView", true, false)[0])
	lamps.sort_custom(func(a: GadgetView, b: GadgetView) -> bool: return a.prop.global_position.x < b.prop.global_position.x)
	check(lamps.size() == 3, "three lamps on the traffic table (%d)" % lamps.size())
	var lit := [Color(), Color(), Color()]
	for i in 14:
		for c in ["Red", "Yellow", "Green"]: if float(tl.outs.get(c, 0.0)) > 0.5: seen[c] = true
		for k in lamps.size():
			var m := lamps[k]._glow.material_override as StandardMaterial3D
			if m.emission_energy_multiplier > 1.5: lit[k] = m.albedo_color
		await wait(0.5)
	check(seen.size() == 3, "the traffic light showed all three colours " + str(seen.keys()))
	# a lit lamp is its own colour (red, yellow, green) and not the cream of every lamp; the ball is big enough to read from the spawn
	if lamps.size() == 3:
		check(lit[0].r > 0.8 and lit[0].g < 0.35 and lit[0].b < 0.35, "the red lamp lights red " + str(lit[0]))
		check(lit[1].r > 0.8 and lit[1].g > 0.6 and lit[1].b < 0.3, "the yellow lamp lights yellow " + str(lit[1]))
		check(lit[2].g > 0.8 and lit[2].r < 0.4, "the green lamp lights green " + str(lit[2]))
		var cam := get_viewport().get_camera_3d()
		var vh := get_viewport().get_visible_rect().size.y
		for k in 3:
			var gl: MeshInstance3D = lamps[k]._glow
			var rad := 0.22 * gl.scale.x
			var c0 := cam.unproject_position(gl.global_position)
			var c1 := cam.unproject_position(gl.global_position + cam.global_transform.basis.x * rad)
			var px1080 := (c1 - c0).length() * 2.0 * 1080.0 / vh
			print("[rf] lamp ", k, " is ", snappedf(px1080, 0.1), " px across at 1080p, from ", snappedf(cam.global_position.distance_to(gl.global_position), 0.1), " m")
			check(px1080 >= 28.0, "lamp %d is at least 28 px across at 1080p from the spawn (%.0f)" % [k, px1080])
	# press Add: the counter becomes the player's
	var add_btn: Gadget = null
	for pid: int in w.logic.gadgets:
		var g: Gadget = w.logic.gadgets[pid]
		var pr := w.props.get_prop(pid)
		if g.kind == "button" and pr != null and pr.global_position.distance_to(Vector3(Yard.COUNTER_AT.x - 0.8, Yard.G + 0.75, Yard.COUNTER_AT.z + 0.3)) < 0.3: add_btn = g
	check(add_btn != null, "the Add button was found")
	w.logic.set_out(add_btn, "Out", 1.0); await wait(0.2); w.logic.set_out(add_btn, "Out", 0.0)
	await wait(0.4)
	var after := str(counter.outs.get("Text", ""))
	await wait(5.0)
	var later := str(counter.outs.get("Text", ""))
	print("[rf] after the press ", after, ", 5 s later ", later)
	check(after == "Count: 1", "the first press starts the player's own count at 1 (" + after + ")")
	check(later == after, "after a press the counter no longer counts by itself")

func _wave() -> void:
	var f: YardCrew.Figure = crew.figures[1]
	check(f.wave_left <= 0.0, "figure waits before the player comes near")
	w.players.teleport(Game.me(), Transform3D(Basis(), f.at + Vector3(0, 0.1, 3.0)))
	await wait(0.5)
	check(f.wave_left > 0.0, "figure waves when the player is within 4 m (%.2f s left)" % f.wave_left)
	check(f.avatar._emote_id == Emotes.WAVE, "its body plays the Wave emote (%d)" % f.avatar._emote_id)
	await snap("b_wave")
	await wait(crew.WAVE_SECS + 0.5)
	check(f.wave_left <= 0.0 and f.avatar._emote_id == f.pose, "it goes back to its pose after the wave (%d)" % f.avatar._emote_id)
	await wait(1.0)
	check(f.wave_left <= 0.0, "no second wave while the player stays close")
	w.players.teleport(Game.me(), Transform3D(Basis(), Vector3(64, 16.1, 62)))
	await wait(0.5)
	w.players.teleport(Game.me(), Transform3D(Basis(), f.at + Vector3(0, 0.1, 3.0)))
	await wait(0.5)
	check(f.wave_left > 0.0, "it waves again when the player comes back")
	w.players.teleport(Game.me(), Transform3D(Basis(), Vector3(64, 16.1, 62)))
	await wait(0.5)

func _closeups() -> void:
	var i := 0
	for f: YardCrew.Figure in crew.figures:
		var p := f.at
		var to_spawn := (Vector3(64, 0, 62) - Vector3(p.x, 0, p.z)).normalized()
		var from := p + to_spawn * 3.2 + Vector3(0, 1.6, 0)
		w.players.teleport(Game.me(), Transform3D(Basis(), from - Vector3(0, 1.6, 0)))
		l.yaw = atan2(-(p.x - from.x), -(p.z - from.z)); l.pitch = -0.05
		await wait(0.7)
		await snap("c_figure%d" % i)
		i += 1
	w.players.teleport(Game.me(), Transform3D(Basis(), Vector3(64, 16.1, 62)))
	l.yaw = 0.0; l.pitch = 0.0
	await wait(0.3)

## What a figure stands on is read from the real blocks: a grenade under his feet must not leave him in the air, and a block put on his spot must not swallow him.
func _floor_below(f: YardCrew.Figure) -> int:   ## the y of the top face of the first solid block below his spot (-999: none within 8 blocks)
	var cx := int(floorf(f.at.x)); var cz := int(floorf(f.at.z))
	for k in range(1, 9):
		if w.voxels.get_block(Vector3i(cx, int(crew.ground) - k, cz)) != 0: return int(crew.ground) - k + 1
	return -999

func _crater() -> void:
	var f: YardCrew.Figure = crew.figures[0]
	var cx := int(floorf(f.at.x)); var cz := int(floorf(f.at.z))
	var g := int(crew.ground)
	check(f.root.visible and absf(f.root.position.y - crew.ground) < 0.01, "figure 1 stands on the ground before the blast (y %.2f)" % f.root.position.y)
	w.combat.explode(Vector3(f.at.x, crew.ground - 0.6, f.at.z), 6.0, 90.0, Net.my_id())
	await wait(1.0)
	var under := 0
	for k in range(1, 4): if w.voxels.get_block(Vector3i(cx, g - k, cz)) == 0: under += 1
	print("[rf] after one grenade: air blocks under his feet ", under, ", first solid face at y ", _floor_below(f), ", his root y ", f.root.position.y, " visible ", f.root.visible)
	if w.voxels.get_block(Vector3i(cx, g - 1, cz)) != 0:   # the blast spared the cell right under him: take it away like a second one would
		print("[rf] the blast left the block under his feet: removing the column under him as a stronger blast does")
		var cells := []
		for k in range(1, 3): for dx in range(-1, 2): for dz in range(-1, 2): cells.append(Vector3i(cx + dx, g - k, cz + dz))
		w.voxels.set_blocks(cells, 0, Net.my_id())
	await wait(4.0)
	var fl := _floor_below(f)
	var air_under := w.voxels.get_block(Vector3i(cx, g - 1, cz)) == 0
	check(air_under, "there is a hole under figure 1 (the test made one)")
	check(not f.root.visible or absf(f.root.position.y - float(fl)) < 0.05, "figure 1 stands on the first block below (y %.2f, floor %d) or is hidden (%s)" % [f.root.position.y, fl, str(not f.root.visible)])
	await snap("d_figure_after_grenade")
	# Continue: the crew is built again on the world as it was saved
	var parent := crew.get_parent()
	crew.free()
	crew = YardCrew.add_to(parent, float(Yard.G))
	await wait(3.0)
	var f2: YardCrew.Figure = crew.figures[0]
	var fl2 := _floor_below(f2)
	check(not f2.root.visible or absf(f2.root.position.y - float(fl2)) < 0.05, "after Continue (a new crew on the cratered ground) figure 1 stands on the first block below (y %.2f, floor %d) or is hidden (%s)" % [f2.root.position.y, fl2, str(not f2.root.visible)])
	# a block put on a figure's spot: he is hidden, not swallowed, and back when it is gone
	var f3: YardCrew.Figure = crew.figures[1]
	var spot := Vector3i(int(floorf(f3.at.x)), int(crew.ground), int(floorf(f3.at.z)))
	check(f3.root.visible, "figure 2 is there before the block")
	w.voxels.set_blocks([spot], 1, Net.my_id())
	await wait(1.0)
	check(not f3.root.visible, "a block on his spot hides figure 2 and his board")
	w.voxels.set_blocks([spot], 0, Net.my_id())
	await wait(1.0)
	check(f3.root.visible, "figure 2 is back when the spot is free")
	# a shallow hole (one block): he steps down onto the block below, he does not hang
	var f4: YardCrew.Figure = crew.figures[2]
	var col := Vector3i(int(floorf(f4.at.x)), int(crew.ground) - 1, int(floorf(f4.at.z)))
	var was := w.voxels.get_block(col)
	w.voxels.set_blocks([col], 0, Net.my_id())
	await wait(2.0)
	check(f4.root.visible and absf(f4.root.position.y - (crew.ground - 1.0)) < 0.05, "one block dug under figure 3: he stands one lower (y %.2f, visible %s)" % [f4.root.position.y, str(f4.root.visible)])
	w.voxels.set_blocks([col], was, Net.my_id())
	await wait(2.0)
	check(f4.root.visible and absf(f4.root.position.y - crew.ground) < 0.05, "the block put back: he is on the ground again (y %.2f)" % f4.root.position.y)
