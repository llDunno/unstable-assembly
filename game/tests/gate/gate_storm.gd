extends Node
## POLISH gate, EFFECT CAPS and items 98 and 100: a storm of explosions and impacts, once per graphics level. Counts the live
## particles, effect lights and decals at their peak (budget about 400 / 8 / 48), compares Low with High, and checks that the node
## count is back to where it began 5 s after the storm. Windowed (invisible desktop), listen server, no menu:
##   ./gd shot 150 -- --host --map=flatgrass --port=P --no-ui --no-save --no-vsync --out=<dir> [--quick] --test=res://tests/gate/gate_storm.gd
## Writes <out>/values.storm.json and <out>/md.caps.md.
const BUDGET := {"particles": 400, "lights": 8, "decals": 48}
var out := ""
var quick := false
var w: World
var values := {}
var md := PackedStringArray()

func _ready() -> void:
	out = str(Config.args.get("out", ""))
	quick = Config.args.has("quick")
	get_tree().create_timer(170.0).timeout.connect(func() -> void: printerr("[gate_storm] timeout"); get_tree().quit(2))
	await _wait(5.0)
	w = Game.world
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var levels: Array = [2, 0] if quick else [2, 1, 0]
	md.append("### Effect caps (storm of explosions and impacts, 10 per second, around the player)\n")
	md.append("Budget about %d particles, %d effect lights, %d decals live at once (plan 5.3: the budget of play). Peak = the highest count seen in 0.1 s samples. Node change = nodes 5 s after the storm minus nodes before it. A storm of 10 explosions or impacts a second is far above play on purpose: a peak over the budget here is information, not a failing condition. The conditions of the gate are item 98 (Low has at most half of High's particles and no effect light) and item 100 (nodes back to where they were).\n" % [BUDGET.particles, BUDGET.lights, BUDGET.decals])
	md.append("| Level | Peak particles | Peak effect lights | Peak decals | Node change | Frames/s in storm | Worst frame, ms |\n|---|---|---|---|---|---|---|")
	await _storm(2, 3.0, "warm")     # first uses build the pools and caches that stay; they are not a leak
	await _wait(6.0)
	for q: int in levels:
		await _storm(q, 4.0 if quick else 8.0, Quality.NAMES[q])
	_finish()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

var _master_peak := -200.0
var _sampling := false
## The master bus is read at a fixed 60 times a second, whatever the frame rate of the graphics level (item 66): reading once per
## drawn frame gave the fast Low level three times as many looks at the peaks as High.
func _physics_process(_dt: float) -> void:
	if _sampling: _master_peak = maxf(_master_peak, maxf(AudioServer.get_bus_peak_volume_left_db(0, 0), AudioServer.get_bus_peak_volume_right_db(0, 0)))

func _count() -> Dictionary:
	var root := get_tree().root
	var parts := 0
	for t in ["CPUParticles3D", "GPUParticles3D"]:
		for n: Node in root.find_children("*", t, true, false):
			if n.emitting: parts += n.amount
	var lights := 0
	for t in ["OmniLight3D", "SpotLight3D"]:
		for n: Light3D in root.find_children("*", t, true, false):
			if n.is_visible_in_tree() and n.light_energy > 0.01: lights += 1
	var decals := root.find_children("*", "Decal", true, false).size()
	return {"particles": parts, "lights": lights, "decals": decals, "nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))}

func _storm(q: int, seconds: float, label: String) -> void:
	Config.set_setting("quality", q)
	await _wait(2.5)
	var base := _count()
	var peak := {"particles": 0, "lights": 0, "decals": 0}
	var here := w.players.local.global_position
	var t_end := Time.get_ticks_msec() + int(seconds * 1000.0)
	var next_fx := 0
	var frames := 0; var worst := 0.0; var t_prev := Time.get_ticks_usec()
	var t_sample := 0
	_master_peak = -200.0; _sampling = true
	seed(4242)
	var t_begin := Time.get_ticks_msec()
	while Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - t_prev) / 1000.0); t_prev = now; frames += 1
		if Time.get_ticks_msec() >= next_fx:
			next_fx = Time.get_ticks_msec() + 100
			var a := randf() * TAU; var d := randf_range(3.0, 14.0)
			var p := Vector3(here.x + cos(a) * d, here.y, here.z + sin(a) * d)
			if randi() % 4 == 0: Fx.explosion(w, p, 2.5)
			else:
				Fx.impact(w, p, Vector3.UP); Fx.impact(w, p + Vector3(0.6, 0, 0.3), Vector3.UP)
				Fx.dust(w, p, Color(0.5, 0.45, 0.4), 8, 0.5, 1.5, 0.6)
		if Time.get_ticks_msec() >= t_sample:
			t_sample = Time.get_ticks_msec() + 100
			var c := _count()
			for k: String in peak: peak[k] = maxi(peak[k], c[k])
	var secs := (Time.get_ticks_msec() - t_begin) / 1000.0
	_sampling = false
	var master_peak := _master_peak
	await _wait(5.0)
	var after := _count()
	if label == "warm": return
	var key := "storm.%s." % label.to_lower()
	values[key + "particles_peak"] = peak.particles
	values[key + "lights_peak"] = maxi(peak.lights - base.lights, 0)
	values[key + "decals_peak"] = peak.decals
	values[key + "nodes_before"] = base.nodes; values[key + "nodes_after"] = after.nodes; values[key + "nodes_delta"] = after.nodes - base.nodes
	if master_peak > -150.0: values["audio.master_peak_db.%s" % label.to_lower()] = snappedf(master_peak, 0.1)
	values[key + "fps"] = snappedf(frames / secs, 0.1); values[key + "worst_ms"] = snappedf(worst, 0.1)
	md.append("| %s | %d | %d | %d | %+d | %.0f | %.0f |" % [label, peak.particles, maxi(peak.lights - base.lights, 0), peak.decals, after.nodes - base.nodes, frames / secs, worst])
	print("[gate_storm] %s peak particles %d lights %d decals %d nodes %d -> %d, %.0f fps" % [label, peak.particles, peak.lights - base.lights, peak.decals, base.nodes, after.nodes, frames / secs])

func _finish() -> void:
	if values.has("storm.low.particles_peak") and values.has("storm.high.particles_peak"):
		values["storm.low_vs_high_particles"] = snappedf(float(values["storm.low.particles_peak"]) / maxf(float(values["storm.high.particles_peak"]), 1.0), 0.01)
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		FileAccess.open(out.path_join("values.storm.json"), FileAccess.WRITE).store_string(JSON.stringify(values, " "))
		FileAccess.open(out.path_join("md.caps.md"), FileAccess.WRITE).store_string("\n".join(md) + "\n")
	print("[gate_storm] RESULT DONE")
	get_tree().quit(0)
