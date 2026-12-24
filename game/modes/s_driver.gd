class_name SurfDriver
extends RefCounted
## OWNER S. Drives the local player through the surf simulation (see SSim). LocalController calls step() every physics tick
## instead of its own walking and absorb() when the server moves the player. Keeps the input logs that records are made from.
signal event(e: Dictionary)

const LAT_TOL := 4.0        ## a server move this close to ours is the answer to one of our own events

var sim: SSim
var active := true
var hold := false           ## spectating: the body stays where it is
var practice := false
var tainted := false        ## the server moved us against our will: this run can no longer be a record
var map_log := PackedByteArray()
var stage_log := PackedByteArray()
var saves: Array[Dictionary] = []   ## practice positions, newest last
var _load_i := -1
var _load_t := 0.0
var expect_corr := 0
var last_keys := 0
var _keys_prev := 0

func _init(c: SCourse) -> void:
	sim = SSim.new(c)

func reset_logs() -> void:
	map_log = PackedByteArray(); stage_log = PackedByteArray(); tainted = false

## Speed over the ground (m/s) and total.
func speed() -> float: return sim.st.vel.length()

func step(c: LocalController, _dt: float, inp: Dictionary) -> void:
	if hold or c.frozen or not c.alive:
		c.velocity = Vector3.ZERO; return
	var move: Vector2 = inp.get("move", Vector2.ZERO)
	var bot := not c.bot.is_empty()
	var rs: bool = inp.get("restart_stage", false) or (not bot and Input.is_action_just_pressed("surf_restart", true))
	var rm: bool = inp.get("restart_map", false) or (not bot and Input.is_action_just_pressed("surf_restart_map", true))
	var keys := SLog.keys_from(move, inp.get("jump", false), rs, rm)
	var yq := SLog.quant_yaw(c.yaw)
	last_keys = keys
	var ev := sim.tick(keys, yq)
	if not practice and not tainted:
		SLog.push(map_log, keys, yq); SLog.push(stage_log, keys, yq)
	for e: Dictionary in ev:
		event.emit(e)
		match e.k:
			SSim.RESTART_MAP: reset_logs()
			SSim.RESTART_STAGE: stage_log = PackedByteArray()
			SSim.FALL: if e.reset: stage_log = PackedByteArray()
			SSim.GATE: stage_log = PackedByteArray()
	c.global_position = sim.st.pos
	c.velocity = sim.st.vel

## The server placed us. Returns true when LocalController must not apply it (it was the answer to our own event).
func absorb(c: LocalController, pos: Vector3, _yaw: float, id: int, _vel: Vector3) -> bool:
	c.corr_echo = id
	var near := pos.distance_to(sim.st.pos) < LAT_TOL
	if expect_corr > 0:
		expect_corr -= 1
		if near: return true
	elif near and pos.distance_to(sim.st.pos) < 0.05: return true
	# the server disagrees: take its position, and this run is no record
	sim.st.pos = pos; sim.st.vel = Vector3.ZERO
	tainted = true
	map_log = PackedByteArray(); stage_log = PackedByteArray()
	c.global_position = pos; c.velocity = Vector3.ZERO; c._prev = pos; c._cur = pos
	return true

func sent_event() -> void: expect_corr += 1

# --- practice -----------------------------------------------------------------------------
func set_practice(on: bool, c: LocalController) -> void:
	if on == practice: return
	practice = on
	if not on:
		saves.clear()
		sim.reset_run(0); reset_logs()
		c.global_position = sim.st.pos; c.velocity = Vector3.ZERO

func save_spot(c: LocalController) -> void:
	var d := sim.snapshot(); d.yaw = c.yaw
	saves.append(d)
	if saves.size() > 6: saves.pop_front()
	_load_i = -1

## Loads the newest saved position; pressing again within a second goes one further back.
func load_spot(c: LocalController) -> bool:
	if saves.is_empty(): return false
	var now := Time.get_ticks_msec() / 1000.0
	_load_i = (_load_i + 1) % saves.size() if now - _load_t < 1.0 and _load_i >= 0 else 0
	_load_t = now
	var d: Dictionary = saves[saves.size() - 1 - _load_i]
	sim.restore(d); c.yaw = d.yaw; c.pitch = 0.0
	c.global_position = sim.st.pos; c.velocity = sim.st.vel
	return true
