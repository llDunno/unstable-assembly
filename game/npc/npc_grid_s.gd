class_name NpcGridS
extends NpcGrid
## Path grid of a streamed world (any size). Same moves and flags as NpcGrid, but the flags live in pages of one column
## (16 x 16 x height bytes) that are made when a loaded column is first looked at and freed when the column leaves memory
## (`column_gone`) or when no player is near (`prune`), so memory follows the players, not the world. A cell in a column
## that is not in memory is blocked: nothing plans a way into it. Node id = (y << 40) | (z << 20) | x.
class Page:
	var stand := PackedByteArray()

const MAXC := 1 << 20

var _pages := {}                 ## column key -> Page
var _last_ck := -1
var _last: Page
var _bc := {}                    ## node id -> break cost (flag 3 cells)
var _wu := {}                    ## node id -> weight set by modes
var _wp := {}                    ## node id -> weight of heavy props
var _nx := 1
var _sx := 0
var _sy := 0
var _sz := 0
var pages_made := 0              ## stats

func _init(v: VoxelWorld) -> void:
	super(v, false)
	_nx = v.nx; _sx = v.size.x; _sy = v.size.y; _sz = v.size.z

static func pack(x: int, y: int, z: int) -> int: return (y << 40) | (z << 20) | x

func nid(c: Vector3i) -> int: return (c.y << 40) | (c.z << 20) | c.x
func cell(id: int) -> Vector3i: return Vector3i(id & (MAXC - 1), id >> 40, (id >> 20) & (MAXC - 1))
func contains(x: int, y: int, z: int) -> bool: return x >= 0 and z >= 0 and y >= 1 and x < _sx and z < _sz and y < _sy - 2
func kind_at(id: int) -> int: return flag(id & (MAXC - 1), id >> 40, (id >> 20) & (MAXC - 1))
func bcost_at(id: int) -> int: return _bc.get(id, 0)
func set_user_weight(id: int, w: int) -> void:
	if w > 0: _wu[id] = w
	else: _wu.erase(id)
func set_prop_weight(id: int, w: int) -> void:
	if w > 0: _wp[id] = w
	else: _wp.erase(id)
func prop_weight(id: int) -> int: return _wp.get(id, 0)
func weight(i: int) -> int: return (int(_wu.get(i, 0)) + int(_wp.get(i, 0))) * 10 if not (_wu.is_empty() and _wp.is_empty()) else 0

## True when the column of this cell is in memory.
func loaded(x: int, z: int) -> bool: return x >= 0 and z >= 0 and x < _sx and z < _sz and vox.streamer.cols.has((z >> 4) * _nx + (x >> 4))

func air(x: int, y: int, z: int) -> bool: return loaded(x, z) and vox.get_block(Vector3i(x, y, z)) == 0

func page_count() -> int: return _pages.size()

func _page(x: int, z: int) -> Page:
	var ck := (z >> 4) * _nx + (x >> 4)
	if ck == _last_ck: return _last
	var pg: Page = _pages.get(ck)
	if pg == null and vox.streamer.cols.has(ck):
		pg = Page.new(); pg.stand.resize(_sy << 8)
		_pages[ck] = pg; pages_made += 1
	_last_ck = ck; _last = pg
	return pg

func prune(keep: Dictionary) -> void:
	for ck: int in _pages.keys():
		if not keep.has(ck): _pages.erase(ck)
	_last_ck = -1; _last = null
	if _bc.size() > 4096: _bc.clear()   # only the cost of flag 3 cells; they are computed again on demand
	version += 1

func column_gone(ck: int) -> void:
	_pages.erase(ck)
	_last_ck = -1; _last = null
	version += 1

func invalidate(c: Vector3i) -> void:
	var pg := _page(c.x, c.z) if loaded(c.x, c.z) else null
	if pg != null:
		for dy in [-1, 0, 1]:
			if c.y + dy >= 0 and c.y + dy < _sy: pg.stand[((c.y + dy) << 8) | ((c.z & 15) << 4) | (c.x & 15)] = 0
	version += 1

func flag(x: int, y: int, z: int) -> int:
	if x < 0 or z < 0 or y < 1 or x >= _sx or z >= _sz or y >= _sy - 2: return 1
	var pg := _page(x, z)
	if pg == null: return 1
	var i := (y << 8) | ((z & 15) << 4) | (x & 15)
	var v := pg.stand[i]
	if v == 0: v = _compute_s(x, y, z, pg, i)
	return v

func _compute_s(x: int, y: int, z: int, pg: Page, i: int) -> int:
	var b0 := vox.get_block(Vector3i(x, y, z))
	var b1 := vox.get_block(Vector3i(x, y + 1, z))
	var bf := vox.get_block(Vector3i(x, y - 1, z))
	var v := 1
	if bf != 0 and y < vox.sea and b0 == 0: pass   # the bed of the sea: the dead do not walk under water (water blocks already block, they are not air)
	elif bf != 0:
		if b0 == 0 and b1 == 0: v = 2
		else:
			var h0 := 0 if b0 == 0 else block_hp(b0)
			var h1 := 0 if b1 == 0 else block_hp(b1)
			if (b0 == 0 or h0 > 0) and (b1 == 0 or h1 > 0):
				v = 3
				_bc[pack(x, y, z)] = mini(120, (h0 + h1) / 2)
	pg.stand[i] = v
	return v

func pred(x: int, y: int, z: int, breaking: bool, up := 1) -> int:
	var n := 0
	for d in 8:
		var dx: int = DX[d]; var dz: int = DZ[d]
		var nx := x + dx; var nz := z + dz
		if nx < 0 or nz < 0 or nx >= _sx or nz >= _sz: continue
		var diag := dx != 0 and dz != 0
		if _ok(flag(nx, y, nz), breaking):
			if diag and not (_ok(flag(x + dx, y, z), breaking) and _ok(flag(x, y, z + dz), breaking)): continue
			nb_id[n] = pack(nx, y, nz); nb_cost[n] = DIAG if diag else FLAT; n += 1
			continue
		if diag: continue
		var found := false
		for k in range(1, up + 1):
			if y - k >= 1 and flag(nx, y - k, nz) == 2 and (k > 1 or (air(nx, y + 1, nz) and flag(x, y, z) >= 2)):
				nb_id[n] = pack(nx, y - k, nz); nb_cost[n] = UP * k; n += 1; found = true
				break
		if found: continue
		for k in range(1, maxi(MAX_DROP, up) + 1):
			if not air(x, y + k + 1, z): break
			if flag(nx, y + k, nz) == 2:
				nb_id[n] = pack(nx, y + k, nz); nb_cost[n] = FLAT + 3 * k; n += 1
				break
	return n

func succ(x: int, y: int, z: int, breaking: bool, up := 1) -> int:
	var n := 0
	for d in 8:
		var dx: int = DX[d]; var dz: int = DZ[d]
		var nx := x + dx; var nz := z + dz
		if nx < 0 or nz < 0 or nx >= _sx or nz >= _sz: continue
		var diag := dx != 0 and dz != 0
		if _ok(flag(nx, y, nz), breaking):
			if diag and not (_ok(flag(x + dx, y, z), breaking) and _ok(flag(x, y, z + dz), breaking)): continue
			nb_id[n] = pack(nx, y, nz); nb_cost[n] = DIAG if diag else FLAT; n += 1
			continue
		if diag: continue
		if not air(nx, y, nz):
			if not loaded(nx, nz): continue
			for k in range(1, up + 1):
				if flag(nx, y + k, nz) == 2 and (k > 1 or air(x, y + 2, z)):
					nb_id[n] = pack(nx, y + k, nz); nb_cost[n] = UP * k; n += 1
					break
		elif air(nx, y + 1, nz):
			for k in range(1, maxi(MAX_DROP, up) + 1):
				if flag(nx, y - k, nz) == 2:
					nb_id[n] = pack(nx, y - k, nz); nb_cost[n] = FLAT + 3 * k; n += 1
					break
				if not air(nx, y - k, nz): break
	return n

func standing_at(pos: Vector3) -> Vector3i:
	var x := floori(pos.x); var z := floori(pos.z)
	var y := floori(pos.y + 0.15)
	for dy in [0, -1, 1, -2, -3]:
		if flag(x, y + dy, z) == 2: return Vector3i(x, y + dy, z)
	return Vector3i(-1, -1, -1)
