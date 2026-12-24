class_name NpcGrid
extends RefCounted
## OWNER N. Walkable cells of the voxel world for the npc path field. A node is a standing cell: its block and the one above
## are free and the block below is solid. Flags are computed on demand and cached; blocks changing invalidate three cells.
## Moves: flat (8 directions, diagonals only when both sides are flat), step up 1 (climbers: up to 6), drop up to 4.
## Cell index = (y * 128 + z) * 128 + x.
const SX := 128
const SY := 48
const SZ := 128
const N := SX * SY * SZ
const DX := [1, -1, 0, 0, 1, 1, -1, -1]
const DZ := [0, 0, 1, -1, 1, -1, 1, -1]
const DOFF := [1, -1, 128, -128, 129, -127, 127, -129]   ## DX + DZ * SX
const FLAT := 10
const DIAG := 14
const UP := 16
const MAX_DROP := 4
const CLIMB := 6

var vox: VoxelWorld
var stand := PackedByteArray()    ## 0 unknown, 1 blocked, 2 free standing cell, 3 standing cell that holds breakable blocks
var bcost := PackedByteArray()    ## for flag 3: path cost of breaking through, in units of 4
var wu := PackedByteArray()       ## extra cost set by modes (set_blocked_weight), units of 10
var wp := PackedByteArray()       ## extra cost of heavy props, units of 10
var nb_id := PackedInt64Array()   ## result of pred() / succ()
var nb_cost := PackedInt32Array()
var version := 0                  ## grows with every change that matters to the fields

func _init(v: VoxelWorld, dense := true) -> void:
	vox = v
	if dense: stand.resize(N); bcost.resize(N); wu.resize(N); wp.resize(N)
	nb_id.resize(40); nb_cost.resize(40)

## Node ids and per-node reads through the instance, so NpcManager works with this grid and with NpcGridS (streamed worlds).
func nid(c: Vector3i) -> int: return (c.y * SZ + c.z) * SX + c.x
func cell(id: int) -> Vector3i: return Vector3i(id & 127, id >> 14, (id >> 7) & 127)
func contains(x: int, y: int, z: int) -> bool: return inside(x, y, z)
func kind_at(id: int) -> int: return stand[id]
func bcost_at(id: int) -> int: return bcost[id]
func set_user_weight(id: int, w: int) -> void: wu[id] = w
func set_prop_weight(id: int, w: int) -> void: wp[id] = w
func prop_weight(id: int) -> int: return wp[id]
## The loaded columns the grid keeps data for are the ones in `keep` (a set of column keys); other pages are freed (streamed worlds).
func prune(_keep: Dictionary) -> void: pass
func loaded(_x: int, _z: int) -> bool: return true
func column_gone(_ck: int) -> void: pass

static func idx(x: int, y: int, z: int) -> int: return (y * SZ + z) * SX + x
static func idx_v(c: Vector3i) -> int: return (c.y * SZ + c.z) * SX + c.x
static func cell_of(i: int) -> Vector3i: return Vector3i(i & 127, i >> 14, (i >> 7) & 127)
static func inside(x: int, y: int, z: int) -> bool: return x >= 0 and z >= 0 and y >= 1 and x < SX and z < SZ and y < SY - 2

## Hit points of a block for npcs; 0 = unbreakable.
func block_hp(id: int) -> int:
	if id == 0: return 0
	var b := Registry.block(id)
	if b.get("hidden", false) or BlockTable.protected_[id] == 1: return 0
	return int(b.get("hardness", 1)) * 30

func invalidate(c: Vector3i) -> void:
	for dy in [-1, 0, 1]:
		if c.y + dy >= 0 and c.y + dy < SY: stand[idx(c.x, c.y + dy, c.z)] = 0
	version += 1

func air(x: int, y: int, z: int) -> bool: return vox.get_block(Vector3i(x, y, z)) == 0

## 1 blocked, 2 free standing cell, 3 standing cell through breakable blocks.
func flag(x: int, y: int, z: int) -> int:
	if not inside(x, y, z): return 1
	var i := (y * SZ + z) * SX + x
	var v := stand[i]
	if v == 0: v = _compute(x, y, z, i)
	return v

func _compute(x: int, y: int, z: int, i: int) -> int:
	var b0 := vox.get_block(Vector3i(x, y, z))
	var b1 := vox.get_block(Vector3i(x, y + 1, z))
	var bf := vox.get_block(Vector3i(x, y - 1, z))
	var v := 1
	if bf != 0:
		if b0 == 0 and b1 == 0: v = 2
		else:
			var h0 := 0 if b0 == 0 else block_hp(b0)
			var h1 := 0 if b1 == 0 else block_hp(b1)
			if (b0 == 0 or h0 > 0) and (b1 == 0 or h1 > 0):
				v = 3
				bcost[i] = mini(120, (h0 + h1) / 2)
	stand[i] = v
	return v

func weight(i: int) -> int: return (wu[i] + wp[i]) * 10

func _ok(f: int, breaking: bool) -> bool: return f == 2 or (breaking and f == 3)

## Cells m from which a walker can move INTO (x, y, z) (used by the field search). Fills nb_id / nb_cost.
## up = highest step a walker climbs (1 normally, 6 for climbers).
func pred(x: int, y: int, z: int, breaking: bool, up := 1) -> int:
	var n := 0
	var base := (y * SZ + z) * SX + x
	for d in 8:
		var dx: int = DX[d]; var dz: int = DZ[d]
		var nx := x + dx; var nz := z + dz
		if nx < 0 or nz < 0 or nx >= SX or nz >= SZ: continue
		var diag := dx != 0 and dz != 0
		var ni: int = base + DOFF[d]
		var f := stand[ni]
		if f == 0: f = flag(nx, y, nz)
		if f == 2 or (breaking and f == 3):
			if diag:
				var f1 := stand[base + dx]
				if f1 == 0: f1 = flag(x + dx, y, z)
				var f2 := stand[base + dz * SX]
				if f2 == 0: f2 = flag(x, y, z + dz)
				if not (f1 == 2 or (breaking and f1 == 3)) or not (f2 == 2 or (breaking and f2 == 3)): continue
			nb_id[n] = ni; nb_cost[n] = DIAG if diag else FLAT; n += 1
			continue
		if diag: continue
		var found := false
		for k in range(1, up + 1):
			if y - k >= 1 and flag(nx, y - k, nz) == 2 and (k > 1 or (air(nx, y + 1, nz) and flag(x, y, z) >= 2)):
				nb_id[n] = idx(nx, y - k, nz); nb_cost[n] = UP * k; n += 1; found = true
				break
		if found: continue
		for k in range(1, maxi(MAX_DROP, up) + 1):
			if not air(x, y + k + 1, z): break
			if flag(nx, y + k, nz) == 2:
				nb_id[n] = idx(nx, y + k, nz); nb_cost[n] = FLAT + 3 * k; n += 1
				break
	return n

## Cells a walker standing in (x, y, z) can move to. Fills nb_id / nb_cost.
func succ(x: int, y: int, z: int, breaking: bool, up := 1) -> int:
	var n := 0
	for d in 8:
		var dx: int = DX[d]; var dz: int = DZ[d]
		var nx := x + dx; var nz := z + dz
		if nx < 0 or nz < 0 or nx >= SX or nz >= SZ: continue
		var diag := dx != 0 and dz != 0
		if _ok(flag(nx, y, nz), breaking):
			if diag and not (_ok(flag(x + dx, y, z), breaking) and _ok(flag(x, y, z + dz), breaking)): continue
			nb_id[n] = idx(nx, y, nz); nb_cost[n] = DIAG if diag else FLAT; n += 1
			continue
		if diag: continue
		if not air(nx, y, nz):
			for k in range(1, up + 1):
				if flag(nx, y + k, nz) == 2 and (k > 1 or air(x, y + 2, z)):
					nb_id[n] = idx(nx, y + k, nz); nb_cost[n] = UP * k; n += 1
					break
		elif air(nx, y + 1, nz):
			for k in range(1, maxi(MAX_DROP, up) + 1):
				if flag(nx, y - k, nz) == 2:
					nb_id[n] = idx(nx, y - k, nz); nb_cost[n] = FLAT + 3 * k; n += 1
					break
				if not air(nx, y - k, nz): break
	return n

## The standing cell for a world position (feet), or (-1,-1,-1).
func standing_at(pos: Vector3) -> Vector3i:
	var x := floori(pos.x); var z := floori(pos.z)
	var y := floori(pos.y + 0.15)
	for dy in [0, -1, 1, -2, -3]:
		if flag(x, y + dy, z) == 2: return Vector3i(x, y + dy, z)
	return Vector3i(-1, -1, -1)
