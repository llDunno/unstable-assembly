extends Node
## The Machine Zoo on its real map (machine_zoo), with the real plots: all thirty machines are started one after the other where they stand, each does what its label says (the same steps
## as tests/v1_zoo.gd), touches no wall, stays over its stand (a vehicle in its lane), is put back by its red button, can be copied with the Blueprint tool and be taken apart.
## Before that, the layout: the stands, the lanes, the viewing marks and the reach of the controls.
##   ./gd run -- --host --map=machine_zoo --mode=sandbox --port=35365 --no-ui --no-save --test=res://tests/nx_zoo_real.gd [--zoo_only=lift,tank]
const T := preload("res://tests/b_util.gd")
const MARGIN := 0.08          ## m: how close to a wall counts as touching it
var w: World
var zoo: ZooWorld
var me: PlayerInfo
var _hits: Array[String] = []
var _out: Array[String] = []
var _watching := false

func _ready() -> void:
	get_tree().create_timer(600.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "nx_zoo_real"))
	await get_tree().create_timer(2.5).timeout
	w = Game.world
	zoo = w.get_meta("zoo", null)
	T.ok(zoo != null and zoo.plots.size() == 30, "thirty plots on the real map (%d)" % (zoo.plots.size() if zoo else -1))
	w.players.process_mode = Node.PROCESS_MODE_DISABLED
	if w.players.get("local") is Node: w.players.local.process_mode = Node.PROCESS_MODE_DISABLED
	me = T.player(1, Vector3(64, 12.05, 122))
	me.admin = true
	_layout()
	var ids: Array = ZooMachines.IDS
	if str(Config.args.get("zoo_only", "")) != "": ids = str(Config.args.zoo_only).split(",")
	for id: String in ids: await _machine(id)
	if ids.has("rover_avoider"): await _rover_roam()
	T.finish(get_tree(), "nx_zoo_real")

# ---- the layout ------------------------------------------------------------------------------------------------
func _solid(x: int, y: int, z: int) -> bool: return w.voxels.is_solid(Vector3i(x, y, z))

func _layout() -> void:
	var floor_y := int(zoo.floor_y)
	var bad_stand := []; var bad_mark := []; var bad_lane := []; var bad_reach := []; var bad_plate := []; var bad_wall := []; var bad_aim := []; var bad_gap := []; var bad_reset := []
	for i in ZooMachines.IDS.size():
		var id: String = ZooMachines.IDS[i]
		var c := ZooWorld.plot_cells(i)
		var plinth := ZooWorld.plinth_of(i) > 0.0
		# the stand: solid block high (plinth) or just the floor, the machine's origin on it
		var top := floor_y + (1 if plinth else 0)
		for x in range(c.x0, c.x1 + 1): for z in range(c.z0, c.z1 + 1):
			if not _solid(x, top - 1, z) or _solid(x, top, z) or _solid(x, top + 1, z): bad_stand.append("%s %d,%d" % [id, x, z])
		var o := ZooWorld.origin_of(i, float(floor_y))
		if absf(o.y - (top + 0.0)) > 0.001: bad_stand.append("%s origin y %.2f" % [id, o.y])
		# the viewing mark: floor, free above (the visitor stands there), and in front of the stand
		var spot := ZooWorld.view_spot(i, float(floor_y))
		var mx := int(floorf(spot.x - 0.5)); var mz := int(floorf(spot.z))
		if not _solid(mx, floor_y - 1, mz) or _solid(mx, floor_y, mz) or _solid(mx, floor_y + 1, mz) or _solid(mx, floor_y + 2, mz): bad_mark.append(id)
		# a drive lane: nothing solid above the floor from the stand's back edge to the lane's end wall, 6 m wide
		if ZooWorld.LANE[i / ZooWorld.COLS] > 0.0:
			var end := int(c.wz) + 1
			for z in range(end, c.z0): for x in range(c.cx - 3, c.cx + 3): for y in range(floor_y, floor_y + 4):
				if _solid(x, y, z): bad_lane.append("%s %d,%d,%d" % [id, x, y, z])
			if (o.z - float(end)) < 17.5: bad_lane.append("%s lane only %.1f m" % [id, o.z - float(end)])
		# a wall behind every stand, and the aisle in front free of solid blocks to the mark
		if not _solid(c.cx, floor_y + 1, c.wz): bad_wall.append(id)
		# the red reset button: its cell is free (not buried in a wall or kerb) and the eye at the viewing mark sees it and can press it
		var rb := w.props.get_prop(int(zoo.plots[id].reset))
		if rb == null: bad_reset.append("%s: no button" % id)
		else:
			var rc := Vector3i(floori(rb.global_position.x), floori(rb.global_position.y), floori(rb.global_position.z))
			if _solid(rc.x, rc.y, rc.z): bad_reset.append("%s: button in solid cell %s" % [id, rc])
			else:
				var reye := ZooWorld.view_spot(i, float(floor_y)) + Vector3(0, 1.62, 0)
				var rseen := false; var rlast := ""
				for off: Vector3 in [Vector3.ZERO, Vector3(0.1, 0.0, 0.0), Vector3(-0.1, 0.0, 0.0), Vector3(0.0, 0.1, 0.0)]:
					var rtp := rb.global_position + off
					var rah := w.aim(reye, rtp - reye, reye.distance_to(rtp) + 0.5, Layers.WORLD | Layers.PROPS)
					if not rah.is_empty() and int(rah.ref) == rb.pid and reye.distance_to(rtp) <= UseData.reach(): rseen = true; break
					rlast = "%s at %.1f of %.1f m" % [str(rah.get("kind", "nothing")), float(rah.get("dist", 0.0)), reye.distance_to(rtp)]
				if not rseen: bad_reset.append("%s: reset button not reachable by the eye ray from the mark (%s)" % [id, rlast])
		# the controls can be used from the floor in front of the stand without jumping: a button, a switch, a lever, a keypad, a panel within the reach of the eye; a plate at floor height
		for pid: int in zoo.plots[id].pids:
			var p := w.props.get_prop(pid)
			var g: Gadget = w.logic.gadgets.get(pid)
			if p == null or g == null: continue
			if g.kind == "plate" and p.global_position.y - float(floor_y) > 0.3: bad_plate.append(id)
			if g.kind in ["button", "toggle", "lever", "keypad", "exhibit"]:
				var from := Vector3(clampf(p.global_position.x, float(c.x0) + 0.3, float(c.x1) + 0.7), float(floor_y) + 1.7, float(c.z1) + 1.4)
				if from.distance_to(p.global_position) > UseData.reach(): bad_reach.append("%s %s %.1f m" % [id, g.kind, from.distance_to(p.global_position)])
				# aimed at from the viewing mark (eye 1.62 m): the first thing the eye ray meets is the control itself, not a barrel or a wall in front of it
				var eye := ZooWorld.view_spot(i, float(floor_y)) + Vector3(0, 1.62, 0)
				var seen := false; var last := ""
				for off: Vector3 in [Vector3.ZERO, Vector3(0.1, 0.0, 0.0), Vector3(-0.1, 0.0, 0.0), Vector3(0.0, 0.1, 0.0), Vector3(0.0, 0.2, 0.0)]:   # the middle of the control or a hand's width round it
					var tp := p.global_position + off
					var ah := w.aim(eye, tp - eye, eye.distance_to(tp) + 0.5, Layers.WORLD | Layers.PROPS)
					if not ah.is_empty() and int(ah.ref) == pid: seen = true; break
					var hp := w.props.get_prop(int(ah.ref)) if not ah.is_empty() and ah.kind == "prop" else null
					last = "%s at %.1f of %.1f m" % [hp.def_id if hp else str(ah.get("kind", "nothing")), float(ah.get("dist", 0.0)), eye.distance_to(tp)]
				if not seen: bad_aim.append("%s %s hits %s" % [id, g.kind, last])
	# the cross aisles: the three blocks of every gap are free from the front of the next row to the row wall, so one can walk through them (the central aisle to the tower too)
	for r in range(1, 5):
		for gx: int in w.map.GAPS:
			for z in range(int(ZooWorld.WALL_Z[r]) - 1, int(ZooWorld.ROW_F[r]) + 1):
				for x in range(gx, gx + 3): for y in [floor_y, floor_y + 1]:
					if _solid(x, y, z): bad_gap.append("row %d x%d z%d" % [r, x, z])
	T.ok(bad_gap.is_empty(), "the five cross aisles are free of blocks in every row, from the row wall to the front of the plots: %s" % [bad_gap.slice(0, 4)])
	T.ok(bad_reset.is_empty(), "the red reset button of every machine stands in a free cell and can be aimed at and pressed from the viewing mark: %s" % [bad_reset.slice(0, 4)])
	T.ok(bad_aim.is_empty(), "every control can be aimed at from the viewing mark, nothing in front of it: %s" % [bad_aim.slice(0, 4)])
	T.ok(bad_stand.is_empty(), "every machine stands on a solid stand with clear air above it, origin on its top: %s" % [bad_stand.slice(0, 4)])
	T.ok(bad_mark.is_empty(), "every viewing mark is floor with room to stand: %s" % [bad_mark])
	T.ok(bad_lane.is_empty(), "the six drive lanes are free from the stand to the wall, 6 m wide and 17.5 m or more long: %s" % [bad_lane.slice(0, 4)])
	T.ok(bad_wall.is_empty(), "a row wall stands behind every plot: %s" % [bad_wall])
	T.ok(bad_plate.is_empty(), "plates lie at floor height (walk on, no jump): %s" % [bad_plate])
	T.ok(bad_reach.is_empty(), "every button, switch, lever, keypad and panel is within reach (%.1f m) from the floor in front of the stand: %s" % [UseData.reach(), bad_reach.slice(0, 4)])
	# the other things of the map still work in its size: gate, tower, walls, shed, crash stack
	var floor_y2 := floor_y
	T.ok(_solid(53, floor_y2 + 1, 115) and _solid(75, floor_y2 + 5, 115) and not _solid(64, floor_y2, 115) and not _solid(64, floor_y2 + 3, 115), "the gate: two pylons, a lintel high above the way in (3 m clear)")
	var spawns: Array = w.map.spawns(0)
	var ok_spawn := true
	for xf: Transform3D in spawns:
		var q := xf.origin
		if _solid(int(q.x), floor_y2, int(q.z)) or _solid(int(q.x), floor_y2 + 1, int(q.z)) or not _solid(int(q.x), floor_y2 - 1, int(q.z)): ok_spawn = false
	T.ok(ok_spawn and spawns.size() >= 12, "%d spawns stand on the entrance square, free above" % spawns.size())
	T.ok(_solid(64, floor_y2 + 8, TZ_MID) and not _solid(64, floor_y2 + 1, TZ_FRONT), "the tower stands at the end of the central aisle with its arch open")
	var glass := Registry.block_id("glass")
	T.ok(w.voxels.get_block(Vector3i(32, floor_y2 + 1, 121)) == glass, "the breakable shed has its glass panel")
	var boxes := 0
	for p: Prop in w.props.props.values(): if p.def_id.begins_with("proto_box") and absf(p.global_position.x - 95.0) < 4.0 and p.global_position.z > 118.0: boxes += 1
	T.ok(boxes >= 40, "the crash stack stands (%d boxes) on its pad east of the entrance" % boxes)

const TZ_MID := 10
const TZ_FRONT := 12

## What makes two blueprints the same machine: the parts (by kind), the joints (by kind), the wires, and the code of every chip.
func _sig(bp: Dictionary) -> String:
	var defs := []; var codes := []
	for e: Dictionary in bp.props:
		defs.append(str(e.d))
		if e.has("l") and (e.l as Dictionary).has("code"): codes.append(str(e.l.code).md5_text())
	var cons := []
	for c: Dictionary in bp.cons: cons.append(str(c.k))
	defs.sort(); cons.sort(); codes.sort()
	return "%s | %s | %d wires | %s" % [defs, cons, (bp.wires as Array).size(), codes]

# ---- one machine, started and run where it stands -----------------------------------------------------------------
func _box(p: Prop) -> AABB:
	var s := Registry.prop_size(p.def_id) * 0.5
	var b := p.global_transform.basis
	var ext := (b * Vector3(s.x, 0, 0)).abs() + (b * Vector3(0, s.y, 0)).abs() + (b * Vector3(0, 0, s.z)).abs()
	return AABB(p.global_position - ext, ext * 2.0)

func _watch(id: String, pids: Array, index: int, top: int) -> void:
	var c := ZooWorld.plot_cells(index)
	var plinth := ZooWorld.plinth_of(index) > 0.0
	while _watching:
		for pid: int in pids:
			var p := w.props.get_prop(pid)
			if p == null: continue
			var bb := _box(p)
			var lo := Vector3i(floori(bb.position.x - MARGIN), floori(bb.position.y + 0.05), floori(bb.position.z - MARGIN))
			var hi := Vector3i(floori(bb.end.x + MARGIN), floori(bb.end.y), floori(bb.end.z + MARGIN))
			var hit := false
			for x in range(lo.x, hi.x + 1):
				for y in range(maxi(lo.y, top), hi.y + 1):
					for z in range(lo.z, hi.z + 1): if _solid(x, y, z): hit = true
			if hit and _hits.size() < 6: _hits.append("%s %s at %s" % [id, p.def_id, p.global_position.snapped(Vector3(0.1, 0.1, 0.1))])
			var cx: float = p.global_position.x; var cz: float = p.global_position.z
			var in_x := cx >= float(c.x0) - 0.3 and cx <= float(c.x1) + 1.3
			var in_z := cz >= float(c.z0) - 0.3 and cz <= float(c.z1) + 1.3
			if plinth and not (in_x and in_z) and _out.size() < 6: _out.append("%s %s left its stand at %s" % [id, p.def_id, p.global_position.snapped(Vector3(0.1, 0.1, 0.1))])
			if not plinth and not (cx >= float(c.cx) - 4.5 and cx <= float(c.cx) + 4.5 and cz <= float(c.z1) + 1.5) and _out.size() < 6: _out.append("%s %s left its lane at %s" % [id, p.def_id, p.global_position.snapped(Vector3(0.1, 0.1, 0.1))])
		await get_tree().create_timer(0.05).timeout

func _machine(id: String) -> void:
	var index := ZooMachines.IDS.find(id)
	var plot: Dictionary = zoo.plots[id]
	# start it fresh: the red button's work, without the button, then let it settle
	zoo.reset(id)
	var resets_before := zoo.resets
	var pids: Array = plot.pids.duplicate()
	var origin: Vector3 = plot.origin
	var top := int(floorf(origin.y))
	var tags := ZooCheck.tags_of(id, pids)
	_hits.clear(); _out.clear()
	_watching = true
	_watch(id, pids, index, top)
	var r: Dictionary = await ZooCheck.run_placed(w, id, origin, me, {"pids": tags, "all": []})   # all: [] so that the machine stays standing
	_watching = false
	T.ok(r.ok, "%s: does its thing (%d steps)%s" % [id, r.steps, "" if r.ok else ": " + "; ".join(r.fails)])
	T.ok(_hits.is_empty(), "%s: touches no wall %s" % [id, _hits])
	T.ok(_out.is_empty(), "%s: stays over its stand or in its lane %s" % [id, _out])
	# the red button puts it back as it was
	var btn: Gadget = w.logic.gadgets[plot.reset]
	var old := pids.duplicate()
	w.logic.press(btn, 0.3)
	await get_tree().create_timer(0.25).timeout
	var new_pids: Array = plot.pids
	var bp := ZooMachines.blueprint(id)
	var back := 0; var gone := 0; var chips_ok := true
	var tol := 0.25
	for k in new_pids.size():
		var p := w.props.get_prop(new_pids[k])
		if p == null: continue
		var e: Dictionary = bp.props[k]
		var want: Vector3 = origin + Blueprint.to_v3(e.x.slice(0, 3))
		if p.global_position.distance_to(want) <= tol: back += 1
	for pid: int in old: if w.props.get_prop(pid) == null: gone += 1
	await get_tree().create_timer(0.8).timeout        # the chips start a moment after the paste
	for pid: int in new_pids:
		var g2: Gadget = w.logic.gadgets.get(pid)
		if g2 != null and g2.kind == "chip" and g2.state != Gadget.S_RUN: chips_ok = false
	T.ok(zoo.resets == resets_before + 1 and new_pids.size() == old.size() and back == new_pids.size() and gone == old.size() and chips_ok,
		"%s: the red button put it back (%d of %d parts at home, %d of %d old parts gone, chips run %s)" % [id, back, new_pids.size(), gone, old.size(), chips_ok])
	# the Blueprint tool copies it, and it can be taken apart
	var cap := Blueprint.capture(w, new_pids, Blueprint.NO_BOX[0], Blueprint.NO_BOX[1], 0)
	T.ok(cap.ok and _sig(cap.bp) == _sig(bp), "%s: the Blueprint tool copies it: %s%s" % [id, Blueprint.summary(cap.bp) if cap.ok else cap.get("text"), "" if cap.ok and _sig(cap.bp) == _sig(bp) else "  wanted " + _sig(bp).left(160) + "  got " + _sig(cap.bp).left(160)])
	for pid: int in new_pids: w.props.remove(pid)
	await get_tree().process_frame
	var left := 0
	for pid: int in new_pids: if w.props.get_prop(pid) != null: left += 1
	T.ok(left == 0, "%s: taken apart (%d parts left)" % [id, left])
	zoo.reset(id)                                  # and put back for the next
	await get_tree().create_timer(0.2).timeout

# ---- the rover on the real map ----------------------------------------------------------------------------------
## The rover stands on its stand until the switch is flipped, then roams its lane box for 100 s: it turns at least a quarter of a turn in all, never lies still for 12 s away from its stand,
## stays in the lane box, and is not put back by the zoo (it never jammed).
func _rover_roam() -> void:
	var id := "rover_avoider"
	zoo.reset(id)
	await get_tree().create_timer(2.0).timeout
	var plot: Dictionary = zoo.plots[id]
	var tags := ZooCheck.tags_of(id, plot.pids)
	var body := w.props.get_prop(tags.body)
	var o: Vector3 = plot.origin
	var c := ZooWorld.plot_cells(ZooMachines.IDS.find(id))
	T.ok(body != null and body.global_position.distance_to(o + Vector3(0, body.global_position.y - o.y, 0)) < 0.5, "rover: stands on its stand before the switch is flipped (%.2f m from its place)" % (body.global_position.distance_to(o + Vector3(0, body.global_position.y - o.y, 0)) if body else -1.0))
	var tog := w.props.get_prop(tags.toggle)
	me.position = Vector3(tog.global_position.x, o.y + 0.05, tog.global_position.z + 1.2)
	T.ok(w.logic.on_use(me, {"kind": "prop", "ref": tags.toggle}), "rover: the switch takes E")
	var returns0 := int(zoo.returned.get(id, 0))
	var yaw0 := body.global_rotation.y
	var turned := 0.0; var yaw := yaw0
	var anchor := body.global_position; var still := 0.0; var max_still := 0.0; var out_of_box := 0
	var t := 0.0
	while t < 100.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
		var cur := w.props.get_prop(tags.body)
		if cur == null: break
		turned += absf(wrapf(cur.global_rotation.y - yaw, -PI, PI)); yaw = cur.global_rotation.y
		if cur.global_position.distance_to(anchor) > 0.5: anchor = cur.global_position; still = 0.0
		else: still += 0.25
		if Vector2(anchor.x - o.x, anchor.z - o.z).length() > 3.0: max_still = maxf(max_still, still)
		if absf(cur.global_position.x - float(c.cx) - 0.5) > 5.2 or cur.global_position.z < float(c.wz) + 1.0: out_of_box += 1
		if int(t * 4.0) % 20 == 0: print("[rover] t=%.0f at %s yaw %.0f still %.1f returned %d" % [t, (cur.global_position - o).snapped(Vector3(0.1, 0.1, 0.1)), rad_to_deg(yaw), still, int(zoo.returned.get(id, 0)) - returns0])
	T.ok(turned >= PI * 0.5, "rover: turns away from the walls (%.0f degrees turned in %.0f s)" % [rad_to_deg(turned), t])
	T.ok(max_still < 12.0, "rover: never lies still for 12 s away from its stand (longest %.1f s)" % max_still)
	T.ok(out_of_box == 0, "rover: stays in its lane, between the walls beside it (%d samples outside)" % out_of_box)
	T.ok(int(zoo.returned.get(id, 0)) == returns0, "rover: not put back by the zoo (never jammed)")
	zoo.reset(id)
	await get_tree().create_timer(0.2).timeout
