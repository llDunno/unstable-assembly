class_name SBuild
extends RefCounted
## OWNER S. Turtle for laying surf courses: a position, a heading, a descent angle. Chutes and walls are ribbons through shared
## cross sections, so consecutive pieces meet exactly: no seams, no steps, whatever the turn between them. Angles are degrees.
## Walls: "V" a chute (two walls meeting along the path), "L" one wall rising to the left of the path, "R" to the right.
const MAX_SECTIONS := 40

var pieces: Array[Dictionary] = []
var p := Vector3.ZERO           ## on the path line: the low edge of a wall, the crease of a chute
var yaw := 0.0                  ## radians, heading (0 = towards -z)
var pitch := 12.0               ## degrees the path descends
var roll := 55.0
var width := 7.0
var kind := "V"
var thick := 1.0
var trail := PackedVector3Array()    ## the path so far, a point per section (for bots and previews)
var sides := PackedFloat32Array()    ## per trail point: +1 wall high on the right, -1 on the left, 0 chute or gap
var marks: Array[Dictionary] = []    ## checkpoints: {p (feet position to respawn at), yaw}
var motion := {}                     ## Kinetic Courses: {k, amp, per, hold, ph} (SMotion kinds); the strips flushed while it is set move
var _left := PackedVector3Array()    ## open ribbon: low, high, low, high ...
var _right := PackedVector3Array()

func at(pos: Vector3, heading_deg := 0.0, descent_deg := 12.0) -> SBuild:
	flush(); p = pos; yaw = deg_to_rad(heading_deg); pitch = descent_deg
	return self

func heading_vec() -> Vector3:
	return Basis.from_euler(Vector3(-deg_to_rad(pitch), yaw, 0.0), EULER_ORDER_YXZ) * Vector3(0, 0, -1)

func turn(deg: float) -> SBuild:
	flush(); yaw += deg_to_rad(deg); return self

func advance(distance: float) -> SBuild:
	flush()
	if trail.is_empty(): trail.append(p); sides.append(0.0)
	p += heading_vec() * distance
	trail.append(p); sides.append(0.0)
	return self

## A checkpoint at the current path point (the respawn is a little above it, on a chute).
func mark() -> SBuild:
	flush()
	marks.append({"p": p + Vector3(0, 1.2, 0), "yaw": yaw, "sz": Vector2(7, 7)})
	return self

## Drops the path by `h` metres (the next piece starts lower, so a flying runner lands on it).
func lower(h: float) -> SBuild:
	flush(); p.y -= h
	trail.append(p); sides.append(0.0)
	return self

## Moves the path sideways (positive = right of the heading): the transfer between two walls.
func shift(lateral: float) -> SBuild:
	flush()
	var right := Basis(Vector3.UP, yaw) * Vector3.RIGHT
	p += right * lateral
	trail.append(p); sides.append(0.0)
	return self

func _frame(roll_deg: float) -> Basis:
	return Basis.from_euler(Vector3(-deg_to_rad(pitch), yaw, deg_to_rad(roll_deg)), EULER_ORDER_YXZ)

## Section of the open ribbon at the current state.
func _section() -> void:
	if kind != "R":
		var bl := _frame(-roll)
		_left.append(p); _left.append(p - bl.x * width)       # low edge on the path, high edge to the left
	if kind != "L":
		var br := _frame(roll)
		_right.append(p); _right.append(p + br.x * width)

## Continues the wall or chute `length` further. `turn_deg` bends the heading over this piece; NaN keeps a value.
func run(length: float, turn_deg := 0.0, new_kind := "", new_roll := NAN, new_width := NAN, new_descent := NAN) -> SBuild:
	if new_kind != "" and new_kind != kind: flush(); kind = new_kind
	if _left.is_empty() and _right.is_empty(): _section()
	var yaw0 := yaw
	yaw += deg_to_rad(turn_deg) * 0.5
	if not is_nan(new_descent): pitch = new_descent
	var mid := heading_vec()
	yaw = yaw0 + deg_to_rad(turn_deg)
	if not is_nan(new_roll): roll = new_roll
	if not is_nan(new_width): width = new_width
	if trail.is_empty(): trail.append(p); sides.append(0.0)
	p += mid * length
	trail.append(p); sides.append(1.0 if kind == "R" else -1.0 if kind == "L" else 0.0)
	_section()
	if _left.size() / 2 >= MAX_SECTIONS or _right.size() / 2 >= MAX_SECTIONS: _split()
	return self

func chute(length: float, turn_deg := 0.0, new_roll := NAN, new_width := NAN, new_descent := NAN) -> SBuild:
	return run(length, turn_deg, "V", new_roll, new_width, new_descent)

func _split() -> void:
	var l := _left.slice(_left.size() - 2); var r := _right.slice(_right.size() - 2)
	flush()
	_left = l; _right = r

## Closes the open ribbon into pieces.
func flush() -> void:
	if _left.size() >= 4: pieces.append(_with_motion(SCourse.strip(_left, thick)))
	if _right.size() >= 4: pieces.append(_with_motion(SCourse.strip(_right, thick)))
	_left = PackedVector3Array(); _right = PackedVector3Array()

## The pieces laid from here on move like this (see SMotion): "slide" sideways (positive amp = to the right of the heading),
## "lift" straight up, "swing" about the high edge of the ribbon so that the low edge drops away. Call still() to stop.
func moving(mv: Dictionary) -> SBuild:
	flush(); motion = mv.duplicate(); return self

func still() -> SBuild:
	flush(); motion = {}; return self

func _with_motion(pc: Dictionary) -> Dictionary:
	if motion.is_empty(): return pc
	var mv := motion.duplicate()
	var pts: PackedVector3Array = pc.pts
	var lo0 := pts[0]; var lo1 := pts[pts.size() - 2]
	var along := (lo1 - lo0).normalized() if lo1.distance_to(lo0) > 0.01 else heading_vec()
	if mv.k == SMotion.SWING:     # a trapdoor hinged along the high edge: the low edge, where the runner is, drops away
		var hi0 := pts[1]; var hi1 := pts[pts.size() - 1]
		var hinge := (hi1 - hi0).normalized() if hi1.distance_to(hi0) > 0.01 else along
		var w := lo0 - hi0
		if (Basis(hinge, 0.2) * w).y > w.y: hinge = -hinge
		mv["ax"] = hinge; mv["piv"] = hi0
	elif mv.k == SMotion.SLIDE:
		mv["ax"] = Vector3(along.x, 0.0, along.z).normalized().cross(Vector3.UP)
	return SCourse.moving(pc, mv)

## A single flat-edged ramp (a box), see SCourse.ramp().
func ramp(length: float, wd: float, roll_deg: float, turn_deg := 0.0, descent := NAN) -> SBuild:
	flush(); yaw += deg_to_rad(turn_deg)
	if not is_nan(descent): pitch = descent
	pieces.append(SCourse.ramp(p, yaw, length + 0.4, wd, roll_deg, pitch))
	return advance(length)

## Level slab (a box): a landing, a start pad. `top` is the middle of the top face; the slab hangs below it.
func slab(top: Vector3, size_x: float, size_z: float, depth := 1.0, heading := 0.0) -> SBuild:
	pieces.append(SCourse.box(top - Vector3(0, depth * 0.5, 0), Vector3(size_x, depth, size_z), heading))
	return self

func done() -> Array[Dictionary]:
	flush(); return pieces
