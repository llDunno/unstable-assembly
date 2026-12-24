class_name SoundOcclusion
extends Node
## Walls muffle sound (docs/DEPTH.md item 254). Every positional voice that registers with `track` is tested five times a second
## with one ray from the listener to the voice (blocks and scenery only): behind a wall it moves to the "SFXMuffled" bus (a low-pass
## filter that sends to "SFX") and loses 10 dB, in the open it goes back. The change eases in over 0.15 s. Client only; `Sfx` owns
## the one instance and the sound pools call `SoundOcclusion.track(player)` after they start a voice.
const BUS := "SFXMuffled"
const CUTOFF := 1300.0
const DROP_DB := 10.0
const TICK := 0.2
const SKIN := 0.35          ## the ray stops this far short of the voice, so a voice standing against a wall is not behind it
const MIN_DIST := 2.0

class Entry:
	var player: AudioStreamPlayer3D
	var base_db := 0.0       ## the volume the caller asked for
	var blocked := false
	var k := 0.0             ## 0 open, 1 muffled (eased)
	var born := 0.0

var tracked: Array[Entry] = []
var rays := 0                ## rays cast so far (tests and the perf overlay read it)
var _t := 0.0
var _clock := 0.0

static func ensure_bus() -> void:
	if AudioServer.get_bus_index(BUS) >= 0: return
	AudioServer.add_bus(); var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master")
	var lp := AudioEffectLowPassFilter.new(); lp.cutoff_hz = CUTOFF; lp.resonance = 0.6
	AudioServer.add_bus_effect(i, lp)

## Registers a voice that just started playing. `base_db` is the volume it was started with.
static func track(p: AudioStreamPlayer3D) -> void:
	if Sfx.occlusion != null and is_instance_valid(p): Sfx.occlusion.add(p)

func add(p: AudioStreamPlayer3D) -> void:
	for e in tracked:
		if e.player == p:
			e.base_db = p.volume_db; e.born = _clock
			e.k = 0.0; e.blocked = false   # a reused voice is a new sound: the next ray decides again
			e.player.bus = _normal_bus(p)
			return
	var en := Entry.new(); en.player = p; en.base_db = p.volume_db; en.born = _clock
	tracked.append(en)

func _ready() -> void:
	ensure_bus()
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(dt: float) -> void:
	_clock += dt
	for i in range(tracked.size() - 1, -1, -1):
		var e := tracked[i]
		if not is_instance_valid(e.player) or (not e.player.playing and _clock - e.born > 0.5):
			if is_instance_valid(e.player): _release(e)
			tracked.remove_at(i); continue
		var goal := 1.0 if e.blocked else 0.0
		if not is_equal_approx(e.k, goal):
			e.k = move_toward(e.k, goal, dt / 0.15)
			e.player.volume_db = e.base_db - DROP_DB * e.k
			e.player.bus = BUS if e.k > 0.0 else _normal_bus(e.player)

func _normal_bus(_p: AudioStreamPlayer3D) -> String:
	return "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"

func _release(e: Entry) -> void:
	e.player.volume_db = e.base_db; e.player.bus = _normal_bus(e.player)

func _physics_process(dt: float) -> void:
	_t += dt
	if _t < TICK or tracked.is_empty(): return
	_t = 0.0
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var space := get_viewport().world_3d.direct_space_state
	for e in tracked:
		if is_instance_valid(e.player) and e.player.playing: e.blocked = is_blocked(space, cam.global_position, e.player.global_position)

## True when blocks or scenery stand between `from` (the listener) and `to` (the voice).
func is_blocked(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var d := from.distance_to(to)
	if d < MIN_DIST: return false
	rays += 1
	var end := to + (from - to) / d * SKIN
	var q := PhysicsRayQueryParameters3D.create(from, end, Layers.WORLD)
	return not space.intersect_ray(q).is_empty()
