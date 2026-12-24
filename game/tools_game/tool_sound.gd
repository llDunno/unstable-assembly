class_name ToolSound
extends Node
## OWNER B. Small pitch-varied one-shots for tool clicks with a pitch of the caller's own (by tool and outcome). Sounds come from
## the same files and trims as Sfx, one of the takes at random. Repeats of the same cue within half a second get quieter, so a held or
## hammered button never turns into noise. Dedicated servers play nothing.
const POOL := 12
const TAIL_DB := -13.0      ## the ring-out under every cue, against the cue's own level
static var _tail: AudioStreamWAV
static var _none: AudioStreamWAV
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _cache := {}
var _last := {}    ## cue key -> [msec, streak]

func _ready() -> void:
	if Net.is_dedicated(): return
	for i in POOL:
		var p := AudioStreamPlayer.new(); p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		add_child(p); _players.append(p)

## The soft ring-out under a cue: the files are 40 to 50 ms ticks, too short to be sure to be heard as a cue (and to be seen by the response gate, which samples
## once per drawn frame). A small decaying two-tone ring of 0.16 s, made once; it plays with the cue at its pitch.
static func tail_stream() -> AudioStreamWAV:
	if _tail != null: return _tail
	var rate := 22050; var n := int(rate * 0.16)
	var data := PackedByteArray(); data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var env := minf(t / 0.004, 1.0) * exp(-t / 0.05)
		data.encode_s16(i * 2, int(clampf((sin(TAU * 1250.0 * t) * 0.6 + sin(TAU * 1870.0 * t) * 0.25) * env * 0.5, -1.0, 1.0) * 32000.0))
	_tail = AudioStreamWAV.new(); _tail.format = AudioStreamWAV.FORMAT_16_BITS; _tail.mix_rate = rate; _tail.stereo = false; _tail.data = data
	return _tail

## "Nothing there": one soft falling breath of 0.13 s, the same for every tool (a click at nothing is answered one way, item 11). Made once, never a file: it is
## long enough to be heard whole, and the same stream every time, so it is the one name for the answer.
static func none_stream() -> AudioStreamWAV:
	if _none != null: return _none
	var rate := 22050; var n := int(rate * 0.13)
	var data := PackedByteArray(); data.resize(n * 2)
	var ph := 0.0
	for i in n:
		var t := float(i) / rate
		ph += TAU * lerpf(760.0, 430.0, t / 0.13) / rate
		var env := minf(t / 0.006, 1.0) * exp(-t / 0.05)
		data.encode_s16(i * 2, int(clampf(sin(ph) * env * 0.5, -1.0, 1.0) * 32000.0))
	_none = AudioStreamWAV.new(); _none.format = AudioStreamWAV.FORMAT_16_BITS; _none.mix_rate = rate; _none.stereo = false; _none.data = data
	return _none

func _stream(name: String) -> AudioStream:
	if name == "none": return none_stream()
	var list: Array = Sfx.MAP.get(name, [])
	if list.is_empty(): return null
	var f: String = list[randi() % list.size()]
	if _cache.has(f): return _cache[f]
	var s: AudioStream = load(Sfx.DIR + f) if ResourceLoader.exists(Sfx.DIR + f) else null
	_cache[f] = s
	return s

## key groups repeats (tool + outcome); pitch is the centre, varied by +-6 %; volume_db is the first-hit level.
func play(name: String, key: String, pitch := 1.0, volume_db := 0.0) -> void:
	if _players.is_empty(): return
	var s := _stream(name)
	if s == null: return
	var now := Time.get_ticks_msec()
	var l: Array = _last.get(key, [-10000, 0])
	var streak: int = l[1] + 1 if now - int(l[0]) < 500 else 0
	if now - int(l[0]) < 60: return
	_last[key] = [now, streak]
	var p := _players[_next]; _next = (_next + 1) % POOL
	p.stream = s
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.volume_db = volume_db + Sfx.trim(name) - minf(float(streak) * 3.0, 9.0)
	p.play()
	if name == "none": return
	var t := _players[_next]; _next = (_next + 1) % POOL
	t.stream = tail_stream(); t.pitch_scale = p.pitch_scale; t.volume_db = p.volume_db + TAIL_DB
	t.play()
