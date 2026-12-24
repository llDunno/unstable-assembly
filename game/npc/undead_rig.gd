class_name UndeadRig
extends RefCounted
## Pose maths on the human skeleton (HumanChar._body(sex)) without a scene tree: sampling clips, world-space bone rotations, two-bone
## limb solving and ground-contact measurements. Used by tools/characters/gen_undead_anims.gd (which makes the undead clips) and by the tests.
## Skeleton space: the model faces +Z, +Y is up, the left limbs lie at +X. A bone's pose is its local Transform3D (parent first, indices ascend).

static var _lens := {}

## Local transforms of every bone: the rest pose with the clip's tracks at time `t` applied.
static func pose_from(d: Dictionary, a: Animation, t: float) -> Array:
	var pose: Array = d.rest.duplicate()
	for tr in a.get_track_count():
		var bi := int(d.index.get(String(a.track_get_path(tr)).get_slice(":", 1), -1))
		if bi < 0: continue
		var cur := pose[bi] as Transform3D
		if a.track_get_type(tr) == Animation.TYPE_ROTATION_3D: pose[bi] = Transform3D(Basis(a.rotation_track_interpolate(tr, t)), cur.origin)
		elif a.track_get_type(tr) == Animation.TYPE_POSITION_3D: pose[bi] = Transform3D(cur.basis, a.position_track_interpolate(tr, t))
	return pose

static func globals(d: Dictionary, loc: Array) -> Array: return HumanChar._globals(d, loc)

## Rotates `bone` by the world-space basis `r` about its joint; the bone's children follow rigidly (their local poses are untouched).
static func rotate_world(d: Dictionary, loc: Array, bone: int, r: Basis) -> void:
	var par := int(d.parent[bone])
	var pg := Basis.IDENTITY
	if par >= 0: pg = (globals_to(d, loc, par) as Transform3D).basis
	var t := loc[bone] as Transform3D
	loc[bone] = Transform3D(pg.inverse() * r * pg * t.basis, t.origin)

## Global transform of one bone (walks up the chain only).
static func globals_to(d: Dictionary, loc: Array, bone: int) -> Transform3D:
	var chain := []
	var i := bone
	while i >= 0: chain.append(i); i = int(d.parent[i])
	var g := Transform3D.IDENTITY
	for k in range(chain.size() - 1, -1, -1): g = g * (loc[chain[k]] as Transform3D)
	return g

static func set_global_basis(d: Dictionary, loc: Array, bone: int, b: Basis) -> void:
	var par := int(d.parent[bone])
	var pg := Basis.IDENTITY
	if par >= 0: pg = (globals_to(d, loc, par) as Transform3D).basis
	var t := loc[bone] as Transform3D
	loc[bone] = Transform3D(pg.inverse() * b, t.origin)

static func euler_world(deg: Vector3) -> Basis:
	return Basis(Vector3(0, 0, 1), deg_to_rad(deg.z)) * Basis(Vector3(0, 1, 0), deg_to_rad(deg.y)) * Basis(Vector3(1, 0, 0), deg_to_rad(deg.x))

static func _swing(from: Vector3, to: Vector3) -> Basis:
	from = from.normalized(); to = to.normalized()
	var c := from.cross(to)
	if c.length() < 1e-6: return Basis.IDENTITY if from.dot(to) > 0.0 else Basis(Vector3(1, 0, 0), PI)
	return Basis(c.normalized(), acos(clampf(from.dot(to), -1.0, 1.0)))

## Two-bone limb: puts the end joint (ankle / wrist) at world position `target`, the middle joint (knee / elbow) on the side of `pole`.
## `bones` = [root joint, middle joint, end joint]; the end joint keeps its world orientation. Returns the distance that was missing (0 = reached).
static func solve_limb(d: Dictionary, loc: Array, bones: Array, target: Vector3, pole: Vector3, keep_end := true) -> float:
	var i0: int = bones[0]; var i1: int = bones[1]; var i2: int = bones[2]
	var g0 := globals_to(d, loc, i0); var g1 := globals_to(d, loc, i1); var g2 := globals_to(d, loc, i2)
	var l1 := (g1.origin - g0.origin).length(); var l2 := (g2.origin - g1.origin).length()
	var end_basis := g2.basis
	var to := target - g0.origin
	var dist := to.length()
	var maxd := (l1 + l2) * 0.998
	var miss := maxf(0.0, dist - maxd)
	dist = clampf(dist, absf(l1 - l2) + 0.01, maxd)
	var u := to.normalized()
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sa := sqrt(1.0 - ca * ca)
	var perp := pole - u * pole.dot(u)
	if perp.length() < 1e-5: perp = Vector3(0, 0, 1) - u * u.z
	perp = perp.normalized()
	var knee := g0.origin + (u * ca + perp * sa) * l1
	var ankle := g0.origin + u * dist
	var dir0 := (g1.origin - g0.origin)
	rotate_world(d, loc, i0, _swing(dir0, knee - g0.origin))
	g1 = globals_to(d, loc, i1); g2 = globals_to(d, loc, i2)
	rotate_world(d, loc, i1, _swing(g2.origin - g1.origin, ankle - g1.origin))
	if keep_end: set_global_basis(d, loc, i2, end_basis)
	return miss

static func leg(d: Dictionary, side: String) -> Array: return [d.index["thigh_" + side], d.index["calf_" + side], d.index["foot_" + side]]
static func arm(d: Dictionary, side: String) -> Array: return [d.index["upperarm_" + side], d.index["lowerarm_" + side], d.index["hand_" + side]]

## Ground contact of a clip: [speed, lowest ball joint, planted share, top of the head]. `speed` is how fast a planted ball joint
## travels backwards relative to the body (metres per second of the clip at model scale 1): the speed the body must move for the feet not to slide.
## Measured as the least-squares slope of the planted ball joints (within 1.5 cm of their lowest point) over runs of at least 4 frames.
static func contact(d: Dictionary, a: Animation, fps := 30.0) -> Array:
	var n := maxi(int(a.length * fps), 2)
	var bl: int = d.index["ball_l"]; var br: int = d.index["ball_r"]; var ht: int = d.index["wp_head_top"]
	var ps := []; var low := 9.0; var top := 0.0
	for k in n + 1:
		var g := globals(d, pose_from(d, a, minf(k / fps, a.length)))
		var p := [(g[bl] as Transform3D).origin, (g[br] as Transform3D).origin]
		low = minf(low, minf(p[0].y, p[1].y))
		top = maxf(top, (g[ht] as Transform3D).origin.y)
		ps.append(p)
	var vs := []; var planted := 0
	for f in 2:
		var start := -1
		for k in range(0, ps.size() + 1):
			var on: bool = k < ps.size() and ps[k][f].y < low + 0.015
			if on and start < 0: start = k
			if (not on) and start >= 0:
				if k - start >= 4:
					# slope of z against time over the run
					var m := k - start
					var st := 0.0; var sz := 0.0; var stt := 0.0; var stz := 0.0; var sx := 0.0
					for q in m:
						var tq := q / fps; var zq: float = (ps[start + q][f] as Vector3).z
						st += tq; sz += zq; stt += tq * tq; stz += tq * zq
					var den := m * stt - st * st
					if den > 1e-9: vs.append(absf((m * stz - st * sz) / den))
					planted += m
				start = -1
	var s := 0.0
	for v: float in vs: s += v
	return [s / maxf(vs.size(), 1), low, minf(planted / float(n * 2), 1.0), top]
