extends Node
## Integration (V0): the signal-block row of the Machine Zoo works, and logic blocks, wheels and control seats stand side by side there.
## ./gd run -- --host --map=machine_zoo --port=33781 --no-ui --no-save --test=res://tests/v0_zoo_blocks.gd
const T := preload("res://tests/b_util.gd")
var w: World
var zb: ZooBlocks
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "v0_zoo_blocks"))
	await get_tree().process_frame
	w = Game.world
	zb = w.get_node_or_null("ZooBlocks") as ZooBlocks
	T.ok(zb != null and zb.plots.size() == ZooBlocks.IDS.size(), "the zoo has its signal-block row")
	me = T.player(1, Vector3(60, 12.05, 60))
	await get_tree().create_timer(1.5).timeout
	await _run()
	T.finish(get_tree(), "v0_zoo_blocks")

func lit(c: Vector3i) -> bool: return LbDefs.is_on(w.voxels.get_block(c))
func settle(s := 0.6) -> void: await get_tree().create_timer(s).timeout
func use(c: Vector3i) -> void:
	me.position = Vector3(c) + Vector3(0.5, 0, 3.5)
	T.ok(w.lblocks.on_use(me, {"kind": "block", "cell": c}), "E on the block at %s" % str(c))

func _run() -> void:
	T.ok(w.get_node_or_null("Zoo") != null and (w.get_node("Zoo") as ZooWorld).plots.size() == 30, "the thirty machines are still there")
	T.ok(Registry.props.has("gadget_wheel") and Registry.props.has("gadget_controlseat") and Registry.props.has("gadget_blockport"), "wheel, control seat and block port are all props of this build")
	var c: Vector3i
	# 1) switch - wire - lamp
	var a := "lb_switch_lamp"
	T.ok(not lit(zb.cell(a, 3)), "wire plot: dark at the start")
	use(zb.cell(a, -3)); await settle()
	T.ok(lit(zb.cell(a, 3)), "wire plot: the lamp is on")
	# 2) AND
	a = "lb_and"
	use(zb.cell(a, 0, -3)); await settle()
	T.ok(not lit(zb.cell(a, 4)), "AND: one switch is not enough")
	use(zb.cell(a, 0, 3)); await settle()
	T.ok(lit(zb.cell(a, 4)), "AND: both switches light the lamp")
	# 3) NOT
	a = "lb_not"
	await settle()
	T.ok(lit(zb.cell(a, 3)), "NOT: the lamp is on while the switch is off")
	use(zb.cell(a, -4)); await settle()
	T.ok(not lit(zb.cell(a, 3)), "NOT: the switch turns the lamp off")
	# 4) delay
	a = "lb_delay"
	use(zb.cell(a, -4)); await settle(0.3)
	T.ok(not lit(zb.cell(a, 3)), "delay: the lamp has not followed yet")
	await settle(2.0)
	T.ok(lit(zb.cell(a, 3)), "delay: the lamp followed")
	# 5) blocks to gadgets
	a = "lb_to_gadgets"
	var lamp: int = zb.plots[a].tags.lamp
	T.ok(w.logic.gadgets.has(lamp) and float(w.logic.gadgets[lamp].ins.On) == 0.0, "to gadgets: the gadget lamp is off")
	use(zb.cell(a, -4)); await settle(1.0)
	T.ok(float(w.logic.gadgets[lamp].ins.On) == 1.0, "to gadgets: the switch block turns the gadget lamp on through the port")
	# 6) gadgets to blocks
	a = "lb_from_gadgets"
	var tog: int = zb.plots[a].tags.toggle
	w.logic.set_out(w.logic.gadgets[tog], "Out", 1.0); await settle(1.0)
	T.ok(lit(zb.cell(a, 2)), "from gadgets: the toggle lights the lamp block through the port")
	# reset
	var sw := zb.cell("lb_switch_lamp", -3)
	zb.reset("lb_switch_lamp"); await settle(0.8)
	T.ok(not lit(zb.cell("lb_switch_lamp", 3)) and not LbDefs.is_on(w.voxels.get_block(sw)) and LbDefs.kind(w.voxels.get_block(sw)) == LbDefs.SWITCH, "reset: the plot is as it was")
	zb.reset("lb_to_gadgets"); await settle(1.0)
	T.ok(float(w.logic.gadgets[zb.plots["lb_to_gadgets"].tags.lamp].ins.On) == 0.0, "reset: the gadget plot is rebuilt and dark")
	# a wheel and a control seat next to signal blocks: the port's gadget wires take them like any gadget
	var o := Vector3(90, 12.0, 112)
	var wheel := w.props.spawn("gadget_wheel", Transform3D(Basis(), o), 1, false)
	var seat := w.props.spawn("gadget_controlseat", Transform3D(Basis(), o + Vector3(3, 0, 0)), 1, false)
	var port := w.props.spawn("gadget_blockport", Transform3D(Basis(), o + Vector3(0, 0, 4)), 1, true)
	await settle(0.8)
	T.ok(wheel != null and seat != null and port != null, "a wheel, a control seat and a block port spawn in the zoo")
	if wheel != null and port != null:
		T.ok(w.logic.add_wire(port.pid, "Level", wheel.pid, "Drive") == "", "the port's Level drives a wheel")
