extends Node
## TESTER probe (T_spawns): physics overlap checks of every spawn, spot, zone and pickup of one map+mode on a listen server.
## ./gd run -- --host --map=town --mode=traitor --no-save --port=28001 --test=res://tests/t_spawns.gd
## Prints "[T] ..." lines; "[T] BAD" marks a problem. JSON of the positions is written to res://../t_spawns_<map>_<mode>.json
const R := 0.35
const H := 1.8
const EYE := 1.62
var w: World
var ss: PhysicsDirectSpaceState3D
var map_id := ""
var mode_id := ""
var cap := CapsuleShape3D.new()
var bad := 0
var escape_q: Array = []
var out := {"map": "", "mode": "", "items": []}

func _ready() -> void:
	map_id = str(Config.args.get("map", "meadow")); mode_id = str(Config.args.get("mode", "sandbox"))
	cap.radius = R; cap.height = H
	get_tree().create_timer(100.0).timeout.connect(func() -> void: print("[T] TIMEOUT"); get_tree().quit(2))
	_run()

func _until(cond: Callable, seconds := 30.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().create_timer(0.1).timeout
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _kind_of(c: Object) -> String:
	if c == null: return "none"
	var n := c as Node
	var k := String(n.get_meta("kind", "?"))
	if k == "prop":
		var pr := w.props.get_prop(int(n.get_meta("ref", 0)))
		return "prop:" + (pr.def_id if pr != null else str(n.get_meta("ref", 0)))
	if k == "decor":
		return "decor@%d,%d" % [roundi((n as Node3D).global_position.x), roundi((n as Node3D).global_position.z)]
	return k

func _ray(a: Vector3, b: Vector3, mask := Layers.WORLD | Layers.PROPS) -> Dictionary:
	return ss.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, mask))

func _bkey(c: Vector3i) -> String:
	var id := w.voxels.get_block(c)
	return "air" if id == 0 else String(Registry.block(id).key)

## Probes one standing position. kind = label of the point. Returns the record.
func probe(label: String, pos: Vector3, yaw: float, check_view := true) -> Dictionary:
	var rec := {"label": label, "pos": pos, "yaw": yaw, "issues": []}
	var iss: Array = rec.issues
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap; q.collision_mask = Layers.WORLD | Layers.PROPS
	q.transform = Transform3D(Basis(), pos + Vector3(0, H * 0.5 + 0.03, 0))
	var hits := ss.intersect_shape(q, 12)
	var names: Array = []
	for h: Dictionary in hits: names.append(_kind_of(h.collider))
	rec["overlap"] = names
	var depth := 0.0
	if not hits.is_empty():
		var cp := ss.collide_shape(q, 32)
		for i in range(0, cp.size() - 1, 2): depth = maxf(depth, (cp[i] as Vector3).distance_to(cp[i + 1]))
		rec["depth"] = depth
		iss.append("capsule overlaps %s (penetration %.2f m)" % [",".join(names), depth])
	# voxel cells inside the body (the server rejects a state with a solid cell at +0.3/+0.9/+1.5)
	for y: float in [0.3, 0.9, 1.5]:
		var c := Vector3i(floori(pos.x), floori(pos.y + y), floori(pos.z))
		if w.voxels.is_solid(c): iss.append("solid cell %s (%s) at +%.1f" % [c, _bkey(c), y])
	# floor
	var fl := _ray(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 6.0)
	if fl.is_empty(): iss.append("no floor within 6 m")
	else:
		var d: float = pos.y - fl.position.y
		rec["floor_gap"] = d
		rec["floor_kind"] = _kind_of(fl.collider)
		if d > 0.35: iss.append("hovers %.2f m above %s" % [d, rec.floor_kind])
		if d < -0.35: iss.append("below floor by %.2f" % -d)
	var fy: float = pos.y if fl.is_empty() else float(fl.position.y)
	rec["under"] = _bkey(Vector3i(floori(pos.x), floori(fy - 0.05), floori(pos.z)))
	var surf := w.map.surface_y(pos.x, pos.z)
	rec["above_surface"] = pos.y - surf
	if pos.y - surf > 1.6 and map_id != "stackpads": iss.append("elevated %.1f m above map surface (standing on %s)" % [pos.y - surf, rec.under])
	if String(rec.under) in ["leaves", "log"]: iss.append("standing on a tree (%s)" % rec.under)
	# headroom
	var up := _ray(pos + Vector3.UP * H, pos + Vector3.UP * (H + 3.0))
	rec["headroom"] = 3.0 if up.is_empty() else up.position.y - (pos.y + H)
	if not up.is_empty() and rec.headroom < 0.2: iss.append("ceiling %.2f m over the head" % rec.headroom)
	# can walk out? cast the body 4 m in 16 directions at step height and at jump height
	var open_step := 0; var open_jump := 0
	for lift: float in [0.55, 1.25]:
		for i in 16:
			var dir := Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * 3.0
			var mq := PhysicsShapeQueryParameters3D.new()
			mq.shape = cap; mq.collision_mask = Layers.WORLD | Layers.PROPS
			mq.transform = Transform3D(Basis(), pos + Vector3(0, H * 0.5 + lift, 0)); mq.motion = dir
			var r := ss.cast_motion(mq)
			if r.size() >= 2 and r[0] >= 0.99:
				if lift < 1.0: open_step += 1
				else: open_jump += 1
	rec["open_step"] = open_step; rec["open_jump"] = open_jump
	if open_step == 0 and hits.is_empty(): iss.append("walled in: no free direction at step height (%d at jump height)" % open_jump)
	elif open_step <= 3 and hits.is_empty(): iss.append("nearly walled in: %d/16 directions free" % open_step)
	# view
	if check_view:
		var f := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		var eye := pos + Vector3.UP * EYE
		var dists: Array = []
		for da: float in [0.0, -0.5, 0.5]:
			var dd := Basis(Vector3.UP, da) * f
			var h := _ray(eye, eye + dd * 40.0)
			dists.append(40.0 if h.is_empty() else eye.distance_to(h.position))
		var hf := _ray(eye, eye + f * 40.0)
		rec["view_dist"] = dists[0]; rec["view_min3"] = minf(dists[0], minf(dists[1], dists[2]))
		rec["view_kind"] = "sky" if hf.is_empty() else _kind_of(hf.collider)
		if dists[0] < 3.0: iss.append("faces %s at %.1f m" % [rec.view_kind, dists[0]])
	rec["board"] = _board_info(pos, yaw) if check_view else {}   # hide spots may sit under the (decorative, collision-free) board
	if (rec.board as Dictionary).get("inside", false): iss.append("inside the record board box")
	elif (rec.board as Dictionary).get("view_hit", 99.0) < 4.0: iss.append("record board fills the view at %.1f m" % rec.board.view_hit)
	if not iss.is_empty(): bad += 1
	if rec.get("depth", 0.0) > 0.05 and Config.args.has("escape") and escape_q.size() < 7: escape_q.append([label, pos, yaw])
	out.items.append(_ser(rec))
	print("[T] ", "BAD  " if not iss.is_empty() else "ok   ", label, " ", pos.snapped(Vector3.ONE * 0.01), " under=", rec.under, " floor=", snappedf(rec.get("floor_gap", -1.0), 0.01), " view=", snappedf(rec.get("view_dist", -1.0), 0.1), " ", rec.get("view_kind", ""), " free=", open_step, "/", open_jump, "  ", "; ".join(iss))
	return rec

func _ser(rec: Dictionary) -> Dictionary:
	var d := {}
	for k: String in rec:
		var v: Variant = rec[k]
		d[k] = str(v) if v is Vector3 else v
	return d

func _board_info(pos: Vector3, yaw: float) -> Dictionary:
	var b: Node3D = w.decor.get_node_or_null("RecordBoard")
	if b == null or not b.visible: return {}
	var inv := b.global_transform.affine_inverse()
	var box := AABB(Vector3(-2.3, 0.0, -0.3), Vector3(4.6, 3.7, 0.5))
	var info := {"board": b.global_position, "dist": b.global_position.distance_to(pos)}
	var lp := inv * (pos + Vector3.UP * 0.9)
	var grown := box.grow(R)
	info["inside"] = grown.has_point(lp) and absf(lp.y - 0.9) < 99.0 and (inv * pos).y > -0.5 and (inv * pos).y < 3.7 and AABB(Vector3(-2.3 - R, -2.0, -0.3 - R), Vector3(4.6 + 2 * R, 8.0, 0.5 + 2 * R)).has_point(inv * pos)
	var eye := pos + Vector3.UP * EYE
	var dir := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var le := inv * eye; var ld := inv.basis * dir
	var hit: Variant = box.intersects_ray(le, ld)
	if hit != null: info["view_hit"] = le.distance_to(hit)
	return info

func _run() -> void:
	await _until(func() -> bool: return Game.world != null and Game.world.mode != null and Game.players.has(1) and Game.players[1].alive, 40.0)
	w = Game.world
	out["map"] = map_id; out["mode"] = mode_id
	await get_tree().create_timer(5.5).timeout     # props settle, the record board finds its place
	ss = w.get_world_3d().direct_space_state
	var m := w.map
	var mode: RoundMode = w.mode as RoundMode
	print("[T] ==== map=", map_id, " mode=", mode_id, " players=", Game.players.size())
	var b: Node3D = w.decor.get_node_or_null("RecordBoard")
	print("[T] board at ", b.global_position if b != null else "none", " yaw ", snappedf(b.rotation.y, 0.01) if b != null else 0.0)
	# 1. the map's own spawn lists
	for t in 3:
		var lst := m.spawns(t)
		for i in lst.size():
			var xf: Transform3D = lst[i]
			var f := xf.basis * Vector3.FORWARD
			probe("spawn t%d #%d" % [t, i], xf.origin, atan2(-f.x, -f.z))
	# 2. what the mode really picks (all teams, many draws), and what spawn() does with it
	var me: PlayerInfo = Game.players[1]
	var seen := {}
	var team0 := me.team
	for t in 3:
		me.team = t
		for _i in 120:
			var xf := w.mode.pick_spawn(me)
			var key := str(xf.origin.snapped(Vector3.ONE * 0.05))
			if seen.has(key): continue
			seen[key] = true
			var f := xf.basis * Vector3.FORWARD
			probe("pick t%d" % t, xf.origin, atan2(-f.x, -f.z))
	me.team = team0
	print("[T] pick_spawn distinct positions: ", seen.size())
	# 3. spots used by the party modes
	var spots = w.mode.get("spots")
	if spots is Array and not (spots as Array).is_empty():
		for i in (spots as Array).size():
			var s: Vector3 = spots[i]
			probe("spot #%d (%s)" % [i, "zone" if mode_id == "koth" else "teleport"], s + Vector3.UP * 0.1, 0.0, false)
			if mode_id == "koth": _zone_disc(i, s)
			if mode_id == "traitor":
				_item("loot", PUtil.free_item_pos(w, s + Vector3.UP * 0.6))
				_item("ammo", PUtil.free_item_pos(w, s + Vector3(1.0, 0.6, 0.5)))
	# 4. points
	for tag in ["pickups", "vehicles", "drone_spawns"]:
		if tag == "vehicles" and map_id != "wasteland": continue   # only Deadlands and Last Zone use vehicle points
		var pts := m.points(tag)
		for i in pts.size():
			var p: Vector3 = pts[i]
			if tag == "pickups": _pickup(i, p)
			else: _item(tag + " #%d" % i, p, 0.6 if tag == "vehicles" else 0.5, tag != "drone_spawns")
	# 5. real respawn cycles
	if mode != null and w.mode.respawn_delay(me) >= 0.0:
		for k in 4:
			w.players.kill(me, null, "test")
			await _until(func() -> bool: return me.alive, 12.0)
			await get_tree().create_timer(0.3).timeout
			var f := Basis(Vector3.UP, me.yaw) * Vector3.FORWARD
			probe("respawn #%d (live)" % k, me.position, atan2(-f.x, -f.z) * 0.0 + me.yaw)
	# 5b. statistics of the run-time spot picker (random, so sample it many times)
	if spots is Array and not (spots as Array).is_empty(): _spot_stats()
	# 5c. can a real player walk out of a point whose body overlaps geometry
	for e: Array in escape_q: await _escape(e[0], e[1], e[2])
	if mode_id in ["gungame", "koth"]: _far_pick_stats()
	# 6. round start stacking: eight fake players spawn in sequence
	if mode_id in ["gungame", "koth"] or not (mode_id in ["traitor", "hideseek"]): _stack_test(mode)
	if Config.args.has("json"):
		var fa := FileAccess.open("res://../scratch/t_spawns_%s_%s.json" % [map_id, mode_id], FileAccess.WRITE)
		if fa != null: fa.store_string(JSON.stringify(out, "\t")); fa.close()
	print("[T] SUMMARY map=", map_id, " mode=", mode_id, " probed=", out.items.size(), " bad=", bad)
	get_tree().quit(0)

func _item(label: String, p: Vector3, radius := 0.35, need_floor := true) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new(); s.radius = radius
	q.shape = s; q.collision_mask = Layers.WORLD | Layers.PROPS; q.transform = Transform3D(Basis(), p)
	var hits := ss.intersect_shape(q, 6)
	var names: Array = []
	for h: Dictionary in hits: names.append(_kind_of(h.collider))
	var cell := Vector3i(p.floor())
	var inblock := w.voxels.is_solid(cell)
	var fl := _ray(p, p + Vector3.DOWN * 8.0)
	var gap: float = -1.0 if fl.is_empty() else p.y - float(fl.position.y)
	var issue := ""
	if not hits.is_empty() or inblock: issue = "inside " + ",".join(names) + (" block " + _bkey(cell) if inblock else "")
	elif gap > 3.0 and need_floor: issue = "floats %.1f m above the floor" % gap
	elif gap < 0.0 and need_floor: issue = "no floor"
	if issue != "": bad += 1
	out.items.append({"label": label, "pos": str(p), "issue": issue})
	print("[T] ", "BAD  " if issue != "" else "ok   ", label, " ", p.snapped(Vector3.ONE * 0.01), " gap=", snappedf(gap, 0.01), " ", issue)

func _pickup(i: int, p: Vector3) -> void:
	_item("pickup #%d" % i, p)
	# can a player stand next to it: the body at the pickup's column, feet 0.5 lower
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap; q.collision_mask = Layers.WORLD | Layers.PROPS
	q.transform = Transform3D(Basis(), p + Vector3(0, -0.5 + H * 0.5 + 0.03, 0))
	var hits := ss.intersect_shape(q, 6)
	if not hits.is_empty():
		var names: Array = []
		for h: Dictionary in hits: names.append(_kind_of(h.collider))
		bad += 1
		print("[T] BAD  pickup #", i, " ", p, " cannot be walked onto, a player body there overlaps ", ",".join(names))
		out.items.append({"label": "pickup #%d walk" % i, "pos": str(p), "issue": "unreachable " + ",".join(names)})

func _zone_disc(i: int, c: Vector3) -> void:
	var blocked := 0; var lo := 999.0; var hi := -999.0; var n := 0
	var kinds := {}
	for k in 17:
		var off := Vector3.ZERO if k == 0 else Vector3(cos((k - 1) * TAU / 16.0), 0, sin((k - 1) * TAU / 16.0)) * (3.0 if k % 2 == 0 else 5.5)
		var p := c + off
		var fl := _ray(p + Vector3.UP * 6.0, p + Vector3.DOWN * 10.0)
		if fl.is_empty(): continue
		n += 1
		lo = minf(lo, fl.position.y); hi = maxf(hi, fl.position.y)
		kinds[_bkey(Vector3i(floori(p.x), floori(fl.position.y - 0.1), floori(p.z)))] = true
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap; q.collision_mask = Layers.WORLD | Layers.PROPS
		q.transform = Transform3D(Basis(), Vector3(p.x, fl.position.y + 0.03 + H * 0.5, p.z))
		if not ss.intersect_shape(q, 1).is_empty(): blocked += 1
	var issue := ""
	if hi - lo > 2.5: issue += "uneven %.1f m; " % (hi - lo)
	if blocked > 3: issue += "%d of 17 sample spots inside geometry; " % blocked
	if c.y - w.map.surface_y(c.x, c.z) > 1.6: issue += "zone centre %.1f m above the map surface; " % (c.y - w.map.surface_y(c.x, c.z))
	if issue != "": bad += 1
	print("[T] ", "BAD  " if issue != "" else "ok   ", "hill zone #", i, " ", c.snapped(Vector3.ONE * 0.01), " floors ", snappedf(lo, 0.1), "..", snappedf(hi, 0.1), " blocked ", blocked, " ground ", ",".join(kinds.keys()), " ", issue)
	out.items.append({"label": "zone #%d" % i, "pos": str(c), "issue": issue})

func _stack_test(mode: RoundMode) -> void:
	var worst := 0; var total := 0
	var runs := 40
	for _r in runs:
		var fakes: Array[PlayerInfo] = []
		for i in 6:
			var p := PlayerInfo.new(); p.id = 5000 + i; p.alive = true; p.team = 1 + i % 2 if mode_id == "koth" else 0
			p.position = Vector3(-50, 0, -50)
			fakes.append(p); Game.players[p.id] = p   # registered, as real players are
		var placed: Array[PlayerInfo] = []
		for p: PlayerInfo in fakes:
			var xf: Transform3D
			match mode_id:
				"gungame": xf = PUtil.spawn_away(w, p, fakes)
				"koth":
					var foes := fakes.filter(func(o: PlayerInfo) -> bool: return o.team != p.team)
					xf = PUtil.spawn_away(w, p, foes, [[(w.mode.get("zone") as Vector3), 12.0]], p.team)
				_:
					xf = w.mode.pick_spawn(p)
			p.position = xf.origin; p.alive = true
			placed.append(p)
		for p: PlayerInfo in fakes: Game.players.erase(p.id)
		var stacked := 0
		for i in 6: for j in range(i + 1, 6):
			if placed[i].position.distance_to(placed[j].position) < 0.9: stacked += 1
		worst = maxi(worst, stacked); total += stacked
	print("[T] stack test (6 players spawning in a row, ", runs, " rounds, ", mode_id, "): rounds' worst pair count ", worst, ", average ", snappedf(total / float(runs), 0.01))
	if worst > 0: bad += 1; print("[T] BAD  players stacked on the same spot at a round start: worst round ", worst, " pairs")
	out["stack_worst"] = worst; out["stack_avg"] = total / float(runs)

func _spot_stats() -> void:
	var params := {"koth": [8, 6.0, 22.0], "hideseek": [16, 2.0, 12.0], "traitor": [18, 2.0, 7.0]}
	if not params.has(mode_id): return
	var a: Array = params[mode_id]
	var n := 0; var overlap := 0; var deep := 0; var roof := 0; var tree := 0; var uneven := 0; var runs := 60
	var by_decor := {}; var by_under := {}
	var t0 := Time.get_ticks_msec()
	for _r in runs:
		for s: Vector3 in PUtil.flat_spots(w, a[0], a[1], a[2]):
			n += 1
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = cap; q.collision_mask = Layers.WORLD | Layers.PROPS
			q.transform = Transform3D(Basis(), s + Vector3(0, H * 0.5 + 0.13, 0))
			var hits := ss.intersect_shape(q, 4)
			if not hits.is_empty():
				overlap += 1
				var cp := ss.collide_shape(q, 16); var depth := 0.0
				for i in range(0, cp.size() - 1, 2): depth = maxf(depth, (cp[i] as Vector3).distance_to(cp[i + 1]))
				if depth > 0.3: deep += 1
				by_decor[_kind_of(hits[0].collider)] = int(by_decor.get(_kind_of(hits[0].collider), 0)) + 1
			var fl := _ray(s + Vector3.UP * 0.5, s + Vector3.DOWN * 3.0)
			var under := "?" if fl.is_empty() else _bkey(Vector3i(floori(s.x), floori(float(fl.position.y) - 0.05), floori(s.z)))
			if s.y - w.map.surface_y(s.x, s.z) > 1.6:
				roof += 1; by_under[under] = int(by_under.get(under, 0)) + 1
			if under in ["leaves", "log"]: tree += 1
	print("[T] SPOTSTAT ms per call ", (Time.get_ticks_msec() - t0) / runs, " ", mode_id, " on ", map_id, ": ", n, " spots drawn in ", runs, " runs: overlapping geometry ", overlap, " (", snappedf(100.0 * overlap / n, 0.1), " %), deeper than 0.3 m ", deep, " (", snappedf(100.0 * deep / n, 0.1), " %), elevated on roofs/trees ", roof, " (", snappedf(100.0 * roof / n, 0.1), " %) standing on ", by_under, ", overlapping ", by_decor)

func _escape(label: String, pos: Vector3, yaw: float) -> void:
	var me: PlayerInfo = Game.players[1]
	var lc: LocalController = w.players.local
	if lc == null: print("[T] escape test: no local controller"); return
	var best := 0.0
	for dir in 4:
		w.players.teleport(me, Transform3D(Basis(Vector3.UP, yaw), pos))
		await get_tree().create_timer(0.5).timeout
		var start := lc.global_position
		lc.bot = {"move": Vector2(0, -1), "yaw": yaw + dir * PI * 0.5, "pitch": 0.0, "sprint": false}
		await get_tree().create_timer(1.2).timeout
		lc.bot = {}
		var moved := Vector2(lc.global_position.x - start.x, lc.global_position.z - start.z).length()
		best = maxf(best, moved)
		print("[T]   escape ", label, " dir ", dir, " start ", start.snapped(Vector3.ONE * 0.01), " moved ", snappedf(moved, 0.01), " m, y ", snappedf(lc.global_position.y - start.y, 0.01))
	print("[T] ESCAPE ", label, " ", pos, ": best walk in 1.2 s = ", snappedf(best, 0.1), " m (free walking is ~6 m)", " STUCK" if best < 1.5 else "")

## With one opponent standing in the middle, how often does spawn_away put the newcomer inside geometry?
func _far_pick_stats() -> void:
	var foe := PlayerInfo.new(); foe.id = 5999; foe.alive = true; foe.position = Vector3(64, 16, 64)
	var me := PlayerInfo.new(); me.id = 5998; me.alive = true; me.team = 0
	var n := 300; var over := 0; var deep := 0; var cnt := {}
	for _i in n:
		var xf: Transform3D = PUtil.spawn_away(w, me, [foe, me], [[(w.mode.get("zone") as Vector3), 12.0]] if mode_id == "koth" else [])
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap; q.collision_mask = Layers.WORLD | Layers.PROPS
		q.transform = Transform3D(Basis(), xf.origin + Vector3(0, H * 0.5 + 0.03, 0))
		if not ss.intersect_shape(q, 1).is_empty():
			over += 1
			var cp := ss.collide_shape(q, 16); var depth := 0.0
			for i in range(0, cp.size() - 1, 2): depth = maxf(depth, (cp[i] as Vector3).distance_to(cp[i + 1]))
			if depth > 0.3: deep += 1
			cnt[str(xf.origin.snapped(Vector3.ONE * 0.1))] = int(cnt.get(str(xf.origin.snapped(Vector3.ONE * 0.1)), 0)) + 1
	print("[T] FARPICK ", mode_id, " on ", map_id, ": one foe in the middle, ", n, " spawn_away picks: inside geometry ", over, " (", snappedf(100.0 * over / n, 0.1), " %), penetration over 0.3 m ", deep, " (", snappedf(100.0 * deep / n, 0.1), " %) ", cnt)
