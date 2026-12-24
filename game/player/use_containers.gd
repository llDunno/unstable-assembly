class_name UseContainers
extends RefCounted
## Chests, trunks, barrels, boxes, crates, fridges and cabinets that hold props (docs/DEPTH.md item 236). A stored prop leaves
## the world: it stops counting against the prop caps, adds its mass to the container and is kept as a stack
## [definition, tint, count]. At most 24 stacks and half of the box volume. When the container breaks, what the caps
## allow spills out (96 props at most, a dozen per physics step, so a full barrel never stalls the server); the rest is gone. One player looks inside at a time. Server side; the viewer gets the grid.
const MAX_VIEW_DIST := 5.5
const SPILL_SPEED := 2.5
const SPILL_PER_STEP := 12    ## props a broken container lets out per physics step
const MAX_SPILL := 96         ## props one break spills at most

class Box extends RefCounted:
	var stacks: Array = []        ## [[def_id, tint, count], ...]
	var base_mass := 0.0

var boxes := {}      ## pid -> Box
var viewer := {}     ## pid -> peer looking inside
var viewing := {}    ## peer -> pid
var _spill_q: Array[Dictionary] = []   ## broken containers waiting to spill
var verbs: UseVerbs
var world: World

func _init(v: UseVerbs) -> void:
	verbs = v; world = v.world

func box_of(pid: int) -> Box:
	return boxes.get(pid)

func stacks_of(pid: int) -> Array:
	var b: Box = boxes.get(pid)
	return b.stacks if b != null else []

func item_count(pid: int) -> int:
	var n := 0
	for s: Array in stacks_of(pid): n += int(s[2])
	return n

func used_volume(pid: int) -> float:
	var v := 0.0
	for s: Array in stacks_of(pid): v += UseData.volume(s[0]) * int(s[2])
	return v

func stored_mass(pid: int) -> float:
	var m := 0.0
	for s: Array in stacks_of(pid): m += float(Registry.prop(s[0]).get("mass", 1.0)) * int(s[2])
	return m

## Server: peer opens `prop`. Returns "" and sends the grid, or the reason it did not open.
func open(p: PlayerInfo, prop: Prop) -> String:
	if not world.mode.can_use_verb(p, "open", prop): return "Not in this mode"
	if not verbs.can_open(p, prop): return "Locked"
	var cur: int = viewer.get(prop.pid, 0)
	if cur != 0 and cur != p.id and Game.players.has(cur) and Game.players[cur].alive: return "%s is using it" % Game.players[cur].name
	close(p.id)
	viewer[prop.pid] = p.id; viewing[p.id] = prop.pid
	verbs.set_bit(prop.pid, UseVerbs.VIEWED, true)
	_send_view(p.id, prop.pid)
	return ""

## Server: the panel of `peer` closed, or must close.
func close(peer: int, tell := false) -> void:
	var pid: int = viewing.get(peer, 0)
	if pid == 0: return
	viewing.erase(peer)
	if viewer.get(pid, 0) == peer:
		viewer.erase(pid)
		verbs.set_bit(pid, UseVerbs.VIEWED, false)
	if tell: Net.send(peer, UseVerbs.CONT_CLOSE, [pid])

func _send_view(peer: int, pid: int) -> void:
	var prop := world.props.get_prop(pid)
	if prop == null: return
	Net.send(peer, UseVerbs.CONT_VIEW, [pid, UseData.container(prop.def_id), stacks_of(pid).duplicate(true), used_volume(pid), UseData.capacity(prop.def_id), int(UseData.cont_num("max_stacks")), stored_mass(pid)])

## Server, every physics step: close the panel of anyone who walked away, died or sat down.
func tick() -> void:
	_spill_step()
	for peer: int in viewing.keys():
		var p: PlayerInfo = Game.players.get(peer)
		var prop := world.props.get_prop(viewing[peer])
		if p == null or not p.alive or prop == null or p.vehicle != 0 or world.players.eye(p).distance_to(prop.global_position) > MAX_VIEW_DIST + prop.radius():
			close(peer, true)

func _reach_ok(p: PlayerInfo, prop: Prop) -> bool:
	return world.players.eye(p).distance_to(prop.global_position) <= MAX_VIEW_DIST + prop.radius()

## Server: take `count` items out of stack `index`. They appear in front of the container, owned by the taker.
func take(p: PlayerInfo, pid: int, index: int, count: int) -> void:
	var prop := world.props.get_prop(pid)
	var b: Box = boxes.get(pid)
	if prop == null or b == null or viewing.get(p.id, 0) != pid or index < 0 or index >= b.stacks.size() or not _reach_ok(p, prop): return
	var s: Array = b.stacks[index]
	count = clampi(count, 1, int(s[2]))
	var made := 0
	var toward := (p.position - prop.global_position) * Vector3(1, 0, 1)
	toward = toward.normalized() if toward.length() > 0.05 else Vector3.BACK
	var out := prop.global_position + toward * (maxf(prop.size.x, prop.size.z) * 0.5 + 0.45) + Vector3.UP * 0.3
	for i in count:
		if world.props.count_for(p.id) >= world.mode.max_props() or world.props.props.size() >= int(Config.sv("max_props_total", 400)):
			Net.send(p.id, UseVerbs.MSG, ["Prop limit reached %d/%d" % [world.props.count_for(p.id), world.mode.max_props()], 1])
			break
		var spot := out + Vector3(randf_range(-0.12, 0.12), 0.05 * i, randf_range(-0.12, 0.12))
		var np := world.props.spawn(s[0], Transform3D(Basis(Vector3.UP, randf() * TAU), spot), p.id)
		if np == null: break
		if int(s[1]) > 0: world.props.set_tint(np, int(s[1]))
		np.linear_velocity = toward * 1.2 + Vector3.UP * 1.5
		made += 1
	if made == 0: return
	s[2] = int(s[2]) - made
	if int(s[2]) <= 0: b.stacks.remove_at(index)
	_changed(prop)

## Server: put the prop `ppid` into container `pid`. Returns "" or the reason it did not fit.
func store(p: PlayerInfo, pid: int, ppid: int) -> String:
	var prop := world.props.get_prop(pid)
	var item := world.props.get_prop(ppid)
	if prop == null or item == null or item == prop or not _reach_ok(p, prop): return "Too far"
	if viewing.get(p.id, 0) != pid and not _carried_by(p, ppid): return "Open it first"
	return put(p, prop, item)

func _carried_by(p: PlayerInfo, ppid: int) -> bool:
	return verbs.carry.carried_by(p.id) == ppid

## Server: moves `item` into the container prop on behalf of `p`. Used by the panel and by dropping a carried prop on it.
func put(p: PlayerInfo, prop: Prop, item: Prop) -> String:
	var def_id := item.def_id
	if not verbs.can_open(p, prop): return "Locked"
	if not world.mode.can_use_verb(p, "open", prop): return "Not in this mode"
	if not UseData.storable(def_id): return "That does not go in a %s" % UseData.container(prop.def_id).to_lower()
	if not world.props.may_modify(p, item): return "Not yours"
	if item.user_frozen or (item.held_by != 0 and item.held_by != p.id): return "Cannot take that"
	if item.global_position.distance_to(prop.global_position) > 4.5 + prop.radius(): return "Too far from the %s" % UseData.container(prop.def_id).to_lower()
	if world.constraints.connected_props(item.pid).size() > 1: return "Detach it first"
	var cap := UseData.capacity(prop.def_id)
	var b: Box = boxes.get(prop.pid)
	if b == null:
		b = Box.new(); b.base_mass = prop.mass; boxes[prop.pid] = b
	if used_volume(prop.pid) + UseData.volume(def_id) > cap + 0.0001: return "Not enough room"
	var slot := -1
	for i in b.stacks.size():
		var s: Array = b.stacks[i]
		if s[0] == def_id and int(s[1]) == item.tint and int(s[2]) < int(UseData.cont_num("stack_size")): slot = i; break
	if slot < 0 and b.stacks.size() >= int(UseData.cont_num("max_stacks")): return "All %d slots are full" % int(UseData.cont_num("max_stacks"))
	if slot >= 0: b.stacks[slot][2] = int(b.stacks[slot][2]) + 1
	else: b.stacks.append([def_id, item.tint, 1])
	verbs.carry.forget(item.pid)
	world.props.remove(item.pid)
	world.props.fx("pickup", prop.global_position)
	_changed(prop)
	return ""

func _changed(prop: Prop) -> void:
	var b: Box = boxes.get(prop.pid)
	if b != null: prop.mass = b.base_mass + stored_mass(prop.pid)
	var v: int = viewer.get(prop.pid, 0)
	if v != 0: _send_view(v, prop.pid)

## Server: the prop is gone. A broken container spills what the caps allow, a few props per physics step; the stacks are
## dropped either way.
func removed(prop: Prop) -> void:
	var pid := prop.pid
	var b: Box = boxes.get(pid)
	var v: int = viewer.get(pid, 0)
	if v != 0: close(v, true)
	if b == null: return
	boxes.erase(pid)
	if not prop.broken or b.stacks.is_empty(): return
	var left := MAX_SPILL
	for s: Array in b.stacks:
		var n := mini(int(s[2]), left)
		if n > 0: _spill_q.append({"def": s[0], "tint": int(s[1]), "n": n, "pos": prop.global_position, "owner": prop.owner_peer, "size": prop.size})
		left -= n
		if left <= 0: break

## Server, every physics step: lets the next few spilled props out.
func _spill_step() -> void:
	var cap := int(Config.sv("max_props_total", 400))
	var budget := SPILL_PER_STEP
	while budget > 0 and not _spill_q.is_empty():
		var job: Dictionary = _spill_q[0]
		if world.props.props.size() >= cap: _spill_q.clear(); return
		var size: Vector3 = job.size
		var ang := randf() * TAU
		var r := randf_range(0.0, maxf(size.x, size.z) * 0.4)
		var spot: Vector3 = job.pos + Vector3(cos(ang) * r, 0.25 + 0.08 * (int(job.n) % 6), sin(ang) * r)
		var np := world.props.spawn(job.def, Transform3D(Basis(Vector3.UP, randf() * TAU), spot), job.owner)
		if np == null: _spill_q.clear(); return
		if int(job.tint) > 0: world.props.set_tint(np, int(job.tint))
		np.linear_velocity = Vector3(cos(ang), 0.6, sin(ang)) * randf_range(0.8, SPILL_SPEED)
		np.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
		job.n = int(job.n) - 1
		if int(job.n) <= 0: _spill_q.pop_front()
		budget -= 1

# --- save and load -------------------------------------------------------------------------------

func save(pid: int) -> Array:
	var out: Array = []
	for s: Array in stacks_of(pid): out.append([s[0], int(s[1]), int(s[2])])
	return out

func load_state(pid: int, stacks: Array) -> void:
	var prop := world.props.get_prop(pid)
	if prop == null or UseData.container(prop.def_id) == "": return
	var b := Box.new(); b.base_mass = prop.mass
	for s: Array in stacks:
		if Registry.has_prop(str(s[0])) and UseData.storable(str(s[0])) and b.stacks.size() < int(UseData.cont_num("max_stacks")):
			b.stacks.append([str(s[0]), int(s[1]), int(s[2])])
	boxes[pid] = b
	_changed(prop)
