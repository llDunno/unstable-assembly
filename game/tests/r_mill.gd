extends Node
## The Millrace mode on the Millrace Valley map: the board and depot at the spawn, the starter veins, the guide line of the first minutes, the spawn
## menu paying from the depot (and tiers locking machines), hand mining, the five Lighthouse phases (tiers, lit windows, the beam, the record), the
## orders (sized by players^0.7, marks, deadlines), the deep vein survey, the board window messages and saving.
## ./gd run -- --host --map=millrace --mode=millrace --port=32752 --no-ui --no-save --test=res://tests/r_mill.gd
const T := preload("res://tests/b_util.gd")
var w: World
var m: Node
var fm: FactoryManager
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "r_mill"))
	while Game.world == null or Game.players.is_empty(): await get_tree().process_frame
	await get_tree().create_timer(1.5).timeout
	w = Game.world; m = w.mode; fm = w.factory
	me = T.player(1, Vector3(56.5, 22, 66.5))
	_fixtures()
	_guide_and_spawn()
	_mining()
	_phases()
	_orders()
	_survey()
	_save()
	T.finish(get_tree(), "r_mill")

func _fixtures() -> void:
	T.ok(m.id == "millrace" and w.map.id == "millrace", "the world is Millrace on the Millrace Valley map")
	var board := 0; var depots := 0
	for mm: FMachine in fm.machines.values():
		if mm.logic == "board": board += 1
		if mm.kind == "depot": depots += 1
	T.ok(board == 1 and depots == 1, "one orders board and one depot stand at the spawn (%d, %d)" % [board, depots])
	T.ok(m.stock("stone") == 40 and m.stock("log") == 40 and m.stock("coal") == 24, "the depot starts with the starter stock (%s)" % str(m.stock_all()))
	var sv: Vector3 = w.map.points("starter_vein")[0]
	var iron := 0; var coal := 0
	for y in range(10, 30): for dz in range(-6, 7): for dx in range(-6, 7):
		var key := str(Registry.block(w.voxels.get_block(Vector3i(int(sv.x) + dx, y, int(sv.z) + dz))).key)
		if key == "iron_ore": iron += 1
	for y in range(10, 30): for dz in range(-3, 16): for dx in range(-6, 7):
		if str(Registry.block(w.voxels.get_block(Vector3i(int(sv.x) + dx, y, int(sv.z) + dz))).key) == "coal_ore": coal += 1
	T.ok(iron >= 40 and iron <= 400, "the starter iron vein has %d cells (40 to 400)" % iron)
	T.ok(coal >= 30, "coal lies next to it (%d cells)" % coal)
	var top := w.voxels.get_block(Vector3i(int(sv.x), int(sv.y) - 1, int(sv.z)))
	T.ok(str(Registry.block(top).key) == "iron_ore", "the starter vein reaches the surface (%s)" % Registry.block(top).key)
	var total := 0
	for z in range(0, 128, 2): for x in range(0, 128, 2): for y in range(4, 40, 2):
		var k := str(Registry.block(w.voxels.get_block(Vector3i(x, y, z))).key)
		if k in ["iron_ore", "copper_ore", "coal_ore", "clay"]: total += 1
	T.ok(total > 150, "veins fill the valley (%d sampled ore cells)" % total)
	var deep: Array = w.map.veins(w.map.seed_value).filter(func(b: Dictionary) -> bool: return b.deep)
	T.ok(deep.size() >= 3 and deep.size() <= 6, "%d deep veins" % deep.size())
	var again: Array = w.map.veins(w.map.seed_value)
	T.ok(again.size() == w.map.veins(w.map.seed_value).size(), "veins are a pure function of the seed")
	var dc: Vector3i = deep[0].c
	var dv := fm.vein_at(dc)
	T.ok(bool(dv.get("deep", false)), "the centre of a deep vein is a deep source (%s)" % str(dv))
	var left := int(dv.units)
	fm.vein_take(dc, 5)
	T.ok(w.voxels.get_block(dc) != 0 and bool(fm.vein_at(dc).get("deep", false)), "a deep cell is never used up")
	T.ok(left == 30, "a cell holds 30 units")

func _place(def: String, cell: Vector3i) -> bool:
	var before := fm.machines.size()
	me.position = Vector3(cell.x + 0.5, cell.y, cell.z - 1.5)
	fm._sv_place(1, [def, cell, 0])
	return fm.machines.size() > before

func _guide_and_spawn() -> void:
	T.ok(m.goal_line().begins_with("Place a Drill"), "the goal line starts with the Drill (%s)" % m.goal_line())
	T.ok(not m.first_done and m.tier == 1, "tier 1")
	T.ok(not m.rule_can_spawn_prop(me, "f_assembler", Vector3.ZERO) and "tier 2" in m.refusal(me), "a tier 2 machine is locked (%s)" % m.refusal(me))
	T.ok(not m.rule_can_spawn_prop(me, "crate_coal", Vector3.ZERO), "crates cannot be bought")
	var cost: Dictionary = MlData.cost_of_def("f_drill")
	T.ok(cost.get("stone", 0) == 6 and cost.get("log", 0) == 4, "a drill costs 6 stone and 4 logs")
	var sv: Vector3 = w.map.points("starter_vein")[0]
	var cell := Vector3i(int(sv.x), int(sv.y), int(sv.z))
	T.ok(_place("f_drill", cell), "a drill is placed on the starter vein through the real placement request")
	T.ok(m.stock("stone") == 34 and m.stock("log") == 36, "the spawn menu paid from the depot (stone %d, log %d)" % [m.stock("stone"), m.stock("log")])
	T.ok(m.goal_line().begins_with("Fuel the Drill"), "next the line says fuel (%s)" % m.goal_line())
	var drill: FMachine = fm.machine_in(cell)
	for i in 4: drill.accept("coal")
	T.ok(m.goal_line().begins_with("Place a Smelter"), "then the smelter (%s)" % m.goal_line())
	T.ok(_place("f_smelter", cell + Vector3i(4, 0, 0)), "smelter placed")
	T.ok(m.goal_line().begins_with("Deliver 20 iron plates"), "then 20 iron plates (%s)" % m.goal_line())
	# not enough in the depot: refused and nothing is taken
	var stone: int = m.stock("stone")
	for i in 3: _place("f_smelter", cell + Vector3i(8 + i * 2, 0, 0))
	T.ok(m.stock("stone") >= stone - 24, "a depot that lacks the goods refuses (stone %d)" % m.stock("stone"))
	T.ok(not m.can_pay({"stone": 1000}), "can_pay checks the whole price")
	var dep: FMachine = m.depots()[0]
	dep.outbuf["iron_plate"] = 20
	m._t = 1.0; m.tick(0.0)
	T.ok(m.first_done, "20 iron plates in the depot finish the first goal")

func _mining() -> void:
	var cell := Vector3i(52, 21, 40)
	w.voxels.set_block(cell, Registry.block_id("iron_ore"), 0)
	var before := fm.loose_crates()
	var n := fm.crates.size()
	w.voxels.set_block(cell, 0, 1)
	T.ok(fm.crates.size() > n, "breaking ore by hand drops a crate (%d crates)" % fm.crates.size())
	var got := 0
	for c: Array in fm.crates.values(): if c[0] == "iron_ore": got += int(c[1])
	T.ok(got == 30, "a vein cell is 30 units (%d)" % got)
	T.ok(not m.rule_can_edit_block(me, cell, Registry.block_id("iron_ore")), "ore blocks cannot be placed from the hotbar")
	T.ok(m.rule_can_edit_block(me, cell, Registry.block_id("stone")), "other blocks can")
	var c2 := fm.crates.size()
	w.voxels.set_block(Vector3i(52, 21, 42), Registry.block_id("stone"), 0)
	w.voxels.set_block(Vector3i(52, 21, 42), 0, 1)
	T.ok(fm.crates.size() == c2, "stone drops nothing")
	before = before

func _phases() -> void:
	var dep: FMachine = m.depots()[0]
	dep.outbuf.clear()
	T.ok(m.tier == 1 and m.lh_phase == 0, "phase 0 before delivering")
	dep.outbuf["iron_plate"] = 60
	var took: Dictionary = m.deliver_phase(me)
	T.ok(took.get("iron_plate", 0) == 60 and m.lh_phase == 0 and int(m.delivered.iron_plate) == 60, "60 plates go to the Lighthouse, the phase is not done")
	T.ok(m.goal_line().contains("iron plate 60/100"), "the goal line shows progress (%s)" % m.goal_line())
	dep.outbuf["iron_plate"] = 80
	m.deliver_phase(me)
	T.ok(m.lh_phase == 1 and m.tier == 2 and dep.stock("iron_plate") == 40, "phase 1 done at 100: tier 2, only 40 plates were taken")
	var ring: Array = w.map.ring_cells(0)
	T.ok(w.voxels.get_block(ring[0]) == Registry.block_id("lamp") and w.voxels.get_block((w.map.ring_cells(1) as Array)[0]) == Registry.block_id("black"), "the first ring of windows lit, the second is dark")
	T.ok(fm.recipe_gate.call(Recipes.recipe("gear")) and not fm.recipe_gate.call(Recipes.recipe("steel")), "tier 2 knows gears and not steel")
	T.ok(m.rule_can_spawn_prop(me, "f_assembler", Vector3.ZERO) == false, "an assembler is unlocked but the depot lacks the price (%s)" % m.refusal(me))
	dep.outbuf["iron_plate"] = 40; dep.outbuf["brick"] = 10
	T.ok(m.rule_can_spawn_prop(me, "f_assembler", Vector3.ZERO), "with iron plates and bricks it can be bought")
	m._pending.clear()
	T.ok(m.rule_can_use_tool(me, "seeds", null) and m.rule_can_use_tool(me, "belt", null), "the Seed Bag opens at tier 2")
	# the other phases
	for i in range(1, 5):
		var g: Dictionary = m.goods()
		dep.outbuf.clear()
		for k: String in g: dep.outbuf[k] = int(g[k])
		m.deliver_phase(me)
	T.ok(m.lh_phase == 5 and m.won and m.tier == 5, "after five phases the Lighthouse is lit and won")
	T.ok(w.voxels.get_block((w.map.lamp_cells() as Array)[0]) == Registry.block_id("lamp"), "the lamp room is lit")
	T.ok(m.goal_line().begins_with("The Lighthouse is lit"), "the goal line says so (%s)" % m.goal_line())
	var s: Dictionary = m.state()
	T.ok(int(s.ml.phase) == 5 and bool(s.ml.won) and s.ml.stock is Dictionary, "the mode state carries the phase for the beam")
	var info: Dictionary = m.board_info()
	T.ok(info.won and info.phase == 5 and info.name == "The beam is lit", "the board window says it is lit")

func _orders() -> void:
	m.orders.clear(); m.players_override = 1; m._fill_orders()
	T.ok(m.orders.size() == 3, "three orders are posted")
	var items := {}
	for o: Dictionary in m.orders: items[o.item] = true
	T.ok(items.size() == 3, "of three different goods")
	var n1: int = m.orders[0].n
	m.orders.clear(); m.players_override = 8; m._fill_orders()
	var base: Dictionary = {}
	for e: Dictionary in MlData.data().orders.pool: base[e.item] = e.base
	var o0: Dictionary = m.orders[0]
	var want := int(ceilf(float(base[o0.item]) * pow(8.0, 0.7) / 5.0)) * 5
	T.ok(o0.n == want and want > int(base[o0.item]) * 3, "8 players: %d %s instead of %d" % [o0.n, o0.item, base[o0.item]])
	m.orders.clear(); m.players_override = 1; m._fill_orders()
	var o: Dictionary = m.orders[0]
	var dep: FMachine = m.depots()[0]
	dep.outbuf.clear(); dep.outbuf[o.item] = int(o.n) - 5
	m.deliver_order(int(o.id))
	T.ok(o.got == o.n - 5 and m.marks == 0, "a partial delivery pays nothing yet")
	dep.outbuf[o.item] = 50
	var marks0: int = m.marks
	var reward: int = o.reward
	m.deliver_order(int(o.id))
	T.ok(m.marks == marks0 + reward and m.orders.size() == 3 and m.order_by_id(int(o.id)).is_empty(), "the filled order pays %d marks and a new one is posted" % reward)
	var due: float = m.orders[0].due
	m.elapsed = due + 1.0; m.tick(1.1)
	T.ok(m.orders.size() == 3 and m.orders[0].due > m.elapsed, "late orders vanish and are replaced")
	T.ok(due - 0.0 > 0.0, "orders have a deadline")
	# a partly delivered order that runs out pays its share and takes nothing away
	m.orders.clear(); m.players_override = 1; m._fill_orders()
	var o2: Dictionary = m.orders[0]
	dep.outbuf.clear(); dep.outbuf[o2.item] = int(o2.n) / 2
	m.deliver_order(int(o2.id))
	var got2: int = o2.got
	var marks1: int = m.marks
	m.elapsed = float(o2.due) + 1.0; m.tick(1.1)
	var share := roundi(float(o2.reward) * float(got2) / float(o2.n))
	T.ok(got2 > 0 and share > 0 and m.marks == marks1 + share, "an expired order pays its share: %d of %d delivered, %d marks" % [got2, o2.n, m.marks - marks1])

func _survey() -> void:
	m.marks = 10
	T.ok("costs" in m.survey(me) and m.revealed.is_empty(), "a survey needs marks")
	m.marks = 200
	var text: String = m.survey(me)
	T.ok(m.marks == 150 and m.revealed.size() == 1 and "Deep" in text, "a survey costs 50 marks and reveals a deep vein (%s)" % text)
	var n := 1
	for i in 8: m.survey(me)
	T.ok(m.revealed.size() == m._deep.size(), "every deep vein can be found once (%d)" % m.revealed.size())
	var board: Prop = w.props.get_prop(m._board_pid)
	me.position = board.global_position + Vector3(1.5, 0, 0)
	T.ok(fm.on_use(me, {"kind": "prop", "ref": m._board_pid}), "E on the board opens the window")
	m._sv_board_act(1, ["refresh", ""])
	n = n

func _save() -> void:
	var d: Dictionary = m.save_part()
	var keep := {"marks": m.marks, "phase": m.lh_phase, "orders": m.orders.size()}
	m.lh_phase = 0; m.marks = 0; m.orders = []
	m.load_part(d)
	T.ok(m.marks == keep.marks and m.lh_phase == keep.phase and m.orders.size() == keep.orders and m.tier == 5, "the Lighthouse, marks and orders survive a save (%d)" % m.tier)
	var names := []
	for e: Dictionary in fm.save_data(): if e.get("t", "") == "part": names.append(str(e.name))
	T.ok("millrace" in names, "the mode's data rides in the world file (%s)" % str(names))
