extends Node
## V2: logic blocks (moonshot 18): wire, switch, lamp, AND/OR/XOR/NOT, delay, the Block port gadget, budgets, saving, the Anchor rule.
## ./gd run -- --host --map=void --port=33635 --no-ui --no-save --test=res://tests/v2_blocks.gd
const T := preload("res://tests/b_util.gd")
var w: World
var lb: LbManager
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "v2_blocks"))
	await get_tree().process_frame
	w = Game.world; lb = w.lblocks
	T.add_floor(w)
	me = T.player(1, Vector3(30, 0.05, 30))
	await get_tree().create_timer(1.0).timeout
	await _run()
	T.finish(get_tree(), "v2_blocks")

func put(c: Vector3i, kind: int, f := 0, on := false) -> void: w.voxels.set_block(c, LbDefs.id_for(kind, f, on), 0)
func lit(c: Vector3i) -> bool: return LbDefs.is_on(w.voxels.get_block(c))
func run(n: int) -> void:
	await get_tree().create_timer(float(n) * 0.05 + 0.25).timeout   # real time: the manager steps at 20 Hz by itself, and the id of a block changes at most every 0.2 s
func use(c: Vector3i) -> void:
	me.position = Vector3(c) + Vector3(0.5, 0, 3.5)
	T.ok(lb.on_use(me, {"kind": "block", "cell": c}), "E on %s" % str(c))
func wires(from: Vector3i, to: Vector3i) -> void:
	var d := Vector3i(signi(to.x - from.x), signi(to.y - from.y), signi(to.z - from.z))
	var c := from
	while true:
		put(c, LbDefs.WIRE)
		if c == to: break
		c += d

func _run() -> void:
	T.ok(LbDefs.kind(Registry.block_id("lb_and_2")) == LbDefs.AND and LbDefs.facing(Registry.block_id("lb_and_2")) == 2, "block table: lb_and_2 is an AND gate facing south")
	T.ok(LbDefs.kind(Registry.block_id("lb_wire_on")) == LbDefs.WIRE and LbDefs.is_on(Registry.block_id("lb_wire_on")) and not LbDefs.is_on(Registry.block_id("lb_wire")), "lit variants")
	T.ok(LbDefs.turned_key("lb_not", 1) == "lb_not_1" and LbDefs.turned_key("lb_not_3", 1) == "lb_not" and LbDefs.turned_key("stone", 1) == "stone", "turning a blueprint turns the gates")
	T.ok(LbDefs.facing_of_yaw(0.0) == 0 and LbDefs.facing_of_yaw(PI / 2.0) == 3 and LbDefs.facing_of_yaw(PI) == 2 and LbDefs.facing_of_yaw(-PI / 2.0) == 1, "facing from yaw")
	var o := Vector3i(40, 2, 40)
	# 1) switch - wire - lamp
	put(o, LbDefs.SWITCH); wires(o + Vector3i(1, 0, 0), o + Vector3i(5, 0, 0)); put(o + Vector3i(6, 0, 0), LbDefs.LAMP)
	await run(5)
	T.ok(not lit(o + Vector3i(6, 0, 0)), "off: the lamp is dark")
	use(o); await run(3)
	T.ok(lit(o) and lit(o + Vector3i(6, 0, 0)) and lit(o + Vector3i(3, 0, 0)), "a switch on lights the wire line and the lamp in a few steps")
	T.ok(lb.net_count() == 1 and lb.cell_count() == 7, "one net of five wires (nets %d, cells %d)" % [lb.net_count(), lb.cell_count()])
	# cut the line
	w.voxels.set_block(o + Vector3i(3, 0, 0), 0, 0); await run(4)
	T.ok(not lit(o + Vector3i(6, 0, 0)) and not lit(o + Vector3i(4, 0, 0)) and lit(o + Vector3i(2, 0, 0)) and lb.net_count() == 2, "cutting the line darkens the far half (nets %d)" % lb.net_count())
	put(o + Vector3i(3, 0, 0), LbDefs.WIRE); await run(4)
	T.ok(lit(o + Vector3i(6, 0, 0)) and lb.net_count() == 1, "mending it lights the lamp again")
	use(o); await run(4)
	T.ok(not lit(o + Vector3i(6, 0, 0)) and not lit(o), "switch off: everything dark")
	# 2) NOT gate: switch, NOT facing east, lamp
	var n0 := Vector3i(40, 2, 44)
	put(n0, LbDefs.SWITCH); put(n0 + Vector3i(1, 0, 0), LbDefs.NOT, 1); put(n0 + Vector3i(2, 0, 0), LbDefs.LAMP)
	await run(4)
	T.ok(lit(n0 + Vector3i(2, 0, 0)), "NOT: the lamp is on while the switch is off")
	use(n0); await run(4)
	T.ok(not lit(n0 + Vector3i(2, 0, 0)), "NOT: the lamp goes out when the switch is on")
	# the gate only drives its front: a lamp behind it is not lit
	put(n0 + Vector3i(1, 0, 1), LbDefs.LAMP); await run(3)
	T.ok(not lit(n0 + Vector3i(1, 0, 1)), "a lamp at the side of a gate is not driven")
	# 3) AND gate with two switches
	var a0 := Vector3i(40, 2, 48)
	put(a0, LbDefs.SWITCH); put(a0 + Vector3i(2, 0, 0), LbDefs.SWITCH); put(a0 + Vector3i(1, 0, 0), LbDefs.AND, 0); put(a0 + Vector3i(1, 0, -1), LbDefs.LAMP)
	use(a0); await run(4)
	T.ok(not lit(a0 + Vector3i(1, 0, -1)), "AND: one switch is not enough")
	use(a0 + Vector3i(2, 0, 0)); await run(4)
	T.ok(lit(a0 + Vector3i(1, 0, -1)), "AND: both on lights the lamp in front")
	# OR and XOR on the same layout
	w.voxels.set_block(a0 + Vector3i(1, 0, 0), 0, 0); put(a0 + Vector3i(1, 0, 0), LbDefs.XOR, 0); await run(4)
	T.ok(not lit(a0 + Vector3i(1, 0, -1)), "XOR: two highs make low")
	use(a0); await run(4)
	T.ok(lit(a0 + Vector3i(1, 0, -1)), "XOR: one high makes high")
	w.voxels.set_block(a0 + Vector3i(1, 0, 0), 0, 0); put(a0 + Vector3i(1, 0, 0), LbDefs.OR, 0); await run(4)
	T.ok(lit(a0 + Vector3i(1, 0, -1)), "OR: one is enough")
	use(a0 + Vector3i(2, 0, 0)); await run(4)
	T.ok(not lit(a0 + Vector3i(1, 0, -1)), "OR: none, dark")
	# 4) delay
	var d0 := Vector3i(40, 2, 52)
	put(d0, LbDefs.SWITCH); put(d0 + Vector3i(1, 0, 0), LbDefs.DELAY, 1); put(d0 + Vector3i(2, 0, 0), LbDefs.LAMP)
	use(d0 + Vector3i(1, 0, 0))   # 0.5 -> 1 s
	await run(1); use(d0); await run(10)
	T.ok(not lit(d0 + Vector3i(2, 0, 0)), "delay 1 s: still dark after 0.5 s")
	await run(14)
	T.ok(lit(d0 + Vector3i(2, 0, 0)), "delay 1 s: lit after 1.2 s")
	use(d0); await run(8)
	T.ok(lit(d0 + Vector3i(2, 0, 0)), "delay: the fall is late too")
	await run(14)
	T.ok(not lit(d0 + Vector3i(2, 0, 0)), "delay: dark after the second")
	# 5) turning a gate with E
	var g := Vector3i(40, 2, 56)
	put(g, LbDefs.AND, 0)
	use(g)
	T.ok(LbDefs.facing(w.voxels.get_block(g)) == 1 and LbDefs.kind(w.voxels.get_block(g)) == LbDefs.AND, "E turns a gate east")
	# gate placed by hand faces the player's look
	me.yaw = PI
	put(g + Vector3i(2, 0, 0), LbDefs.OR, 0)
	w.voxels.hand_edited.emit(1, g + Vector3i(2, 0, 0), 0, LbDefs.id_for(LbDefs.OR, 0))
	T.ok(LbDefs.facing(w.voxels.get_block(g + Vector3i(2, 0, 0))) == 2, "a gate placed by hand faces where the player looks (south)")
	me.yaw = 0.0
	# 6) a long line: bounded cost, bounded flips, everything shows up in the end
	var L := Vector3i(60, 2, 60)
	put(L, LbDefs.SWITCH)
	for i in range(1, 1201): put(L + Vector3i(i % 40 if (i / 40) % 2 == 0 else 39 - i % 40, 0, 1 + i / 40) , LbDefs.WIRE)
	put(L + Vector3i(0, 0, 1), LbDefs.WIRE)   # a plate of wires 40 by 30 next to the switch
	await run(40)
	T.ok(lb.dropped == 0, "no block refused under the cap")
	var worst := 0; var worst_flips := 0
	use(L)
	var f0 := lb.flips_total
	for i in 120:
		var t0 := Time.get_ticks_usec()
		var fb := lb.flips_total
		lb.advance(1)
		worst = maxi(worst, Time.get_ticks_usec() - t0); worst_flips = maxi(worst_flips, lb.flips_total - fb)
		await get_tree().create_timer(0.02).timeout
	T.ok(worst_flips <= LbManager.FLIP_BUDGET, "at most %d ids changed in one step (%d)" % [LbManager.FLIP_BUDGET, worst_flips])
	T.ok(worst < 16000, "a step with a %d block plate costs %d us at most" % [lb.cell_count(), worst])
	var dark := 0; var all := 0
	for k: int in lb.kinds:
		if lb.kinds[k] == LbDefs.WIRE and lb.net_of.has(k) and lb.nets[lb.net_of[k]].level:
			all += 1
			if not LbDefs.is_on(w.voxels.get_block(LbManager.cell_of(k))): dark += 1
	T.ok(all > 100 and dark < all, "the big net is on (%d wires on, %d not shown yet)" % [all, dark])
	for i in 80:
		lb.advance(1); await get_tree().create_timer(0.03).timeout
	dark = 0
	for k: int in lb.kinds:
		if lb.kinds[k] == LbDefs.WIRE and lb.net_of.has(k) and lb.nets[lb.net_of[k]].level and not LbDefs.is_on(w.voxels.get_block(LbManager.cell_of(k))): dark += 1
	T.ok(dark == 0, "in the end every wire of the net shows its state (%d flips in all)" % (lb.flips_total - f0))
	use(L)
	for i in 160:
		lb.advance(1); await get_tree().create_timer(0.03).timeout
	var still := 0
	for k: int in lb.kinds: if lb.kinds[k] == LbDefs.WIRE and LbDefs.is_on(w.voxels.get_block(LbManager.cell_of(k))): still += 1
	T.ok(still == 0, "and goes dark again (%d still lit)" % still)
	# 7) an oscillator is bounded: NOT feeding itself through a wire
	var os := Vector3i(70, 2, 40)
	put(os, LbDefs.NOT, 0); put(os + Vector3i(0, 0, -1), LbDefs.WIRE); put(os + Vector3i(1, 0, -1), LbDefs.WIRE); put(os + Vector3i(1, 0, 0), LbDefs.WIRE); put(os + Vector3i(1, 0, 1), LbDefs.WIRE); put(os + Vector3i(0, 0, 1), LbDefs.WIRE)
	var fl := lb.flips_total
	var e0 := Time.get_ticks_usec()
	for i in 100: lb.advance(1); await get_tree().create_timer(0.01).timeout
	T.ok(lb.flips_total - fl < 100 * LbManager.FLIP_BUDGET, "a ring oscillator flips at most %d ids in 100 steps" % (lb.flips_total - fl))
	# 8) save and load
	lb.delay_i[LbManager.key_of(d0 + Vector3i(1, 0, 0))] = 3
	var part := lb.save_part()
	T.ok(int(part.n) == lb.cell_count() and part.delay.size() == 1, "the part saves the cell count and the delay settings")
	lb.kinds.clear(); lb.nets.clear(); lb.net_of.clear(); lb.outs.clear(); lb.faces.clear(); lb.delay_i.clear()
	lb.load_part(part)
	await run(5)
	T.ok(lb.cell_count() > 1200 and int(lb.delay_i.get(LbManager.key_of(d0 + Vector3i(1, 0, 0)), -1)) == 3, "load: the blocks are found again and the delay setting is back (%d cells)" % lb.cell_count())
	# a switch that was on when the world was saved is still on
	use(o); await run(4)
	T.ok(lit(o + Vector3i(6, 0, 0)), "the old circuit still works after a reload")
	use(o); await run(4)
	# 9) the Block port joins gadgets and blocks
	var pa := Vector3i(50, 2, 70)
	wires(pa, pa + Vector3i(4, 0, 0)); put(pa + Vector3i(5, 0, 0), LbDefs.LAMP)
	var tg := w.props.spawn("gadget_toggle", Transform3D(Basis(), Vector3(46.5, 2.0, 70.5)), 1, true)
	var port := w.props.spawn("gadget_blockport", Transform3D(Basis(), Vector3(50.5, 3.0, 70.5)), 1, true)
	await get_tree().create_timer(0.8).timeout
	T.ok(tg != null and port != null and w.logic.gadgets.has(port.pid), "a toggle and a block port stand")
	T.ok(w.logic.add_wire(tg.pid, "Out", port.pid, "Drive") == "", "a gadget wire from the toggle to the port's Drive")
	w.logic.set_out(w.logic.gadgets[tg.pid], "Out", 1.0)
	await run(6)
	T.ok(lit(pa + Vector3i(5, 0, 0)) and lit(pa + Vector3i(2, 0, 0)), "Drive on: the wire line under the port and the lamp light")
	w.logic.set_out(w.logic.gadgets[tg.pid], "Out", 0.0)
	await run(6)
	T.ok(not lit(pa + Vector3i(5, 0, 0)), "Drive off: dark")
	var pb := Vector3i(50, 2, 75)
	put(pb, LbDefs.SWITCH); wires(pb + Vector3i(1, 0, 0), pb + Vector3i(3, 0, 0))
	var port2 := w.props.spawn("gadget_blockport", Transform3D(Basis(), Vector3(54.5, 2.0, 75.5)), 1, true)
	var gl := w.props.spawn("gadget_lamp", Transform3D(Basis(), Vector3(54.5, 2.0, 78.5)), 1, true)
	await get_tree().create_timer(0.8).timeout
	T.ok(w.logic.add_wire(port2.pid, "Level", gl.pid, "On") == "", "a gadget wire from the port's Level to a lamp")
	use(pb); await run(5)
	T.ok(float(w.logic.gadgets[port2.pid].outs.Level) == 1.0 and float(w.logic.gadgets[gl.pid].ins.On) == 1.0, "a switch block on: the port's Level is 1 and the gadget lamp is on")
	use(pb); await run(5)
	T.ok(float(w.logic.gadgets[gl.pid].ins.On) == 0.0, "off again")
	# 10) the rule of the Anchor: a circuit nobody watches stands still
	var far := Vector3i(100, 2, 100)
	w.factory.watch_radius = 30.0
	me.position = Vector3(20, 0.05, 20)
	await get_tree().create_timer(0.6).timeout
	put(far, LbDefs.SWITCH); wires(far + Vector3i(1, 0, 0), far + Vector3i(3, 0, 0)); put(far + Vector3i(4, 0, 0), LbDefs.LAMP)
	w.voxels.set_block(far, LbDefs.id_for(LbDefs.SWITCH, 0, true), 0)
	await get_tree().create_timer(1.2).timeout
	T.ok(not lit(far + Vector3i(4, 0, 0)), "far from every player a circuit does not run")
	me.position = Vector3(95, 0.05, 95)
	await get_tree().create_timer(1.5).timeout
	T.ok(lit(far + Vector3i(4, 0, 0)), "when a player comes near it does")
