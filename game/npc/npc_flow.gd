class_name NpcFlow
extends RefCounted
## OWNER N. A path-cost field over NpcGrid, computed outward from the target cells with a bucket queue (Dijkstra with small
## integer costs) in time slices, double buffered: walkers read the finished field while the next one is being built.
## Walkers step to the neighbour with the lowest cost, so one field serves any number of them. Costs are walking time
## (10 per metre) plus breaking time for blocks and the extra weights of props and modes.
class Buf:
	var dist := PackedInt32Array()
	var stamp := PackedByteArray()

const BUCKETS := 512
const MARGIN := 80

var grid: NpcGrid
var breaking := false
var up := 1
var ready := false
var cur_version := -1             ## grid.version when the running build started
var building := false
var started_msec := 0
var nodes_done := 0               ## nodes expanded by the last build (stats)
var _buf: Array[Buf] = [Buf.new(), Buf.new()]   ## packed arrays are copied on write: always reach them through these objects
var _gen := [0, 0]
var _cur := 0
var _work := 1
var _buckets: Array[PackedInt32Array] = []
var _d := 0
var _bi := 0
var _queued := 0
var _need := PackedByteArray()
var _need_left := 0
var _limit := 1 << 30
var _need_list := PackedInt32Array()

func _init(g: NpcGrid, brk: bool, climb := 1, dense := true) -> void:
	grid = g; breaking = brk; up = climb
	if not dense: return
	for b in 2:
		_buf[b].dist.resize(NpcGrid.N); _buf[b].stamp.resize(NpcGrid.N)
	_need.resize(NpcGrid.N)
	for i in BUCKETS: _buckets.append(PackedInt32Array())

## Begin a new build. targets: node ids to reach; stand_cells: node ids of the walkers (the build stops soon after they are covered).
func start(targets, stand_cells) -> void:   # PackedInt32Array / PackedInt64Array of node ids
	for i in _need_list: _need[i] = 0
	_need_list = stand_cells
	_need_left = 0
	for i in stand_cells:
		if _need[i] == 0: _need[i] = 1; _need_left += 1
	_work = 1 - _cur
	_gen[_work] = (_gen[_work] % 255) + 1
	if _gen[_work] == 1: _buf[_work].stamp.fill(0)
	for b in BUCKETS: _buckets[b].resize(0)
	var w := _buf[_work]; var g: int = _gen[_work]
	_queued = 0; _d = 0; _bi = 0; _limit = 1 << 30; nodes_done = 0
	for t in targets:
		w.dist[t] = 0; w.stamp[t] = g
		_buckets[0].append(t); _queued += 1
	building = true
	cur_version = grid.version
	started_msec = Time.get_ticks_msec()

## Run for at most budget_us microseconds. Returns true when no build is running (a finished one is in use).
func run(budget_us: int) -> bool:
	if not building: return true
	var t0 := Time.get_ticks_usec()
	var w := _buf[_work]; var g: int = _gen[_work]
	var gr := grid
	var count := 0
	while true:
		var bi := _d & (BUCKETS - 1)
		if _bi >= _buckets[bi].size():
			_buckets[bi].resize(0); _bi = 0
			if _queued <= 0: break
			_d += 1
			if _d > _limit: break
			continue
		var n := _buckets[bi][_bi]; _bi += 1
		_queued -= 1
		if w.dist[n] != _d: continue
		count += 1
		if _need[n] == 1:
			_need[n] = 2; _need_left -= 1
			if _need_left == 0: _limit = _d + MARGIN
		var k := gr.pred(n & 127, n >> 14, (n >> 7) & 127, breaking, up)
		for j in k:
			var m := gr.nb_id[j]
			var extra := gr.weight(m)
			if gr.stand[m] == 3: extra += gr.bcost[m] * 4
			var nd := _d + mini(gr.nb_cost[j] + extra, BUCKETS - 2)
			if w.stamp[m] == g and w.dist[m] <= nd: continue
			w.stamp[m] = g; w.dist[m] = nd
			_buckets[nd & (BUCKETS - 1)].append(m); _queued += 1
		if (count & 1) == 0 and Time.get_ticks_usec() - t0 > budget_us:
			nodes_done += count
			return false
	nodes_done += count
	for i in _need_list: _need[i] = 0
	_cur = _work
	ready = true; building = false
	return true

func covered(n: int) -> bool: return ready and _buf[_cur].stamp[n] == _gen[_cur]

## Cost to reach a target from node n, or -1 when the field does not cover it.
func cost(n: int) -> int: return _buf[_cur].dist[n] if covered(n) else -1

## The neighbour of (x, y, z) with the lowest cost, or -1 when nothing is better than staying.
func step(x: int, y: int, z: int) -> int:
	var here := cost(NpcGrid.idx(x, y, z))
	var k := grid.succ(x, y, z, breaking, up)
	var best := -1
	var best_c := here if here >= 0 else 1 << 30
	var cb := _buf[_cur]; var g: int = _gen[_cur]
	for j in k:
		var m := grid.nb_id[j]
		if cb.stamp[m] != g: continue
		var c := cb.dist[m]
		if c < best_c: best_c = c; best = m
	return best
