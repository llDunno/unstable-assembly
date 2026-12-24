class_name PropSnap
extends RefCounted
## Things line up (docs/DEPTH.md item 263). Holding the snap key (default comma) while a prop ghost is aimed:
##  - on blocks, floors and walls the ghost moves in 0.25 m steps along the surface (the distance to the surface stays);
##  - on another prop it lines up face to face: it turns to the aimed prop's yaw (in quarter turns) and sits flush against the aimed
##    face, its centre on the 0.25 m grid of that prop. Props that are tilted or lying on the side are only grid-snapped.
## Pure functions of numbers, so tests call them without a world. `size` is the whole prop size (Registry.prop_size), unrotated.
const STEP := 0.25

static func snap(v: float, step := STEP) -> float:
	return roundf(v / step) * step

## `pos` (the centre the ghost would have) moved onto the grid along the surface with normal `normal`. The axis the normal mostly
## points along keeps its value, so the prop keeps resting on the surface.
static func to_grid(pos: Vector3, normal: Vector3, step := STEP) -> Vector3:
	var out := pos
	for a in 3:
		if absf(normal[a]) < 0.5: out[a] = snap(pos[a], step)
	return out

## Half extents on the world axes of a box of `size` turned about y by `yaw`.
static func half_extent(size: Vector3, yaw: float) -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	return Vector3(absf(b.x.x) * size.x + absf(b.y.x) * size.y + absf(b.z.x) * size.z,
		absf(b.x.y) * size.x + absf(b.y.y) * size.y + absf(b.z.y) * size.z,
		absf(b.x.z) * size.x + absf(b.y.z) * size.y + absf(b.z.z) * size.z) * 0.5

## True when a prop stands upright enough for its faces to be used (turned about y only).
static func upright(xf: Transform3D) -> bool:
	return absf(xf.basis.y.normalized().y) > 0.98

## Face-to-face: the ghost of `size` (turned `yaw`) set flush against the face of the prop at `target` (size `target_size`) that
## the hit at `hit_pos` with normal `hit_normal` belongs to. Returns {pos, yaw}, or {} when the target cannot be used.
static func to_face(target: Transform3D, target_size: Vector3, size: Vector3, yaw: float, hit_pos: Vector3, hit_normal: Vector3, step := STEP) -> Dictionary:
	if not upright(target): return {}
	var inv := target.affine_inverse()
	var n := inv.basis * hit_normal                       # the hit normal in the target's own frame
	var axis := 0
	if absf(n.y) > absf(n[axis]): axis = 1
	if absf(n.z) > absf(n[axis]): axis = 2
	var side := 1.0 if n[axis] >= 0.0 else -1.0
	var ty := target.basis.get_euler().y                  # the target's yaw
	var my := ty + roundf((yaw - ty) / (PI * 0.5)) * (PI * 0.5)   # the nearest quarter turn to the target
	var e_t := target_size * 0.5
	var e_g := half_extent(size, my - ty)                 # the ghost's half extents in the target's frame
	var local := inv * hit_pos
	var c := Vector3.ZERO
	for a in 3:
		c[a] = snap(local[a], step)                       # along the face: on the grid of the target
	c[axis] = side * (e_t[axis] + e_g[axis])              # across the face: flush
	return {"pos": target * c, "yaw": my}
