extends Node
## Team P2: circuit guards. A player who spawns during the grid countdown gets a car on the grid, held until GO; a racer who gets out
## of the car is put back in after FOOT_SECONDS and earns no gate credit on foot.
## ./gd run -- --host --map=race_ring --mode=racecircuit --port=32568 --no-ui --no-save --rule-scale=0.1 --test=res://tests/p2_race_foot.gd
const T := preload("res://tests/b_util.gd")
var w: World
var m: RaceMode
var me: PlayerInfo
var tr: RaceTrack

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p2_race_foot"))
	await get_tree().process_frame
	w = Game.world; m = w.mode as RaceMode; me = Game.players[1]; tr = m.track
	m.solo = true
	m.force_phase(GameMode.Phase.BUILD)
	await wait(0.4)
	m.force_phase(GameMode.Phase.PLAY)
	await get_tree().process_frame
	var o := PlayerInfo.new(); o.id = 43; o.name = "Late"; o.ready = true; o.alive = true; Game.players[43] = o
	m.joined(o)
	m.spawned(o)
	await get_tree().process_frame
	var c := m.chassis_of(o)
	T.ok(not m.go and c != null and o.vehicle == c.pid, "a joiner during the countdown is seated in a car")
	T.ok(c != null and c.user_frozen, "the car is held until the lights go out")
	var t := 0.0
	while not m.go and t < 6.0: await wait(0.1); t += 0.1
	T.ok(m.go and not c.user_frozen, "GO releases the late car too")
	# on foot
	w.vehicles.exit(me)
	T.ok(me.vehicle == 0, "the player is on foot")
	m.rs(me).next = 1
	await wait(0.5)
	T.ok(int(m.rs(me).next) == 1 and m.rs(me).prev == Vector3.INF, "no gate credit while on foot")
	t = 0.0
	while me.vehicle == 0 and t < 6.0: await wait(0.2); t += 0.2
	T.ok(me.vehicle != 0, "after %.1f s on foot the racer is back in the car" % t)
	Game.players.erase(43)
	T.finish(get_tree(), "p2_race_foot")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout
