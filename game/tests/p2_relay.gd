extends Node
## Team P2: the relay with a team of two: the first runner drives the leg, crosses the line, the baton passes (the first car goes to the
## pit lane and waits, the second car is on the line and released), the second runner finishes and the team time ends the race.
## ./gd run -- --host --map=race_ring --mode=racerelay --port=32562 --no-ui --no-save --rule-scale=0.1 --test=res://tests/p2_relay.gd
const T := preload("res://tests/b_util.gd")
var w: World
var m: RaceRelay
var a: PlayerInfo
var b: PlayerInfo
var tr: RaceTrack

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p2_relay"))
	await get_tree().process_frame
	w = Game.world; m = w.mode as RaceRelay; a = Game.players[1]; tr = m.track
	b = PlayerInfo.new(); b.id = 40; b.name = "Mate"; b.ready = true; b.alive = true; Game.players[40] = b
	m.joined(b)
	Game.set_team(b, a.team)
	T.ok(a.team == b.team and a.team in [1, 2], "two players on team %d" % a.team)
	m.force_phase(GameMode.Phase.BUILD)
	await wait(0.5)
	T.ok(m.chassis_of(a) != null and m.chassis_of(b) != null, "both runners have a cart")
	m.force_phase(GameMode.Phase.PLAY)
	await wait(0.5)
	var ca := m.chassis_of(a); var cb := m.chassis_of(b)
	T.ok(m._active.get(a.team, 0) == a.id and not cb.user_frozen == false, "the first runner is active, the second waits frozen in the pit lane")
	T.ok(cb.global_position.distance_to(tr.gates[0].pos) < 40.0 and m.rs(b).waiting, "the waiting car stands near the line, off the track")
	var t := 0.0
	while not m.go and t < 6.0: await wait(0.1); t += 0.1
	T.ok(m.go and not ca.user_frozen and cb.user_frozen, "GO: only the first runner is released")
	await _lap(a)
	T.ok(m._active.get(a.team, 0) == b.id and int(m.rs(a).lap) == 1, "the baton passed to the second runner")
	T.ok(not cb.user_frozen and cb.global_position.distance_to(tr.gates[0].pos) < 6.0 and ca.user_frozen and m.rs(a).waiting, "the second car is on the line and free, the first one rests in the pit lane")
	T.ok(m.phase == GameMode.Phase.PLAY, "the race is not over yet")
	await _lap(b)
	T.ok(m.phase == GameMode.Phase.END and a.id in m.result.winners and b.id in m.result.winners, "the second leg ends the race for the team: %s" % str(m.result.get("title")))
	T.ok(float(m._team_fin[a.team]) > 0.0 and float(m.rs(a).fin) == float(m.rs(b).fin), "both share the team time %.1f s" % float(m.rs(a).fin))
	Game.players.erase(40)
	T.finish(get_tree(), "p2_relay")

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
