extends Node
## The cached polynomial of Prop.mirror_pose gives the same poses as the Hermite spline it replaces, a snapshot arriving drops the cache, and
## a pose is never behind the newest sample it should have reached. ./gd run -- --no-ui --no-save --test=res://tests/pl1b_mirror_unit.gd
const T := preload("res://tests/b_util.gd")
func _ready() -> void:
	await get_tree().create_timer(1.0).timeout
	var p := Prop.new(); p.setup(901, "proto_box_a", true); add_child(p)
	var base := Time.get_ticks_usec() * 0.000001
	var pts := []
	for i in 12:   # a curved path sampled at 20 Hz
		var t := base - 0.6 + i * 0.05
		var pos := Vector3(sin(i * 0.5) * 10.0, i * 0.3, cos(i * 0.5) * 10.0)
		var q := Quaternion(Vector3.UP, i * 0.2)
		pts.append([t, pos, q])
		p.push_sample(pos, q, t)
	pts = pts.slice(4)   # the prop keeps the newest 8
	var worst := 0.0; var worst_q := 0.0
	for k in 36:
		var now := base - 0.3 + k * 0.0098      # rt = now - INTERP lies inside the samples
		p.mirror_pose(now)
		var rt := now - Prop.INTERP
		var i := 0
		while i < pts.size() - 2 and pts[i + 1][0] <= rt: i += 1
		var a: Array = pts[i]; var b: Array = pts[i + 1]
		var span := float(b[0] - a[0]); var f := clampf((rt - a[0]) / span, 0.0, 1.0)
		var ma: Vector3 = (b[1] - pts[maxi(i - 1, 0)][1]) / (b[0] - pts[maxi(i - 1, 0)][0]) if i > 0 else (b[1] - a[1]) / span
		var mb: Vector3 = (pts[i + 2][1] - a[1]) / (pts[i + 2][0] - a[0]) if i + 2 < pts.size() else (b[1] - a[1]) / span
		var want := Prop._hermite(a[1], b[1], ma, mb, f, span)
		worst = maxf(worst, p.snap_xf.origin.distance_to(want))
		worst_q = maxf(worst_q, p.snap_xf.basis.get_rotation_quaternion().angle_to(a[2].slerp(b[2], f)))
	T.ok(worst < 1.0e-4, "cached polynomial equals the Hermite spline (largest difference %.6f m)" % worst)
	T.ok(worst_q < 0.002, "and the same slerp (%.6f rad; angle_to of equal rotations is only good to about 1e-3)" % worst_q)
	# a new snapshot changes the tangent of the segment before it: the cache must not survive it
	var before := p._seg_t1
	p.push_sample(Vector3(50, 50, 50), Quaternion.IDENTITY, base + 0.05)
	T.ok(p._seg_t1 < p._seg_t0, "a new sample drops the cached segment (was valid until %.3f)" % before)
	# in the slow case (nothing cached) and in the fast case the poses of the same moment are equal
	p.mirror_pose(base - 0.2); var slow := p.snap_xf.origin
	p.mirror_pose(base - 0.2); var fast := p.snap_xf.origin
	T.ok(slow.distance_to(fast) < 1.0e-6, "the first and the cached pose of one moment are equal")
	T.finish(get_tree(), "pl1b_mirror_unit")
