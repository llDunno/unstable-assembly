extends Node
## P3 robot league: garage rules, entering a machine, the knockout flow with house robots, budgets, clean-up. Listen host.
## ./gd run -- --host --map=robot_arena --mode=robots --rule-scale=0.1 --port=32611 --no-ui --no-save --test=res://tests/p3_league.gd
const T := preload("res://tests/b_util.gd")
var w: World
var mode: RobotLeague
var me: PlayerInfo
var props0 := 0

func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func(): T.ok(false, "timeout in %s phase %d" % [mode.sub if mode else "?", mode.phase if mode else -1]); T.finish(get_tree(), "p3_league"))
	await get_tree().process_frame
	w = Game.world; mode = w.mode as RobotLeague
	me = Game.players[1]
	T.ok(mode != null and mode.id == "robots", "the robot league is the mode")
	_unit()
	await _ninth()
	await _build()
	await _tournament()
	T.finish(get_tree(), "p3_league")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0 / Engine.time_scale)): await get_tree().physics_frame

func _unit() -> void:
	var r := RobotBracket.make([1, 2, 3, 4, 5], "t")
	T.ok(r.rounds.size() == 3 and r.rounds[0].size() == 4, "a bracket of five has three rounds")
	var byes := 0
	for m: Dictionary in r.rounds[0]: if m.a == -1 or m.b == -1: byes += 1
	T.ok(byes == 3, "with three byes (%d)" % byes)
	var played := 0
	while not r.is_done():
		var m := r.next_match()
		r.report(m.round, m.index, m.a)
		played += 1
	T.ok(played == 4 and r.champion() > 0, "four matches decide it, champion %d" % r.champion())
	var pools := RobotRules.pools([{"id": 1, "klass": "feather"}, {"id": 2, "klass": "heavy"}, {"id": 3, "klass": "heavy"}, {"id": 4, "klass": "middle"}])
	T.ok(pools.size() == 2 and pools[0].entries.size() == 2 and pools[1].entries.size() == 2, "a lone Feather joins the Middle pool: %d pool(s)" % pools.size())
	var bp := RobotExamples.blueprint("hunter", 64.0, 48.0)
	var info := RobotRules.inspect(bp)
	T.ok(info.ok and info.klass.id == "middle", "the Hunter is a legal Middle robot: %s %s" % [info.summary, info.problems])
	for id in RobotExamples.IDS:
		var i2 := RobotRules.inspect(RobotExamples.blueprint(id, 64.0, 48.0))
		T.ok(i2.ok, "%s passes the rules (%s)" % [id, i2.summary])
	var bad := RobotExamples.blueprint("rammer", 64.0, 48.0)
	(bad.props as Array).append({"d": "gadget_thruster", "x": [0, 1, 0, 0, 0, 0, 1], "f": 0, "t": 0})
	var i3 := RobotRules.inspect(bad)
	T.ok(not i3.ok and i3.problems.size() >= 2, "a thruster that hangs loose is refused (%s)" % [i3.problems])

const U := preload("res://tests/u_util.gd")
## More players than garages: the extra ones watch, and take a garage when one is free.
func _ninth() -> void:
	var fakes: Array[PlayerInfo] = []
	for i in 8:
		fakes.append(U.fake(w, 3101 + i, Vector3(0, 0.05, 30 + i)))
		mode.joined(fakes[-1])
	await wait(0.2)
	var with_bay := 0
	for p: PlayerInfo in Game.players.values(): if p.meta.has("bay"): with_bay += 1
	T.ok(with_bay == RobotArena.BAYS, "all %d garages are taken and nobody has two (%d)" % [RobotArena.BAYS, with_bay])
	var waiting: Array[PlayerInfo] = []
	for p: PlayerInfo in Game.players.values(): if not p.meta.has("bay"): waiting.append(p)
	T.ok(waiting.size() == 1, "the ninth player watches (%d without a garage)" % waiting.size())
	var leaver: PlayerInfo = fakes[0] if fakes[0].meta.has("bay") else fakes[1]
	var lid := leaver.id
	mode.left(leaver)
	U.drop_fake(w, lid)
	await wait(0.2)
	T.ok(waiting[0].meta.has("bay"), "when a garage is free the watcher gets it")
	for f: PlayerInfo in fakes: if Game.players.has(f.id): U.drop_fake(w, f.id)
	await wait(0.2)

func _bay_origin() -> Vector3:
	return Vector3(RobotArena.bay_x0(0) + 6.0, RobotArena.G + 0.02, RobotArena.BAY_Z0 + 5.0)

func _own(res: Dictionary) -> void:
	for pid in res.pids: w.props.give_to(w.props.get_prop(pid), 1)

func _build() -> void:
	for i in 600:
		if mode.phase == GameMode.Phase.BUILD: break
		await get_tree().physics_frame
	T.ok(mode.phase == GameMode.Phase.BUILD and int(me.meta.get("bay", -1)) == 0, "the build phase starts and the player has garage 1")
	T.ok(w.logic.arcade.canvas(mode.terms[0]).drawn, "the terminal screen of the bay shows its status")
	# a chip alone is not a robot
	var lone := w.props.spawn("gadget_chip", Transform3D(Basis(), _bay_origin() + Vector3(3, 0.2, 0)), 1, false)
	w.logic.upload_code(w.logic.gadgets[lone.pid], "--@outputs L R\n")
	var r1 := mode.submit(me)
	T.ok(not r1.ok and str(r1.problems).contains("wheel"), "a chip alone is refused for lack of a wheel: %s" % [r1.problems])
	w.props.remove(lone.pid)
	T.ok(not mode.rule_can_spawn_prop(me, "gadget_thruster", _bay_origin()), "a thruster may not be spawned in a garage")
	T.ok(mode.rule_can_spawn_prop(me, "gadget_wheel", _bay_origin() + Vector3(0, 1, 0)) and not mode.rule_can_spawn_prop(me, "gadget_wheel", Vector3(5, 20, 5)), "parts only inside the own bay")
	var bp := RobotExamples.blueprint("rammer", RobotArena.CX, RobotArena.CZ)
	var res := Blueprint.paste(w, bp, 0, _bay_origin(), 0.0, false)
	_own(res)
	var far := w.props.spawn("robot_plate_s", Transform3D(Basis(), _bay_origin() + Vector3(20, 1, 0)), 1, false)
	T.ok(res.ok, "a machine is built in the bay (%s)" % res.text)
	var r2 := mode.submit(me)
	T.ok(r2.ok and r2.entry.klass == "feather", "it is entered as a Feather robot: %s" % [r2.entry.get("summary", r2.problems)])
	w.props.remove(far.pid)
	T.ok(mode.entry_of(1).get("mass", 0.0) > 40.0, "the entry keeps the machine's weight")
	await wait(0.5)
	T.ok(mode.entries.size() == 1, "one entry so far")
	props0 = w.props.props.size()

func _tournament() -> void:
	Engine.time_scale = 3.0
	var seen := {"intro": 0, "fight": 0, "result": 0}
	var chips_capped := false
	var frozen_in_intro := false
	var released := false
	var last_sub := ""
	for i in 12000:
		await get_tree().physics_frame
		if mode.phase == GameMode.Phase.END: break
		if mode.phase != GameMode.Phase.PLAY or mode.match_ == null: continue
		if mode.sub != last_sub:
			last_sub = mode.sub
			seen[mode.sub] = int(seen.get(mode.sub, 0)) + 1
		if mode.sub == "intro" and not frozen_in_intro:
			var s: Dictionary = mode.match_.slots[0]
			var p0: Prop = w.props.get_prop(s.pids[0])
			frozen_in_intro = p0 != null and p0.freeze
			for pid: int in s.chips:
				var g: Gadget = w.logic.gadgets[pid]
				chips_capped = g.scratch.get("league", false) and int(g.scratch.get("cap_ops", 0)) == RobotRules.CHIP_OPS_EVENT and g.state == Gadget.S_STOPPED
		if mode.sub == "fight" and not released:
			var s: Dictionary = mode.match_.slots[0]
			var p0: Prop = w.props.get_prop(s.pids[0])
			var g: Gadget = w.logic.gadgets[s.chips[0]]
			released = p0 != null and not p0.freeze and g.state == Gadget.S_RUN and not w.logic.chip_trusted(g)
	Engine.time_scale = 1.0
	T.ok(mode.phase == GameMode.Phase.END, "the tournament ends the round (phase %d, sub %s)" % [mode.phase, mode.sub])
	T.ok(mode.entries.size() == 4 and mode.pools.size() == 2, "house robots filled the field to four, two classes (%d pools)" % mode.pools.size())
	T.ok(seen.intro >= 2 and seen.fight >= 2 and seen.result >= 2, "every match went intro, fight, result (%s)" % [seen])
	T.ok(frozen_in_intro and chips_capped, "robots wait frozen with stopped, budgeted chips in the intro")
	T.ok(released, "at the bell they are released and the chips run untrusted")
	T.ok(mode.match_ == null and w.props.props.size() <= props0 + 1, "the robots of the fights are gone afterwards (%d props, %d before)" % [w.props.props.size(), props0])
	T.ok(str(mode.result.get("title", "")).begins_with("Champions"), "the result names the champions: %s" % mode.result.get("title", ""))
	var champs := 0
	for pl: Dictionary in mode.pools: if (pl.bracket as RobotBracket).champion() > 0: champs += 1
	T.ok(champs == 2, "each class has a champion")
