class_name SSim
extends RefCounted
## OWNER S. The run simulation: one player's surf state plus the rules of the course (start pad cap, timer, gates,
## checkpoints, kill floor, restarts). tick() consumes exactly one logged input frame, so the client plays it live, a ghost
## replays it and the server re-simulates it to verify a record. No engine physics, no frame time.
## Events returned by tick(): {k: "start"|"gate"|"finish"|"fall"|"cp"|"restart_stage"|"restart_map", ...}
const START := "start"
const GATE := "gate"
const FINISH := "finish"
const FALL := "fall"
const CP := "cp"
const RESTART_STAGE := "restart_stage"
const RESTART_MAP := "restart_map"

var course: SCourse
var st := SurfMove.State.new()
var stage := 0
var cp := -1                      ## checkpoint reached in this stage
var map_started := false
var map_ticks := 0                ## clock of the run: from leaving the first start pad
var stage_started := false
var stage_ticks := 0              ## clock of the stage attempt: from leaving its start pad
var attempt_ticks := 0            ## ticks since the stage attempt began (including waiting on the pad)
var total_ticks := 0              ## all ticks fed since the last map restart
var finished := false
var stage_times: Array[int] = []  ## stage clock at each gate of this run
var split_times: Array[int] = []  ## map clock at each gate of this run
var practice := false
var in_zone := true
var vmax := 45.0

func _init(c: SCourse, first_stage := 0) -> void:
	course = c; vmax = c.vmax
	reset_run(first_stage)

func reset_run(first_stage := 0) -> void:
	stage = first_stage; cp = -1
	map_started = false; map_ticks = 0; total_ticks = 0; finished = false
	stage_times.clear(); split_times.clear()
	_enter_stage(stage)

func _enter_stage(s: int) -> void:
	stage = s; cp = -1
	_place(course.start_xf(s))
	stage_started = false; stage_ticks = 0; attempt_ticks = 0; in_zone = true

func _place(xf: Transform3D) -> void:
	st.pos = xf.origin.snapped(Vector3.ONE * SurfMove.QUANT); st.vel = Vector3.ZERO; st.ground = false; st.touching = false

func yaw_of_stage_start() -> float:
	return course.start_xf(stage).basis.get_euler().y

## Feeds one input frame. Returns the events of this tick (usually none).
func tick(keys: int, yaw_q: int) -> Array:
	var ev := []
	total_ticks += 1
	if keys & SLog.RESTART_MAP:
		reset_run(0); ev.append({"k": RESTART_MAP}); return ev
	if finished: return ev
	if keys & SLog.RESTART_STAGE:
		var s0 := stage
		_enter_stage(s0); ev.append({"k": RESTART_STAGE, "stage": s0}); return ev
	attempt_ticks += 1
	var mx := (1 if keys & SLog.RIGHT else 0) - (1 if keys & SLog.LEFT else 0)
	var my := (1 if keys & SLog.BACK else 0) - (1 if keys & SLog.FWD else 0)
	var before := st.pos
	var space := course.space(stage)
	space.clock = kinetic_clock()
	SurfMove.step(st, mx, my, SLog.yaw_of(yaw_q), keys & SLog.JUMP != 0, space, vmax)
	in_zone = course.in_start(stage, st.pos)
	if in_zone:
		var h := Vector2(st.vel.x, st.vel.z)
		if h.length() > SCourse.START_CAP:
			h = h.normalized() * SCourse.START_CAP; st.vel.x = h.x; st.vel.z = h.y
	elif not stage_started:
		stage_started = true; stage_ticks = 0
		if not map_started: map_started = true; map_ticks = 0
		ev.append({"k": START, "stage": stage})
	if stage_started: stage_ticks += 1
	if map_started: map_ticks += 1
	var c := course.cp_at(stage, st.pos)
	if c > cp:
		cp = c; ev.append({"k": CP, "stage": stage, "cp": c})
	if course.gate_crossed(stage, before, st.pos):
		stage_times.append(stage_ticks); split_times.append(map_ticks)
		var done := stage
		if stage + 1 >= course.stage_count():
			finished = true
			ev.append({"k": FINISH, "stage": done, "stage_ticks": stage_ticks, "map_ticks": map_ticks})
		else:
			ev.append({"k": GATE, "stage": done, "stage_ticks": stage_ticks, "map_ticks": map_ticks})
			_enter_stage(done + 1)
	elif st.pos.y < course.kill_y(stage):
		var back := cp
		if back >= 0:
			_place(course.start_xf(stage, back)); ev.append({"k": FALL, "stage": stage, "cp": back, "reset": false})
		else:
			_enter_stage(stage); ev.append({"k": FALL, "stage": stage, "cp": -1, "reset": true})
	return ev

## Ticks the moving pieces of this stage have run: 0 on the start pad, then the stage clock. A pure function of the input log.
func kinetic_clock() -> int: return stage_ticks if stage_started else 0

# --- practice ----------------------------------------------------------------------------
func snapshot() -> Dictionary:
	return {"pos": st.pos, "vel": st.vel, "stage": stage, "cp": cp, "yaw": 0.0, "ms": map_started, "mt": map_ticks,
		"ss": stage_started, "stt": stage_ticks}

func restore(d: Dictionary) -> void:
	stage = clampi(int(d.stage), 0, course.stage_count() - 1); cp = int(d.cp)
	st.pos = d.pos; st.vel = d.vel; st.ground = false; st.touching = false
	map_started = d.ms; map_ticks = d.mt; stage_started = d.ss; stage_ticks = d.stt
	in_zone = course.in_start(stage, st.pos)

## Speed over the ground, m/s.
func speed_h() -> float: return Vector2(st.vel.x, st.vel.z).length()
