class_name ZooCheck
extends RefCounted
## Team V1, idea 80. Runs the steps of one zoo machine against a World (server side): pastes it, starts its chips, then does what a visitor would do and
## looks at what happens. A step is an array whose first word says what it is:
##   do:      use tag | set tag port value | keypad tag text | exhibit tag port text | player dx dz | near tag | teleport tag Vector3 | ahead tag of_tag metres | mark | wait seconds
##   expect:  in/out tag port op value | moved tag min [max] | rise tag min [max] | speed tag min [max] | spin tag min [max] | turned tag degrees | drawn tag | px tag count | viewing tag
## `moved`, `rise` and `turned` measure from the last `mark` (the start of the machine when there is none).
## run() is a coroutine: `var r: Dictionary = await ZooCheck.run(...)` gives {ok, fails: Array[String], steps: int}.
const SETTLE := 0.8

static func _wait(world: World, s: float) -> void:
	await world.get_tree().create_timer(s).timeout

## Pastes machine `id` at `origin` (the floor) and returns {ok, pids: {tag: pid}, all: Array[int], text}.
static func place(world: World, id: String, origin: Vector3) -> Dictionary:
	var bp := ZooMachines.blueprint(id)
	if bp.is_empty(): return {"ok": false, "text": "no blueprint"}
	var res := Blueprint.paste(world, bp, 0, origin, 0.0, false)
	if not res.ok: return {"ok": false, "text": res.text}
	for pid: int in res.chips: world.logic.approve_chips(pid)
	var tags := {}
	var b := ZooBuilder.new()
	ZooMachines.fill(b, id)
	for t: String in b.tags: tags[t] = res.pids[b.tags[t]]
	return {"ok": true, "pids": tags, "all": res.pids, "text": res.text}

static func remove(world: World, placed: Dictionary) -> void:
	for pid: int in placed.get("all", []): world.props.remove(pid)

static func _num(v: Variant) -> float: return float(v) if (v is float or v is int) else NAN

static func _cmp(a: Variant, op: String, b: Variant) -> bool:
	if a is String or b is String:
		return (str(a) == str(b)) if op == "==" else (str(a) != str(b))
	var x := _num(a); var y := _num(b)
	if is_nan(x) or is_nan(y): return false
	match op:
		"==": return absf(x - y) < 0.001
		"!=": return absf(x - y) >= 0.001
		">=": return x >= y - 0.0001
		"<=": return x <= y + 0.0001
		">": return x > y
		"<": return x < y
	return false

## Runs the machine `id` in `world` with `me` as the visitor. Cleans up after itself.
static func run(world: World, id: String, origin: Vector3, me: PlayerInfo) -> Dictionary:
	me.position = origin + Vector3(60.0, 0.05, 60.0)   # a visitor from an earlier machine must not stand on this one
	var placed := place(world, id, origin)
	if not placed.ok: return {"ok": false, "fails": ["paste: " + str(placed.text)], "steps": 0}
	return await run_placed(world, id, origin, me, placed)

## The tag -> prop id map of machine `id` from the props a paste of its blueprint made (in the blueprint's order).
static func tags_of(id: String, pids: Array) -> Dictionary:
	var tags := {}
	var b := ZooBuilder.new()
	ZooMachines.fill(b, id)
	for t: String in b.tags: tags[t] = pids[b.tags[t]]
	return tags

## The steps of machine `id` against a copy of it that is already standing at `origin` (`placed` as place() returns it, or {pids: tags_of(...), all: pids}).
## Removes it afterwards, like run().
static func run_placed(world: World, id: String, origin: Vector3, me: PlayerInfo, placed: Dictionary) -> Dictionary:
	var fails: Array[String] = []
	var pids: Dictionary = placed.pids
	var lm := world.logic
	await _wait(world, SETTLE)
	var base := {}
	var mark := func() -> void:
		base.clear()
		for t: String in pids:
			var p := world.props.get_prop(pids[t])
			if p != null: base[t] = [p.global_position, p.global_rotation.y]
	mark.call()
	var steps := ZooMachines.steps(id)
	var n := 0
	for st: Array in steps:
		n += 1
		var kind: String = st[0]
		var tag: String = st[1] if st.size() > 1 and st[1] is String else ""
		var pid: int = pids.get(tag, 0)
		var prop := world.props.get_prop(pid) if pid != 0 else null
		var g: Gadget = lm.gadgets.get(pid)
		if tag != "" and prop == null and kind != "wait" and kind != "mark": fails.append("step %d (%s): no prop '%s'" % [n, kind, tag]); continue
		match kind:
			"wait": await _wait(world, float(st[1]))
			"mark": mark.call()
			"use":
				me.position = Vector3(prop.global_position.x, origin.y + 0.05, prop.global_position.z + 1.2)
				if not lm.on_use(me, {"kind": "prop", "ref": pid}): fails.append("step %d: E on '%s' did nothing" % [n, tag])
			"near": me.position = Vector3(prop.global_position.x, origin.y + 0.05, prop.global_position.z + 1.2)
			"player": me.position = Vector3(origin.x + float(st[1]), origin.y + 0.1, origin.z + float(st[2]))
			"set":
				if g == null: fails.append("step %d: '%s' is no gadget" % [n, tag])
				else: lm.set_out(g, str(st[2]), st[3])
			"keypad": lm._sv_input(me.id, [pid, "Code", str(st[2])])
			"exhibit": world.logic.exhibit._sv_set(me.id, [pid, str(st[2]), str(st[3]), 0])
			"teleport":
				prop.global_position = origin + (st[2] as Vector3); prop.linear_velocity = Vector3.ZERO; prop.angular_velocity = Vector3.ZERO; prop.sleeping = false
			"ahead":
				var of := world.props.get_prop(pids[st[2]])
				var fwd := -of.global_basis.z; fwd.y = 0.0
				prop.global_position = of.global_position + fwd.normalized() * float(st[3]) + Vector3(0, 0.1, 0)
				prop.linear_velocity = Vector3.ZERO; prop.sleeping = false
			"in", "out":
				if g == null: fails.append("step %d: '%s' is no gadget" % [n, tag]); continue
				var v: Variant = (g.ins if kind == "in" else g.outs).get(str(st[2]))
				if not _cmp(v, str(st[3]), st[4]): fails.append("step %d: %s.%s %s is %s, wanted %s %s" % [n, tag, st[2], kind, v, st[3], st[4]])
			"moved":
				var d := prop.global_position.distance_to(base[tag][0])
				if d < float(st[2]) - 0.001 or (st.size() > 3 and d > float(st[3])): fails.append("step %d: %s moved %.2f m, wanted %s" % [n, tag, d, _range(st)])
			"rise":
				var r := prop.global_position.y - float(base[tag][0].y)
				if r < float(st[2]) - 0.001 or (st.size() > 3 and r > float(st[3])): fails.append("step %d: %s rose %.2f m, wanted %s" % [n, tag, r, _range(st)])
			"speed":
				var sp := prop.linear_velocity.length()
				if sp < float(st[2]) or (st.size() > 3 and sp > float(st[3])): fails.append("step %d: %s moves at %.2f m/s, wanted %s" % [n, tag, sp, _range(st)])
			"spin":
				var w := prop.angular_velocity.length()
				if w < float(st[2]) or (st.size() > 3 and w > float(st[3])): fails.append("step %d: %s spins at %.2f rad/s, wanted %s" % [n, tag, w, _range(st)])
			"turned":
				var t := absf(rad_to_deg(angle_difference(float(base[tag][1]), prop.global_rotation.y)))
				if t < float(st[2]): fails.append("step %d: %s turned %.0f degrees, wanted %s" % [n, tag, t, st[2]])
			"drawn":
				var pic := lm.arcade.picture(pid)
				if pic == null or not pic.drawn: fails.append("step %d: nothing was drawn on '%s'" % [n, tag])
			"px":
				var pic2 := lm.arcade.picture(pid)
				var c := 0
				if pic2 != null: for b: int in pic2.px: if b != 0: c += 1
				if c < int(st[2]): fails.append("step %d: only %d lit pixels on '%s', wanted %d" % [n, c, tag, st[2]])
			"viewing":
				if not (lm.exhibit._viewers.get(pid, {}) as Dictionary).has(me.id): fails.append("step %d: nobody has the panel of '%s' open" % [n, tag])
			_: fails.append("step %d: unknown step '%s'" % [n, kind])
	remove(world, placed)
	await _wait(world, 0.2)
	return {"ok": fails.is_empty(), "fails": fails, "steps": n}

static func _range(st: Array) -> String:
	return ">= %s" % st[2] if st.size() <= 3 else "%s to %s" % [st[2], st[3]]
