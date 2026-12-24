extends Node
## Q3 probe: what the watchdog sees on a listen server in the first seconds (Rolling Fortress on Flatgrass).
## ./gd run -- --host --map=flatgrass --mode=barricade --barricade_variant=1 --no-ui --no-save --port=33850 --test=res://tests/q3_probe.gd --dur=30
var t := 0.0
var steps := 0
var last_wall := 0
var last_pf := -1
var n_same := 0
var dur := 30.0
var warned := false
var _w: TickWatchdog = null
var _raw := PackedFloat32Array()
var _next_say := 1.0

func _ready() -> void:
	dur = float(Config.args.get("dur", 30))
	last_wall = Time.get_ticks_usec()
	if Config.args.has("novsync"): DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("[q3] vsync mode ", DisplayServer.window_get_vsync_mode(), " max_fps ", Engine.max_fps)

var _menu_t := 0.0
var _menu_next := 1.0
func _process(dt: float) -> void:
	if Game.world != null: return       # the main menu (no world yet): what does the main scene do on this desktop?
	_menu_t += dt
	if _menu_t > _menu_next:
		_menu_next += 2.0
		print("[q3] main menu t=%.1f fps %d process %.1f ms (wall time %.1f s)" % [_menu_t, Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Time.get_ticks_msec() / 1000.0])
	if _menu_t > dur: print("[q3] done"); get_tree().quit(0)

func _physics_process(dt: float) -> void:
	var w := Game.world
	if w == null or w.watchdog == null: return
	if _w == null:
		_w = w.watchdog
		_w.reported.connect(func(k: String, text: String, o: int) -> void: print("[q3] t=%.2f WATCHDOG %s: %s" % [t, k, text]))
	t += dt; steps += 1
	var now := Time.get_ticks_usec()
	var wall := (now - last_wall) / 1000.0
	last_wall = now
	var ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var pf := Engine.get_process_frames()
	if pf == last_pf: n_same += 1
	else: n_same = 0
	last_pf = pf
	if (ms > 15.0 or wall > 40.0) and Config.args.has("verbose"): print("[q3] step %d t=%.2f monitor %.1f ms wall-since-last-step %.1f ms procframe %d (same-frame step #%d) p90 %.1f" % [steps, t, ms, wall, pf, n_same, _w.p90])
	if t > _next_say:
		_next_say += 2.0
		print("[q3] t=%.1f proc %.1f ms gpu %.1f ms cpu-render %.1f ms draws %d wallfps %d p90 %.1f calm %s truck_awake %s" % [t, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, RenderingServer.get_frame_setup_time_cpu() * 0.0 + Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME) * 0.0, 0.0, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), Engine.get_frames_per_second(), _w.p90, str(_w.calm.keys()), str(w.mode.truck.prop.sleeping if w.mode != null and w.mode.get("truck") != null else "-")])
	if t > dur:
		print("[q3] done; watchdog log: ", _w.log)
		get_tree().quit(0)
