class_name NSfx
## OWNER N. Small sound player for the weapon, item and zombie sounds (assets/sounds/n_<name>.wav), so that audio/ needs no
## changes. NSfx.play("shotgun", position) or NSfx.play("reload"). Ignored on a dedicated server and for unknown names.
## Voices (wave 3): a folder assets/sounds/voice/<name>/ holds takes <name>_1.wav, <name>_2.wav ... and an optional far layer
## <name>_far_1.wav ...; a play picks a take that is not the last one, varies pitch and level, and adds the far layer: a long, dull
## tail that carries (large unit size, long reach) while the near layer is sharp and falls off quickly. Own sounds (no position) are
## flat: the near layer in the ear, the far layer low as the room. How far a voice carries follows its row in data/sound_table.json.
const DIR := "res://assets/sounds/n_%s.wav"
const VOICE_DIR := "res://assets/sounds/voice/%s/%s_%d.wav"
const VOICE_FAR := "res://assets/sounds/voice/%s/%s_far_%d.wav"
const MAX_TAKES := 6
const PITCH_JITTER := 0.04
const WORLD_DB := 3.0         ## a shot heard in the world is a little louder than the same flat: the world falls off, the ear does not
const FLAT_FAR_DB := -6.0     ## the far layer of an own shot, under the near layer
const GUN_LOUD := 45.0        ## a sound that carries this far in the sound table is a gunshot ...
const GUN_UNIT := 15.0        ## ... and is at full volume at least this far, so that a pistol or an SMG across a yard is still there (not 9 m of the table)
const POOL := 16
const FAR_POOL := 10
static var _cache := {}
static var _voices := {}      ## name -> {near: Array[AudioStream], far: Array[AudioStream]}
static var _lastpick := {}
static var _root: Node
static var _p3: Array[AudioStreamPlayer3D] = []
static var _far3: Array[AudioStreamPlayer3D] = []
static var _next_far := 0
static var _flat: Array[AudioStreamPlayer] = []   ## own sounds: a few voices, so that an automatic gun does not cut its own shots
static var _flat_far: Array[AudioStreamPlayer] = []
static var _nf := 0
static var _nff := 0
static var _p2: AudioStreamPlayer
static var _next := 0
static var _hooked := false

## Static caches hold resources; freeing them when the tree goes down keeps the exit log clean.
static func install_exit_hook() -> void:
	if _hooked: return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null: return
	_hooked = true
	tree.root.tree_exiting.connect(func() -> void:
		for cls in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
			for pl in tree.root.find_children("*", cls, true, false):
				pl.stop(); pl.stream = null
		_cache.clear(); _voices.clear(); _p3.clear(); _far3.clear(); _flat.clear(); _flat_far.clear(); _p2 = null; _root = null
		WeaponModels._mats.clear(); UndeadBuild.clear_cache(); ItemDefs._icons.clear(); ItemManager._disc = null; BYTheme._theme = null)

static func _ensure() -> bool:
	if Net.is_dedicated(): return false
	install_exit_hook()
	if is_instance_valid(_root): return true
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null: return false
	_root = Node.new(); _root.name = "NSfx"; tree.root.add_child(_root)
	_p3.clear(); _far3.clear()
	for i in POOL:
		var p := AudioStreamPlayer3D.new(); p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		p.unit_size = 12.0; p.max_distance = 90.0; _root.add_child(p); _p3.append(p)
	for i in FAR_POOL:
		var p := AudioStreamPlayer3D.new(); p.bus = _p3[0].bus; p.unit_size = 40.0; p.max_distance = 300.0; _root.add_child(p); _far3.append(p)
	_p2 = AudioStreamPlayer.new(); _p2.bus = _p3[0].bus; _root.add_child(_p2)
	_flat.clear(); _flat.append(_p2); _flat_far.clear(); _nf = 0; _nff = 0
	for i in 3:
		var f := AudioStreamPlayer.new(); f.bus = _p2.bus; _root.add_child(f); _flat.append(f)
	for i in 4:
		var f := AudioStreamPlayer.new(); f.bus = _p2.bus; _root.add_child(f); _flat_far.append(f)
	return true

static func stream(name: String) -> AudioStream:
	if _cache.has(name): return _cache[name]
	var path := DIR % name
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	_cache[name] = s
	return s

## The takes of a voice: {near, far}, both empty when there is no voice folder of this name.
static func voice(name: String) -> Dictionary:
	if _voices.has(name): return _voices[name]
	var v := {"near": [] as Array, "far": [] as Array}
	for k in range(1, MAX_TAKES + 1):
		var a := VOICE_DIR % [name, name, k]
		if ResourceLoader.exists(a): v.near.append(load(a))
		var b := VOICE_FAR % [name, name, k]
		if ResourceLoader.exists(b): v.far.append(load(b))
	_voices[name] = v
	return v

## Loads the takes of these sounds now, so that the first shot or reload in a world does not pay for it (a first reload click cost
## about 7 ms once). Nothing plays; ignored on a dedicated server.
static func warm(names: Array) -> void:
	if Net.is_dedicated(): return
	for n in names:
		var nm := str(n)
		if nm == "": continue
		if (voice(nm).near as Array).is_empty(): stream(nm)

static func has_sound(name: String) -> bool:
	return not (voice(name).near as Array).is_empty() or ResourceLoader.exists(DIR % name)

## pos: Vector3 plays positionally, null plays flat (own gun, UI). volume_db and pitch for variety; every play also varies by itself.
static func play(name: String, pos: Variant = null, volume_db := 0.0, pitch := 1.0) -> Array:
	if not _ensure(): return []
	var v := voice(name)
	var near: Array = v.near
	var pt := pitch * randf_range(1.0 - PITCH_JITTER, 1.0 + PITCH_JITTER)
	var db := volume_db + randf_range(-0.9, 0.5)
	var s: AudioStream
	var take := 0
	if near.is_empty():
		s = stream(name)
		if s == null: return []
	else:
		take = randi() % near.size()
		if near.size() > 1 and take == int(_lastpick.get(name, -1)): take = (take + 1 + randi() % (near.size() - 1)) % near.size()
		_lastpick[name] = take
		s = near[take]
	var far: Array = v.far
	var fs: AudioStream = far[take % far.size()] if not far.is_empty() else null
	if pos is Vector3:
		db += WORLD_DB
		var loud := SoundTable.loudness(name)
		var unit := clampf(loud * 0.18, 6.0, 22.0) if not near.is_empty() else 12.0
		if loud >= GUN_LOUD and not near.is_empty(): unit = maxf(unit, GUN_UNIT)
		var p := _p3[_next]; _next = (_next + 1) % POOL
		p.stream = s; p.volume_db = db; p.pitch_scale = pt; p.unit_size = unit; p.attenuation_filter_cutoff_hz = 12000.0 if loud >= GUN_LOUD else 5000.0; p.global_position = pos; p.bus = _p2.bus; p.play()
		SoundOcclusion.track(p)
		if fs != null:
			var q := _far3[_next_far]; _next_far = (_next_far + 1) % FAR_POOL
			q.stream = fs; q.volume_db = db; q.pitch_scale = pt * 0.98; q.unit_size = unit * 4.0; q.global_position = pos; q.bus = _p2.bus; q.play()
			SoundOcclusion.track(q)
		SoundTable.heard(name, pos)
		return []
	else:
		var f := _flat[_nf]; _nf = (_nf + 1) % _flat.size()
		f.stream = s; f.volume_db = db; f.pitch_scale = pt; f.play()
		var voices: Array = [[f, s]]
		if fs != null:
			var g := _flat_far[_nff]; _nff = (_nff + 1) % _flat_far.size()
			g.stream = fs; g.volume_db = db + FLAT_FAR_DB; g.pitch_scale = pt; g.play()
			voices.append([g, fs])
		SoundTable.heard(name)
		return voices

## Stops what an own (flat) play started, e.g. a reload that was put away. `voices` is what play() returned; a voice that was meanwhile given to
## another sound (the pool is round-robin) is left alone.
static func stop(voices: Array) -> void:
	for v: Array in voices:
		var pl: AudioStreamPlayer = v[0]
		if is_instance_valid(pl) and pl.playing and pl.stream == v[1]: pl.stop()
