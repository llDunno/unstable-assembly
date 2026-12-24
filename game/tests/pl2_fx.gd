extends Node
## Polish wave 4 (team block), the effects rule (plan 5.3) and gate items 98 and 100: what every pooled effect costs, a mixed storm against the
## budget (about 400 particles, 8 lights, 48 decals on High; Medium 300 / 8 / 32, Low 150 / 0 / 16), "newest and nearest win", the node count
## after the storm, and the first use of every effect with and without the warm-up (Fx.warm). Windowed (invisible desktop), listen host:
##   APPDATA=<fresh> ./gd shot 270 -- --host --map=flatgrass --mode=sandbox --port=P --no-ui --no-save --no-first-run --no-vsync --out=<dir> [--quick] [--no-fx-warm] --test=res://tests/pl2_fx.gd
## Writes <dir>/values.fx.json and <dir>/md.fx.md (the effect table, the storm table and the first-use table).
const BUDGET := {"particles": 400, "lights": 8, "decals": 48}
var w: World
var out := ""
var quick := false
var values := {}
var md := PackedStringArray()
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl2fx] ", "ok   " if ok else "FAIL ", what)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	out = str(Config.args.get("out", ""))
	quick = Config.args.has("quick")
	get_tree().create_timer(250.0).timeout.connect(func() -> void: print("[pl2fx] FAIL timeout"); get_tree().quit(2))
	if not "scratch" in OS.get_user_data_dir(): print("[pl2fx] FAIL not an isolated data folder, refusing to go on"); get_tree().quit(1); return
	_run()

func _run() -> void:
	var t_load := Time.get_ticks_msec()
	while Game.world == null or Game.world.players == null or Game.world.players.local == null or not Game.world.players.local.alive: await get_tree().process_frame
	w = Game.world
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	print("[pl2fx] world ready after %d ms, warm-up %s" % [Time.get_ticks_msec() - t_load, "OFF" if Config.args.has("no-fx-warm") else "on"])
	await _wait(2.5)
	if Config.args.has("first-use-only"):
		await _first_use()
	else:
		Config.set_setting("quality", 2)
		await _first_use()
		await _wait(4.0)
		await _table()
		await _storms()
		await _nearest()
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		FileAccess.open(out.path_join("values.fx.json"), FileAccess.WRITE).store_string(JSON.stringify(values, " "))
		FileAccess.open(out.path_join("md.fx.md"), FileAccess.WRITE).store_string("\n".join(md) + "\n")
	print("[pl2fx] ", "ALL OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(0 if fails == 0 else 1)

# --- first use ------------------------------------------------------------------------------------------------------------------------

## The worst frame in the 4 frames after the first use of an effect. A shader that has to be compiled on the spot shows as a long frame.
func _first_use() -> void:
	var cam := w.players.camera()
	var base := cam.global_position - cam.global_basis.z * 6.0
	var ground := base - Vector3(0, 1.2, 0)
	var stone := Registry.block_id("stone")
	var cell := Vector3i(base.floor())
	var cases := [
		["explosion", func() -> void: Fx.explosion(w, ground, 2.5)],
		["impact", func() -> void: Fx.impact(w, ground + Vector3(1, 0, 0), Vector3.UP)],
		["tracer", func() -> void: Fx.tracer(w, cam.global_position + Vector3(0.3, -0.3, -1), ground)],
		["dust", func() -> void: Fx.dust(w, ground + Vector3(-1, 0, 0), Color(0.6, 0.5, 0.4), 6, 0.5, 1.2, 0.5)],
		["block_place", func() -> void: w.voxels.set_block(cell, stone, 0); BlockFx.placed(w, cell, stone, false)],
		["block_break", func() -> void: w.voxels.set_block(cell, 0, 0); BlockFx.broken(w, cell, stone, false)],
		["prop_debris", func() -> void: MatterFx.debris(w, ground, 1, 0.8)],
		["splash", func() -> void: MatterFx.splash(w, ground, 40.0)],
		["steam", func() -> void: MatterFx.steam(w, ground + Vector3(1, 0, 1), 1.0, false)],
		["burnout", func() -> void: MatterFx.burnout(w, ground + Vector3(-1, 0, 1), 1.0)],
		["ignite", func() -> void: MatterFx.ignite(w, ground + Vector3(1, 0, -1), 1.0)],
		["sim_sparks", func() -> void: w.sim.view.fx.steam(ground + Vector3(-1, 0, -1), 1.0)],
	]
	md.append("### First use of each effect: worst frame in the 4 frames after it (warm-up %s)\n" % ("OFF" if Config.args.has("no-fx-warm") else "on"))
	md.append("| Effect | Worst frame, ms | Frame before, ms |\n|---|---|---|")
	var worst_all := 0.0
	for c: Array in cases:
		await get_tree().process_frame
		await get_tree().process_frame
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		var quiet := (Time.get_ticks_usec() - t0) / 1000.0
		var tc := Time.get_ticks_usec()
		(c[1] as Callable).call()
		var worst := (Time.get_ticks_usec() - tc) / 1000.0   # the call itself (textures built, resources made) stalls the frame too
		for i in 4:
			var t := Time.get_ticks_usec()
			await get_tree().process_frame
			worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)
		values["fx.first_use_ms." + str(c[0])] = snappedf(worst, 0.1)
		worst_all = maxf(worst_all, worst)
		md.append("| %s | %.1f | %.1f |" % [c[0], worst, quiet])
		await _wait(0.5)
	values["fx.first_use_ms.worst"] = snappedf(worst_all, 0.1)
	print("[pl2fx] first use: worst frame %.1f ms" % worst_all)
	md.append("")

# --- the effect table -----------------------------------------------------------------------------------------------------------------

func _light_starts() -> int:
	var n := 0
	for v: Variant in Fx._lights: if is_instance_valid(v): n += int((v as Node).get_meta("gen", 0))
	return n

## What one call of `fn` starts: particles and their longest life (from the budget's own register), effect lights, decals and sprite-like nodes.
func _measure(fn: Callable, settle := 0.9) -> Dictionary:
	if settle > 0.0: await _wait(settle)
	FxPool._prune()
	var seen := []
	for e: Dictionary in FxPool._live: seen.append(e.ref)
	var drop0 := FxPool.dropped
	var l0 := _light_starts()
	var d0 := Fx._decals.size()
	var s0 := _visible_pooled()
	fn.call()
	var parts := 0; var life := 0.0
	for e: Dictionary in FxPool._live:
		if seen.has(e.ref): continue
		parts += int(e.n); life = maxf(life, (float(int(e.end) - int(e.t0)) / 1000.0) - 0.5)
	return {"particles": parts, "life": life, "lights": _light_starts() - l0, "decals": Fx._decals.size() - d0, "nodes": _visible_pooled() - s0, "dropped": FxPool.dropped - drop0}

func _visible_pooled() -> int:
	var n := 0
	for k: String in ["sprite", "wave", "tracer", "pop"]:
		for x: Variant in w.find_children("*", "MeshInstance3D", true, false): if (x as Node).has_meta("fxkind") and str((x as Node).get_meta("fxkind")) == k and (x as Node3D).visible: n += 1
	return n

func _table() -> void:
	var cam := w.players.camera()
	var base := cam.global_position - cam.global_basis.z * 8.0
	var ground := Vector3(base.x, w.voxels.height_at(floori(base.x), floori(base.z)), base.z)
	var stone := Registry.block_id("stone"); var glass := Registry.block_id("glass")
	var cell := Vector3i((ground + Vector3(0, 0.5, 0)).floor())
	var fam := {}   # sound family -> a material id
	for m in Materials.names.size():
		var f := MatSound.family(m)
		if not fam.has(f): fam[f] = m
	var rows: Array = [
		["Shot tracer (80 ms streak)", "try", func() -> void: Fx.tracer(w, cam.global_position + Vector3(0.3, -0.3, -1), ground)],
		["Dust puff (landing, footstep, wheel, tool)", "try", func() -> void: Fx.dust(w, ground, Color(0.6, 0.5, 0.4), 5, 0.5, 1.2, 0.5)],
		["Bullet impact, generic surface", "hit", func() -> void: Fx.impact(w, ground, Vector3.UP)],
		["Block placed (shell and 3 puffs)", "try", func() -> void: w.voxels.set_block(cell, stone, 0); BlockFx.placed(w, cell, stone, false)],
		["Block placed in a fast mode (calm)", "try", func() -> void: BlockFx.placed(w, cell, stone, true)],
		["Block broken (cracks, flash, 20 pieces, dust)", "hit", func() -> void: w.voxels.set_block(cell, 0, 0); BlockFx.broken(w, cell, stone, false)],
		["Block broken in a fast mode (calm)", "hit", func() -> void: BlockFx.broken(w, cell, stone, true)],
		["Glass block broken", "hit", func() -> void: BlockFx.broken(w, cell, glass, false)],
		["Explosion, radius 3", "finish", func() -> void: Fx.explosion(w, ground, 3.0)],
		["Explosion, radius 1.5 (drone death)", "finish", func() -> void: Fx.explosion(w, ground, 1.5)],
		["Water splash, 40 kg m/s", "hit", func() -> void: MatterFx.splash(w, ground, 40.0)],
		["Steam (fire put out)", "try", func() -> void: MatterFx.steam(w, ground, 1.0, false)],
		["Burnt out prop, 1 m", "finish", func() -> void: MatterFx.burnout(w, ground, 1.0)],
		["Flame catches", "try", func() -> void: MatterFx.ignite(w, ground, 1.0)],
	]
	for f: String in fam: rows.append(["Prop breaks: %s, 0.8 m" % f, "hit", func() -> void: MatterFx.debris(w, ground, int(fam[f]), 0.8)])
	for q: int in [2, 0]:
		Config.set_setting("quality", q)
		await _wait(1.0)
		md.append("### Effect table, %s (what one call starts; the particles are counted from the budget's register)\n" % Quality.NAMES[q])
		md.append("| Effect | Class | Particles | Longest life, s | Effect lights | Decals | Sprites, rings, shells, streaks |\n|---|---|---|---|---|---|---|")
		for r: Array in rows:
			var m: Dictionary = await _measure(r[2])
			var key := "fx.table.%s.%s." % [Quality.NAMES[q].to_lower(), str(r[0]).to_lower().replace(" ", "_").replace(",", "").replace("(", "").replace(")", "")]
			values[key + "particles"] = m.particles; values[key + "lights"] = m.lights
			md.append("| %s | %s | %d | %.1f | %d | %d | %d |" % [r[0], r[1], m.particles, m.life, m.lights, m.decals, m.nodes])
			if q == 2 and r[1] == "finish": check(m.particles <= 100, "%s: %d particles (a finish may use up to a quarter of the budget)" % [r[0], m.particles])
			if q == 2 and r[1] == "try": check(m.particles <= 40, "%s: %d particles (trying is small)" % [r[0], m.particles])
		md.append("")
	w.voxels.set_block(cell, 0, 0)
	await _low_decals(ground)

## Low draws marks only with shadows on (the old rule): the newest decal is the same node after an impact when none was drawn.
func _low_decals(ground: Vector3) -> void:
	Config.set_setting("quality", 0)
	await _wait(1.0)
	var was: bool = bool(Config.setting("shadows", true))
	for on: bool in [false, true]:
		Config.set_setting("shadows", on)
		await _wait(0.2)
		var before: Variant = Fx._decals.back() if not Fx._decals.is_empty() else null
		Fx._decal(w, ground, Vector3.UP, 0.28, false, 10.0)
		var after: Variant = Fx._decals.back() if not Fx._decals.is_empty() else null
		check((after != before) == on or Quality.compat, "Low with shadows %s: a mark %s a decal" % [on, "drew" if after != before else "drew no"])
		values["fx.low_decal_shadows_%s" % on] = 1 if after != before else 0
	Config.set_setting("shadows", was)

# --- storms ---------------------------------------------------------------------------------------------------------------------------

## Node classes (and the pool kind) in the tree: when a storm leaves nodes behind this says which.
func _hist() -> Dictionary:
	var h := {}
	var st: Array = [get_tree().root]
	while not st.is_empty():
		var n: Node = st.pop_back()
		var k: String = n.get_class() + (":" + str(n.get_meta("fxkind")) if n.has_meta("fxkind") else "")
		h[k] = int(h.get(k, 0)) + 1
		for c in n.get_children(): st.append(c)
	return h

func _diff(a: Dictionary, b: Dictionary) -> String:
	var parts := []
	for k in b: if int(b[k]) != int(a.get(k, 0)): parts.append("%s %+d" % [k, int(b[k]) - int(a.get(k, 0))])
	for k in a: if not b.has(k): parts.append("%s %+d" % [k, -int(a[k])])
	return ", ".join(parts)

func _count() -> Dictionary:
	var root := get_tree().root
	var parts := 0
	for t in ["CPUParticles3D", "GPUParticles3D"]:
		for n: Node in root.find_children("*", t, true, false):
			if n.emitting and n.visible: parts += n.amount
	var lights := 0
	for t in ["OmniLight3D", "SpotLight3D"]:
		for n: Light3D in root.find_children("*", t, true, false):
			if n.is_visible_in_tree() and n.light_energy > 0.01: lights += 1
	var decals := 0
	for n: Node in root.find_children("*", "Decal", true, false): if (n as Node3D).visible: decals += 1   # marks on walls; the idle spares of the ring are hidden
	return {"particles": parts, "lights": lights, "decals": decals, "nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "budget": FxPool.live_particles()}

## Sets `n` cells around `at` on fire (the client view only; the server does not know them).
func _ignite(fv: FireView, at: Vector3, n: int) -> void:
	var on := PackedInt32Array()
	var c0 := Vector3i(at.floor())
	for i in n:
		var c := c0 + Vector3i(i % 12 - 6, 0, i / 12 - 6)
		on.append_array([c.x, c.y, c.z, 0])
	fv.apply(on, PackedInt32Array())

## Explosions, bullets, block edits, broken props and dust, all at once, 20 causes a second, around the player.
func _storm(q: int, seconds: float, label: String, fire := false) -> void:
	Config.set_setting("quality", q)
	await _wait(2.5)
	var base := _count()
	var hist0 := _hist()
	var peak := {"particles": 0, "lights": 0, "decals": 0, "budget": 0}
	var here := w.players.local.global_position
	var fv: FireView = w.sim.view.fire
	if fire: _ignite(fv, here, 144)   # a big fire around the player: the slots are the nearest cells, the rest is the cheap cube layer
	var fire_peak := 0
	var stone := Registry.block_id("stone"); var planks := Registry.block_id("planks")
	var t_end := Time.get_ticks_msec() + int(seconds * 1000.0)
	var next_fx := 0; var t_sample := 0
	var frames := 0; var worst := 0.0; var t_prev := Time.get_ticks_usec()
	seed(777)
	var t_begin := Time.get_ticks_msec()
	var drop0 := FxPool.dropped
	while Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - t_prev) / 1000.0); t_prev = now; frames += 1
		if Time.get_ticks_msec() >= next_fx:
			next_fx = Time.get_ticks_msec() + 50
			var a := randf() * TAU; var d := randf_range(3.0, 16.0)
			var p := Vector3(here.x + cos(a) * d, here.y, here.z + sin(a) * d)
			match randi() % 5:
				0: Fx.explosion(w, p, 2.5)
				1: Fx.impact(w, p, Vector3.UP); Fx.tracer(w, here + Vector3(0, 1.5, 0), p)
				2:
					var c := Vector3i(p.floor())
					BlockFx.broken(w, c, stone, false); BlockFx.placed(w, c, planks, false)
				3: MatterFx.debris(w, p, 1 + randi() % 6, randf_range(0.4, 1.5))
				4: Fx.dust(w, p, Color(0.5, 0.45, 0.4), 8, 0.5, 1.5, 0.6)
		if Time.get_ticks_msec() >= t_sample:
			t_sample = Time.get_ticks_msec() + 100
			var c := _count()
			for k: String in peak: peak[k] = maxi(peak[k], c[k])
			fire_peak = maxi(fire_peak, FxPool.ambient_particles())
	if fire: fv._cells.clear(); fv._dirty = true; fv._t = 0.0
	var secs := (Time.get_ticks_msec() - t_begin) / 1000.0
	await _wait(5.0)
	var after := _count()
	print("[pl2fx] %s nodes %d -> %d: %s" % [label, base.nodes, after.nodes, _diff(hist0, _hist())])
	if label == "warm": return
	var key := "fx.storm.%s." % label.to_lower()
	values[key + "particles_peak"] = peak.particles; values[key + "budget_peak"] = peak.budget
	values[key + "lights_peak"] = maxi(peak.lights - base.lights, 0); values[key + "decals_peak"] = peak.decals
	values[key + "nodes_delta"] = after.nodes - base.nodes; values[key + "fps"] = snappedf(frames / secs, 0.1); values[key + "worst_ms"] = snappedf(worst, 0.1)
	values[key + "dropped"] = FxPool.dropped - drop0
	if fire: values[key + "fire_particles"] = fire_peak
	md.append("| %s | %d | %d | %d | %+d | %.0f | %.0f | %d |" % [label, peak.particles, maxi(peak.lights - base.lights, 0), peak.decals, after.nodes - base.nodes, frames / secs, worst, FxPool.dropped - drop0])
	var cap: int = int(FxPool.CAP_PARTICLES[q]) + 24   # the register counts what was asked for; the sample counts emitters still flagged, a few frames of slack
	check(peak.particles <= cap, "%s: peak %d particles (limit %d)" % [label, peak.particles, FxPool.CAP_PARTICLES[q]])
	check(peak.decals <= FxPool.CAP_DECALS[q] + 0, "%s: %d decal nodes (limit %d)" % [label, peak.decals, FxPool.CAP_DECALS[q]])
	check(maxi(peak.lights - base.lights, 0) <= (0 if q == 0 else 8), "%s: %d effect lights (limit %d)" % [label, maxi(peak.lights - base.lights, 0), 0 if q == 0 else 8])
	check(after.nodes - base.nodes <= 10, "%s: node count 5 s after the storm minus before: %+d (limit 10)" % [label, after.nodes - base.nodes])

func _storms() -> void:
	md.append("### Mixed storm (explosions, bullets, block edits, broken props, dust: 20 a second, around the player)\n")
	md.append("Budget on High about %d particles, %d effect lights, %d decals; Medium 300 / 8 / 32; Low 150 / 0 / 16. Peak = the highest count seen in 0.1 s samples of the emitters flagged as emitting. Node change = nodes 5 s after the storm minus before. Dropped = bursts the budget refused or made smaller.\n" % [BUDGET.particles, BUDGET.lights, BUDGET.decals])
	md.append("| Level | Peak particles | Peak effect lights | Decal nodes | Node change | Frames/s | Worst frame, ms | Dropped |\n|---|---|---|---|---|---|---|---|")
	await _storm(2, 3.0, "warm")
	await _wait(5.0)
	for q: int in ([2, 0] if quick else [2, 1, 0]):
		await _storm(q, 4.0 if quick else 8.0, Quality.NAMES[q])
	for q: int in [2, 1]:   # a big fire on top of the storm: the fire slots count against the same cap
		await _storm(q, 4.0 if quick else 8.0, Quality.NAMES[q] + "Fire", true)
	if values.has("fx.storm.low.particles_peak") and values.has("fx.storm.high.particles_peak"):
		values["fx.storm.low_vs_high_particles"] = snappedf(float(values["fx.storm.low.particles_peak"]) / maxf(float(values["fx.storm.high.particles_peak"]), 1.0), 0.01)
		check(float(values["fx.storm.low_vs_high_particles"]) <= 0.5, "Low has %.2f of High's particles (limit 0.5)" % float(values["fx.storm.low_vs_high_particles"]))
	md.append("")

# --- the nearest and the newest win -----------------------------------------------------------------------------------------------------

func _nearest() -> void:
	Config.set_setting("quality", 2)
	await _wait(3.0)
	var cam := w.players.camera()
	var far_at := cam.global_position - cam.global_basis.z * 60.0
	var near_at := cam.global_position - cam.global_basis.z * 4.0
	for i in 30: Fx.explosion(w, far_at + Vector3(i % 5, 0, i / 5), 3.0)   # fill the budget with far bursts
	var full := FxPool.live_particles()
	var m: Dictionary = await _measure(func() -> void: Fx.explosion(w, near_at, 3.0), 0.0)
	check(full >= 300, "far bursts filled the budget (%d of %d)" % [full, FxPool.cap()])
	check(m.particles >= 60, "a near explosion still gets its particles: %d (it evicted far ones)" % m.particles)
	check(FxPool.live_particles() <= FxPool.cap(), "and the budget holds: %d of %d" % [FxPool.live_particles(), FxPool.cap()])
	await _wait(0.3)
	for i in 20: Fx.explosion(w, near_at + Vector3(i % 4, 0, i / 4), 3.0)   # now the budget is full of near bursts
	var dropped0 := FxPool.dropped
	var m2: Dictionary = await _measure(func() -> void: Fx.explosion(w, far_at, 3.0), 0.0)
	check(m2.particles < 70 and FxPool.dropped > dropped0, "a far explosion into a budget full of near ones is made smaller or dropped (%d particles)" % m2.particles)
	values["fx.nearest.near_got"] = m.particles; values["fx.nearest.far_got"] = m2.particles
