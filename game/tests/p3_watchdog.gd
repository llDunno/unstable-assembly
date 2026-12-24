extends Node
## P3 tick watchdog: finds the cause of a slow tick (machine, chips, simulation), eases it in fair steps, tells the owner and the admins,
## deletes nothing, and gives everything back when the server is calm. Listen host; step times are injected, the chips really run.
## ./gd run -- --host --map=void --port=32620 --no-ui --no-save --test=res://tests/p3_watchdog.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var dog: TickWatchdog
var reports: Array = []
var machine: Array[int] = []
var loose: Array[int] = []

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p3_watchdog"))
	await get_tree().process_frame
	w = Game.world; dog = w.watchdog
	T.add_floor(w)
	T.player(1, Vector3(0, 0.05, 20))
	U.fake(w, 3002, Vector3(30, 0.05, 20))
	dog.manual_ms = 6.0
	dog.reported.connect(func(kind: String, text: String, owner: int): reports.append([kind, text, owner]))
	await _chips_run()
	await _machine()
	await _chips()
	await _sim()
	await _flap()
	await _real()
	_commands()
	T.finish(get_tree(), "p3_watchdog")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _busy_chips(n: int, owner: int) -> Array[Gadget]:
	var out: Array[Gadget] = []
	for i in n:
		var p := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(-10 + i * 0.7, 0.1, -10)), owner, true)
		var g: Gadget = w.logic.gadgets[p.pid]
		var e := w.logic.upload_code(g, "--@outputs Out\nstate.n = state.n or 0\nfunction on_tick(dt)\n  state.n = state.n + 1\n  local x = 0\n  for i = 1, 200 do x = x + i end\nend\n")
		T.ok(e == "", "busy chip %d uploads" % i)
		out.append(g)
	await wait(0.2)
	for g in out: T.ok(g.state == Gadget.S_RUN, "a busy chip runs: %s" % g.err)
	return out

var busy: Array[Gadget] = []

func _chips_run() -> void:
	busy = await _busy_chips(8, 3002)
	await wait(2.0)
	T.ok(dog._chip_ms.size() >= 8, "the watchdog measured %d chips" % dog._chip_ms.size())
	var sum := 0.0
	for pid: int in dog._chip_ms: sum += float(dog._chip_ms[pid])
	T.ok(sum > 0.1, "they cost %.2f ms a step together" % sum)
	T.ok(dog.calm.is_empty() and reports.is_empty(), "a smooth tick (6 ms) causes no report")
	dog.advance(30.0, 10.0)
	T.ok(reports.is_empty() and dog.calm.is_empty(), "nor does 10 ms over half a minute")

func _spawn_machine() -> void:
	machine.clear(); loose.clear()
	for i in 30:
		var p := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(30 + (i % 6) * 0.45, 1.0 + (i / 6) * 0.45, 25)), 3002, false)
		machine.append(p.pid)
	for i in range(1, machine.size()): w.constraints.add("weld", machine[i - 1], machine[i], {}, 3002)
	for i in 10:
		var p := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(-30 + i * 0.5, 1.0, 25)), 1, false)
		loose.append(p.pid)
	for pid in machine + loose: (w.props.get_prop(pid) as Prop).can_sleep = false
	await wait(0.4)

func _machine() -> void:
	await _spawn_machine()
	var props_before := w.props.props.size()
	var cons_before := w.constraints.cons.size()
	var d := dog.diagnose()
	T.ok(d.size() >= 3, "the diagnosis lists %d loads" % d.size())
	dog.manual_ms = 40.0
	T.ok(d[0].kind == "contraption" and d[0].owner == 3002 and str(d[0].label).contains("Fake3002") and str(d[0].label).contains("30 parts"), "the biggest is the 30-part machine of Fake3002: %s" % [d[0].label])
	var kinds := d.map(func(x: Dictionary) -> String: return x.kind)
	T.ok("props" in kinds and "chips" in kinds, "loose props and chips are on the list too (%s)" % [kinds])
	dog.advance(2.5, 40.0)
	T.ok(reports.is_empty(), "no report before three seconds of slow steps")
	dog.advance(1.5, 40.0)
	T.ok(reports.size() == 1 and reports[0][2] == 3002, "after three seconds the owner is addressed")
	var text: String = reports[0][1]
	T.ok(text.contains("Fake3002") and text.contains("30 parts") and text.contains("put to sleep") and text.contains("Nothing is deleted"), "the first report is plain words: %s" % text)
	var awake := 0
	for pid in machine: if not (w.props.get_prop(pid) as Prop).sleeping: awake += 1
	T.ok(awake == machine.size(), "step one only tells: the machine still runs")
	dog.advance(5.0, 40.0)
	T.ok(reports.size() == 1, "nothing more within six seconds")
	dog.advance(1.5, 40.0)
	var asleep := 0
	for pid in machine: if (w.props.get_prop(pid) as Prop).sleeping: asleep += 1
	T.ok(reports.size() == 2 and asleep == machine.size(), "step two puts the machine to sleep (%d of %d): %s" % [asleep, machine.size(), reports[-1][1]])
	var loose_awake := 0
	for pid in loose: if not (w.props.get_prop(pid) as Prop).sleeping: loose_awake += 1
	T.ok(loose_awake == loose.size(), "the loose props of the other player are not touched")
	for pid in machine: (w.props.get_prop(pid) as Prop).sleeping = false   # something woke it again
	dog.advance(6.5, 40.0)
	var held := 0
	for pid in machine: if (w.props.get_prop(pid) as Prop).freeze: held += 1
	T.ok(reports.size() == 3 and held == machine.size() and not (w.props.get_prop(machine[0]) as Prop).user_frozen, "step three holds it still, without the freeze tool's mark: %s" % [reports[-1][1]])
	T.ok(w.props.props.size() == props_before and w.constraints.cons.size() == cons_before, "nothing was deleted: %d props, %d joints" % [w.props.props.size(), w.constraints.cons.size()])
	var before := reports.size()
	dog.advance(6.5, 40.0)
	T.ok(reports.size() > before and not reports[-1][1].contains("machine of 30"), "with the machine held, the next load is taken in hand: %s" % [reports[-1][1].substr(0, 90)])
	dog.release_all()
	dog.advance(40.0, 40.0)
	dog.release_all()
	dog.manual_ms = 6.0
	for pid in machine + loose: w.props.remove(pid)
	T.ok(dog.calm.is_empty(), "release_all gives everything back")

func _chips() -> void:
	reports.clear()
	dog.release_all()
	dog._last_step = -99.0
	dog.manual_ms = 40.0
	dog.advance(4.0, 40.0)
	T.ok(reports.size() == 1 and dog.calm.has("chips:3002") and str(reports[0][1]).contains("8 chips"), "the busy chips are the load now: %s" % [reports[-1][1].substr(0, 100) if not reports.is_empty() else "nothing"])
	dog.advance(6.5, 40.0)
	T.ok(int(busy[0].scratch.get("slow", 1)) == 2, "step two runs them half as often")
	var n0: float = busy[0].state_t.hash.get("n", 0.0)
	dog.advance(6.5, 40.0)
	T.ok(int(busy[0].scratch.get("slow", 1)) == 4 and int(busy[0].scratch.get("cap_ops", 0)) == 5000, "step three: a quarter as often, smaller budget")
	dog.manual_ms = 6.0
	await wait(1.5)
	var n1: float = busy[0].state_t.hash.get("n", 0.0)
	T.ok(n1 - n0 > 3.0 and n1 - n0 < 22.0, "they really run slower: %d ticks in 1.5 s instead of 30" % int(n1 - n0))
	dog.manual_ms = 40.0
	dog.advance(6.5, 40.0)
	var stopped := 0
	for g in busy: if g.state == Gadget.S_STOPPED: stopped += 1
	T.ok(stopped == 8 and busy[0].code.contains("on_tick"), "step four stops the chips and keeps their code (%d stopped)" % stopped)
	T.ok(bool(w.logic.prop_save(busy[0].pid).get("running", false)), "a saved world still starts them")
	T.ok(w.logic.gadgets.size() >= 8, "no chip is gone")
	dog.manual_ms = 6.0
	dog.advance(60.0, 6.0)
	var running := 0
	for g in busy: if g.state == Gadget.S_RUN and not g.scratch.has("slow") and not g.scratch.has("wd_stopped"): running += 1
	T.ok(running == 8 and dog.calm.is_empty(), "after a calm minute all eight run normally again (%d)" % running)
	T.ok(str(reports[-1][1]).contains("calm"), "and the last word is that the server is calm: %s" % reports[-1][1])
	for g in busy: w.props.remove(g.pid)

func _sim() -> void:
	reports.clear()
	dog.release_all()
	dog._last_step = -99.0
	dog._chip_ms.clear()
	dog._sim_ms = 4.0
	dog.manual_ms = 40.0
	w.sim.load_now = {"row": [0, 90, 0, 0, 0, 120, 8000]}
	dog.advance(4.0, 40.0)
	T.ok(reports.size() == 1 and dog.calm.has("sim:water") and str(reports[0][1]).contains("The water"), "water is named: %s" % [reports[0][1].substr(0, 80) if not reports.is_empty() else "no report"])
	dog.advance(6.5, 40.0)
	T.ok(is_equal_approx(w.sim.throttle, 0.5), "step two halves the simulation budget (%.2f)" % w.sim.throttle)
	dog.advance(6.5, 40.0)
	T.ok(is_equal_approx(w.sim.throttle, 0.2), "step three gives it a fifth")
	dog.advance(6.5, 40.0)
	T.ok(w.sim.frozen, "step four pauses it")
	dog.manual_ms = 6.0
	dog.advance(80.0, 6.0)
	T.ok(not w.sim.frozen and is_equal_approx(w.sim.throttle, 1.0) and dog.calm.is_empty(), "and calm gives it back")

## No injected step times: forty busy chips make the real tick slow, the watchdog measures it and names the chips.
## A load that comes back every time the hold is lifted must not make the watchdog flap: one announcement, the same level again at once,
## no repeated chat lines, and a longer wait before the next release. Step times follow the hold (30 ms free, 8 ms held).
func _flap() -> void:
	reports.clear(); dog.release_all(); dog._last_step = -99.0; dog._ring.clear(); dog.log.clear()
	var ids: Array[int] = []
	for i in 12:
		var p := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(50 + i * 0.5, 1.0, 40)), 3002, false)
		p.can_sleep = false; ids.append(p.pid)
	await wait(0.3)
	var held_now := func() -> bool:
		for pid in ids: if (w.props.get_prop(pid) as Prop).freeze: return true
		return false
	for sec in 400: dog.advance(1.0, 8.0 if held_now.call() else 30.0)
	var told := reports.filter(func(r: Array) -> bool: return r[2] == 3002)
	T.ok(told.size() <= 8, "400 s of a load that returns: the owner was told %d times, not every 25 s" % told.size())
	T.ok(dog._relapses >= 1, "the watchdog noticed that the load came back (%d relapses)" % dog._relapses)
	var texts := {}
	var dup := 0
	for r: Array in told: if texts.has(r[1]): dup += 1
	else: texts[r[1]] = true
	T.ok(dup <= 1, "a line is said again at most once in 400 s (every five minutes at the earliest): %d repeats" % dup)
	dog.release_all(); dog.manual_ms = 6.0
	for pid in ids: w.props.remove(pid)

func _real() -> void:
	reports.clear()
	dog.release_all()
	dog._last_step = -99.0
	dog._ring.clear()
	for k in 5: busy.append_array(await _busy_chips(8, 3010 + k))
	dog.manual_ms = -1.0
	dog.slow_ms = 5.0; dog.calm_ms = 3.5
	await wait(7.0)
	var worst := dog.p90
	T.ok(worst > 5.0, "the real tick got slow: slowest tenth %.1f ms" % worst)
	T.ok(not reports.is_empty() and str(reports[0][1]).contains("chips"), "and the watchdog named the chips: %s" % [reports[0][1].substr(0, 110) if not reports.is_empty() else "no report"])
	for g in busy: w.props.remove(g.pid)
	dog.release_all()
	dog.slow_ms = 24.0; dog.calm_ms = 16.0; dog.manual_ms = 6.0

func _commands() -> void:
	var me: PlayerInfo = Game.players[1]
	T.ok(w.logic.chat_command(me, "/watchdog"), "/watchdog is an admin command")
	T.ok(dog.admin_command("").contains("Tick watchdog on"), "status: %s" % dog.admin_command(""))
	T.ok(dog.admin_command("off").contains("off") and not dog.enabled and dog.admin_command("on").contains("on") and dog.enabled, "it can be switched off and on")
