class_name HoldSound
extends RefCounted
## Client: the sound of holding a prop with the physgun or the gravity gun. A hum (physgun_hum, a loop with whole cycles) that is lower and
## louder the heavier the held thing is (a crate hums high, a car low), a little stronger while it is moving, and a strained whine
## (physgun_strain) that grows when the prop cannot follow the aim: far from where the tool wants it and hardly moving, that is, blocked
## by a wall or too heavy. Both end with a short fade, never with a click. ToolFeedback ticks it while a tool is in hand.
const HUM := "physgun_hum"
const STRAIN := "physgun_strain"
const FADE := 0.07
var world: World
var weight := 0.0        ## 0 light (1 kg) .. 1 heavy (2 tonnes), of the held prop and what is welded to it
var strain := 0.0        ## 0 free .. 1 jammed (smoothed)
var speed := 0.0
var _pid := 0
var _let_go := 0         ## prop id I have let go of, until the server says so too
var _last := Vector3.ZERO
var _group_t := 0.0

## Pitch and level of the hum for a weight 0..1.
static func hum_pitch(w: float) -> float: return lerpf(1.32, 0.78, clampf(w, 0.0, 1.0))
static func hum_db(w: float) -> float: return lerpf(-17.0, -9.0, clampf(w, 0.0, 1.0))
static func weight_of(mass: float) -> float: return clampf(log(maxf(mass, 1.0)) / log(10.0) / 3.3, 0.0, 1.0)

func tick(tool: String, dt: float) -> void:
	var hold := world.tools.local_hold
	if hold != _let_go: _let_go = 0
	var prop: Prop = world.props.get_prop(hold) if hold != 0 and hold != _let_go and (tool == "physgun" or tool == "gravgun") else null
	if prop == null or dt <= 0.0:
		stop(); return
	var l := world.players.local
	if l == null: stop(); return
	var handler := world.handler_for("tool:" + tool) as ToolHandler
	if tool == "physgun" and handler != null and not handler.holding and _pid == prop.pid:
		# my click let go: the sound is made now, the server's own message about the release comes a round trip later and is dropped
		Sfx.play("physgun_release", null, 0.0, PropWeight.pitch_of(prop.mass))
		Sfx.hush("physgun_release", 0.6)
		_let_go = prop.pid
		stop(); return
	if _pid != prop.pid:
		_pid = prop.pid; _last = prop.global_position; strain = 0.0; _group_t = 99.0
	_group_t += dt
	if _group_t > 0.6:
		_group_t = 0.0
		var m := 0.0
		for pid: int in world.constraints.connected_props(prop.pid):
			var o := world.props.get_prop(pid)
			if o != null and not o.user_frozen: m += o.mass
		weight = weight_of(m if m > 0.0 else prop.mass)
	var pos := prop.global_position
	speed = lerpf(speed, pos.distance_to(_last) / dt, 1.0 - exp(-dt * 10.0)); _last = pos
	# where the tool wants the prop: along the aim at the held distance
	var goal := ToolServer.GRAV_DIST if tool == "gravgun" or handler == null else handler.dist
	var err := (l.eye_pos() + l.look_dir() * goal).distance_to(pos)
	var want := clampf((err - 0.9) / 2.0, 0.0, 1.0) * clampf(1.0 - speed / 2.5, 0.0, 1.0)
	strain = lerpf(strain, want, 1.0 - exp(-dt * 7.0))
	var effort := clampf(speed / 8.0, 0.0, 1.0)
	var pitch := hum_pitch(weight) * (1.0 + 0.05 * effort) * (1.16 if tool == "gravgun" else 1.0)
	var db := hum_db(weight) + 2.0 * effort
	if Sfx.has_loop(HUM): Sfx.set_loop(HUM, db, pitch)
	else: Sfx.start_loop(HUM, "physgun_hum", null, db, pitch)
	if strain > 0.12 or Sfx.has_loop(STRAIN):
		var sdb := lerpf(-34.0, -13.0, strain); var sp := lerpf(0.85, 1.3, strain)
		if strain > 0.12 and not Sfx.has_loop(STRAIN): Sfx.start_loop(STRAIN, "physgun_strain", null, sdb, sp)
		elif strain < 0.04: Sfx.stop_loop(STRAIN, FADE)
		else: Sfx.set_loop(STRAIN, sdb, sp)

func stop() -> void:
	if _pid == 0 and not Sfx.has_loop(HUM): return
	_pid = 0; strain = 0.0; speed = 0.0
	Sfx.stop_loop(HUM, FADE); Sfx.stop_loop(STRAIN, FADE)
