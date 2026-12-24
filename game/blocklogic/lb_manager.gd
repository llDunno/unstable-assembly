class_name LbManager
extends Node
## Logic blocks (moonshot 18), server side, one per World (`world.lblocks`). Wire, switch, lamp, AND, OR, XOR, NOT and delay blocks carry signals through the terrain
## without chips and without code; a gadget joins them through the Block port (data/gadgets_v2.json, kind `blockport`). Nothing is sent over the network: the blocks'
## state is in their ids (LbDefs), so the voxel sync shows it to everyone, late joiners included, and the world file keeps it.
##
## Rules. A *net* is a connected group of wire blocks and is one conductor: it is high when any driver touching it is high. Drivers: a switch that is on (any side),
## the front of a gate or delay whose output is high, a block port whose Drive is not 0. A gate reads the blocks touching it on every side but its front: wires (their
## net), switches, ports, and gates or delays that face it. AND needs at least two inputs connected and all of them high, OR any, XOR an odd number, NOT none (a NOT with
## nothing connected is on). A delay repeats its input after 0.25 to 4 s. Every gate hop costs one 20 Hz step; a wire costs none.
##
## Cost, all bounded per step: at most EVAL_BUDGET gate, lamp and port evaluations (the rest wait for the next step), LABEL_BUDGET wire blocks (re)labelled into nets (cutting a wire is a job that goes on over several steps and only walks the smaller side),
## FLIP_BUDGET block ids changed to show a new state (a block flips at most every FLIP_GAP seconds, so a fast clock cannot flood the network), MAX_CELLS logic blocks in all.
## Only places that run are simulated (FactoryManager.runs_here rule: near a player, or inside a working Anchor area at 2 Hz, and overnight only when the host allowed it).
const STEP := 0.05
const EVAL_BUDGET := 4000
const LABEL_BUDGET := 300
const FLIP_BUDGET := 40
const FLIP_GAP := 0.2
const SCAN_BUDGET := 1500       ## blocks of a line looked at per step to see whether their id shows the line's state
const WAKE_STEPS := 10          ## unwatched Anchor areas are looked at every this many steps (2 Hz)
const MAX_DELAY_QUEUE := 12

class Line extends RefCounted:
	var cells: Array = []        ## wire block keys
	var level := false
	var drv := {}                ## keys of the switches, ports and gates that drive the net
	var cons := {}               ## keys of gates, lamps and ports that touch the net
	var touched := {}            ## keys of blocks next to the net that came, went or turned since drv and cons were last made right
	var vis_i := 0               ## the next cell of `cells` whose id has to be checked

var world: World
var max_cells := 30000
var kinds := {}                  ## key -> kind
var faces := {}                  ## key -> facing
var outs := {}                   ## key -> bool (switch on, gate or delay output)
var delay_i := {}                ## key -> index into LbDefs.DELAYS (only where it is not the default)
var net_of := {}                 ## wire key -> net id
var nets := {}                   ## id -> Net
var steps := 0
var evals_last := 0              ## stats: evaluations in the last step
var flips_total := 0
var dropped := 0                 ## logic blocks that did not fit under max_cells
var _next_net := 1
var _acc := 0.0
var _clock := 0.0
var _scanned := false
var _dk := PackedInt64Array()
var _dirty_gates := {}
var _dirty_nets := {}
var _dirty_lamps := {}
var _dirty_ports := {}
var _frozen: Array = []          ## [kind of work, key] waiting for their place to run
var _ops: Array = []             ## [op, key]: 0 wire added, 1 wire removed
var _job := {}                   ## the wire cut that is being worked off, empty when none
var _vis_nets := {}
var _vis_cells := {}
var _pend := {}                  ## delay key -> Array of [due step, value]
var _inp := {}                   ## delay key -> last input seen
var _flip_at := {}
var _ports := {}                 ## pid -> {key, drive, level}
var _port_at := {}               ## cell key -> pid
var _port_t := 0.0
var _sv := false

func setup(w: World) -> void:
	world = w
	_sv = Net.is_server()
	if not _sv: return
	LbDefs.ensure()
	max_cells = int(Config.sv("lb_max_cells", 30000))
	for d: Vector3i in LbDefs.DIRS: _dk.append(BeltSim.key_of(d) - BeltSim.key_of(Vector3i.ZERO))
	w.voxels.block_changed.connect(_on_block)
	w.voxels.hand_edited.connect(_on_hand)
	w.props.prop_added.connect(_on_prop)
	w.props.prop_removed.connect(_on_prop_gone)
	if w.voxels.streaming:
		w.voxels.column_added.connect(scan_column)
		w.voxels.column_dropped.connect(_drop_column)
	w.factory.register_part("lblocks", self)

# --- keys ----------------------------------------------------------------------------------------------------------------------

static func key_of(c: Vector3i) -> int: return BeltSim.key_of(c)
static func cell_of(k: int) -> Vector3i: return BeltSim.cell_of(k)
func _nb(k: int, i: int) -> int: return k + _dk[i]

func kind_at(k: int) -> int:
	var v: int = kinds.get(k, 0)
	if v != 0: return v
	return LbDefs.PORT if _port_at.has(k) else 0

func front_key(k: int) -> int: return _nb(k, int(faces.get(k, 0)))

func cell_count() -> int: return kinds.size()
func net_count() -> int: return nets.size()
## Tests and tools: is the signal at this block high? A wire: its line; a switch, gate or delay: its output; a lamp: lit.
func level_at(cell: Vector3i) -> bool:
	var k := key_of(cell)
	var kd := kind_at(k)
	if kd == LbDefs.WIRE: return bool(nets[net_of[k]].level) if net_of.has(k) else false
	if kd == LbDefs.LAMP: return LbDefs.is_on(world.voxels.get_block(cell))
	return bool(outs.get(k, false))

# --- finding the blocks that are already there ---------------------------------------------------------------------------------

func scan_all() -> void:
	var v := world.voxels
	for ck in v.nx * v.nz: scan_column(ck)

func scan_column(ck: int) -> void:
	var v := world.voxels
	var cx := ck % v.nx; var cz := ck / v.nx
	for cy in v.ny:
		var ch: VoxelWorld.Chunk = v._chunks[(cy * v.nz + cz) * v.nx + cx]
		if ch == null or ch.n <= 0 or ch.data.is_empty(): continue
		var any := false
		if ch.pal.is_empty():
			for id in range(1, LbDefs._kind.size()): if LbDefs._kind[id] != 0 and ch.data.has(id): any = true; break
		else:
			for id: int in ch.pal: if LbDefs.kind(id) != 0: any = true; break
		if not any: continue
		var o := Vector3i(cx, cy, cz) * 16
		for i in 4096:
			var b: int = ch.data[i]
			var id: int = b if ch.pal.is_empty() else ch.pal[b]
			if id == 0 or LbDefs.kind(id) == 0: continue
			_register(o + Vector3i(i & 15, i >> 8, (i >> 4) & 15), id)
	_scanned = true

func _drop_column(ck: int) -> void:
	var v := world.voxels
	var gone: Array = []
	for k: int in kinds:
		if v.region_key(cell_of(k)) == ck: gone.append(k)
	for k: int in gone: _unregister(k)

# --- the world changes ---------------------------------------------------------------------------------------------------------

func _on_block(cell: Vector3i, old: int, new: int, _by: int) -> void:
	var ko := LbDefs.kind(old); var kn := LbDefs.kind(new)
	if ko == 0 and kn == 0: return
	var k := key_of(cell)
	if ko == kn and ko != 0 and LbDefs.facing(old) == LbDefs.facing(new):
		if ko == LbDefs.SWITCH and kinds.has(k):
			var on := LbDefs.is_on(new)
			if bool(outs.get(k, false)) != on: outs[k] = on; _poke_around(k)
		elif not kinds.has(k): _register(cell, new)
		return
	if kinds.has(k): _unregister(k)
	if kn != 0: _register(cell, new)

func _register(cell: Vector3i, id: int) -> void:
	var k := key_of(cell)
	var kd := LbDefs.kind(id)
	if kinds.has(k): _unregister(k)
	if kinds.size() >= max_cells: dropped += 1; return
	kinds[k] = kd
	if LbDefs.is_facing_kind(kd): faces[k] = LbDefs.facing(id)
	match kd:
		LbDefs.WIRE: _ops.append([0, k])
		LbDefs.SWITCH: outs[k] = LbDefs.is_on(id); _poke_around(k)
		LbDefs.LAMP: _dirty_lamps[k] = true
		_: _dirty_gates[k] = true
	_topology(k); _poke_around(k)

func _unregister(k: int) -> void:
	var kd: int = kinds.get(k, 0)
	if kd == 0: return
	kinds.erase(k); faces.erase(k); outs.erase(k); _dirty_gates.erase(k); _dirty_lamps.erase(k); _pend.erase(k); _inp.erase(k); delay_i.erase(k)
	if kd == LbDefs.WIRE: _ops.append([1, k])
	_topology(k); _poke_around(k)

## A gate placed by a player's hand faces the way they look.
func _on_hand(peer: int, cell: Vector3i, _old: int, new: int) -> void:
	var kd := LbDefs.kind(new)
	if not LbDefs.is_facing_kind(kd) or LbDefs.facing(new) != 0 or LbDefs.is_on(new): return
	var p: PlayerInfo = Game.players.get(peer)
	if p == null: return
	var f := LbDefs.facing_of_yaw(p.yaw)
	if f != 0: world.voxels.set_block(cell, LbDefs.id_for(kd, f), peer)

# --- poking what has to look again -------------------------------------------------------------------------------------------

func _poke(k: int) -> void:
	match kind_at(k):
		LbDefs.WIRE:
			if net_of.has(k): _dirty_nets[net_of[k]] = true
		LbDefs.LAMP: _dirty_lamps[k] = true
		LbDefs.PORT: _dirty_ports[_port_at[k]] = true
		LbDefs.AND, LbDefs.OR, LbDefs.XOR, LbDefs.NOT, LbDefs.DELAY: _dirty_gates[k] = true

func _poke_around(k: int) -> void:
	for i in 6: _poke(_nb(k, i))

## A block next to a wire line came or went: the line has to look for its drivers and consumers again.
func _topology(k: int) -> void:
	for i in 6:
		var n := _nb(k, i)
		if kinds.get(n, 0) == LbDefs.WIRE and net_of.has(n): (nets[net_of[n]] as Line).touched[k] = true

# --- the step ---------------------------------------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not _sv: return
	_clock += dt
	if not _scanned and world.voxels.is_idle() and not world.voxels.streaming: scan_all()
	_acc += dt
	var n := 0
	while _acc >= STEP and n < 3:
		_acc -= STEP; n += 1
		_step()
	if n == 3: _acc = 0.0
	_port_t += dt
	if _port_t >= 0.5: _port_t = 0.0; _refresh_ports()

func _may(k: int) -> bool:
	var fm := world.factory
	if not fm.pause_unwatched: return true
	var c := cell_of(k)
	if fm.watched(c): return true
	return _wake and fm.anchors.covering(c) != null and (fm.anchors.online() > 0 or fm.anchors.overnight())

var _wake := false

func _step() -> void:
	steps += 1
	_wake = steps % WAKE_STEPS == 0
	if _wake and not _frozen.is_empty(): _thaw()
	var t_ops := _run_ops()
	var evals := 0
	# delays that are due
	var due: Array = []
	if not _pend.is_empty():
		for k: int in _pend.keys():
			var q: Array = _pend[k]
			while not q.is_empty() and int(q[0][0]) <= steps:
				var e: Array = q.pop_front()
				due.append([k, bool(e[1])])
			if q.is_empty(): _pend.erase(k)
	# gates read the levels of the last step, then all change together
	var work := _dirty_gates.keys()
	_dirty_gates.clear()
	var changes: Array = []
	for k: int in work:
		if evals >= EVAL_BUDGET: _dirty_gates[k] = true; continue
		var kd: int = kinds.get(k, 0)
		if kd == 0: continue
		if not _may(k): _frozen.append([0, k]); continue
		evals += 1
		var r := _read_inputs(k)
		if kd == LbDefs.DELAY:
			var inp: bool = r.high > 0
			if bool(_inp.get(k, false)) != inp:
				_inp[k] = inp
				var q: Array = _pend.get_or_add(k, [])
				if q.size() < MAX_DELAY_QUEUE: q.append([steps + maxi(1, roundi(float(LbDefs.DELAYS[int(delay_i.get(k, 1))]) / STEP)), inp])
			continue
		var nv := false
		match kd:
			LbDefs.AND: nv = r.conn >= 2 and r.high == r.conn
			LbDefs.OR: nv = r.high > 0
			LbDefs.XOR: nv = r.high % 2 == 1
			LbDefs.NOT: nv = r.high == 0
		if nv != bool(outs.get(k, false)): changes.append([k, nv])
	for e: Array in due:
		if kinds.get(e[0], 0) == LbDefs.DELAY and bool(outs.get(e[0], false)) != e[1]: changes.append(e)
	for e: Array in changes:
		outs[e[0]] = e[1]
		_poke(_nb(int(e[0]), int(faces.get(e[0], 0))))
	# nets
	var nwork := _dirty_nets.keys()
	_dirty_nets.clear()
	for id: int in nwork:
		var net: Line = nets.get(id)
		if net == null: continue
		if not net.touched.is_empty(): _refresh_net(net, id)
		if net.cells.is_empty(): continue
		if not _may(int(net.cells[0])): _frozen.append([1, id]); continue
		evals += 1
		var lv := false
		for d: int in net.drv:
			if _drives(d): lv = true; break
		if lv != net.level:
			net.level = lv; net.vis_i = 0; _vis_nets[id] = true
			for ck: int in net.cons: _poke(ck)
	# lamps
	var lwork := _dirty_lamps.keys()
	_dirty_lamps.clear()
	for k: int in lwork:
		if evals >= EVAL_BUDGET: _dirty_lamps[k] = true; continue
		if kinds.get(k, 0) != LbDefs.LAMP: continue
		if not _may(k): _frozen.append([2, k]); continue
		evals += 1
		var lit: bool = _read_inputs(k).high > 0
		if lit != LbDefs.is_on(world.voxels.get_block(cell_of(k))): _vis_cells[k] = lit
	# ports
	if not _dirty_ports.is_empty():
		var pw := _dirty_ports.keys()
		_dirty_ports.clear()
		for pid: int in pw:
			var pe: Dictionary = _ports.get(pid, {})
			if pe.is_empty(): continue
			var lv: bool = _read_inputs(int(pe.key)).high > 0
			if lv != bool(pe.level):
				pe.level = lv
				var g: Gadget = world.logic.gadgets.get(pid)
				if g != null: world.logic.set_out(g, "Level", 1.0 if lv else 0.0)
	evals_last = evals + t_ops
	_flip()

func _thaw() -> void:
	var list := _frozen
	_frozen = []
	for e: Array in list:
		match int(e[0]):
			0: _dirty_gates[e[1]] = true
			1: _dirty_nets[e[1]] = true
			2: _dirty_lamps[e[1]] = true

## What touches `k` and carries a signal into it: {conn: how many inputs are connected, high: how many of them are high}.
func _read_inputs(k: int) -> Dictionary:
	var conn := 0; var high := 0
	var front := front_key(k) if LbDefs.is_facing_kind(int(kinds.get(k, 0))) else -1
	for i in 6:
		var n := _nb(k, i)
		if n == front: continue
		match kind_at(n):
			LbDefs.WIRE:
				conn += 1
				if net_of.has(n) and nets[net_of[n]].level: high += 1
			LbDefs.SWITCH:
				conn += 1
				if bool(outs.get(n, false)): high += 1
			LbDefs.AND, LbDefs.OR, LbDefs.XOR, LbDefs.NOT, LbDefs.DELAY:
				if front_key(n) == k:
					conn += 1
					if bool(outs.get(n, false)): high += 1
			LbDefs.PORT:
				conn += 1
				if bool(_ports.get(_port_at[n], {}).get("drive", false)): high += 1
	return {"conn": conn, "high": high}

func _drives(d: int) -> bool:
	match kind_at(d):
		LbDefs.SWITCH: return bool(outs.get(d, false))
		LbDefs.AND, LbDefs.OR, LbDefs.XOR, LbDefs.NOT, LbDefs.DELAY: return bool(outs.get(d, false))   ## its front is in the net (checked in _refresh_net)
		LbDefs.PORT: return bool(_ports.get(_port_at[d], {}).get("drive", false))
	return false

## Looks again at the blocks next to the net that changed. The work follows what changed, not the size of the net.
func _refresh_net(net: Line, id: int) -> void:
	for k: int in net.touched.keys():
		net.drv.erase(k); net.cons.erase(k)
		var kd := kind_at(k)
		if kd == 0 or kd == LbDefs.WIRE: continue
		var adj := false
		for i in 6:
			if net_of.get(_nb(k, i), 0) == id: adj = true; break
		if not adj: continue
		match kd:
			LbDefs.SWITCH, LbDefs.PORT: net.drv[k] = true
			LbDefs.AND, LbDefs.OR, LbDefs.XOR, LbDefs.NOT, LbDefs.DELAY:
				if net_of.get(front_key(k), 0) == id: net.drv[k] = true
		if kd == LbDefs.LAMP or kd == LbDefs.PORT or LbDefs.is_facing_kind(kd): net.cons[k] = true
	net.touched.clear()

# --- wire nets -------------------------------------------------------------------------------------------------------------------------

func _run_ops() -> int:
	var cost := 0
	while cost < LABEL_BUDGET:
		if not _job.is_empty(): cost += _job_step(LABEL_BUDGET - cost); continue
		if _ops.is_empty(): break
		var op: Array = _ops.pop_front()
		if int(op[0]) == 0: cost += _wire_added(int(op[1]))
		else: cost += _wire_removed(int(op[1]))
	return cost

func _wire_added(k: int) -> int:
	if kinds.get(k, 0) != LbDefs.WIRE or net_of.has(k): return 1
	var best := 0
	var ids: Array = []
	for i in 6:
		var n := _nb(k, i)
		if kinds.get(n, 0) == LbDefs.WIRE and net_of.has(n):
			var id: int = net_of[n]
			if id not in ids: ids.append(id)
			if best == 0 or nets[id].cells.size() > nets[best].cells.size(): best = id
	var cost := 2   ## about 40 us of work
	if best == 0:
		best = _new_net()
	else:
		for id: int in ids:
			if id == best: continue
			var o: Line = nets[id]
			var bn: Line = nets[best]
			for c: int in o.cells: net_of[c] = best
			if o.level != bn.level: for c: int in o.cells: _vis_cells[c] = bn.level
			bn.cells.append_array(o.cells)
			bn.drv.merge(o.drv); bn.cons.merge(o.cons); bn.touched.merge(o.touched)
			cost += o.cells.size()
			nets.erase(id); _dirty_nets.erase(id); _vis_nets.erase(id)
	var net: Line = nets[best]
	net.cells.append(k); net_of[k] = best
	for i in 6:
		var n2 := _nb(k, i)
		var kd := kind_at(n2)
		if kd != 0 and kd != LbDefs.WIRE: net.touched[n2] = true
	if LbDefs.is_on(world.voxels.get_block(cell_of(k))) != net.level: _vis_cells[k] = net.level
	_dirty_nets[best] = true
	return cost

func _cells_remove(net: Line, k: int) -> void:
	var i := net.cells.find(k)
	if i < 0: return
	net.cells[i] = net.cells.back()
	net.cells.pop_back()
	net.vis_i = 0

## A wire block went. If it may have cut its line in two, a job walks outwards from the wires next to it, all sides at the same pace, and stops as soon as the sides meet
## again (a plate with a hole is still one line, at the cost of a few blocks) or only one side is still walking: the sides that ended are the small ones, and only they are relabelled.
func _wire_removed(k: int) -> int:
	var id: int = net_of.get(k, 0)
	if id == 0: return 1
	net_of.erase(k)
	var net: Line = nets[id]
	_cells_remove(net, k)
	if net.cells.is_empty():
		nets.erase(id); _dirty_nets.erase(id); _vis_nets.erase(id)
		return 1
	for i in 6: net.touched[_nb(k, i)] = true
	_dirty_nets[id] = true
	var origins: Array = []
	for i in 6:
		var n := _nb(k, i)
		if net_of.get(n, 0) == id: origins.append(n)
	if origins.size() < 2: return 1
	var seen := {}
	var stacks: Array = []; var lists: Array = []; var adjs: Array = []; var uf: Array = []
	for i in origins.size():
		seen[origins[i]] = i
		stacks.append([origins[i]]); lists.append([]); adjs.append({}); uf.append(i)
	_job = {"id": id, "n": origins.size(), "seen": seen, "stacks": stacks, "lists": lists, "adjs": adjs, "uf": uf}
	return 1

func _uf_find(uf: Array, i: int) -> int:
	while int(uf[i]) != i: i = int(uf[i])
	return i

## One slice of the cut job; returns the cost spent.
func _job_step(budget: int) -> int:
	var id: int = _job.id
	var n_or: int = _job.n
	var seen: Dictionary = _job.seen
	var stacks: Array = _job.stacks; var lists: Array = _job.lists; var adjs: Array = _job.adjs; var uf: Array = _job.uf
	var cost := 0
	while cost < budget:
		var any := false
		for i in n_or:
			var st: Array = stacks[i]
			if st.is_empty(): continue
			any = true
			var cur: int = st.pop_back()
			cost += 1
			(lists[i] as Array).append(cur)
			for d in 6:
				var n := _nb(cur, d)
				if net_of.get(n, 0) == id and kinds.get(n, 0) == LbDefs.WIRE:
					var o: int = seen.get(n, -1)
					if o < 0: seen[n] = i; st.append(n)
					else:
						var a := _uf_find(uf, i); var b := _uf_find(uf, o)
						if a != b: uf[a] = b
				else:
					var kd := kind_at(n)
					if kd != 0 and kd != LbDefs.WIRE: (adjs[i] as Dictionary)[n] = true
		# groups: which are still walking?
		var live := {}; var groups := {}
		for i in n_or:
			var r := _uf_find(uf, i)
			groups[r] = true
			if not (stacks[i] as Array).is_empty(): live[r] = true
		if groups.size() == 1 or live.size() <= 1 or not any:
			_finish_cut(id, groups, live)
			return cost
	return cost

func _finish_cut(id: int, groups: Dictionary, live: Dictionary) -> void:
	var stacks: Array = _job.stacks; var lists: Array = _job.lists; var adjs: Array = _job.adjs; var uf: Array = _job.uf
	var n_or: int = _job.n
	_job = {}
	var net: Line = nets[id]
	if groups.size() > 1:
		var main := -1
		if not live.is_empty(): main = int(live.keys()[0])
		else:
			var most := -1
			for r: int in groups.keys():
				var cnt := 0
				for i in n_or: if _uf_find(uf, i) == r: cnt += (lists[i] as Array).size()
				if cnt > most: most = cnt; main = r
		var gone := {}
		for r: int in groups.keys():
			if r == main: continue
			var nid := _new_net()
			var nn: Line = nets[nid]
			for i in n_or:
				if _uf_find(uf, i) != r: continue
				for c: int in lists[i]:
					net_of[c] = nid; nn.cells.append(c); gone[c] = true
				for a: int in adjs[i]: nn.touched[a] = true; net.touched[a] = true
			nn.level = net.level
			_dirty_nets[nid] = true
			if _vis_nets.has(id): _vis_nets[nid] = true
		if gone.size() <= 16:
			for c: int in gone: _cells_remove(net, c)
		else:
			var keep: Array = []
			for c: int in net.cells: if not gone.has(c): keep.append(c)
			net.cells = keep
		net.vis_i = 0
	_dirty_nets[id] = true
	net.vis_i = 0

func _new_net() -> int:
	var id := _next_net; _next_net += 1
	nets[id] = Line.new()
	return id

# --- showing the state ------------------------------------------------------------------------------------------------------------------

func _flip() -> void:
	var budget := FLIP_BUDGET
	var scan := 0
	var v := world.voxels
	for k: int in _vis_cells.keys():
		if budget <= 0: return
		var c := cell_of(k)
		var kd: int = kinds.get(k, 0)
		if kd == 0: _vis_cells.erase(k); continue
		var want: bool = _vis_cells[k]
		if kd == LbDefs.WIRE:
			if not net_of.has(k): _vis_cells.erase(k); continue
			want = (nets[net_of[k]] as Line).level
		var cur := v.get_block(c)
		if LbDefs.is_on(cur) == want: _vis_cells.erase(k); continue
		if _clock - float(_flip_at.get(k, -9.0)) < FLIP_GAP: continue
		var to := LbDefs.id_for(kd, LbDefs.facing(cur), want)
		if to == 0: _vis_cells.erase(k); continue
		_flip_at[k] = _clock; _vis_cells.erase(k); budget -= 1; flips_total += 1
		v.set_block(c, to, 0)
	for id: int in _vis_nets.keys():
		var net: Line = nets.get(id)
		if net == null: _vis_nets.erase(id); continue
		var want_id := LbDefs.id_for(LbDefs.WIRE, 0, net.level)
		var deferred := false
		while net.vis_i < net.cells.size():
			if budget <= 0 or scan >= SCAN_BUDGET: return
			scan += 1
			var k: int = net.cells[net.vis_i]
			var c := cell_of(k)
			var cur := v.get_block(c)
			if LbDefs.kind(cur) != LbDefs.WIRE or LbDefs.is_on(cur) == net.level: net.vis_i += 1; continue
			if _clock - float(_flip_at.get(k, -9.0)) < FLIP_GAP: deferred = true; net.vis_i += 1; continue
			_flip_at[k] = _clock; budget -= 1; flips_total += 1
			v.set_block(c, want_id, 0)
			net.vis_i += 1
		if deferred: net.vis_i = 0
		else: _vis_nets.erase(id)

# --- E on a block ----------------------------------------------------------------------------------------------------------------------

## E on a logic block: a switch flips, a gate turns, a delay changes its time, a wire or lamp tells its state. True when it was one.
func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if not _sv or hit.get("kind", "") != "block": return false
	var cell: Vector3i = hit.get("cell", Vector3i.ZERO)
	var id := world.voxels.get_block(cell)
	var kd := LbDefs.kind(id)
	if kd == 0: return false
	if world.players.eye(p).distance_to(Vector3(cell) + Vector3.ONE * 0.5) > 7.0: return false
	var k := key_of(cell)
	var say := world.ping.notify
	match kd:
		LbDefs.SWITCH:
			var on := not LbDefs.is_on(id)
			if not world.mode.can_flip_switch(p, cell, LbDefs.id_for(kd, 0, on)): return true
			world.voxels.set_block(cell, LbDefs.id_for(kd, 0, on), p.id)
			say.call(p.id, "Switch %s" % ("on" if on else "off"))
		LbDefs.AND, LbDefs.OR, LbDefs.XOR, LbDefs.NOT:
			var f := (LbDefs.facing(id) + 1) % 4
			if not world.mode.can_edit_block(p, cell, LbDefs.id_for(kd, f)): return true
			world.voxels.set_block(cell, LbDefs.id_for(kd, f), p.id)
			say.call(p.id, "%s now points %s" % [LbDefs.NAMES[kd], LbDefs.FACE_NAMES[f]])
		LbDefs.DELAY:
			var sp: ServerPlayer = world.players.server_player(p.id)
			if sp != null and sp.crouch:   # crouching: turn it, and it keeps its time
				var f := (LbDefs.facing(id) + 1) % 4
				if not world.mode.can_edit_block(p, cell, LbDefs.id_for(kd, f)): return true
				var keep := int(delay_i.get(k, 1))
				world.voxels.set_block(cell, LbDefs.id_for(kd, f), p.id)
				if keep != 1: delay_i[k] = keep
				say.call(p.id, "Delay now points %s" % LbDefs.FACE_NAMES[f])
			else:
				if not world.mode.can_edit_block(p, cell, id): return true   # a new time is an edit
				var i := (int(delay_i.get(k, 1)) + 1) % LbDefs.DELAYS.size()
				delay_i[k] = i
				say.call(p.id, "Delay %s s, points %s" % [_num(LbDefs.DELAYS[i]), LbDefs.FACE_NAMES[LbDefs.facing(id)]])
		LbDefs.WIRE:
			var net: Line = nets.get(net_of.get(k, 0))
			say.call(p.id, "Signal wire: %s, %d blocks in this line" % ["on" if net != null and net.level else "off", net.cells.size() if net != null else 1])
		LbDefs.LAMP: say.call(p.id, "Signal lamp: %s" % ("on" if LbDefs.is_on(id) else "off"))
	return true

static func _num(x: float) -> String: return ("%.2f" % x).rstrip("0").rstrip(".")

# --- block ports (gadget) -----------------------------------------------------------------------------------------------------------

func _on_prop(p: Prop) -> void:
	if str(p.def.get("gadget", "")) != "blockport": return
	_ports[p.pid] = {"key": 0, "drive": false, "level": false}
	_place_port(p.pid)

func _on_prop_gone(p: Prop) -> void:
	if not _ports.has(p.pid): return
	var e: Dictionary = _ports[p.pid]
	_port_at.erase(e.key)
	_ports.erase(p.pid); _dirty_ports.erase(p.pid)
	_topology(int(e.key)); _poke_around(int(e.key))

func _place_port(pid: int) -> void:
	var p: Prop = world.props.get_prop(pid)
	var e: Dictionary = _ports.get(pid, {})
	if p == null or e.is_empty(): return
	var k := key_of(Vector3i((p.global_position + Vector3(0, 0.3, 0)).floor()))
	if k == int(e.key): return
	if int(e.key) != 0 and _port_at.get(e.key, 0) == pid: _port_at.erase(e.key); _topology(int(e.key)); _poke_around(int(e.key))
	e.key = k
	if not _port_at.has(k): _port_at[k] = pid
	_topology(k); _poke_around(k); _dirty_ports[pid] = true

func _refresh_ports() -> void:
	for pid: int in _ports.keys(): _place_port(pid)

## The Drive input of a block port changed (LogicManager calls this).
func port_drive(g: Gadget) -> void:
	var e: Dictionary = _ports.get(g.pid, {})
	if e.is_empty(): return
	var d: bool = float(g.ins.get("Drive", 0.0)) != 0.0
	if d == bool(e.drive): return
	e.drive = d
	_topology(int(e.key)); _poke_around(int(e.key)); _dirty_ports[g.pid] = true

# --- saving ---------------------------------------------------------------------------------------------------------------------------------

func save_part() -> Dictionary:
	if kinds.is_empty(): return {}
	var dl := {}
	for k: int in delay_i: if int(delay_i[k]) != 1: dl[str(k)] = int(delay_i[k])
	return {"n": kinds.size(), "delay": dl}

func load_part(d: Dictionary) -> void:
	scan_all()
	var dl: Variant = d.get("delay", {})
	if dl is Dictionary:
		for s: String in dl:
			var k := int(s)
			if kinds.get(k, 0) == LbDefs.DELAY: delay_i[k] = clampi(int(dl[s]), 0, LbDefs.DELAYS.size() - 1)

## Tests: run `n` steps now.
func advance(n: int) -> void:
	for i in n: _step()
