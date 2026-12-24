extends Node
## Team P2: a relay runner who leaves mid-leg with nobody to take the baton must not give the team a finish, a place or a record;
## the other team still wins by driving its lap. Also: a player who spawns during the countdown gets a car on the grid and is held
## until the lights go out, and a driver on foot is put back into the car.
## ./gd run -- --host --map=race_ring --mode=racerelay --port=32566 --no-ui --no-save --rule-scale=0.1 --test=res://tests/p2_relay_leave.gd
const T := preload("res://tests/b_util.gd")
var w: World
var m: RaceRelay
var a: PlayerInfo
var b: PlayerInfo
var tr: RaceTrack

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p2_relay_leave"))
	await get_tree().process_frame
	w = Game.world; m = w.mode as RaceRelay; a = Game.players[1]; tr = m.track
	b = PlayerInfo.new(); b.id = 41; b.name = "Rival"; b.ready = true; b.alive = true; Game.players[41] = b
	m.joined(b)
	Game.set_team(a, 1); Game.set_team(b, 2)
	m.force_phase(GameMode.Phase.BUILD)
	await wait(0.5)
	m.force_phase(GameMode.Phase.PLAY)
	await get_tree().process_frame
	# a third player arrives in the middle of the countdown
	var late := PlayerInfo.new(); late.id = 42; late.name = "Late"; late.ready = true; late.alive = true; Game.players[42] = late
	m.joined(late)
	Game.set_team(late, 2)
	m.spawned(late)
	await get_tree().process_frame
	var cl := m.chassis_of(late)
	T.ok(not m.go and cl != null, "a joiner during the countdown gets a car")
	T.ok(cl != null and cl.user_frozen and m.rs(late).waiting, "and waits in the pit lane for the baton (his team already has a runner)")
	var t := 0.0
	while not m.go and t < 6.0: await wait(0.1); t += 0.1
	T.ok(m.go, "the lights go out")
	# the runner of team 1 drives to the first gates, then quits
	var ca := m.chassis_of(a)
	m._place(a, ca, tr.slot(2, 3.0, 0.0, 1.0))
	await wait(0.3)
	m.left(a)
	T.ok(m._team_dnf.has(1) and not m._team_fin.has(1) and m._team_order.is_empty(), "the team without a runner did not finish")
	T.ok(float(m.rs(a).fin) < 0.0 and m.phase == GameMode.Phase.PLAY, "no finish time, no place, and the race goes on")
	# the other team: the active runner leaves, a mate waits, so the baton passes instead
	var active_b: int = m._active.get(2, 0)
	T.ok(active_b == 41, "team 2 is run by the first runner")
	await _lap(b)
	T.ok(m._active.get(2, 0) == 42, "the baton passed to the late joiner")
	await _lap(late)
	T.ok(m.phase == GameMode.Phase.END and m.result.winners.has(41) and not m.result.winners.has(1) and m._team_order == [2], "team 2 wins alone: %s" % str(m.result.get("title")))
	Game.players.erase(41); Game.players.erase(42)
	T.finish(get_tree(), "p2_relay_leave")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _lap(p: PlayerInfo) -> void:
	var n := tr.gate_count()
	var order := range(1, n)
	order.append(0)
	for gi: int in order:
		var c := m.chassis_of(p)
		var xf := tr.slot(gi, 3.0, 0.0, 1.0)
		m._place(p, c, xf)
		c.linear_velocity = xf.basis.z * 14.0
		var sim := w.vehicles.sim_of(c)
		for i in 60:
			sim.set_input(1.0, 0.0, false)
			await get_tree().physics_frame
