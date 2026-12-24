extends Node
## P3 robots: a pasted example robot drives, turns and pushes a loose prop. Listen host.
## ./gd run -- --host --map=void --port=32610 --no-ui --no-save --test=res://tests/p3_bot_drive.gd
const T := preload("res://tests/b_util.gd")
var w: World
var lm: LogicManager

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p3_bot_drive"))
	await get_tree().process_frame
	w = Game.world; lm = w.logic
	T.add_floor(w)
	T.player(1, Vector3(0, 0.05, 30))
	await _drive()
	T.finish(get_tree(), "p3_bot_drive")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _core(res: Dictionary) -> Prop:
	for pid in res.pids:
		var p: Prop = w.props.get_prop(pid)
		if p.def_id == "gadget_chip": return p
	return null

func _drive() -> void:
	var bp := RobotExamples.blueprint("rammer", 0.0, 0.0)
	T.ok(not bp.is_empty(), "the Rammer blueprint is valid")
	var info := RobotRules.inspect(bp)
	T.ok(info.ok and info.klass.id == "feather", "it passes the rules: %s %s" % [info.summary, info.problems])
	for e: Dictionary in bp.props:
		if e.has("l"): e.l.code = "--@outputs L R\nfunction on_tick(dt)\n outputs.L = 1\n outputs.R = 1\nend\n"
	var res := Blueprint.paste(w, bp, 0, Vector3(0, 0.02, 0), 0.0, false)
	T.ok(res.ok and res.pids.size() == bp.props.size(), "pasted: %s" % res.text)
	for pid in res.chips: lm.approve_chips(pid)
	var chip := _core(res)
	var g: Gadget = lm.gadgets[chip.pid]
	T.ok(g.state == Gadget.S_RUN, "the chip runs (%s)" % g.err)
	await wait(0.5)
	var z0 := chip.global_position.z
	await wait(2.0)
	var dz := chip.global_position.z - z0
	T.ok(dz < -5.0 and absf(chip.global_position.x) < 1.0, "drives straight ahead (-Z): moved %.1f m, sideways %.2f" % [dz, chip.global_position.x])
	T.ok(chip.global_basis.y.y > 0.95, "stays upright (%.2f)" % chip.global_basis.y.y)
	var yaw0 := chip.global_rotation.y
	lm.upload_code(g, "--@outputs L R\nfunction on_tick(dt)\n outputs.L = 1\n outputs.R = -1\nend\n")
	await wait(2.0)
	var turned := absf(angle_difference(yaw0, chip.global_rotation.y))
	T.ok(turned > 1.0 and chip.global_basis.y.y > 0.95, "turns on the spot (%.1f rad in 2 s, drifted %.1f m)" % [turned, chip.global_position.distance_to(Vector3(chip.global_position.x, chip.global_position.y, chip.global_position.z))])
	lm.upload_code(g, "--@outputs L R\nfunction on_tick(dt)\n outputs.L = 0\n outputs.R = 0\nend\n")
	await wait(1.5)
	T.ok(chip.linear_velocity.length() < 0.4, "stops when told to (%.2f m/s)" % chip.linear_velocity.length())
	# push a loose box
	var box := w.props.spawn("proto_barrel_a", Transform3D(Basis(), Vector3(chip.global_position.x, 0.4, chip.global_position.z - 3.0)), 1, false)
	var heading := -chip.global_basis.z
	box.global_position = chip.global_position + heading * 3.0 + Vector3(0, 0.4, 0)
	lm.upload_code(g, "--@outputs L R\nfunction on_tick(dt)\n outputs.L = 1\n outputs.R = 1\nend\n")
	var d0 := box.global_position.distance_to(chip.global_position)
	await wait(3.0)
	T.ok(box.global_position.distance_to(Vector3(chip.global_position.x, box.global_position.y, chip.global_position.z)) < 3.0 and (box.global_position - chip.global_position).dot(heading) > 0.0,
		"the wedge shoves the barrel along (%.1f m ahead, was %.1f)" % [(box.global_position - chip.global_position).dot(heading), d0])
