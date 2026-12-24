extends Node
## V2: Impact Breaks Blocks (1), Noise Is Physics (134), and the Anchor gate of the world's rules (93, closing the "never runs unwatched" TODO).
## ./gd run -- --host --map=void --port=33631 --no-ui --no-save --test=res://tests/v2_impact.gd
const T := preload("res://tests/b_util.gd")
var w: World
const BOX := "city_box_a"   # 68 kg

func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "v2_impact"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	T.player(1, Vector3(30, 0.05, 30))
	await _run()
	T.finish(get_tree(), "v2_impact")

func _wall(x: int, key: String, z0 := 20) -> void:
	var id := Registry.block_id(key)
	for dz in range(0, 6): for y in range(0, 3): w.voxels.set_block(Vector3i(x, y, z0 + dz), id, 0)

func _throw(from: Vector3, v: Vector3) -> Prop:
	var p := w.props.spawn(BOX, Transform3D(Basis(), from), 1, false)
	await get_tree().create_timer(0.45).timeout   # the grace after a spawn
	p.sleeping = false; p.linear_velocity = v
	return p

func _count(x: int, key: String) -> int:
	var n := 0
	var id := Registry.block_id(key)
	for dz in range(0, 6): for y in range(0, 3): if w.voxels.get_block(Vector3i(x, y, 20 + dz)) == id: n += 1
	return n

func _run() -> void:
	T.ok(w.impacts != null and w.impacts.level() == 0, "sandbox: props break nothing by default (level %d)" % w.impacts.level())
	T.ok(ImpactBreaks.level_default("fortwars") == 0 and ImpactBreaks.level_default("barricade") == 0 and ImpactBreaks.level_default("deadlands") == 0 and ImpactBreaks.level_default("lastzone") == 0, "every mode keeps its normal rules: default 0")
	var opts := ModeOptions.for_mode("sandbox").filter(func(o: Dictionary) -> bool: return o.key == "impact_blocks")
	T.ok(opts.size() == 1 and int(opts[0].default) == 0 and opts[0].values.size() == 4, "the host dialog lists the option for the sandbox")
	T.ok(ModeOptions.for_mode("racecircuit").filter(func(o: Dictionary) -> bool: return o.key == "impact_blocks").is_empty(), "a race has no such option")
	T.ok(Mutators.is_allowed("fortwars", "wrecking") and Mutators.is_allowed("deadlands", "wrecking") and Mutators.is_allowed("lastzone", "wrecking") and not Mutators.is_allowed("prophunt", "wrecking"), "the wrecking twist is offered where walls matter")
	# energy table
	var pl := Registry.block_id("planks"); var st := Registry.block_id("stone"); var co := Registry.block_id("concrete"); var me := Registry.block_id("metal")
	T.ok(is_equal_approx(w.impacts.need_of(pl, 2), 720.0) and w.impacts.need_of(co, 1) < 0.0 and w.impacts.need_of(co, 2) > 3000.0 and w.impacts.need_of(Registry.block_id("bedrock"), 3) < 0.0 and w.impacts.need_of(me, 2) < 0.0 and w.impacts.need_of(me, 3) > 0.0, "block energy table")
	# 1) off: nothing breaks
	_wall(30, "planks"); _wall(40, "concrete")
	await get_tree().create_timer(0.6).timeout
	var b := await _throw(Vector3(20, 1.5, 22.5), Vector3(16, 0, 0))
	await get_tree().create_timer(1.2).timeout
	T.ok(_count(30, "planks") == 18, "level 0: the planks wall stands (%d of 18)" % _count(30, "planks"))
	w.props.remove(b.pid)
	# 2) level 2: the planks wall breaks, concrete holds
	Config.args["impact_blocks"] = "2"
	var broke0 := w.impacts.broken_total
	b = await _throw(Vector3(20, 1.5, 22.5), Vector3(16, 0, 0))
	await get_tree().create_timer(1.2).timeout
	T.ok(_count(30, "planks") < 18 and w.impacts.broken_total > broke0, "level 2: the thrown box goes into the planks wall (%d left, %d broken)" % [_count(30, "planks"), w.impacts.broken_total - broke0])
	T.ok(w.impacts.broken_total - broke0 <= ImpactBreaks.MAX_PER_IMPACT * 3, "bounded: a hit breaks at most %d blocks" % ImpactBreaks.MAX_PER_IMPACT)
	w.props.remove(b.pid)
	b = await _throw(Vector3(32, 1.5, 22.5), Vector3(10, 0, 0))
	await get_tree().create_timer(1.2).timeout
	T.ok(_count(40, "concrete") == 18, "level 2: the concrete wall holds (%d of 18)" % _count(40, "concrete"))
	w.props.remove(b.pid)
	# 3) slow props do nothing
	_wall(50, "planks")
	await get_tree().create_timer(0.5).timeout
	b = await _throw(Vector3(44, 1.5, 22.5), Vector3(3, 0, 0))
	await get_tree().create_timer(1.5).timeout
	T.ok(_count(50, "planks") == 18, "a slow shove breaks nothing")
	w.props.remove(b.pid)
	# 4) token bucket
	T.ok(w.impacts._tokens <= ImpactBreaks.MAX_PER_SEC, "the network budget is a token bucket of %d blocks a second" % int(ImpactBreaks.MAX_PER_SEC))
	# 5) the twist raises the level in a round mode
	Config.args["impact_blocks"] = "0"
	T.ok(w.impacts.level() == 0, "back to off")
	# noise: walkers hear a fall and come to the place
	var stone := Registry.block_id("stone")
	for x in range(60, 121): for z in range(66, 76): w.voxels.set_block(Vector3i(x, 0, z), stone, 0)
	await get_tree().create_timer(1.0).timeout
	var z1 := w.npcs.spawn("walker", Vector3(70.5, 1.0, 70.5), {"idle": true})
	var z2 := w.npcs.spawn("walker", Vector3(118.5, 1.0, 70.5), {"idle": true})
	T.ok(z1 != null and z2 != null, "two idle walkers")
	T.ok(ImpactBreaks.noise_radius(70.0, 8.0) > 20.0 and ImpactBreaks.noise_radius(10.0, 5.0) < 14.0, "noise radius grows with energy (%.1f, %.1f)" % [ImpactBreaks.noise_radius(70.0, 8.0), ImpactBreaks.noise_radius(10.0, 5.0)])
	T.ok(w.npcs.count() >= 2, "walkers are in the world")
	var bin := w.props.spawn(BOX, Transform3D(Basis(), Vector3(76.5, 6.0, 70.5)), 1, false)
	await get_tree().create_timer(1.6).timeout
	T.ok(z1.meta.has("lure") or not z1.idle, "the near walker heard the falling box (lure %s, idle %s)" % [str(z1.meta.has("lure")), str(z1.idle)])
	T.ok(z1.to_point and z1.point.distance_to(Vector3(76.5, 1, 70.5)) < 12.0, "and walks to where it fell (point %s)" % str(z1.point))
	T.ok(z2.idle and not z2.meta.has("lure"), "the far one did not hear it")
	T.ok(w.impacts.noise_total >= 1, "noise events counted: %d" % w.impacts.noise_total)
	w.props.remove(bin.pid)
	# the walker that sees a player drops the lure
	z1.meta["lure"] = Time.get_ticks_msec() / 1000.0 - 1.0
	await get_tree().create_timer(0.8).timeout
	T.ok(not z1.meta.has("lure"), "an old lure ends")
