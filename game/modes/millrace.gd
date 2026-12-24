extends RoundMode
## OWNER FB. Millrace (docs/FACTORY.md sections 6 to 8): a factory builder without rounds. One unfinished Lighthouse asks for goods in five phases,
## every phase unlocks a tier for everybody and lights the tower higher, phase 5 lights the beam (the time is a record) and the world carries on
## as an endless factory. An orders board posts three orders at a time (sized by the players online to the power 0.7) that pay marks, a world-only
## currency (deep vein surveys). The spawn menu pays from the depots: everything in every Depot machine is the company's stock. The first 15 minutes
## are guided by one line of text on the HUD. Server: all rules; clients: the Lighthouse beam, the starter vein outline and the board window (MlClient).
## Data: data/millrace.json and data/factory/millrace.json. Messages: FMsg.BOARD (473) and BOARD_ACT (474).
const ORES := ["iron_ore", "copper_ore", "coal_ore", "clay"]
const BOARD_REACH := 16.0

var lh_phase := 0               ## phases done (0..5)
var tier := 1
var delivered := {}             ## item -> amount given to the Lighthouse for the current phase
var first_done := false         ## the 20 iron plates of the first minutes
var won := false
var won_s := 0.0
var marks := 0
var elapsed := 0.0              ## seconds of play in this world
var orders: Array = []          ## [{id, item, n, got, due (elapsed seconds), reward}]
var revealed: Array = []        ## deep veins found by surveys: [x, z, ore item]
var _next_id := 1
var _deep: Array = []
var _placed := false
var _first_tick := true
var _pending := {}              ## peer -> [prop id, cost, clock]
var _why := {}                  ## peer -> why the last spawn was refused
var _t := 0.0
var _last_obj := ""
var _board_pid := 0
var _client: MlClient
var players_override := -1      ## tests: the number of players the orders are sized for

func title() -> String: return "Millrace"
func description() -> String: return "Build the factory that lights the Lighthouse. Mine, smelt, farm, deliver goods and fill the orders."
func has_rounds() -> bool: return false
func weapons_free() -> bool: return false
func rule_can_damage(_a: PlayerInfo, _v: PlayerInfo) -> bool: return Config.sv("sandbox_damage", false)
func rule_respawn_delay(_p: PlayerInfo) -> float: return 1.0
func rule_max_props() -> int: return Config.sv("max_props_per_player", 150)
func rule_shared_props() -> bool: return true   ## one company: anybody may tend anybody's machines

func rule_loadout(p: PlayerInfo) -> Array:
	if p.meta.get("millrace_loadout", false): return []
	p.meta["millrace_loadout"] = true
	return ["block:planks", "block:stone", "block:glass", "tool:belt", "tool:seeds", "tool:physgun", "tool:weld", "tool:remover"]

func setup_client() -> void:
	_client = MlClient.new(); _client.name = "MlClient"; _client.mode = self
	world.add_child(_client)
	Net.on_server(FMsg.BOARD_ACT, _sv_board_act, [Proto.S, Proto.S], 8.0)

func client_state(s: Dictionary) -> void:
	if _client != null: _client.apply(s.get("ml", {}))

# --- start, fixtures, saving -------------------------------------------------------------------------------------------

func start() -> void:
	var fm := world.factory
	fm.recipe_gate = _recipe_ok
	fm.register_part("millrace", self)
	world.props.prop_added.connect(_on_prop_added)
	if world.map.has_method("veins"):
		_deep = (world.map.veins(world.map.seed_value) as Array).filter(func(b: Dictionary) -> bool: return b.deep)
		fm.vein_sources.append(VeinGen.deep_source(_deep, world.voxels))
	_fill_orders()
	_refresh_objective()

## The board and the first depot stand beside the spawn; a world that was loaded already has them. True when both stand (or are there already); false while the
## spawn is not in memory yet (a streamed world) or the place is taken: it is tried again every second.
func _ensure_fixtures() -> bool:
	var fm := world.factory
	var board_cell := _fixture_cell("board", Vector3i(3, 0, 0))
	var depot_cell := _fixture_cell("depot", Vector3i(5, 0, 0))
	if not world.voxels.is_loaded(board_cell) or not world.voxels.is_loaded(depot_cell): return false
	var have_board := false
	var have_depot := false
	for m: FMachine in fm.machines.values():
		if m.logic == "board": have_board = true; _board_pid = m.pid
		elif m.kind == "depot": have_depot = true
	if not have_board:
		var p := fm._place("f_board", board_cell, PI * 0.5, 0)
		if p != null: _board_pid = p.pid
	if not have_depot:
		var p := fm._place("f_depot", depot_cell, PI * 0.5, 0)
		if p != null:
			var m := fm.machine_of_pid(p.pid)
			var starter: Dictionary = MlData.data().get("starter", {})
			for i: String in starter: m.outbuf[i] = int(starter[i])
	_apply_lights()
	return _board_pid != 0 and _has_machine("depot")

## The map's tagged spot, or a spot beside the first spawn on maps that have none.
func _fixture_cell(tag: String, off: Vector3i) -> Vector3i:
	var pts: Array = world.map.points(tag)
	if not pts.is_empty(): return Vector3i((pts[0] as Vector3).floor())
	var xf: Transform3D = world.map.spawns(0)[0]
	var c := Vector3i(xf.origin.floor()) + off
	if world.voxels.is_loaded(c): c.y = world.voxels.height_at(c.x, c.z)   # the ground beside a spawn on rough terrain is not at the height of the spawn
	return c

func save_part() -> Dictionary:
	return {"phase": lh_phase, "delivered": delivered, "first": first_done, "marks": marks, "elapsed": elapsed, "won": won, "won_s": won_s,
		"orders": orders, "revealed": revealed, "next": _next_id}

func load_part(d: Dictionary) -> void:
	lh_phase = clampi(int(d.get("phase", 0)), 0, MlData.phases().size())
	tier = mini(5, 1 + lh_phase)
	delivered = {}
	var dv: Variant = d.get("delivered", {})
	if dv is Dictionary: for k: String in dv: if FactoryItems.has(k): delivered[k] = maxi(0, int(dv[k]))
	first_done = bool(d.get("first", false)); marks = maxi(0, int(d.get("marks", 0)))
	elapsed = maxf(0.0, float(d.get("elapsed", 0.0))); won = bool(d.get("won", false)); won_s = float(d.get("won_s", 0.0)); _next_id = maxi(1, int(d.get("next", 1)))
	orders = []
	for o: Variant in d.get("orders", []):
		if o is Dictionary and FactoryItems.has(str(o.get("item", ""))): orders.append({"id": int(o.id), "item": str(o.item), "n": int(o.n), "got": int(o.get("got", 0)), "due": float(o.due), "reward": int(o.reward)})
	revealed = []
	for r: Variant in d.get("revealed", []): if r is Array and (r as Array).size() >= 3: revealed.append([int(r[0]), int(r[1]), str(r[2])])
	_fill_orders(); _apply_lights(); _refresh_objective()

# --- stock: everything in every depot ----------------------------------------------------------------------------------------

func depots() -> Array:
	var out: Array = []
	for m: FMachine in world.factory.machines.values(): if m.kind == "depot": out.append(m)
	return out

func stock(item: String) -> int:
	var n := 0
	for m: FMachine in depots(): n += int(m.outbuf.get(item, 0))
	return n

func stock_all() -> Dictionary:
	var out := {}
	for m: FMachine in depots(): for i: String in m.outbuf: out[i] = int(out.get(i, 0)) + int(m.outbuf[i])
	return out

func can_pay(cost: Dictionary) -> bool:
	for i: String in cost: if stock(i) < int(cost[i]): return false
	return true

## Takes up to `n` of an item out of the depots (lowest pid first). Returns how many.
func take_items(item: String, n: int) -> int:
	var left := n
	var pids: Array = depots().map(func(m: FMachine) -> int: return m.pid)
	pids.sort()
	for pid: int in pids:
		var m: FMachine = world.factory.machine_of_pid(pid)
		var got := mini(left, int(m.outbuf.get(item, 0)))
		if got > 0: m._take(m.outbuf, item, got); left -= got
		if left <= 0: break
	return n - left

func pay(cost: Dictionary) -> void:
	for i: String in cost: take_items(i, int(cost[i]))

# --- the spawn menu pays from the depots ---------------------------------------------------------------------------------------

func rule_can_spawn_prop(p: PlayerInfo, id: String, _pos: Vector3) -> bool:
	var def := Registry.prop(id)
	var why := ""
	if def.has("crate") or def.has("heap"): why = "Crates come out of machines and depots"
	elif MlData.tier_of_def(id) > tier: why = "Locked: needs tier %d (finish phase %d at the Lighthouse)" % [MlData.tier_of_def(id), MlData.tier_of_def(id) - 1]
	elif str(def.get("machine", "")) == "anchor": why = world.factory.anchors.refusal_for(p.id)
	var cost := MlData.cost_of_def(id)
	if why == "" and not can_pay(cost): why = "The depot lacks the goods: it costs %s" % MlData.cost_text(cost)
	if why != "": _why[p.id] = why; return false
	_why.erase(p.id)
	if not cost.is_empty(): _pending[p.id] = [id, cost, world.factory.clock]
	return true

func refusal(p: PlayerInfo) -> String: return str(_why.get(p.id, ""))

func _on_prop_added(pr: Prop) -> void:
	var e: Array = _pending.get(pr.owner_peer, [])
	if e.is_empty() or e[0] != pr.def_id: return
	_pending.erase(pr.owner_peer)
	if world.factory.clock - float(e[2]) < 5.0: pay(e[1])

func rule_can_use_tool(p: PlayerInfo, tool: String, _prop: Node) -> bool:
	var need := MlData.tier_of_tool(tool)
	if need > tier:
		world.ping.refuse(p.id, "The %s needs tier %d" % [Registry.TOOLS.get(tool, tool), need]); return false
	return true

func rule_can_edit_block(_p: PlayerInfo, _cell: Vector3i, id: int) -> bool:
	return id == 0 or not (str(Registry.block(id).key) in ORES)   # ore comes out of the ground, not out of the hotbar

## Breaking an ore block by hand drops its crates (the pickaxe route of docs/FACTORY.md section 3); a drill takes it as units instead.
func on_block_changed(cell: Vector3i, old: int, new: int, by: int) -> void:
	if by <= 0 or new != 0 or old == 0: return
	var key := str(Registry.block(old).key)
	if key not in ORES: return
	var s := FactoryItems.source_of(key)
	if s.is_empty(): return
	var k := BeltSim.key_of(cell)
	var units := int(world.factory.veins.get(k, int(s.units)))
	world.factory.veins.erase(k)
	world.factory.spill({str(s.item): units}, Vector3(cell) + Vector3(0.5, 0.4, 0.5), by)

func _recipe_ok(r: Dictionary) -> bool: return int(r.get("tier", 1)) <= tier

# --- the Lighthouse ------------------------------------------------------------------------------------------------------------

func goods() -> Dictionary:
	if lh_phase >= MlData.phases().size(): return {}
	return (MlData.phases()[lh_phase] as Dictionary).goods

## Moves goods from the depots into the Lighthouse. Returns what was taken. A finished phase unlocks the next tier.
func deliver_phase(by: PlayerInfo) -> Dictionary:
	var took := {}
	var g := goods()
	for i: String in g:
		var need := int(g[i]) - int(delivered.get(i, 0))
		if need <= 0: continue
		var got := take_items(i, need)
		if got > 0: delivered[i] = int(delivered.get(i, 0)) + got; took[i] = got
	var done := not g.is_empty()
	for i: String in g: if int(delivered.get(i, 0)) < int(g[i]): done = false
	if done: _phase_done(by)
	_refresh_objective(true)
	return took

func _phase_done(by: PlayerInfo) -> void:
	var ph: Dictionary = MlData.phases()[lh_phase]
	lh_phase += 1
	tier = mini(5, 1 + lh_phase)
	delivered = {}
	_apply_lights()
	var text := "Lighthouse phase %d done: %s" % [lh_phase, str(ph.get("unlocks", ""))]
	Game.announce(text, Color(1.0, 0.9, 0.4), 4.0)
	_sfx("round_start")   # a phase of the Lighthouse is done: the start-of-round fanfare, the same family as a round starting
	if lh_phase >= MlData.phases().size() and not won:
		won = true; won_s = elapsed
		Game.announce("The beam is lit! Time: %d min. The world goes on as an endless factory." % roundi(elapsed / 60.0), Color(1.0, 0.95, 0.5), 6.0)
		_sfx("round_win")
		if Game.services != null and by != null: Game.services.submit_record("lighthouse_time", Game.players.values().filter(func(p: PlayerInfo) -> bool: return p.ready), elapsed / 60.0)
	_fill_orders()
	push_state()

## Server: the window rings and the lamp room show how far the Lighthouse is.
func _apply_lights() -> void:
	var lamp := Registry.block_id("lamp"); var dark := Registry.block_id("black")
	if not world.map.has_method("ring_cells"): return
	for k in 4:
		for c: Vector3i in world.map.ring_cells(k):
			var want := lamp if lh_phase > k else dark
			if world.voxels.is_loaded(c) and world.voxels.get_block(c) != want: world.voxels.set_block(c, want, 0)
	for c: Vector3i in world.map.lamp_cells():
		var want2 := lamp if lh_phase >= 5 else dark
		if world.voxels.is_loaded(c) and world.voxels.get_block(c) != want2: world.voxels.set_block(c, want2, 0)

# --- orders ---------------------------------------------------------------------------------------------------------------------------

func _slots() -> int: return int(MlData.data().get("orders", {}).get("slots", 3))

func _fill_orders() -> void:
	var cfg: Dictionary = MlData.data().get("orders", {})
	while orders.size() < _slots():
		var pool: Array = (cfg.get("pool", []) as Array).filter(func(e: Dictionary) -> bool:
			if int(e.tier) > tier: return false
			for o: Dictionary in orders: if o.item == e.item: return false
			return true)
		if pool.is_empty(): break
		var rng := RandomNumberGenerator.new(); rng.seed = int(world.map.seed_value) * 131 + _next_id * 7919
		var e: Dictionary = pool[rng.randi() % pool.size()]
		var players := maxi(1, online_count())
		var n := int(ceilf(float(e.base) * pow(float(players), float(cfg.get("players_power", 0.7))) / 5.0)) * 5
		orders.append({"id": _next_id, "item": str(e.item), "n": n, "got": 0, "due": elapsed + float(cfg.get("minutes", 20)) * 60.0, "reward": roundi(float(n) * float(e.mark))})
		_next_id += 1

func online_count() -> int:
	if players_override >= 0: return players_override
	var n := 0
	for p: PlayerInfo in Game.players.values(): if p.ready: n += 1
	return n

func order_by_id(id: int) -> Dictionary:
	for o: Dictionary in orders: if int(o.id) == id: return o
	return {}

## Gives an order what the depots hold of it; a filled order pays its marks and is replaced.
func deliver_order(id: int) -> int:
	var o := order_by_id(id)
	if o.is_empty(): return 0
	var got := take_items(str(o.item), int(o.n) - int(o.got))
	o.got = int(o.got) + got
	if int(o.got) >= int(o.n):
		marks += int(o.reward)
		Game.announce("Order filled: %d %s, %d marks" % [int(o.n), FactoryItems.name_of(str(o.item)).to_lower(), int(o.reward)], Color(0.6, 1.0, 0.6), 3.0)
		_sfx("coin")
		orders.erase(o); _fill_orders()
	return got

## An order whose time ran out: what was delivered is not lost, it pays its share of the reward.
func expire_order(o: Dictionary) -> int:
	orders.erase(o)
	var pay := roundi(float(o.reward) * float(o.got) / float(maxi(1, int(o.n)))) if int(o.got) > 0 else 0
	if pay > 0:
		marks += pay
		Game.announce("Order ran out: %d of %d %s paid %d marks" % [int(o.got), int(o.n), FactoryItems.name_of(str(o.item)).to_lower(), pay], Color(1.0, 0.85, 0.4), 3.0)
	return pay

## Pays marks for the position of the next deep vein nobody has found; returns the text for the player or "".
func survey(p: PlayerInfo) -> String:
	var cost := int(MlData.data().get("survey_marks", 50))
	if marks < cost: return "A deep vein survey costs %d marks (you have %d)" % [cost, marks]
	var best: Dictionary = {}
	var bd := 1e9
	for b: Dictionary in _deep:
		var c: Vector3i = b.c
		var known := false
		for r: Array in revealed: if r[0] == c.x and r[1] == c.z: known = true
		if known: continue
		var d := Vector2(c.x, c.z).distance_to(Vector2(p.position.x, p.position.z))
		if d < bd: bd = d; best = b
	if best.is_empty(): return "Every deep vein of this world is already known"
	marks -= cost
	var c2: Vector3i = best.c
	var item := str(FactoryItems.source_of(str(best.kind)).get("item", best.kind))
	revealed.append([c2.x, c2.z, item])
	var text := "Deep %s vein surveyed at x %d, z %d, about %d blocks down. It never runs out; a drill takes half speed from it." % [FactoryItems.name_of(item).to_lower(), c2.x, c2.z, int(world.map.surface_y(c2.x, c2.z)) - c2.y]
	world.ping.notify(p.id, text, Vector3(c2.x + 0.5, world.map.surface_y(c2.x, c2.z) + 1.0, c2.z + 0.5))
	return text

# --- the board window -------------------------------------------------------------------------------------------------------------

## Called by FactoryManager when E hits the board machine.
func board_use(p: PlayerInfo) -> bool:
	Net.send(p.id, FMsg.BOARD, [world.session, board_info()])
	return true

func board_info() -> Dictionary:
	var ph: Array = MlData.phases()
	var g := goods()
	var rows: Array = []
	for i: String in g: rows.append([i, int(delivered.get(i, 0)), int(g[i]), stock(i)])
	var ords: Array = []
	for o: Dictionary in orders: ords.append([int(o.id), str(o.item), int(o.got), int(o.n), int(maxf(0.0, float(o.due) - elapsed)), int(o.reward), stock(str(o.item))])
	return {"phase": lh_phase, "phases": ph.size(), "name": str(ph[lh_phase].name) if lh_phase < ph.size() else "The beam is lit", "unlocks": str(ph[lh_phase].unlocks) if lh_phase < ph.size() else "",
		"goods": rows, "orders": ords, "marks": marks, "survey": int(MlData.data().get("survey_marks", 50)), "revealed": revealed, "tier": tier, "won": won,
		"won_min": roundi(won_s / 60.0), "first": first_done}

func _sv_board_act(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var near := false
	for bm: FMachine in world.factory.machines.values():
		var bp: Prop = world.props.get_prop(bm.pid) if bm.logic == "board" else null
		if bp != null and p != null and bp.global_position.distance_to(p.position + Vector3.UP) <= BOARD_REACH: near = true
	if p == null or not near: return
	match d[0]:
		"deliver":
			var took := deliver_phase(p)
			if took.is_empty(): world.ping.notify(peer, "The depots hold none of the goods the Lighthouse asks for")
			else: world.ping.notify(peer, "Delivered %s to the Lighthouse" % MlData.cost_text(took))
		"order":
			var got := deliver_order(int(d[1]))
			world.ping.notify(peer, "Delivered %d to the order" % got if got > 0 else "The depots hold none of it")
		"survey": world.ping.notify(peer, survey(p))
	if d[0] != "close": Net.send(peer, FMsg.BOARD, [world.session, board_info()])
	push_state()

# --- the clock, the HUD line, the state sent to clients -----------------------------------------------------------------------------------

func tick(dt: float) -> void:
	if not _placed and _first_tick: _first_tick = false; _placed = _ensure_fixtures()
	elapsed += dt
	_t += dt
	if _t < 1.0: return
	_t = 0.0
	if not _placed: _placed = _ensure_fixtures()
	for o: Dictionary in orders.duplicate():
		if elapsed > float(o.due): expire_order(o)
	_fill_orders()
	if not first_done and (lh_phase >= 1 or stock("iron_plate") >= int(MlData.first_goods().get("iron_plate", 20))):
		first_done = true
		Game.announce("First goods in the depot. The Lighthouse is waiting at the board.", Color(0.6, 1.0, 0.6), 3.0)
	_refresh_objective()

func _has_machine(kind: String, pred := Callable()) -> bool:
	for m: FMachine in world.factory.machines.values():
		if m.kind == kind and (not pred.is_valid() or pred.call(m)): return true
	return false

## The one goal line on the HUD: the guide of the first minutes, then the Lighthouse goals.
func goal_line() -> String:
	if not first_done:
		var need := int(MlData.first_goods().get("iron_plate", 20))
		if not _has_machine("drill"): return "Place a Drill ({spawn_menu}, Logic tab) on the dark iron ore east of the clearing"
		if not _has_machine("drill", func(m: FMachine) -> bool: return m.heat_left() > 0.0 or m.working):
			return "Fuel the Drill: break the black coal ore or take coal from the Depot, then open the Drill with {use}"
		if not _has_machine("smelter"): return "Place a Smelter and lay belts from the Drill to it (Conveyor Belt tool)"
		return "Deliver %d iron plates to the Depot: %d / %d" % [need, mini(stock("iron_plate"), need), need]
	if lh_phase >= MlData.phases().size(): return "The Lighthouse is lit. Keep filling orders ({use} at the board): marks buy deep vein surveys"
	var g := goods()
	var parts: Array[String] = []
	for i: String in g: parts.append("%s %d/%d" % [FactoryItems.name_of(i).to_lower(), int(delivered.get(i, 0)), int(g[i])])
	return "Lighthouse %d/%d, %s: %s (deliver at the board)" % [lh_phase + 1, MlData.phases().size(), str(MlData.phases()[lh_phase].name), ", ".join(parts)]

func _refresh_objective(force := false) -> void:
	var line := goal_line()
	if line == _last_obj and not force: return
	_last_obj = line; objective = line
	push_state()

func state() -> Dictionary:
	var s := super()
	var keys := {}
	for i: String in MlData.data().get("phases", [])[mini(lh_phase, MlData.phases().size() - 1)].get("goods", {}): keys[i] = true
	for pr: Dictionary in MlData.data().get("prices", {}).values(): for i: String in pr: keys[i] = true
	for o: Dictionary in orders: keys[o.item] = true
	var st := {}
	var all := stock_all() if world != null and world.factory != null else {}
	for i: String in keys: st[i] = int(all.get(i, 0))
	s["ml"] = {"phase": lh_phase, "tier": tier, "won": won, "marks": marks, "stock": st, "hint": not first_done and not _has_machine("drill")}
	return s

## The line under the spawn menu: the stock of the depots.
func depot_line() -> String:
	var ml: Dictionary = Game.mode_state.get("ml", {})
	var parts: Array[String] = []
	for i: String in (ml.get("stock", {}) as Dictionary):
		if int(ml.stock[i]) > 0: parts.append("%d %s" % [int(ml.stock[i]), FactoryItems.name_of(i).to_lower()])
	return "Tier %d.  Depot: %s" % [int(ml.get("tier", 1)), ", ".join(parts) if not parts.is_empty() else "empty"]
