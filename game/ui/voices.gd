class_name Voices
extends Node
## Client: a small pool of positional voices for the interface sounds that need a pitch, a distance or a stream the
## sound table does not have (footsteps, pings, horns). Plays on the "SFX" bus like Sfx. Not created on a dedicated server.
const POOL := 14
var _voices: Array[AudioStreamPlayer3D] = []
var _flat: Array[AudioStreamPlayer] = []
var _next := 0
var _next_flat := 0
var _bus := "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"

func _ready() -> void:
	var bus := _bus
	for i in POOL:
		var p := AudioStreamPlayer3D.new(); p.bus = bus; p.unit_size = 6.0; p.max_distance = 40.0; add_child(p); _voices.append(p)
	for i in 3:
		var f := AudioStreamPlayer.new(); f.bus = bus; add_child(f); _flat.append(f)

## One-shot at `pos`. `unit` is the distance at which it is at full volume, `reach` where it is gone. `kind` is the name
## in the sound table that captions use ("" = not captioned).
func play(stream: AudioStream, pos: Vector3, db := 0.0, pitch := 1.0, unit := 6.0, reach := 40.0, kind := "") -> void:
	if stream == null: return
	var p := _voices[_next]; _next = (_next + 1) % POOL
	p.stream = stream; p.volume_db = db; p.pitch_scale = pitch; p.unit_size = unit; p.max_distance = reach
	p.global_position = pos; p.bus = _bus
	p.play()
	SoundOcclusion.track(p)
	if kind != "": SoundTable.heard(kind, pos)

## One-shot without a position (the sound of an interface action).
func play_flat(stream: AudioStream, db := 0.0, pitch := 1.0) -> void:
	if stream == null: return
	var p := _flat[_next_flat]; _next_flat = (_next_flat + 1) % _flat.size()
	p.stream = stream; p.volume_db = db; p.pitch_scale = pitch
	p.play()
