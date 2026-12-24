class_name Synth
extends RefCounted
## Sounds made in code, so the interface works without asset files: a car horn (a seamless loop), the ping blip and a
## footstep for each material family (docs/DEPTH.md item 205: wood, soft, metal, glass, stone, dirt, plastic, liquid).
## The footsteps are the fallback of `step_<family>` in Sfx.MAP: when the sound table has the family, Footsteps plays that
## file instead. Deterministic (fixed seeds), 22050 Hz mono, built once on first use. Never call on a dedicated server.
const RATE := 22050
const FAMILIES := ["wood", "soft", "metal", "glass", "stone", "dirt", "plastic", "liquid"]
const VARIANTS := 3
static var _cache := {}

## A looping two-tone horn (350 and 440 Hz: whole cycles in the 0.5 s loop, so it is seamless).
static func horn() -> AudioStreamWAV:
	if _cache.has("horn"): return _cache["horn"]
	var n := RATE / 2
	var f := PackedFloat32Array(); f.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for pair: Array in [[350.0, 1.0], [440.0, 0.9]]:
			for h in 5:
				var amp: float = float(pair[1]) / (h + 1.0)
				v += sin(TAU * float(pair[0]) * (h + 1.0) * t) * amp * (1.0 if h % 2 == 0 else 0.55)
		f[i] = v
	var s := _wav(f, 0.5, true)
	_cache["horn"] = s
	return s

## A short two-note blip for a new ping marker.
static func ping() -> AudioStreamWAV:
	if _cache.has("ping"): return _cache["ping"]
	var n := int(RATE * 0.42)
	var f := PackedFloat32Array(); f.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 9.0) * minf(t * 400.0, 1.0)
		var env2 := exp(-maxf(t - 0.09, 0.0) * 8.0) * clampf((t - 0.09) * 400.0, 0.0, 1.0)
		f[i] = sin(TAU * 880.0 * t) * env * 0.7 + sin(TAU * 1318.5 * t) * env2 * 0.8 + sin(TAU * 2637.0 * t) * env2 * 0.12
	var s := _wav(f, 0.55, false)
	_cache["ping"] = s
	return s

## One footstep of a material family; `variant` 0 to VARIANTS - 1 differs in the noise.
static func step(family: String, variant := 0) -> AudioStreamWAV:
	if family not in FAMILIES: family = "stone"
	var key := "step_%s_%d" % [family, variant % VARIANTS]
	if _cache.has(key): return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var p: Dictionary = _step_params(family)
	var n := int(RATE * float(p.len))
	var f := PackedFloat32Array(); f.resize(n)
	var lp := 0.0
	var gold := 1.0 + 0.06 * variant
	for i in n:
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		lp += float(p.lp) * (noise - lp)
		var v := lp * float(p.noise) * exp(-t * float(p.nd)) * minf(t * float(p.attack), 1.0)
		v += sin(TAU * float(p.thump) * gold * t) * float(p.tamp) * exp(-t * float(p.td))
		for r: Array in p.rings:
			v += sin(TAU * float(r[0]) * gold * t) * float(r[1]) * exp(-t * float(r[2]))
		if family == "liquid":
			v += sin(TAU * (260.0 + 900.0 * t) * t) * 0.35 * exp(-t * 14.0) * (0.6 + 0.4 * sin(TAU * 38.0 * t))
		f[i] = v
	var s := _wav(f, 0.75, false)
	_cache[key] = s
	return s

static func _step_params(family: String) -> Dictionary:
	match family:
		"wood": return {"len": 0.14, "lp": 0.45, "noise": 0.55, "nd": 55.0, "attack": 900.0, "thump": 150.0, "tamp": 0.9, "td": 32.0, "rings": [[820.0, 0.18, 70.0]]}
		"soft": return {"len": 0.16, "lp": 0.10, "noise": 0.9, "nd": 26.0, "attack": 260.0, "thump": 80.0, "tamp": 0.5, "td": 22.0, "rings": []}
		"metal": return {"len": 0.30, "lp": 0.6, "noise": 0.35, "nd": 60.0, "attack": 1200.0, "thump": 190.0, "tamp": 0.6, "td": 40.0, "rings": [[1180.0, 0.30, 16.0], [1870.0, 0.2, 20.0], [2650.0, 0.12, 24.0]]}
		"glass": return {"len": 0.22, "lp": 0.8, "noise": 0.3, "nd": 70.0, "attack": 1500.0, "thump": 240.0, "tamp": 0.3, "td": 50.0, "rings": [[2400.0, 0.3, 26.0], [3600.0, 0.22, 34.0], [5100.0, 0.1, 40.0]]}
		"stone": return {"len": 0.12, "lp": 0.85, "noise": 0.9, "nd": 70.0, "attack": 1800.0, "thump": 120.0, "tamp": 0.7, "td": 45.0, "rings": [[1500.0, 0.1, 80.0]]}
		"dirt": return {"len": 0.18, "lp": 0.22, "noise": 1.0, "nd": 34.0, "attack": 500.0, "thump": 70.0, "tamp": 0.7, "td": 26.0, "rings": []}
		"plastic": return {"len": 0.12, "lp": 0.5, "noise": 0.4, "nd": 60.0, "attack": 1200.0, "thump": 230.0, "tamp": 0.7, "td": 50.0, "rings": [[700.0, 0.3, 50.0]]}
		_: return {"len": 0.24, "lp": 0.3, "noise": 0.8, "nd": 14.0, "attack": 300.0, "thump": 110.0, "tamp": 0.3, "td": 18.0, "rings": []}

## Floats (any scale) to a 16 bit stream whose peak is `peak`.
static func _wav(f: PackedFloat32Array, peak: float, looped: bool) -> AudioStreamWAV:
	var m := 0.0001
	for v in f: m = maxf(m, absf(v))
	var data := PackedByteArray(); data.resize(f.size() * 2)
	for i in f.size(): data.encode_s16(i * 2, clampi(roundi(f[i] / m * peak * 32767.0), -32767, 32767))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS; s.mix_rate = RATE; s.stereo = false; s.data = data
	if looped:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_begin = 0; s.loop_end = f.size()
	return s
