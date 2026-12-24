extends Node
## The first minutes of Millrace as a scripted player who only uses what the starter kit gives: place a Drill on the starter iron, break coal by hand and
## drop it into hoppers, place a Smelter, lay six belts, take the first crate of plates out of the smelter (the panel's Take), walk it to the Depot hopper
## and drop it in. Every step goes through the real server requests and is paid from the depot; the clock counts walking, working and waiting. The goal
## line must lead through the steps and 20 iron plates must be in the depot in under 10 minutes of play.
## ./gd run -- --host --map=millrace --mode=millrace --port=32755 --no-ui --no-save --test=res://tests/r_first15.gd
const T := preload("res://tests/b_util.gd")
var w: World
var fm: FactoryManager
var m: Node
var me: PlayerInfo
var t := 0.0                 ## simulated seconds of play
var lines: Array[String] = []
var gy := 0

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "r_first15"))
	while Game.world == null or Game.players.is_empty(): await get_tree().process_frame
	await get_tree().create_timer(1.5).timeout
	w = Game.world; fm = w.factory; m = w.mode
	me = T.player(1, Vector3(60.5, 22, 66.5))
	_play()
	T.finish(get_tree(), "r_first15")

func _step(sec: float) -> void:
	t += sec
	fm.advance(sec)
	m.tick(sec)
	var l: String = m.goal_line()
	var head := l.substr(0, 14)
	if lines.is_empty() or lines.back() != head: lines.append(head)

func _walk_to(p: Vector3) -> void:
	_step(me.position.distance_to(p) / 5.0)
	me.position = p

func _place(def: String, cell: Vector3i) -> FMachine:
	var before := fm.machines.size()
	me.position = Vector3(cell.x + 0.5, gy, cell.z - 2.0)
	fm._sv_place(1, [def, cell, 0])
	_step(2.0)
	return fm.machine_in(cell) if fm.machines.size() > before else null

func _crates_of(item: String) -> Array:
	var out: Array = []
	for pid: int in fm.crates.keys(): if fm.crates[pid][0] == item and not fm.heaps.has(pid): out.append(pid)
	return out

## Drops crates into the mouth of a hopper (they are swallowed when they sit in it).
func _drop_crates(item: String, hopper: FMachine, n: int) -> void:
	for pid: int in _crates_of(item).slice(0, n):
		var p := w.props.get_prop(pid)
		p.global_position = Vector3(hopper.cell) + Vector3(0.5, 0.97, 0.5)
		_step(1.0)
		fm._scan()

func _play() -> void:
	gy = int(w.map.points("starter_vein")[0].y)
	var sv: Vector3 = w.map.points("starter_vein")[0]
	var ore := Vector3i(int(sv.x), gy, int(sv.z))
	_step(1.0)
	T.ok(m.goal_line().begins_with("Place a Drill"), "minute 0: %s" % m.goal_line())
	_walk_to(Vector3(sv.x + 0.5, gy, sv.z - 3.0))
	var drill := _place("f_drill", ore)
	T.ok(drill != null, "the drill stands on the iron (paid from the depot)")
	var h1 := _place("f_hopper", ore + Vector3i(-1, 0, 0))
	T.ok(h1 != null and m.goal_line().begins_with("Fuel the Drill"), "then: %s" % m.goal_line())
	# coal by hand: three cells of the coal vein beside the iron
	var coal := Vector3i(0, 0, 0)
	var found := 0
	for dz in range(6, 16): for dx in range(-6, 8):
		var c := ore + Vector3i(dx, -1, dz)
		if str(Registry.block(w.voxels.get_block(c)).key) == "coal_ore" and found < 3:
			if found == 0: _walk_to(Vector3(c.x + 0.5, gy, c.z - 1.5))
			w.voxels.set_block(c, 0, 1); _step(2.0); found += 1; coal = c
	T.ok(found == 3 and _crates_of("coal").size() >= 3, "three coal cells broken by hand (%d crates)" % _crates_of("coal").size())
	_walk_to(Vector3(ore.x + 0.5, gy, ore.z - 2.0))
	_drop_crates("coal", h1, 2)
	_step(6.0)
	T.ok(drill.heat_left() > 0.0 or drill.working, "the drill burns what the hopper gave it")
	T.ok(m.goal_line().begins_with("Place a Smelter"), "then: %s" % m.goal_line())
	var s := _place("f_smelter", ore + Vector3i(7, 0, 0))
	T.ok(s != null, "the smelter stands six cells away")
	for i in 6:
		me.position = Vector3(ore.x + 1.5 + i, gy, ore.z - 2.0)
		fm._sv_belt_set(1, [ore + Vector3i(1 + i, 0, 0), 1, 0])
		_step(0.5)
	T.ok(fm.sim.belt_count() == 6, "six belts lead from the drill to the smelter")
	var h2 := _place("f_hopper", ore + Vector3i(7, 0, -1))
	_drop_crates("coal", h2, 1)
	T.ok(m.goal_line().begins_with("Deliver 20"), "then: %s" % m.goal_line())
	var h3_cell := Vector3i(int(w.map.points("depot")[0].x), gy, int(w.map.points("depot")[0].z) + 1)
	# wait for the first 20 plates, take the crate, carry it to the depot
	var waited := 0
	while s.stock("iron_plate") < 20 and waited < 300:
		_step(5.0); waited += 5
	T.ok(s.stock("iron_plate") >= 20, "20 plates are ready after %d s of waiting (drill, belts and smelter at their own speed)" % waited)
	me.position = Vector3(ore.x + 7.5, gy, ore.z - 2.0)
	fm._sv_panel_act(1, [s.pid, "take", "iron_plate"])
	_step(2.0)
	T.ok(_crates_of("iron_plate").size() == 1, "the Take button puts the plates in a crate")
	_walk_to(Vector3(h3_cell.x + 0.5, gy, h3_cell.z + 2.0))
	var h3 := _place("f_hopper", h3_cell)
	T.ok(h3 != null, "a hopper beside the depot (the last of the starter stone: %d left)" % m.stock("stone"))
	_drop_crates("iron_plate", h3, 1)
	_step(6.0)
	T.ok(m.stock("iron_plate") >= 20, "20 iron plates are in the depot (%d)" % m.stock("iron_plate"))
	T.ok(m.first_done, "the first goal is done")
	T.ok(t < 600.0, "after %.0f s of play, under 10 minutes" % t)
	print("[r_first15] goal lines in order: ", lines)
	var want := ["Place a Drill ", "Fuel the Drill", "Place a Smelte", "Deliver 20 iro"]
	var at := 0
	for l in lines: if at < want.size() and l == want[at]: at += 1
	T.ok(at == want.size(), "the goal line led through all %d steps in order" % want.size())
	T.ok(m.goal_line().begins_with("Lighthouse 1/5"), "and now asks for the Lighthouse: %s" % m.goal_line())
