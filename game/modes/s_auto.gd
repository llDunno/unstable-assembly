class_name SAuto
extends RefCounted
## OWNER S. A simple autopilot for tests and demos: follows the stage's stored path, looks along it and, on single walls, presses
## the strafe key towards the high side of the wall whenever the runner slides below the middle of it.
var course: SCourse
var idx := 0
var stage := -1
var target := 1.6          ## metres (horizontally) from the low edge of the wall to stay at; a stage may set "bot_target"
var dead := 0.5

func _init(c: SCourse) -> void: course = c

## {move: Vector2, yaw: float} for the next tick of `sim`.
func inputs(sim: SSim) -> Dictionary:
	if sim.stage != stage: stage = sim.stage; idx = 0
	var st: Dictionary = course.stages[sim.stage]
	var path: PackedVector3Array = st.path
	var yaw0 := course.start_xf(sim.stage).basis.get_euler().y
	if sim.in_zone and sim.attempt_ticks < 30: return {"move": Vector2.ZERO, "yaw": yaw0}
	if sim.in_zone or path.size() < 2: return {"move": Vector2(0, -1), "yaw": yaw0}
	var pos := sim.st.pos
	# nearest path point (horizontally), looking only a little behind the last one
	var best := idx; var bd := INF
	for i in range(maxi(idx - 2, 0), mini(idx + 14, path.size() - 1)):
		var d := Vector2(path[i].x - pos.x, path[i].z - pos.z).length()
		if d < bd: bd = d; best = i
	idx = best
	var a := path[idx]; var b := path[mini(idx + 1, path.size() - 1)]
	var f := Vector2(b.x - a.x, b.z - a.z).normalized()
	var yaw := atan2(-f.x, -f.y)
	var side: float = st.pside[idx] if idx < st.pside.size() else 0.0
	target = float(st.get("bot_target", 1.6))
	if side == 0.0: return {"move": Vector2.ZERO, "yaw": yaw}
	var right := Vector2(-f.y, f.x)
	var off := Vector2(pos.x - a.x, pos.z - a.z).dot(right) * side
	var move := Vector2.ZERO
	var d := minf(dead, target * 0.2)
	if off < target - d: move.x = side
	elif off > target + d * 2.0: move.x = -side
	return {"move": move, "yaw": yaw}
