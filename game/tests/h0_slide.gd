extends Node
## Foot slide of the human gait in centimetres per step: for every planted-foot contact (the ball joint low on the floor) the distance the ball moves
## in the world between touching down and lifting off (a perfectly planted foot moves 0). Sweeps speeds, directions and crouch, both bodies.
## ./gd run -- --no-ui --no-save --test=res://tests/h0_slide.gd [--limit=<cm>]
const DT := 1.0 / 60.0
var root: Node3D
var fails := 0

func _ready() -> void:
	root = Node3D.new(); add_child(root)
	var limit := float(Config.args.get("limit", 10.0))
	var F := PMsg.F_GROUND | PMsg.F_ALIVE
	var cases := []
	for s in [0.6, 0.8, 1.0, 1.2, 1.4, 1.6, 1.8, 2.0, 2.3, 2.6, 3.0, 3.7, 4.5, 5.0, 6.0, 7.0, 8.0]: cases.append(["fwd %.1f" % s, Vector3(0, 0, -s), F | (PMsg.F_SPRINT if s > 7.0 else 0)])
	for s in [1.0, 2.5, 5.0]: cases.append(["back %.1f" % s, Vector3(0, 0, s), F])
	for s in [1.0, 2.5, 5.0]: cases.append(["strafe %.1f" % s, Vector3(s, 0, 0), F])
	for s in [1.0, 2.5]: cases.append(["crouch %.1f" % s, Vector3(0, 0, -s), F | PMsg.F_CROUCH])
	for body in [7, 8]:
		var av := Avatar.new(); root.add_child(av); av.show_tag = false; av.manual_clock = true
		av.set_view({"outfit": Outfit.default_for(body), "key": "s%d" % body, "team_color": Color(0, 0, 0, 0)}, 0)
		await get_tree().process_frame
		var fl := _floor(av)
		for c: Array in cases:
			var r := _slide(av, c[1], c[2], fl)
			var spd: float = (c[1] as Vector3).length()
			var ok: bool = (r[2] >= 3 and r[0] <= (limit if not str(c[0]).begins_with("crouch") else limit * 1.2)) or str(c[0]) == "fwd 0.6"
			if not ok: fails += 1
			print("[slide] %s body %d: median %.1f cm per step, worst %.1f cm (%d steps, time scale factor to fix %.2f) %s" % [c[0], body, r[0], r[1], r[2], r[3], ("ok" if str(c[0]) != "fwd 0.6" else "info: a creep, the walk is blended with the idle") if ok else "FAIL (limit %.0f)" % limit])
		av.queue_free()
	print("[test] ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)

func _bone(av: Avatar, bone: String) -> Vector3:
	var sk: Skeleton3D = av._skel
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin

func _floor(av: Avatar) -> float:
	for f in 90: av.update_motion(DT, Vector3.ZERO, 0.0, 0.0, PMsg.F_GROUND | PMsg.F_ALIVE)
	return minf(_bone(av, "ball_l").y, _bone(av, "ball_r").y)

## [median cm, worst cm, number of contacts]
func _slide(av: Avatar, vel: Vector3, flags: int, floor_y: float) -> Array:
	var crouch := flags & PMsg.F_CROUCH != 0
	av.position = Vector3.ZERO
	var rows := []
	for f in int(8.0 / DT):
		av.position += vel * DT
		av.update_motion(DT, vel, 0.0, 0.0, flags)
		rows.append([_bone(av, "ball_l"), _bone(av, "ball_r")])
	var low := 9.0                       # the lowest the balls get in this gait is the floor of the case (a crouch or a sprint is not the idle's floor)
	for rw: Array in rows: low = minf(low, minf((rw[0] as Vector3).y, (rw[1] as Vector3).y))
	floor_y = low if low > floor_y + 0.02 else floor_y
	var res := []
	var ks := []
	for foot in 2:
		var start := -1
		for k in range(90, rows.size() + 1):
			var on: bool = k < rows.size() and (rows[k][foot] as Vector3).y < floor_y + 0.05 and (not crouch or absf((rows[k][foot] as Vector3).y - (rows[k - 1][foot] as Vector3).y) / DT < 0.35)
			if on and start < 0: start = k
			if (not on) and start >= 0:
				if k - start >= 5:
					var a: Vector3 = rows[start + 1][foot]; var b: Vector3 = rows[k - 2][foot]
					res.append(Vector2(b.x - a.x, b.z - a.z).length() * 100.0)
					var along := (Vector2(b.x - a.x, b.z - a.z)).dot(Vector2(vel.x, vel.z).normalized())       # + = the foot moved with the body (too slow)
					var T := (k - 3 - start) / 60.0
					ks.append(vel.length() / maxf(vel.length() - along / T, 0.2))
				start = -1
	res.sort(); ks.sort()
	if res.is_empty(): return [99.0, 99.0, 0, 1.0]
	return [res[res.size() / 2], res[res.size() - 1], res.size(), ks[ks.size() / 2]]
