class_name V4Grid
extends RefCounted
## Last Stand, variant "Keep The Lights On" (idea 128): the Bunker runs on a real circuit of the electricity system (sim/sim_electric.gd).
## A generator (a Spark gadget on a wooden pedestal, switched by the Power switch of the generator room) feeds a trunk of cable props along the
## hall and a feed of cable props into every other room; every lamp of the bunker is wired to the cable nearest to it. The cables are real props
## (they can be shot, blasted or chewed through), the joints between them are electric links (`SimElectric.set_links`), so a broken cable cuts
## off everything behind it and the lamps and machines of those rooms go dark. One zombie in each round is a cable chewer: it ignores the
## crew, walks to the nearest cable it can reach and bites it through. A gap is repaired by holding E next to it for REPAIR_S seconds.
## Server only; clients read the summary in `state()` (V4GridView draws it).
const SPARK := "gadget_spark"
const LAMP := "gadget_lamp"
const CABLE_Y := 12.6
const PEDESTAL := Vector3i(80, 10, 54)
const REPAIR_S := 2.0
const REPAIR_REACH := 3.2
const CHEW_REACH := 2.1
const CHEW_GAP := 1.3
const TICK := 0.25
const REPAIR_POINTS := 30
const ROOM_FEEDS := {"mess": [63.0, "hall"], "armory": [63.0, "hall"], "barracks": [48.0, "hall"], "dorm": [56.0, "mess"], "store": [71.0, "mess"]}

var mode: Node                      ## the mode: earn(peer, points), note(p, text, kind), note_all(text, kind), mark_dirty()
var lay: Dictionary                 ## the Bunker's layout
var open_rooms: Dictionary          ## rooms the zombies can reach (Last Stand); empty where nobody chews
var opts: Dictionary                ## breaker: bool (a Breaker prop between generator and base), console: bool (cables to the console corner of the storage room)
var world: World
var el: SimElectric
var slots: Array[Dictionary] = []   ## {idx, room, def, pos, yaw, pid, up, lamps[pids], floor_pt}
var lamps: Array[Dictionary] = []   ## {pid, room, pos, slot}
var spark_pid := 0
var breaker_slot := -1
var console_slots: Array[int] = []   ## the cables of the console branch, nearest to the base first
var console_pos := Vector3.ZERO
var cuts := 0
var repairs := 0
var chewers := {}                   ## nid -> {slot, bite}
var _acc := 0.0
var _room_live := {}                ## room -> bool
var _rep := {}                      ## peer -> {slot, t, last}
var _lamps_on := 0
var _lit: Array[Dictionary] = []    ## the glowing blocks of the base (lamp, neon): {c, on, off, room}; they go dark with the room's current
var _dark_rooms := {}               ## room -> true while its lit blocks are swapped for the dead ones
var _age := 0.0

func _init(m: Node, lay_: Dictionary, open_: Dictionary, options := {}) -> void:
	mode = m; world = m.world; el = world.sim.electric; lay = lay_; open_rooms = open_; opts = options

# --- building ----------------------------------------------------------------------------------------------------------------------
## Server, once when the round starts: ceiling pipes stop conducting, the generator and the cables are put in place and linked.
func build(rooms: Dictionary) -> void:
	_insulate_pipes()
	world.voxels.set_block(PEDESTAL, Registry.block_id("planks"), 0)
	var sp := world.props.spawn(SPARK, MapUtil.prop_xf(SPARK, Vector3(PEDESTAL.x + 0.5, PEDESTAL.y + 1.0, PEDESTAL.z + 0.5)), 0, true)
	spark_pid = sp.pid if sp != null else 0
	_plan(rooms)
	for s: Dictionary in slots: _place(s)
	_find_lamps()
	_find_lit_blocks()
	_relink_all()
	var g: Gadget = world.logic.gadgets.get(spark_pid)
	if g != null: world.logic.deliver(g, "Enable", 0.0, "number", 0)   # the generator waits for the switch

## The pipes under the ceiling are decoration here: black plastic does not carry current, so only the cables do.
func _insulate_pipes() -> void:
	var metal := Registry.block_id("metal"); var black := Registry.block_id("black")
	for z in range(44, 84):
		for x in range(40, 88):
			var c := Vector3i(x, 13, z)
			if world.voxels.get_block(c) == metal: world.voxels.set_block(c, black, 0)

func _plan(rooms: Dictionary) -> void:
	slots.clear()
	var gen_up := -2
	if opts.get("breaker", false):   # next to the power switch on the north wall of the generator room: everything the generator feeds hangs behind it
		breaker_slot = _slot("gen", "gadget_breaker", Vector3(81.3, 11.3, 46.35), 0.0, -2)
		slots[breaker_slot].kind = "breaker"
		slots[breaker_slot].floor_pt = Vector3(81.3, 10.0, 47.6)
		gen_up = breaker_slot
	var g1 := _slot("gen", "cable_4", Vector3(78.5, CABLE_Y, 54.5), PI * 0.5, gen_up)
	var g2 := _slot("gen", "cable_4", Vector3(78.5, CABLE_Y, 57.0), 0.0, g1)
	var trunk_up := g2
	var hall: Rect2i = rooms.hall.rect
	var hz := float(hall.position.y) + 0.8
	var centers: Array[float] = []
	var cx := 82.0
	while cx > float(hall.position.x) + 3.0: centers.append(cx); cx -= 4.0
	var attach := 0
	for i in centers.size(): if absf(centers[i] - 78.5) < absf(centers[attach] - 78.5): attach = i
	var hidx: Array[int] = []
	for i in centers.size(): hidx.append(_slot("hall", "cable_4", Vector3(centers[i], CABLE_Y, hz), PI * 0.5, -1))
	for i in centers.size():
		slots[hidx[i]].up = trunk_up if i == attach else (hidx[i + 1] if i < attach else hidx[i - 1])
	for id: String in ["mess", "armory", "barracks", "dorm", "store"]:
		var r: Rect2i = rooms[id].rect
		var door_x: float = ROOM_FEEDS[id][0]
		var from: String = ROOM_FEEDS[id][1]
		var zf := float(r.position.y) + 1.5 if id in ["mess", "dorm", "store"] else float(r.position.y + r.size.y) - 2.0
		var mine: Array[int] = []
		for k in 3: mine.append(_slot(id, "cable_4", Vector3(float(r.position.x) + 2.0 + 4.0 * k, CABLE_Y, zf), PI * 0.5, -1))
		mine.sort_custom(func(a: int, b: int) -> bool: return absf(slots[a].pos.x - door_x) < absf(slots[b].pos.x - door_x))
		var base := _nearest(from, door_x)
		slots[mine[0]].up = base
		for k in range(1, mine.size()): slots[mine[k]].up = mine[k - 1]
		if id == "store" and opts.get("console", false):
			var tail: int = mine[mine.size() - 1]
			var prev := tail
			for zc: float in [72.5, 76.5, 80.0]:
				prev = _slot("store", "cable_4", Vector3(84.4, CABLE_Y, zc), 0.0, prev)
				console_slots.append(prev)
			console_pos = Vector3(84.0, 10.0, 80.4)

func _slot(room: String, def: String, pos: Vector3, yaw: float, up: int) -> int:
	var half := float(Registry.prop_size(def).z) * 0.5
	var fp := pos - Vector3(0, CABLE_Y - 10.0, 0)
	slots.append({"kind": "cable", "idx": slots.size(), "room": room, "def": def, "pos": pos, "yaw": yaw, "pid": 0, "up": up, "lamps": [], "floor_pt": fp, "half": half})
	return slots.size() - 1

func _nearest(room: String, x: float) -> int:
	var best := -1
	for s: Dictionary in slots:
		if s.room != room: continue
		if best < 0 or absf(s.pos.x - x) < absf(slots[best].pos.x - x): best = s.idx
	return best

func _place(s: Dictionary) -> void:
	var pr := world.props.spawn(s.def, Transform3D(Basis(Vector3.UP, s.yaw), s.pos), 0, true)
	s.pid = pr.pid if pr != null else 0

func _find_lamps() -> void:
	lamps.clear()
	for pr: Prop in world.props.props.values():
		if pr.def_id != LAMP: continue
		var p := pr.global_position
		var room := _room_at(p)
		var best := -1
		for s: Dictionary in slots:
			if s.room != room or s.kind != "cable": continue
			if best < 0 or Vector2(s.pos.x - p.x, s.pos.z - p.z).length() < Vector2(slots[best].pos.x - p.x, slots[best].pos.z - p.z).length(): best = s.idx
		lamps.append({"pid": pr.pid, "room": room, "pos": p, "slot": best})
		if best >= 0: (slots[best].lamps as Array).append(pr.pid)

func _room_at(p: Vector3) -> String:
	for id: String in lay.rooms:
		if (lay.rooms[id].rect as Rect2i).has_point(Vector2i(floori(p.x), floori(p.z))): return id
	return "hall"

# --- links --------------------------------------------------------------------------------------------------------------------------
func _alive(i: int) -> bool: return i >= 0 and slots[i].pid != 0 and world.props.get_prop(slots[i].pid) != null

func _relink_all() -> void:
	for s: Dictionary in slots: _relink(s)

## Links of one cable: the cable before it (or the generator), the cables behind it and the lamps hanging on it.
func _relink(s: Dictionary) -> void:
	if not _alive(s.idx): return
	var others: Array = []
	if s.up == -2:
		if spark_pid != 0: others.append(spark_pid)
	elif _alive(s.up): others.append(slots[s.up].pid)
	for o: Dictionary in slots: if o.up == s.idx and _alive(o.idx): others.append(o.pid)
	for l: int in s.lamps: others.append(l)
	el.set_links(s.pid, others)

func slot_of(pid: int) -> int:
	for s: Dictionary in slots: if s.pid == pid: return s.idx
	return -1

## A prop left the world: if it was one of our cables, the neighbours forget it and the gap is announced.
func prop_removed(pr: Prop) -> void:
	var i := slot_of(pr.pid)
	if i < 0: return
	slots[i].pid = 0
	cuts += 1
	for o: Dictionary in slots: if o.up == i or slots[i].up == o.idx: _relink(o)
	Net.broadcast(V4Msg.GRID, [world.session, "cut", slots[i].pos, i, cuts], Proto.CH_CTRL)
	Net.broadcast(PMsg.FX, ["spark", slots[i].pos, Vector3.UP], Proto.CH_SNAP)
	mode.mark_dirty()

# --- repair -------------------------------------------------------------------------------------------------------------------------
## The gap nearest to the player within reach, or -1.
func gap_near(p: PlayerInfo) -> int:
	var best := -1
	var bd := REPAIR_REACH
	for s: Dictionary in slots:
		if _alive(s.idx): continue
		var d: float = (s.pos as Vector3).distance_to(p.position + Vector3.UP * 1.4)
		if d < bd: bd = d; best = s.idx
	return best

## Hold E: one call per hold message (or, with `tap`, one per press of E, each worth `dt` seconds). Returns true when it was used on a gap.
func hold(p: PlayerInfo, dt: float, tap := false) -> bool:
	var i := gap_near(p)
	if i < 0: _rep.erase(p.id); return false
	var now_ms := Time.get_ticks_msec()
	for z: Npc in world.npcs.list():
		if chewers.has(z.nid) and z.pos.distance_to(slots[i].floor_pt) < 2.5: mode.note(p, "The chewer is still at the cable", 2); return true
	var r: Dictionary = _rep.get(p.id, {})
	if r.is_empty() or int(r.slot) != i or now_ms - int(r.last) > (4000 if tap else 700): r = {"slot": i, "t": 0.0, "last": now_ms}
	r.t = float(r.t) + dt; r.last = now_ms
	_rep[p.id] = r
	if float(r.t) >= REPAIR_S * Config.rule_scale:
		_rep.erase(p.id)
		_mend(i, p)
	return true

func _mend(i: int, p: PlayerInfo) -> void:
	var s: Dictionary = slots[i]
	if _alive(i): return
	_place(s)
	for o: Dictionary in slots: if o.idx == i or o.up == i or s.up == o.idx: _relink(o)
	repairs += 1
	mode.earn(p.id, REPAIR_POINTS)
	Net.broadcast(V4Msg.GRID, [world.session, "mend", s.pos, i, repairs], Proto.CH_CTRL)
	mode.note_all("%s mended a cable" % p.name, 1)
	mode.mark_dirty()

func repair_progress(p: PlayerInfo) -> float:
	var r: Dictionary = _rep.get(p.id, {})
	return 0.0 if r.is_empty() else clampf(float(r.t) / (REPAIR_S * Config.rule_scale), 0.0, 1.0)

# --- chewers ------------------------------------------------------------------------------------------------------------------------
func add_chewer(n: Npc) -> void: chewers[n.nid] = {"slot": -1, "bite": 0.0}

func forget_chewer(nid: int) -> void: chewers.erase(nid)

## Every 0.25 s: powered rooms, lamps, and every chewer walks to a cable and bites it.
func tick(dt: float) -> void:
	_acc += dt
	if _acc < TICK: return
	var step := _acc; _acc = 0.0
	_age += step
	_rooms()
	for nid: int in chewers.keys():
		var n: Npc = world.npcs.get_npc(nid)
		if n == null or not n.alive: chewers.erase(nid); continue
		_chew(n, chewers[nid], step)

func _reachable(room: String) -> bool: return open_rooms.has(room)

func _pick(n: Npc) -> int:
	var best := -1
	var bd := 1e9
	for s: Dictionary in slots:
		if not _alive(s.idx) or not _reachable(s.room): continue
		var d := Vector2(s.pos.x - n.pos.x, s.pos.z - n.pos.z).length()
		if d < bd: bd = d; best = s.idx
	return best

func _chew(n: Npc, c: Dictionary, dt: float) -> void:
	if int(c.slot) < 0 or not _alive(int(c.slot)):
		c.slot = _pick(n)
		if int(c.slot) < 0:
			if n.to_point: world.npcs.retarget(n, false)   # nothing left to bite: an ordinary zombie
			return
		world.npcs.retarget(n, true, slots[int(c.slot)].floor_pt)
	var s: Dictionary = slots[int(c.slot)]
	c.bite = float(c.bite) - dt
	if Vector2(s.pos.x - n.pos.x, s.pos.z - n.pos.z).length() > CHEW_REACH or absf(n.pos.y - 10.0) > 3.0: return
	if float(c.bite) > 0.0: return
	if n.state == Npc.S.BREAK or n.state == Npc.S.ATTACK: return
	var pr := world.props.get_prop(s.pid)
	if pr == null: return
	c.bite = CHEW_GAP
	n.prop_target = pr   # the npc code swings, and hurts the prop with the block damage of its kind
	world.npcs._begin_attack(n, Npc.S.BREAK)

# --- state --------------------------------------------------------------------------------------------------------------------------
func _rooms() -> void:
	var live := {}
	var lit := 0
	for l: Dictionary in lamps:
		var on := el.is_live(l.pid) and el.supplied(l.pid) > 0.5
		if on: lit += 1; live[l.room] = true
	for s: Dictionary in slots: if _alive(s.idx) and el.is_live(s.pid): live[s.room] = true
	var changed := lit != _lamps_on or live != _room_live
	_lamps_on = lit
	_room_live = live
	if changed: mode.mark_dirty()
	if _age > 1.5: _darken(live)

## The emissive blocks of the building (ceiling lamps, neon strips, door frames, the crate lid) are part of its lighting: they are looked up once.
func _find_lit_blocks() -> void:
	_lit.clear()
	var ids := {}
	for k: String in ["lamp", "neon_pink", "neon_cyan"]: ids[Registry.block_id(k)] = [Registry.block_id(k), Registry.block_id(k + "_off")]
	var lo := Vector2i(999, 999); var hi := Vector2i(-999, -999)
	for id: String in lay.rooms:
		var r: Rect2i = lay.rooms[id].rect
		lo = Vector2i(mini(lo.x, r.position.x), mini(lo.y, r.position.y)); hi = Vector2i(maxi(hi.x, r.end.x), maxi(hi.y, r.end.y))
	for z in range(maxi(0, lo.y - 4), mini(world.voxels.size.z, hi.y + 5)):
		for x in range(maxi(0, lo.x - 4), mini(world.voxels.size.x, hi.x + 5)):
			for y in range(9, 19):
				var b := world.voxels.get_block(Vector3i(x, y, z))
				if b != 0 and ids.has(b) and ids[b][1] > 0: _lit.append({"c": Vector3i(x, y, z), "on": ids[b][0], "off": ids[b][1], "room": _room_at(Vector3(x + 0.5, y, z + 0.5))})

## Rooms without current lose their glowing blocks (dead twins without emission), rooms that get current again get them back.
func _darken(live: Dictionary) -> void:
	for room: String in lay.rooms:
		var dark := not live.has(room)
		if bool(_dark_rooms.get(room, false)) == dark: continue
		if dark: _dark_rooms[room] = true
		else: _dark_rooms.erase(room)
		for l: Dictionary in _lit:
			if l.room == room: world.voxels.set_block(l.c, l.off if dark else l.on, 0)

## Blocks that are dark right now.
func dark_blocks() -> int:
	var n := 0
	for l: Dictionary in _lit: if _dark_rooms.has(l.room): n += 1
	return n

## The console is powered while the last cable of its branch is live.
func console_live() -> bool:
	if console_slots.is_empty(): return false
	var last: Dictionary = slots[console_slots[console_slots.size() - 1]]
	return _alive(last.idx) and el.is_live(last.pid) and el.supplied(last.pid) > 0.5

## Server: open (false) or close (true) the Breaker between the generator and the base.
func set_breaker(closed: bool) -> void:
	if breaker_slot < 0 or not _alive(breaker_slot): return
	var g: Gadget = world.logic.gadgets.get(slots[breaker_slot].pid)
	if g != null: world.logic.deliver(g, "Closed", 1.0 if closed else 0.0, "number", 0)

func breaker_closed() -> bool:
	if breaker_slot < 0 or not _alive(breaker_slot): return false
	var g: Gadget = world.logic.gadgets.get(slots[breaker_slot].pid)
	return g != null and float(g.ins.get("Closed", 1.0)) != 0.0

## A cable within `r` metres of `pos` has current.
func live_near(pos: Vector3, r: float) -> bool:
	for s: Dictionary in slots:
		if s.kind == "cable" and _alive(s.idx) and (s.pos as Vector3).distance_to(pos) <= r and el.is_live(s.pid): return true
	return false

func generator_on() -> bool: return spark_pid != 0 and el.is_live(spark_pid)

## A room (or the generator room, the hall) that has current. The machines of a room and the crate of the hall work only while it has.
func room_live(room: String) -> bool: return bool(_room_live.get(room, false))

func lamps_on() -> int: return _lamps_on

func cables_alive() -> int:
	var n := 0
	for s: Dictionary in slots: if _alive(s.idx): n += 1
	return n

func state() -> Dictionary:
	var gaps := []
	for s: Dictionary in slots: if not _alive(s.idx): gaps.append([s.idx, s.pos])
	var rooms := {}
	for id: String in _room_live: rooms[id] = true
	return {"gen": generator_on(), "lamps": _lamps_on, "lamps_total": lamps.size(), "cables": cables_alive(), "cables_total": slots.size(), "gaps": gaps,
		"chewers": chewers.keys(), "rooms": rooms, "dark": 1.0 - float(_lamps_on) / maxf(1.0, float(lamps.size()))}
