class_name SMover
extends RefCounted
## Team V6 (Kinetic Courses). One moving piece of a stage for the surf mover. A slide or lift keeps the brushes of the piece as stored
## and shifts the trace by the offset of the tick; a swing owns a small table of rotated brushes (built when first needed, the same
## on every machine). SSpace asks pose(clock) for the brushes and the offset to subtract from the traced points.
var piece: Dictionary
var mv: Dictionary
var _base: Array[SBrush] = []
var _poses := {}                 ## swing: pose index -> Array[SBrush]
var _lo := Vector3.ZERO          ## bounds of the whole swept volume, in feet coordinates (see SBrush)
var _hi := Vector3.ZERO

func _init(pc: Dictionary) -> void:
	piece = pc; mv = pc.mv
	_base = SCourse.piece_brushes(pc)
	var reach := SMotion.reach(mv, _radius()) + 1.0
	_lo = Vector3(INF, INF, INF); _hi = -_lo
	for b in _base: _lo = _lo.min(b.lo); _hi = _hi.max(b.hi)
	_lo -= Vector3.ONE * reach; _hi += Vector3.ONE * reach

## Distance of the farthest corner of the piece from the pivot (swing), or 1.
func _radius() -> float:
	if mv.k != SMotion.SWING: return 1.0
	var r := 1.0
	for p: Vector3 in points_of(piece): r = maxf(r, p.distance_to(mv.piv))
	return r

static func points_of(pc: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	if pc.t == "s":
		for v: Vector3 in pc.pts: out.append(v); out.append(v - Vector3(0, pc.th, 0))
	else:
		var sol := SCourse.piece_solid(pc)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]: out.append(sol[0] + sol[1].x * sol[2].x * sx + sol[1].y * sol[2].y * sy + sol[1].z * sol[2].z * sz)
	return out

## [brushes, offset] of the piece at `clock`; a point p of the world meets the brushes at p - offset.
func pose(clock: int) -> Array:
	if mv.k != SMotion.SWING: return [_base, SMotion.offset(mv, clock)]
	var idx := SMotion.pose_index(mv, clock)
	if not _poses.has(idx): _poses[idx] = _rotated(idx)
	return [_poses[idx], Vector3.ZERO]

func _rotated(idx: int) -> Array[SBrush]:
	var xf := SMotion.swing_transform(mv, idx)
	var out: Array[SBrush] = []
	if piece.t == "s":
		var pts := PackedVector3Array()
		for v: Vector3 in piece.pts: pts.append(_snap(xf * v))
		for b in SCourse.piece_brushes(SCourse.strip(pts, piece.th)): out.append(b)
	else:
		var sol := SCourse.piece_solid(piece)
		out.append(SBrush.from_box(_snap(xf * (sol[0] as Vector3)), xf.basis * (sol[1] as Basis), sol[2]))
	return out

static func _snap(v: Vector3) -> Vector3: return v.snapped(Vector3.ONE * SMotion.SNAP)

## Is a player standing at `pos` close enough that this piece may be carrying them?
func near(pos: Vector3) -> bool:
	return pos.x >= _lo.x - 1.5 and pos.x <= _hi.x + 1.5 and pos.y >= _lo.y - 1.5 and pos.y <= _hi.y + 1.5 and pos.z >= _lo.z - 1.5 and pos.z <= _hi.z + 1.5

## Fastest this piece moves anything that rests on it, m/s.
func speed() -> float: return SMotion.peak_speed(mv, _radius())

func overlaps(a: Vector3, b: Vector3) -> bool:
	return not (maxf(a.x, b.x) < _lo.x or minf(a.x, b.x) > _hi.x or maxf(a.y, b.y) < _lo.y or minf(a.y, b.y) > _hi.y
		or maxf(a.z, b.z) < _lo.z or minf(a.z, b.z) > _hi.z)
