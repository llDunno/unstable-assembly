class_name NpcFlowS
extends NpcFlow
## OWNER N. The path-cost field of NpcFlow for streamed worlds: costs live in a dictionary keyed by node id instead of arrays the
## size of the world, and a build stops after MAX_NODES nodes, so memory and time per field are bounded whatever the world size.
## Walkers whose cell the field does not cover fall back to waiting or to chasing in sight (NpcManager).
const MAX_NODES := 40000

var _db: Array[Dictionary] = [{}, {}]
var _sb: Array[PackedInt64Array] = []
var _sneed := {}
var _sneed_list: Array = []
var capped := false              ## the last build hit MAX_NODES

func _init(g: NpcGrid, brk: bool, climb := 1) -> void:
	super(g, brk, climb, false)
	for i in BUCKETS: _sb.append(PackedInt64Array())

func start(targets, stand_cells) -> void:
	_sneed.clear()
	_need_left = 0
	_sneed_list = Array(stand_cells)
	for i: int in stand_cells:
		if not _sneed.has(i): _sneed[i] = 1; _need_left += 1
	_work = 1 - _cur
	_db[_work] = {}
	for b in BUCKETS: _sb[b].resize(0)
	var w := _db[_work]
	_queued = 0; _d = 0; _bi = 0; _limit = 1 << 30; nodes_done = 0; capped = false
	for t: int in targets:
		w[t] = 0
		_sb[0].append(t); _queued += 1
	building = true
	cur_version = grid.version
	started_msec = Time.get_ticks_msec()

func run(budget_us: int) -> bool:
	if not building: return true
	var t0 := Time.get_ticks_usec()
	var w := _db[_work]
	var gr := grid
	var count := 0
	while true:
		var bi := _d & (BUCKETS - 1)
		if _bi >= _sb[bi].size():
			_sb[bi].resize(0); _bi = 0
			if _queued <= 0: break
			_d += 1
			if _d > _limit: break
			continue
		var n: int = _sb[bi][_bi]; _bi += 1
		_queued -= 1
		if w[n] != _d: continue
		count += 1
		if _sneed.get(n, 0) == 1:
			_sneed[n] = 2; _need_left -= 1
			if _need_left == 0: _limit = _d + MARGIN
		if nodes_done + count > MAX_NODES: capped = true; break
		var c := gr.cell(n)
		var k := gr.pred(c.x, c.y, c.z, breaking, up)
		for j in k:
			var m := gr.nb_id[j]
			var extra := gr.weight(m)
			if gr.kind_at(m) == 3: extra += gr.bcost_at(m) * 4
			var nd := _d + mini(gr.nb_cost[j] + extra, BUCKETS - 2)
			var old: int = w.get(m, -1)
			if old >= 0 and old <= nd: continue
			w[m] = nd
			_sb[nd & (BUCKETS - 1)].append(m); _queued += 1
		if (count & 1) == 0 and Time.get_ticks_usec() - t0 > budget_us:
			nodes_done += count
			return false
	nodes_done += count
	_sneed.clear()
	_cur = _work
	ready = true; building = false
	return true

func covered(n: int) -> bool: return ready and _db[_cur].has(n)

func cost(n: int) -> int: return _db[_cur].get(n, -1) if ready else -1

func step(x: int, y: int, z: int) -> int:
	var here := cost(grid.nid(Vector3i(x, y, z)))
	var k := grid.succ(x, y, z, breaking, up)
	var best := -1
	var best_c := here if here >= 0 else 1 << 30
	var cb := _db[_cur]
	for j in k:
		var m := grid.nb_id[j]
		var c: int = cb.get(m, -1)
		if c < 0: continue
		if c < best_c: best_c = c; best = m
	return best
