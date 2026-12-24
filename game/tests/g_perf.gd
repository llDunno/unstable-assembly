extends Node
## Frame-time measurement per quality level, run through ./gd shot (needs a GPU, vsync is switched off):
##   ./gd shot 100 -- --host --port=25702 --no-save --map=meadow --mode=sandbox --test=res://tests/g_perf.gd
## Prints "[perf] q=<level> avg=<ms> p95=<ms> fps=<n>" for each quality level while the player turns on the spot.
const SECONDS := 5.0
var _times: Array[float] = []
var _on := false

func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	get_tree().create_timer(110.0).timeout.connect(func(): print("[perf] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _process(dt: float) -> void:
	if _on: _times.append(dt)
	var w := Game.world
	if w != null and w.players != null and w.players.local != null: w.players.local.yaw += dt * 0.4

func _run() -> void:
	await get_tree().create_timer(6.0).timeout
	var w := Game.world
	for l in [2, 1, 0]:
		Config.set_setting("quality", l)
		await get_tree().create_timer(3.0).timeout
		_times.clear(); _on = true
		await get_tree().create_timer(SECONDS).timeout
		_on = false
		var s := _times.duplicate(); s.sort()
		var sum := 0.0
		for t in s: sum += t
		var avg := sum / maxf(1.0, s.size())
		print("[perf] 1080p map=%s q=%d frames=%d avg=%.2fms p95=%.2fms fps=%.0f" % [Config.args.get("map", "?"), l, s.size(), avg * 1000.0, s[int(s.size() * 0.95)] * 1000.0, 1.0 / avg])
	print("[perf] PASS")
	get_tree().quit(0)
