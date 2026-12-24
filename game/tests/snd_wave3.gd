extends Node
## Wave 3 (sound) in the engine, on the imported samples: every mapped file loads; loops are whole-cycle seamless and really loop; every
## one-shot varies (pitch, level, take) and never repeats a take back to back; the guns have three takes with a far layer and pistol,
## SMG and rifle differ in measured spectrum and decay; world sounds fall off with distance, own ones are flat; the loop cap, the fade
## out, the music duck; kill and hit differ; engine gears and weight pitch behave.
## ./gd run -- --no-ui --no-save --test=res://tests/snd_wave3.gd [--out=<dir>]   (no world needed; with --out it writes <dir>/values.snd.json for the polish gate)
const T := preload("res://tests/b_util.gd")
const LOOPS := ["physgun_hum", "physgun_strain", "engine_lo", "engine_hi", "engine_bike_lo", "engine_bike_hi", "engine_whine", "tyre_roll", "horn_loop",
	"mach_belt", "mach_press", "mach_water", "mach_steam", "mach_gen", "mach_drill"]
const GUNS := ["blaster", "repeater", "smg", "rifle", "sniper", "shotgun", "launcher"]
var cam: Camera3D
var values := {}

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "snd_wave3"))
	await get_tree().process_frame
	cam = Camera3D.new(); cam.current = true; add_child(cam); cam.global_position = Vector3(0, 2, 0)
	if str(Config.args.get("only", "")) == "range": await _combat_range(); T.finish(get_tree(), "snd_wave3"); return   # a quick look at enemy gunfire levels
	_files()
	_loops()
	_voices()
	_vary()
	await _distance()
	await _loop_life()
	await _duck()
	await _select_and_hush()
	await _storm()
	_misc()
	var out := str(Config.args.get("out", ""))
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		FileAccess.open(out.path_join("values.snd.json"), FileAccess.WRITE).store_string(JSON.stringify(values, " "))
	T.finish(get_tree(), "snd_wave3")

## Samples of a 16 bit mono AudioStreamWAV as floats.
func pcm(s: AudioStreamWAV) -> PackedFloat32Array:
	var out := PackedFloat32Array(); var n := s.data.size() / 2
	out.resize(n)
	for i in n: out[i] = s.data.decode_s16(i * 2) / 32768.0
	return out

func _files() -> void:
	var missing := []
	for n: String in Sfx.MAP:
		for f: String in Sfx.MAP[n]:
			if not ResourceLoader.exists(Sfx.DIR + f) or load(Sfx.DIR + f) == null: missing.append(f)
	T.ok(missing.is_empty(), "every file of Sfx.MAP loads (%d names) %s" % [Sfx.MAP.size(), missing])
	var undefined := []
	for n in ["kill", "deny", "snap", "horn", "veh_enter", "veh_exit", "engine_start", "engine_stop", "rotate", "physgun_strain"]:
		if not Sfx.MAP.has(n): undefined.append(n)
	T.ok(undefined.is_empty(), "the new names are in the table %s" % [undefined])

# --- 68: loops have no seam ---------------------------------------------------------------------------------
func _loops() -> void:
	var worst := 0.0; var bad := []
	for n in LOOPS:
		var s := load(Sfx.DIR + Sfx.MAP[n][0]) as AudioStreamWAV
		if s == null or s.format != AudioStreamWAV.FORMAT_16_BITS or s.stereo: bad.append(n + " (format)"); continue
		var x := pcm(s); var cnt := s.loop_end if s.loop_end > 0 else x.size()   # the sample at loop_end is not played: the loop is [0, loop_end)
		var jump := absf(x[0] - x[cnt - 1])
		var steps := PackedFloat32Array(); steps.resize(cnt - 1)
		var sq := 0.0
		for i in cnt - 1:
			steps[i] = absf(x[i + 1] - x[i]); sq += steps[i] * steps[i]
		var below := 0
		for st in steps: if st < jump: below += 1
		var rank := float(below) / float(cnt - 1)   # where the loop-point jump sits among the ordinary steps: 0.99 = as big as the biggest 1 %
		var ratio := jump / maxf(sqrt(sq / float(cnt - 1)), 1e-9)
		worst = maxf(worst, ratio)
		var looped := s.loop_mode == AudioStreamWAV.LOOP_FORWARD and s.loop_end <= 0 or s.loop_end == cnt
		print("[snd] loop %-16s %5.2f s  jump %.2f x the usual step  rank %.3f  loop mode %d end %d of %d samples" % [n, cnt / float(s.mix_rate), ratio, rank, s.loop_mode, s.loop_end, x.size()])
		if rank > 0.995 or ratio > 6.0 or s.loop_mode != AudioStreamWAV.LOOP_FORWARD: bad.append("%s (rank %.3f ratio %.1f mode %d)" % [n, rank, ratio, s.loop_mode])
	values["snd.loops_checked"] = LOOPS.size(); values["snd.loops_bad"] = bad.size(); values["snd.loop_seam_worst_ratio"] = snappedf(worst, 0.01)
	T.ok(bad.is_empty(), "%d loops: the jump at the loop point is an ordinary step (worst %.1f x the usual), and they loop %s" % [LOOPS.size(), worst, bad])

# --- the guns ------------------------------------------------------------------------------------------------
func goertzel(x: PackedFloat32Array, n: int, f: float, sr: float) -> float:
	var k := 2.0 * cos(TAU * f / sr); var s1 := 0.0; var s2 := 0.0
	for i in n:
		var win := 0.5 - 0.5 * cos(TAU * float(i) / float(n - 1))
		var s0 := x[i] * win + k * s1 - s2; s2 = s1; s1 = s0
	return maxf(s1 * s1 + s2 * s2 - k * s1 * s2, 0.0)

## In-place radix-2 FFT of re + i im (the length is a power of two).
func fft(re: PackedFloat64Array, im: PackedFloat64Array) -> void:
	var n := re.size(); var j := 0
	for i in range(1, n):
		var bit := n >> 1
		while j & bit: j ^= bit; bit >>= 1
		j ^= bit
		if i < j:
			var t := re[i]; re[i] = re[j]; re[j] = t; t = im[i]; im[i] = im[j]; im[j] = t
	var span := 2
	while span <= n:
		var ang := -TAU / span; var wr := cos(ang); var wi := sin(ang)
		for i in range(0, n, span):
			var cr := 1.0; var ci := 0.0
			for k in span / 2:
				var a := i + k; var b := a + span / 2
				var xr := re[b] * cr - im[b] * ci; var xi := re[b] * ci + im[b] * cr
				re[b] = re[a] - xr; im[b] = im[a] - xi; re[a] += xr; im[a] += xi
				var nr := cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = nr
		span <<= 1

## Centre of the power spectrum of the first 250 ms (Hann window), in Hz: the figure of docs/SOUND_TABLE.md (tools_dev/snd_lib.py centroid_power).
## The sample is zero padded to a power of two, which only makes the frequency grid finer.
func centroid(s: AudioStreamWAV) -> float:
	var x := pcm(s); var sr := float(s.mix_rate)
	var n := mini(int(sr * 0.25), x.size())
	var size := 1
	while size < n: size <<= 1
	var re := PackedFloat64Array(); re.resize(size)
	var im := PackedFloat64Array(); im.resize(size)
	for i in n: re[i] = x[i] * (0.5 - 0.5 * cos(TAU * float(i) / float(n - 1)))
	fft(re, im)
	var num := 0.0; var den := 0.0
	for k in range(1, size / 2 + 1):
		var p := re[k] * re[k] + im[k] * im[k]
		num += p * float(k) * sr / float(size); den += p
	return num / maxf(den, 1e-12)

func low_share(s: AudioStreamWAV) -> float:
	var x := pcm(s); var n := mini(4096, x.size()); var sr := float(s.mix_rate)
	var lo := 0.0; var all := 0.0
	for i in 50:
		var f := 40.0 * pow(250.0, float(i) / 49.0)
		if f > sr * 0.45: break
		var e := goertzel(x, n, f, sr)
		all += e
		if f < 250.0: lo += e
	return lo / maxf(all, 1e-12)

func decay40(s: AudioStreamWAV) -> float:
	var x := pcm(s); var sr := float(s.mix_rate); var win := int(sr * 0.005)
	var peak := 0.0; var envs := PackedFloat32Array()
	for a in range(0, x.size() - win, win):
		var e := 0.0
		for i in win: e += x[a + i] * x[a + i]
		e = sqrt(e / win); envs.append(e); peak = maxf(peak, e)
	var last := 0
	for i in envs.size(): if envs[i] > peak * 0.01: last = i + 1
	return last * 0.005

func peak_db(s: AudioStreamWAV) -> float:
	var p := 0.0
	for v in pcm(s): p = maxf(p, absf(v))
	return linear_to_db(maxf(p, 1e-9))

## RMS (dBFS) of the part of a sound above 1 % of its own peak, the measure of docs/SOUND_TABLE.md.
func live_rms_db(s: AudioStreamWAV) -> float:
	var x := pcm(s); var pk := 0.0
	for v in x: pk = maxf(pk, absf(v))
	var sq := 0.0; var n := 0
	for v in x: if absf(v) > pk * 0.01: sq += v * v; n += 1
	return linear_to_db(maxf(sqrt(sq / maxf(n, 1)), 1e-9))

func worst_of(m: Dictionary) -> float:
	var w := -99.0
	for g in GUNS: w = maxf(w, m[g].pk)
	return w

func _voices() -> void:
	var wj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	var lacking := []
	for key: String in wj:
		var snd := str(wj[key].get("snd", ""))
		var v := NSfx.voice(snd)
		if (v.near as Array).size() < 3: lacking.append("%s (%s: %d takes)" % [key, snd, (v.near as Array).size()])
		if str(wj[key].type) in ["gun", "projectile"] and (v.far as Array).size() < 3: lacking.append("%s far layer" % key)
	var dead := []
	for key: String in wj: if (wj[key] as Dictionary).has("sfx"): dead.append(key)
	T.ok(dead.is_empty() and not Sfx.MAP.has("shoot") and not Sfx.MAP.has("shoot_repeater"), "no weapon keeps a dead sfx fallback (its voice is snd), and the clipped old gun files are gone %s" % [dead])
	values["snd.weapons_without_voice"] = lacking.size()
	T.ok(lacking.is_empty(), "all %d weapons have a voice of their own with three takes (guns also a far layer) %s" % [wj.size(), lacking])
	var snds := {}
	for key: String in wj: snds[str(wj[key].snd)] = true
	T.ok(snds.size() == wj.size(), "no two weapons share a voice (%d voices for %d weapons)" % [snds.size(), wj.size()])
	for rs in ["reload", "reload_rifle", "reload_shotgun", "empty"]:
		T.ok((NSfx.voice(rs).near as Array).size() == 3, "%s has three takes" % rs)
	var m := {}
	for g in GUNS:
		var takes: Array = NSfx.voice(g).near
		var c := 0.0; var d := 0.0; var l := 0.0; var pk := -99.0
		for t: AudioStreamWAV in takes:
			c += centroid(t) / takes.size(); d += decay40(t) / takes.size(); l += low_share(t) / takes.size(); pk = maxf(pk, peak_db(t))
		m[g] = {"cen": c, "dec": d, "low": l, "pk": pk}
		print("[snd] gun %-9s peak %5.1f dB  centroid %5.0f Hz  to -40 dB %.2f s  low share %3.0f %%" % [g, pk, c, d, l * 100.0])
	values["snd.pistol_smg_rifle_apart"] = 1 if (m.smg.cen > m.blaster.cen * 1.4 and m.blaster.cen > m.rifle.cen * 1.4 and m.smg.dec < m.blaster.dec and m.blaster.dec < m.rifle.dec) else 0
	values["snd.gun_loudest_peak_db"] = snappedf(worst_of(m), 0.1)
	# the doc says the same: the centroids of docs/SOUND_TABLE.md (snd_table.py, numpy) match these (this FFT) within 5 %
	var doc := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../docs/SOUND_TABLE.md"))
	var off := 0.0; var seen := 0
	for pair in [["blaster", m.blaster.cen], ["smg", m.smg.cen], ["rifle", m.rifle.cen]]:
		var rx := RegEx.create_from_string("\\| `%s` \\| 3 \\| [-0-9.]+ \\| [-0-9.]+ \\| [0-9.]+ s \\| ([0-9]+) \\|" % pair[0]).search(doc)
		if rx != null: seen += 1; off = maxf(off, absf(float(rx.get_string(1)) / float(pair[1]) - 1.0))
	values["snd.doc_centroid_off_pct"] = snappedf(off * 100.0, 0.1) if seen == 3 else -1.0
	T.ok(doc == "" or (seen == 3 and off < 0.05), "the centroids in docs/SOUND_TABLE.md are the ones measured here (%d of 3 found, worst %.1f %% apart)" % [seen, off * 100.0])
	T.ok(m.smg.cen > m.blaster.cen * 1.4 and m.blaster.cen > m.rifle.cen * 1.4, "pistol, SMG and rifle differ in spectrum: centroid SMG %.0f > pistol %.0f > rifle %.0f Hz" % [m.smg.cen, m.blaster.cen, m.rifle.cen])
	T.ok(m.smg.dec < m.blaster.dec and m.blaster.dec < m.rifle.dec and m.rifle.dec < m.sniper.dec, "and in decay: SMG %.2f < pistol %.2f < rifle %.2f < bolt rifle %.2f s" % [m.smg.dec, m.blaster.dec, m.rifle.dec, m.sniper.dec])
	T.ok(m.rifle.low > m.blaster.low * 3.0 and m.launcher.low > 0.8, "the rifle has a low body the pistol lacks (%.0f %% against %.0f %% below 250 Hz); the launcher is almost all low (%.0f %%)" % [m.rifle.low * 100, m.blaster.low * 100, m.launcher.low * 100])
	var worst := -99.0
	for g in GUNS: worst = maxf(worst, m[g].pk)
	T.ok(worst <= -2.0 and m.sniper.pk > m.blaster.pk and m.blaster.pk > m.smg.pk, "sized to the gun and not deafening: loudest near layer %.1f dB, bolt rifle %.1f > pistol %.1f > SMG %.1f" % [worst, m.sniper.pk, m.blaster.pk, m.smg.pk])

# --- 45, 67: repeated sounds vary ----------------------------------------------------------------------------------
func _vary() -> void:
	var same_take := []; var same_all := []
	for n: String in Sfx.MAP:
		if n == "music" or n == "physgun_hum" or LOOPS.has(n): continue
		var prev := []
		var distinct := 0
		for i in 8:
			Sfx._last.clear()
			Sfx.play(n)
			var p: AudioStreamPlayer = Sfx._p2[(Sfx._next2 - 1 + Sfx.POOL_2D) % Sfx.POOL_2D]
			var cur := [p.stream.resource_path, p.pitch_scale, snappedf(p.volume_db, 0.01)]
			if prev == cur: same_all.append(n)
			if (Sfx.MAP[n] as Array).size() > 1 and not prev.is_empty() and prev[0] == cur[0]: same_take.append(n)
			if prev != cur: distinct += 1
			prev = cur
	values["snd.vary_identical"] = same_all.size(); values["snd.vary_take_repeats"] = same_take.size()
	T.ok(same_all.is_empty(), "no Sfx one-shot plays with the same file, pitch and level twice running (%d names) %s" % [Sfx.MAP.size(), same_all])
	T.ok(same_take.is_empty(), "names with several takes never repeat a take back to back %s" % [same_take])
	var bad := []
	for v in ["blaster", "repeater", "smg", "rifle", "sniper", "shotgun", "launcher", "throw", "swing_knife", "swing_bat", "swing_axe", "reload", "empty"]:
		var prev := []
		for i in 12:
			NSfx.play(v)
			var p: AudioStreamPlayer = NSfx._flat[(NSfx._nf - 1 + NSfx._flat.size()) % NSfx._flat.size()]
			var cur := [p.stream.resource_path, p.pitch_scale, snappedf(p.volume_db, 0.01)]
			if cur == prev or (not prev.is_empty() and prev[0] == cur[0]): bad.append(v)
			prev = cur
	values["snd.voice_repeats"] = bad.size()
	T.ok(bad.is_empty(), "every gun, swing and reload voice changes take, pitch and level shot after shot (12 shots each) %s" % [bad])

# --- 69: world sounds fall off with distance, own sounds are flat ------------------------------------------------
func _peak(bus: String, seconds: float) -> float:
	var i := AudioServer.get_bus_index(bus); var best := -120.0
	var t := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < t:
		await get_tree().physics_frame
		best = maxf(best, maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0)))
	return best

func _distance() -> void:
	var out := {}
	for d in [8.0, 20.0, 45.0]:
		await wait(1.6)
		Sfx._last.clear()
		Sfx.play("explode", cam.global_position + Vector3(0, 0, -d))   # one file, so the take cannot change the level
		out[d] = await _peak("SFX", 0.3)
	values["snd.world_drop_db"] = snappedf(out[8.0] - out[45.0], 0.1)
	T.ok(out[8.0] - out[20.0] >= 4.0 and out[20.0] - out[45.0] >= 6.0, "a world sound falls off: %.1f dB at 8 m, %.1f at 20 m, %.1f at 45 m" % [out[8.0], out[20.0], out[45.0]])
	var flat := {}
	for x in [0.0, 80.0]:
		cam.global_position = Vector3(x, 2, 0)
		var sum := 0.0
		for rep in 3:   # every play varies in level by up to a dB: the mean of three says whether the position matters
			await wait(1.4)
			Sfx._last.clear()
			Sfx.play("explode")
			sum += await _peak("SFX", 0.3)
		flat[x] = sum / 3.0
	cam.global_position = Vector3(0, 2, 0)
	values["snd.own_flat_delta_db"] = snappedf(absf(flat[0.0] - flat[80.0]), 0.1)
	T.ok(absf(flat[0.0] - flat[80.0]) <= 1.5, "an own sound is flat: %.1f dB with the listener at the start, %.1f dB 80 m away" % [flat[0.0], flat[80.0]])
	var gun := {}
	for d in [10.0, 80.0]:
		gun[d] = -120.0
		for shot in 3:   # three shots (the takes differ a little in their peak), the loudest counts
			await wait(1.0)
			NSfx.play("rifle", cam.global_position + Vector3(0, 0, -d))
			gun[d] = maxf(gun[d], await _peak("SFX", 0.25))
	values["snd.gun_drop_db"] = snappedf(gun[10.0] - gun[80.0], 0.1)
	T.ok(gun[10.0] - gun[80.0] >= 6.0 and gun[80.0] > -60.0, "a rifle shot is %.1f dB at 10 m and %.1f dB at 80 m: it falls off, and the far layer still carries" % [gun[10.0], gun[80.0]])
	var combat := await _combat_range()
	values["snd.enemy_smg_25m_db"] = combat.smg_25; values["snd.enemy_pistol_25m_db"] = combat.blaster_25
	T.ok(combat.blaster_25 >= -19.0 and combat.smg_25 >= -19.0 and combat.smg_40 >= -25.0 and combat.rifle_25 > combat.smg_25 and combat.rifle_25 > combat.blaster_25 and maxf(combat.blaster_10, combat.rifle_10) <= -3.0,
		"enemy gunfire is there at fighting range and not deafening close: pistol %.1f, SMG %.1f, rifle %.1f dBFS at 25 m; SMG %.1f at 40 m; loudest at 10 m %.1f" % [combat.blaster_25, combat.smg_25, combat.rifle_25, combat.smg_40, maxf(combat.blaster_10, combat.rifle_10)])
	var p3 := 0
	for p: Node in get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false):
		if (p as AudioStreamPlayer3D).max_distance > 0.0 and (p as AudioStreamPlayer3D).attenuation_model != AudioStreamPlayer3D.ATTENUATION_DISABLED: p3 += 1
	T.ok(p3 >= Sfx.POOL_3D, "the positional pools attenuate (%d voices with a reach)" % p3)

## True peak (dBFS) of what the SFX bus carries during `seconds`, read from a capture effect (the meter of the bus misses short cracks).
func _cap_peak(cap: AudioEffectCapture, seconds: float) -> float:
	cap.clear_buffer()
	await wait(seconds)
	var best := 0.0
	for f in cap.get_buffer(cap.get_frames_available()): best = maxf(best, maxf(absf(f.x), absf(f.y)))
	return linear_to_db(maxf(best, 1e-6))

## What an enemy's gunfire sounds like at fighting range: the loudest of three shots of each gun at 10, 25 and 40 m, captured on the SFX bus.
func _combat_range() -> Dictionary:
	var bus := AudioServer.get_bus_index("SFX")
	var cap := AudioEffectCapture.new(); cap.buffer_length = 0.5
	AudioServer.add_bus_effect(bus, cap)
	var out := {}
	for g in ["blaster", "smg", "rifle"]:
		for d in [10.0, 25.0, 40.0]:
			var best := -120.0
			for shot in 3:
				await wait(0.2)
				cap.clear_buffer()
				NSfx.play(g, cam.global_position + Vector3(0, 0, -d))
				best = maxf(best, await _cap_peak(cap, 0.25))
			out["%s_%d" % [g, int(d)]] = snappedf(best, 0.1)
	AudioServer.remove_bus_effect(bus, AudioServer.get_bus_effect_count(bus) - 1)
	print("[snd] enemy gunfire at 10, 25, 40 m (true peak dBFS on the SFX bus): ", out)
	return out

# --- loops: cap, clean stop -----------------------------------------------------------------------------------------
func _loop_life() -> void:
	for i in 24: Sfx.start_loop("t_%d" % i, "mach_belt", Vector3(i, 0, -30), -20.0)
	values["snd.loops_over_cap"] = maxi(Sfx.loop_count() - Sfx.MAX_LOOPS, 0)
	T.ok(Sfx.loop_count() <= Sfx.MAX_LOOPS, "no more than %d loops at once (24 asked, %d play)" % [Sfx.MAX_LOOPS, Sfx.loop_count()])
	for i in 24: Sfx.stop_loop("t_%d" % i, 0.07)
	var first := Sfx.start_loop("fade", "physgun_hum", null, -12.0)
	await wait(0.1)
	T.ok(first != null and first.playing, "a loop plays")
	Sfx.stop_loop("fade", 0.07)
	await wait(0.03)
	T.ok(is_instance_valid(first) and first.volume_db < -12.0, "and fades out instead of stopping at once (%.0f dB after 30 ms)" % first.volume_db)
	await wait(0.2)
	values["snd.loop_stop_fades"] = 1 if (not is_instance_valid(first) and not Sfx.has_loop("fade")) else 0
	T.ok(not is_instance_valid(first) and not Sfx.has_loop("fade"), "then it is gone")
	T.ok(Sfx.loop_count() == 0, "no loop is left over")

func _duck() -> void:
	Config.set_setting("music_on", true)
	await wait(0.4)
	var mb := AudioServer.get_bus_index("Music")
	var base := AudioServer.get_bus_volume_db(mb)
	Sfx.play("round_win")
	var low := 0.0
	for i in 40:
		await get_tree().process_frame
		low = minf(low, AudioServer.get_bus_volume_db(mb) - base)
	await wait(2.6)
	var back := AudioServer.get_bus_volume_db(mb) - base
	Config.set_setting("music_on", false)
	values["snd.music_duck_db"] = snappedf(absf(low), 0.1)
	T.ok(low <= -3.0 and absf(back) < 0.5, "the music ducks under a stinger (%.1f dB) and comes back (%.1f dB after 3 s)" % [low, back])

## Choosing a hotbar slot makes a sound at once (65); a played-ahead sound hushes the server's copy.
func _select_and_hush() -> void:
	await wait(0.3)
	Sfx._last.erase("tool"); Sfx._last.erase("toggle")
	var before: int = Sfx._last.get("tool", -1)
	Game.set_slot(0, "tool:physgun"); Game.select(0)
	await get_tree().process_frame
	await get_tree().process_frame
	var tool_ms: int = Sfx._last.get("tool", -1)
	await wait(0.2)
	Game.set_slot(1, "block:planks"); Game.select(1)
	await get_tree().process_frame
	await get_tree().process_frame
	var block_ms: int = Sfx._last.get("toggle", -1)
	await wait(0.2)
	Game.set_slot(2, "weapon:blaster"); Game.select(2)
	await get_tree().process_frame
	var tool_after: int = Sfx._last.get("tool", -1)
	values["snd.select_sounds"] = 1 if (tool_ms > before and block_ms > 0) else 0
	T.ok(tool_ms > before and block_ms > 0 and tool_after == tool_ms, "choosing a tool or a block in the hotbar ticks at once (a gun brings its own equip sound, not this one)")
	Game.select(0)
	Sfx._last.erase("kill")
	Sfx.hush("kill", 0.25)
	Sfx.play("kill")
	var dropped: bool = not Sfx._last.has("kill")
	await wait(0.35)
	Sfx.play("kill")
	T.ok(dropped and Sfx._last.has("kill"), "a hushed name is dropped for its time and plays again after it")

## A storm of explosions, impacts and gunfire around the listener, like the effect storm of the gate; the master bus (after the limiter) must stay under -1 dBFS.
func _storm() -> void:
	var master := AudioServer.get_bus_index("Master")
	var has_lim := false
	for i in AudioServer.get_bus_effect_count(master): if AudioServer.get_bus_effect(master, i) is AudioEffectHardLimiter: has_lim = true
	await wait(2.0)
	var peak := -120.0
	var t_end := Time.get_ticks_msec() + 6000
	var next := 0
	seed(4242)
	while Time.get_ticks_msec() < t_end:
		await get_tree().physics_frame
		peak = maxf(peak, maxf(AudioServer.get_bus_peak_volume_left_db(master, 0), AudioServer.get_bus_peak_volume_right_db(master, 0)))
		if Time.get_ticks_msec() >= next:
			next = Time.get_ticks_msec() + 100
			var a := randf() * TAU; var d := randf_range(3.0, 14.0)
			var p := cam.global_position + Vector3(cos(a) * d, 0, sin(a) * d)
			if randi() % 4 == 0: Sfx.play("explode", p)
			else:
				Sfx.play("impact", p); Sfx.play("break", p + Vector3(0.6, 0, 0.3))
			NSfx.play("smg", p); NSfx.play(["rifle", "shotgun", "sniper", "launcher"][randi() % 4], p)
			NSfx.play("blaster")
	values["snd.storm_peak_db"] = snappedf(peak, 0.1)
	values["snd.limiter_on_master"] = 1 if has_lim else 0
	T.ok(has_lim and peak <= -1.0, "the storm (explosions, impacts, gunfire, 6 s) peaks at %.1f dBFS on the master bus, under -1 (limiter on master: %s)" % [peak, has_lim])

func _misc() -> void:
	# the kill chime is small: no louder on average than the guns that cause it, and its peak is not above the hit's -9 dBFS
	var kills: Array = Sfx.MAP.kill
	var kill_rms := -99.0; var kill_pk := -99.0
	for f: String in kills:
		var ks := load(Sfx.DIR + f) as AudioStreamWAV
		kill_rms = maxf(kill_rms, live_rms_db(ks) + Sfx.trim("kill")); kill_pk = maxf(kill_pk, peak_db(ks) + Sfx.trim("kill"))
	var pistol := NSfx.voice("blaster").near[0] as AudioStreamWAV
	var smg_rms := live_rms_db(NSfx.voice("smg").near[0] as AudioStreamWAV)
	values["snd.kill_rms_over_pistol_db"] = snappedf(kill_rms - live_rms_db(pistol), 0.1)
	T.ok(kill_rms <= live_rms_db(pistol) + 1.5 and kill_rms <= smg_rms + 1.5 and kill_pk <= -9.0, "the kill chime is small: RMS %.1f dB against pistol %.1f and SMG %.1f, peak %.1f (the hit's is -9 after trim)" % [kill_rms, live_rms_db(pistol), smg_rms, kill_pk])
	T.ok(Sfx.MAP.kill != Sfx.MAP.hit, "kill is not the hit")
	var k := load(Sfx.DIR + Sfx.MAP.kill[0]) as AudioStreamWAV; var h := load(Sfx.DIR + Sfx.MAP.hit[0])
	T.ok(k != null and h != null and k.get_length() > 0.25 and k.get_length() < 0.6, "the kill chime is small (%.2f s) and is its own file, not the hit" % k.get_length())
	values["snd.hum_pitch_by_weight"] = 1 if (HoldSound.hum_pitch(0.0) > HoldSound.hum_pitch(0.5) and HoldSound.hum_pitch(0.5) > HoldSound.hum_pitch(1.0) and HoldSound.hum_db(1.0) > HoldSound.hum_db(0.0)) else 0
	values["snd.throw_pitch_by_weight"] = 1 if (PropWeight.pitch_of(2.0) > PropWeight.pitch_of(50.0) and PropWeight.pitch_of(50.0) > PropWeight.pitch_of(1500.0)) else 0
	T.ok(HoldSound.hum_pitch(0.0) > HoldSound.hum_pitch(0.5) and HoldSound.hum_pitch(0.5) > HoldSound.hum_pitch(1.0) and HoldSound.hum_db(1.0) > HoldSound.hum_db(0.0), "the hum is lower and louder the heavier the prop")
	T.ok(HoldSound.weight_of(1.0) < 0.05 and HoldSound.weight_of(2000.0) > 0.95, "weight 0..1 runs from 1 kg to a 2 t car")
	T.ok(PropWeight.pitch_of(2.0) > PropWeight.pitch_of(50.0) and PropWeight.pitch_of(50.0) > PropWeight.pitch_of(1500.0), "punts and throws are higher for light props (%.2f, %.2f, %.2f)" % [PropWeight.pitch_of(2.0), PropWeight.pitch_of(50.0), PropWeight.pitch_of(1500.0)])
	var r := PackedFloat32Array()
	for i in 101: r.append(VehicleSound.rpm_of(float(i) / 100.0))
	var drops := 0
	for i in range(1, 101): if r[i] < r[i - 1] - 0.2: drops += 1
	T.ok(drops == 3 and r[100] > 0.95 and r[0] < 0.1, "the engine climbs through four gears: %d shifts, from %.2f to %.2f" % [drops, r[0], r[100]])
	T.ok(VehicleSound.kind_of("vehicle_motorcycle") == "bike" and VehicleSound.kind_of("vehicle_spacetruck_large") == "whine" and VehicleSound.kind_of("vehicle_truck_red") == "truck" and VehicleSound.kind_of("vehicle_car_sedan") == "car", "each vehicle def picks its sound set")
