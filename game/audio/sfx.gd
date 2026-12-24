extends Node
## OWNER D. Autoload "Sfx": pooled 2D/3D one-shots, loops, and the Master/SFX/Music buses.
## Unknown names and dedicated servers are ignored silently.
## Names every module may use: jump land step break place spawn remove weld rope physgun_grab physgun_release punt
## freeze unfreeze undo tool error deny hit kill hurt death explode pickup click hover round_start
## round_win round_lose countdown chat impact engine skid coin rotate snap toggle horn veh_enter veh_exit engine_start engine_stop
## Loops (start_loop): physgun_hum physgun_strain engine_lo engine_hi engine_bike_lo engine_bike_hi engine_whine tyre_roll
## horn_loop (the driver's horn while the key is down) mach_belt mach_press mach_water mach_steam mach_gen mach_drill. Every one-shot varies a little in pitch and level, the same take never
## plays twice in a row, and each name has a trim (TRIM) that puts its group at the level of the sound table (docs/SOUND_TABLE.md).
## Settings: vol_master, vol_sfx, vol_music (0..1), music_on. Positional voices are muffled behind walls (SoundOcclusion), and every
## played sound is reported to SoundTable for captions.
const DIR := "res://assets/sounds/"
const MAP := {
	"jump": ["jump_a.ogg", "jump_b.ogg", "jump_c.ogg"], "land": ["land.ogg"], "step": ["walking.ogg"],
	"break": ["removal-a.ogg", "removal-b.ogg", "removal-c.ogg", "removal-d.ogg"],
	"place": ["placement-a.ogg", "placement-b.ogg", "placement-c.ogg", "placement-d.ogg"],
	"spawn": ["spawn.wav"], "remove": ["remove.wav"], "weld": ["weld.wav"], "rope": ["rope.wav"],
	"physgun_grab": ["physgun_grab.wav"], "physgun_release": ["physgun_release.wav"], "physgun_hum": ["physgun_hum.wav"],
	"punt": ["punt.wav"], "freeze": ["freeze.wav"], "unfreeze": ["unfreeze.wav"], "undo": ["undo.wav"],
	"tool": ["weapon_change.ogg"], "error": ["error.wav"],
	"hit": ["hit.wav"], "hurt": ["hurt.wav"], "death": ["death.wav"], "explode": ["explode.wav"], "pickup": ["pickup.wav"],
	"click": ["click.wav"], "hover": ["hover.wav"], "round_start": ["round_start.wav"], "round_win": ["round_win.wav"],
	"round_lose": ["round_lose.wav"], "countdown": ["countdown.wav"], "chat": ["chat.wav"], "impact": ["impact.ogg"],
	"engine": ["engine.ogg"], "skid": ["skid.ogg"], "coin": ["coin.ogg"], "rotate": ["rotate.ogg", "rotate_b.wav", "rotate_c.wav"], "toggle": ["toggle.ogg"],
	"kill": ["kill_1.wav", "kill_2.wav", "kill_3.wav"], "deny": ["deny_1.wav", "deny_2.wav"], "snap": ["snap_1.wav", "snap_2.wav", "snap_3.wav"],
	"horn": ["horn_1.wav", "horn_2.wav"], "veh_enter": ["door_open_1.wav", "door_open_2.wav"], "veh_exit": ["door_shut_1.wav", "door_shut_2.wav"],
	"engine_start": ["engine_start.wav"], "engine_stop": ["engine_stop.wav"],
	"physgun_strain": ["physgun_strain.wav"], "engine_lo": ["engine_lo.wav"], "engine_hi": ["engine_hi.wav"], "engine_bike_lo": ["engine_bike_lo.wav"],
	"engine_bike_hi": ["engine_bike_hi.wav"], "engine_whine": ["engine_whine.wav"], "tyre_roll": ["tyre_roll.wav"],
	"horn_loop": ["horn_loop.wav"], "mach_belt": ["mach_belt.wav"], "mach_press": ["mach_press.wav"], "mach_water": ["mach_water.wav"], "mach_steam": ["mach_steam.wav"],
	"mach_gen": ["mach_gen.wav"], "mach_drill": ["mach_drill.wav"],
	"music": ["music_loop.wav"]}
const POOL_2D := 12
const POOL_3D := 20
const JITTER := 0.045           ## pitch +- of every one-shot (a quarter tone is 0.03)
const LEVEL_JITTER := 0.7       ## dB +- of every one-shot
const MAX_LOOPS := 16           ## voices that loop at once (machines, engines, hums); the rest stay silent
const STINGERS := ["round_start", "round_win", "round_lose"]   ## the music ducks under these
const DUCK_DB := -7.0
## dB added to a name so that its group sits where docs/SOUND_TABLE.md says (peaks: interface -8, tools -8, small world sounds -9,
## breaks and impacts -6, hurt and death -6, explosion -3; RMS -15 to -22 by group). Measured from the files by tools_dev/snd_table.py, never more than 0.
const TRIM := {
	"click": -3.6, "toggle": -7.3, "chat": -1.1, "countdown": -4.9, "pickup": -4.9, "error": -10.2, "round_start": -4.1,
	"round_win": -4.1, "round_lose": -3.5, "tool": -9.7, "spawn": -5.4, "remove": -4.9, "weld": -5.5, "rope": -4.7,
	"physgun_grab": -7.6, "physgun_release": -7.2, "punt": -7.1, "freeze": -3.6, "unfreeze": -3.6, "undo": -3.6, "rotate": -10.1,
	"jump": -1.5, "place": -11.1, "break": -8.1, "impact": -7.8, "hit": -7.1, "kill": -5.0, "hurt": -4.4, "death": -4.6,
	"explode": -2.6, "horn": -4.8, "horn_loop": -4.8, "veh_enter": -0.5, "veh_exit": -0.5,
	"engine_start": -2.0, "skid": -0.4, "engine": -10.2}

var _cache := {}
var _p2: Array[AudioStreamPlayer] = []
var _p3: Array[AudioStreamPlayer3D] = []
var _next2 := 0
var _next3 := 0
var _last := {}
var _lastpick := {}
var _hush := {}                 ## name -> msec until which a play of it is dropped (a sound that was already played ahead of the server)
var _loops := {}
var _music: AudioStreamPlayer
var _off := false
var _duck := 0.0                ## dB the music bus is lowered by a stinger right now
var _music_db := 0.0            ## the music bus volume the settings ask for
var _duck_tw: Tween
var occlusion: SoundOcclusion   ## walls muffle positional voices (comfort/sound_occlusion.gd); null on a dedicated server

func _ready() -> void:
	_off = Net.is_dedicated()
	if _off: return
	for b in ["SFX", "Music"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus(); AudioServer.set_bus_name(AudioServer.bus_count - 1, b); AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	_limiter()
	for i in POOL_2D:
		var p := AudioStreamPlayer.new(); p.bus = "SFX"; add_child(p); _p2.append(p)
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new(); p.bus = "SFX"; p.unit_size = 10.0; p.max_distance = 70.0; add_child(p); _p3.append(p)
	_music = AudioStreamPlayer.new(); _music.bus = "Music"; add_child(_music)
	occlusion = SoundOcclusion.new(); occlusion.name = "Occlusion"; add_child(occlusion)
	Config.setting_changed.connect(func(k: String): if k.begins_with("vol_") or k == "music_on": apply_settings())
	apply_settings()
	for ls: Node in [VehicleSound.new(), MachineSound.new(), UseSound.new()]: add_child(ls)   # listeners that read the game's state (audio/vehicle_sound.gd, machine_sound.gd)

## A limiter on Master: a storm of explosions adds up on the bus and would clip at the speakers. The ceiling leaves a margin below 0 dB.
const LIMIT_DB := -1.5
func _limiter() -> void:
	for i in AudioServer.get_bus_effect_count(0): if AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter: return
	var lim := AudioEffectHardLimiter.new(); lim.ceiling_db = LIMIT_DB
	AudioServer.add_bus_effect(0, lim)

## Reads the volume settings into the buses and starts or stops the music.
func apply_settings() -> void:
	if _off: return
	for pair in [["Master", "vol_master", 1.0], ["SFX", "vol_sfx", 1.0], ["Music", "vol_music", 0.4]]:
		var v := clampf(float(Config.setting(pair[1], pair[2])), 0.0, 1.0)
		var db := linear_to_db(maxf(v, 0.0001)) if v > 0.0 else -80.0
		if pair[0] == "Music": _music_db = db; db += _duck if v > 0.0 else 0.0
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(pair[0]), db)
	var want := bool(Config.setting("music_on", false))
	if want and not _music.playing:
		_music.stream = _stream("music", true); _music.play()
	elif not want and _music.playing:
		_music.stop()

## The music steps back for a moment under a stinger (round start, win, lose): quick down, slow back.
func duck(db := DUCK_DB, hold := 1.4) -> void:
	if _off or _music == null or not _music.playing: return
	if _duck_tw != null and _duck_tw.is_valid(): _duck_tw.kill()
	_duck_tw = create_tween()
	_duck_tw.tween_method(_set_duck, _duck, db, 0.08)
	_duck_tw.tween_interval(hold)
	_duck_tw.tween_method(_set_duck, db, 0.0, 0.9)

func _set_duck(db: float) -> void:
	_duck = db
	if _music_db > -79.0: AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), _music_db + db)

## Drops the plays of `name` for the next `seconds` (a sound that was played at once, before the server's own message about it arrives).
func hush(name: String, seconds: float) -> void:
	_hush[name] = Time.get_ticks_msec() + int(seconds * 1000.0)

## The trim of a name in dB (0 for names without one).
func trim(name: String) -> float:
	return float(TRIM.get(name, 0.0))

## A file of the name's list; never the one played last when there is a choice (a single file varies by pitch and level instead).
func _pick(name: String, list: Array) -> String:
	if list.size() == 1: return list[0]
	var i := randi() % list.size()
	if i == int(_lastpick.get(name, -1)): i = (i + 1 + randi() % (list.size() - 1)) % list.size()
	_lastpick[name] = i
	return list[i]

func _stream(name: String, looped := false) -> AudioStream:
	var list: Array = MAP.get(name, [])
	if list.is_empty(): return null
	var file: String = _pick(name, list) if not looped else list[0]
	var key := file + ("#loop" if looped else "")
	if _cache.has(key): return _cache[key]
	var s: AudioStream = null
	if ResourceLoader.exists(DIR + file):
		s = load(DIR + file)
		if looped and s != null:
			s = s.duplicate()
			if s is AudioStreamWAV:
				if s.loop_mode == AudioStreamWAV.LOOP_DISABLED:
					s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_begin = 0
					s.loop_end = s.data.size() / (2 if s.format == AudioStreamWAV.FORMAT_16_BITS else 1) / (2 if s.stereo else 1)
			elif s is AudioStreamOggVorbis: s.loop = true
	_cache[key] = s
	return s

## One-shot. pos: Vector3 plays positionally, anything else plays flat. Pitch and level vary a little every time.
func play(name: String, pos: Variant = null, volume_db := 0.0, pitch := 1.0) -> void:
	if _off: return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(name, -1000)) < 35 or now < int(_hush.get(name, 0)): return
	var s := _stream(name)
	if s == null: return
	_last[name] = now
	var db := volume_db + trim(name) + randf_range(-LEVEL_JITTER, LEVEL_JITTER * 0.6)
	var pt := pitch * randf_range(1.0 - JITTER, 1.0 + JITTER)
	if pos is Vector3:
		var p := _p3[_next3]; _next3 = (_next3 + 1) % POOL_3D
		p.stream = s; p.volume_db = db; p.pitch_scale = pt; p.global_position = pos; p.bus = "SFX"; p.play()
		occlusion.add(p)
		SoundTable.heard(name, pos)
	else:
		var p := _p2[_next2]; _next2 = (_next2 + 1) % POOL_2D
		p.stream = s; p.volume_db = db; p.pitch_scale = pt; p.play()
		SoundTable.heard(name)
	if STINGERS.has(name): duck()

## Looping sound tied to a key (e.g. "physgun_hum"); call stop_loop(key) to end it. pos moves a 3D loop. unit and reach (3D only)
## are the distance of full volume and the distance where it is gone. At most MAX_LOOPS loops play at once; an extra one returns null.
func start_loop(key: String, name: String, pos: Variant = null, volume_db := 0.0, pitch := 1.0, unit := 10.0, reach := 70.0) -> Node:
	if _off: return null
	if _loops.has(key) and is_instance_valid(_loops[key]):
		if pos is Vector3 and _loops[key] is Node3D: _loops[key].global_position = pos
		return _loops[key]
	if _loops.size() >= MAX_LOOPS:
		for k: String in _loops.keys(): if not is_instance_valid(_loops[k]): _loops.erase(k)   # a loop freed by its owner leaves a stale key
		if _loops.size() >= MAX_LOOPS: return null
	var s := _stream(name, true)
	if s == null: return null
	var p: Node
	if pos is Vector3:
		p = AudioStreamPlayer3D.new(); p.unit_size = unit; p.max_distance = reach
	else:
		p = AudioStreamPlayer.new()
	p.bus = "SFX"; p.stream = s; p.volume_db = volume_db + trim(name); p.pitch_scale = pitch
	p.set_meta("trim", trim(name))
	add_child(p)
	if p is Node3D and pos is Vector3: p.global_position = pos
	p.play()
	if p is AudioStreamPlayer3D: occlusion.add(p)
	_loops[key] = p
	return p

## Moves the volume, pitch and place of a running loop (volume_db is the level before the name's trim). False when there is no such loop.
func set_loop(key: String, volume_db: float, pitch := -1.0, pos: Variant = null) -> bool:
	var p: Node = _loops.get(key)
	if p == null or not is_instance_valid(p): return false
	p.volume_db = volume_db + float(p.get_meta("trim", 0.0))
	if pitch > 0.0: p.pitch_scale = pitch
	if pos is Vector3 and p is Node3D: p.global_position = pos
	return true

func has_loop(key: String) -> bool:
	return _loops.has(key) and is_instance_valid(_loops[key])

func loop_count() -> int:
	return _loops.size()

## Ends a loop. With `fade` seconds it fades out first, so it never stops with a click.
func stop_loop(key: String, fade := 0.0) -> void:
	if not _loops.has(key): return
	var p: Node = _loops[key]
	_loops.erase(key)
	if not is_instance_valid(p): return
	if fade <= 0.0 or not p.is_inside_tree(): p.queue_free(); return
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", -60.0, fade)
	tw.tween_callback(p.queue_free)
