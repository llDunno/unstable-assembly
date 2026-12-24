class_name SGuide
extends Control
## Wave 8 (slip). The line to follow: a row of arrowheads over the path of the stage, only the few in front of the runner, getting smaller
## and fainter with distance. Meant for a stage the player has not finished yet (SClient switches it off once there is a personal best for it),
## so a newcomer sees where the chute goes and an old hand sees a clean course. Drawn on the screen (each arrow at the screen spot of its
## path point, pointing the way the path goes on the screen) and not in the world: in a V-chute the path lies between the walls, and arrows
## in the world were cut by them or seen edge-on. Shape (an arrowhead), not colour, carries the meaning. Client only; reads the stored
## path of the stage (SCourse stage "path"), nothing when a course has none.
const AHEAD := 9               ## arrows drawn in front of the runner
const STEP := 2                ## every second point of the path (the turtle lays one about every 3 m)
const LIFT := 0.8
var client: SClient
var on := true
var shown := 0                 ## arrows drawn in the last frame (tests)
var _idx := 0
var _stage := -1

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_dt: float) -> void:
	visible = on and client != null and client.driver != null and not client.spectating()
	if visible: queue_redraw()

func _draw() -> void:
	shown = 0
	if client == null or client.driver == null: return   # drawn once before the first _process
	var sim := client.driver.sim
	var path: PackedVector3Array = client.course.stages[sim.stage].path
	var cam := get_viewport().get_camera_3d()
	if path.size() < 3 or sim.finished or cam == null: return
	if sim.stage != _stage: _stage = sim.stage; _idx = 0
	var pos := sim.st.pos
	var best := _idx; var bd := INF
	for i in range(maxi(_idx - 3, 0), mini(_idx + 14, path.size() - 1)):
		var d := Vector2(path[i].x - pos.x, path[i].z - pos.z).length_squared()
		if d < bd: bd = d; best = i
	_idx = best
	var u := size.y / 1080.0
	var ppm := size.y / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))   # pixels per metre at a distance of 1 m
	var readout := Rect2(size.x * 0.5 - 150.0 * u, size.y - 360.0 * u, 300.0 * u, 230.0 * u)   # the speed digits: no arrow behind them
	var n := 0
	var i := _idx + 1
	while i < path.size() - 1 and n < AHEAD:
		var a := path[i] + Vector3(0, LIFT, 0); var b := path[mini(i + 1, path.size() - 1)] + Vector3(0, LIFT, 0)
		i += STEP; n += 1
		if cam.is_position_behind(a) or cam.is_position_behind(b): continue
		var sa := cam.unproject_position(a)
		var dist := cam.global_position.distance_to(a)
		var dir := cam.unproject_position(b) - sa
		dir = dir.normalized() if dir.length() > 0.5 else Vector2(0, -1)   # straight away from the eye: up the screen
		var s := clampf(1.4 * ppm / maxf(dist, 1.0), 16.0 * u, 64.0 * u)   # never tiny: an arrow far down the chute is still an arrow
		var k := float(n - 1) / AHEAD
		var al := (1.0 - k * 0.75) * 0.95 * clampf((dist - 4.0) / 6.0, 0.0, 1.0)   # none on top of the runner, fainter far ahead
		if al <= 0.02 or readout.has_point(sa) or not Rect2(Vector2.ZERO, size).grow(-s).has_point(sa): continue
		var nrm := Vector2(-dir.y, dir.x)
		shown += 1
		for layer in 2:   # a dark, larger one under the bright one: it reads on a pale ramp and on a dark one
			var k2 := 1.25 if layer == 0 else 1.0
			var col := Color(0.03, 0.05, 0.09, al * 0.7) if layer == 0 else Color(client.accent, al)
			var f := dir * s * k2; var w := nrm * s * k2
			draw_colored_polygon(PackedVector2Array([sa + f * 0.6, sa - f * 0.45 + w * 0.65, sa - f * 0.1 + w * 0.35, sa + f * 0.05, sa - f * 0.1 - w * 0.35, sa - f * 0.45 - w * 0.65]), col)
