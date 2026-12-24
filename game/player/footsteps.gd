class_name Footsteps
extends Node
## Client: positional footsteps for everybody, by ground material (docs/DEPTH.md item 253). One of these is a child of the
## local controller and of every remote player. It counts the distance walked and plays one step per stride from where the
## body is, with the sound of what is underfoot: `step_<family>` from the sound table when it has that name (families are
## `Materials.sound`: wood soft metal glass stone dirt plastic liquid), else the code-made fallback in Synth. Crouching is
## silent. A landing after a real fall thuds.
const STRIDE := 2.0
const STRIDE_SPRINT := 1.5
const LAND_AIR := 0.3        ## seconds in the air before a landing is heard
const LAND_SPEED := 9.0      ## fastest downward speed (m/s) of a fall that thuds; an ordinary jump peaks near 7
const UNIT := 5.0
const REACH := 32.0
const FOE_DB := 2.5          ## the steps of an enemy are a little louder than a friend's: you should hear who comes
static var _files := {}      ## name -> Array[AudioStream], from Sfx.MAP

var world: World
var voices: Voices
var _dist := 0.0
var _air := 0.0
var _fall := 0.0             ## fastest downward speed seen since leaving the ground
var _variant := 0
var steps_played := 0        ## counted for tests and the net overlay
var lands := 0               ## landing thuds played
var last_family := ""

func _physics_process(dt: float) -> void:
	if voices == null or world == null: return
	var body := get_parent()
	var st: Dictionary = _state(body)
	if st.is_empty() or not st.alive or st.seated or st.noclip:
		_dist = 0.0; _air = 0.0; _fall = 0.0; return
	if not st.grounded:
		_air += dt; _dist = 0.0; _fall = maxf(_fall, st.fall); return
	if _air >= LAND_AIR and _fall > LAND_SPEED and not body is LocalController: _land(st.pos)   # the local controller has its own landing sound
	_air = 0.0; _fall = 0.0
	if st.crouch: _dist = 0.0; return
	_dist += st.speed * dt
	if _dist >= (STRIDE_SPRINT if st.sprint else STRIDE):
		_dist = 0.0
		step(st.pos, st.sprint, body is LocalController)

## What the body does now: {pos, speed, grounded, crouch, sprint, alive, seated, noclip, fall}. Empty for an unknown parent.
func _state(body: Node) -> Dictionary:
	if body is LocalController:
		var l := body as LocalController
		return {"pos": l.global_position, "speed": Vector2(l.velocity.x, l.velocity.z).length(), "grounded": l.is_on_floor(), "crouch": l.crouching,
			"sprint": l.sprinting, "alive": l.alive, "seated": l.seat != null or l.seat_pid != 0, "noclip": l.noclip, "fall": -minf(l.velocity.y, 0.0)}
	if body is RemotePlayer:
		var r := body as RemotePlayer
		var fl := r.flags
		return {"pos": r.global_position, "speed": Vector2(r.vel.x, r.vel.z).length(), "grounded": fl & PMsg.F_GROUND != 0, "crouch": fl & PMsg.F_CROUCH != 0,
			"sprint": fl & PMsg.F_SPRINT != 0, "alive": fl & PMsg.F_ALIVE != 0, "seated": fl & PMsg.F_SEATED != 0, "noclip": fl & PMsg.F_NOCLIP != 0, "fall": -minf(r.vel.y, 0.0)}
	return {}

## Plays one step at `pos` for whatever is underfoot. Public so tests and scripted bodies can trigger it.
func step(pos: Vector3, sprint := false, mine := false) -> void:
	var cam := world.players.camera()
	if cam != null and cam.global_position.distance_to(pos) > REACH: return   # inaudible: do not use up a voice
	var fam := family_at(world, pos)
	last_family = fam
	steps_played += 1
	var foe := not mine and _foe()
	var db := (3.0 if sprint else -1.0) + (-3.0 if mine else 0.0) + (FOE_DB if foe else 0.0) + randf_range(-1.5, 0.5)
	# the recorded steps of the ground (assets/sounds/mat), one of three at random, pitch varied; the code-made ones are only the fallback
	var file := MatSound.play_family("step", fam, pos, db + 6.0, randf_range(0.92, 1.08) * (0.95 if sprint else 1.0), UNIT * (1.15 if foe else 1.0), REACH, "" if mine else ("step_run" if sprint else "step"))
	if file == "": voices.play(stream_for(fam, 0), pos, db, randf_range(0.92, 1.08), UNIT, REACH, "" if mine else ("step_run" if sprint else "step"))

## Is the body I belong to an enemy of the local player (a mode with teams, another team)?
func _foe() -> bool:
	var r := get_parent() as RemotePlayer
	if r == null or world.mode == null or not world.mode.uses_teams(): return false
	var me := Game.me()
	var info: PlayerInfo = Game.players.get(r.peer)
	return me != null and info != null and info.team != me.team

func _land(pos: Vector3) -> void:
	lands += 1
	var fam := family_at(world, pos)
	if MatSound.play_family("hit", fam, pos, 2.0, 0.85, 8.0, 40.0, "land") == "": voices.play(stream_for(fam, 0), pos, 4.0, 0.7, 8.0, 40.0)

## The material family of the ground at `feet`: one ray 0.7 m down (props count), water at the feet is "liquid".
static func family_at(world: World, feet: Vector3) -> String:
	var v := world.voxels
	if v.is_fluid(Vector3i(floori(feet.x), floori(feet.y + 0.1), floori(feet.z))): return "liquid"
	var hit := world.aim(feet + Vector3.UP * 0.35, Vector3.DOWN, 1.05, Layers.WORLD | Layers.PROPS)
	match str(hit.get("kind", "")):
		"block": return Materials.sound[BlockTable.mat[v.get_block(hit.cell)]]
		"prop":
			var prop: Prop = world.props.get_prop(int(hit.ref))
			if prop != null: return Materials.sound[prop.mat]
		"decor": return "stone"
	return "dirt"

## The sound table's `step_<family>` when it has one, else the code-made step.
static func stream_for(family: String, variant := 0) -> AudioStream:
	var key := "step_" + family
	if Sfx.MAP.has(key):
		if not _files.has(key):
			var list: Array[AudioStream] = []
			for f: String in Sfx.MAP[key]:
				if ResourceLoader.exists(Sfx.DIR + f): list.append(load(Sfx.DIR + f))
			_files[key] = list
		var pool: Array = _files[key]
		if not pool.is_empty(): return pool[variant % pool.size()]
	return Synth.step(family, variant)
