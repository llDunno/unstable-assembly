extends Node
## POLISH gate, LOADING AND LEAVING (items 89, 94), with the real interface (headless).
##   server: ./gd run -- --server --map=meadow --port=P --no-save
##   client: ./gd run -- --no-save --no-first-run --connect=127.0.0.1:P --name=Shell --role=client --out=<dir> --test=res://tests/gate/gate_shell.gd
##   host:   ./gd run -- --host --map=meadow --mode=sandbox --port=P --no-save --no-first-run --role=host --out=<dir> --test=res://tests/gate/gate_shell.gd
## 89: the chunks of the world are let through one every STEP ms, so that the load takes over a second whatever the machine is: the loading
##     screen must be up all along, its bar and its words must follow what has arrived (more than 4 different values, the words carry a
##     percentage), then Cancel is pressed in a second load: the menu is back within a second, the connection is closed and no world is left.
## 94: leaving through the pause menu's button (the same call the player's click makes): how long the game stands still, measured as the time
##     of the call plus the time of the frame that follows. Client leaving a loaded world, and a host leaving a world with 200 props and 400 blocks.
## Writes <out>/values.shell.<role>.json.
const STEP_MS := 35
var role := ""
var out := ""
var ui: Node
var values := {}
var _next_ms := 0
var _series: Array = []      ## per frame while loading: [seconds, bar value, progress, visible, status]
var _port := 0

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	role = str(Config.args.get("role", "client"))
	out = str(Config.args.get("out", ""))
	get_tree().create_timer(100.0).timeout.connect(func() -> void: printerr("[gate_shell] timeout"); _write(); get_tree().quit(2))
	ui = get_tree().get_first_node_in_group("ui_root")
	if ui == null: printerr("[gate_shell] no interface"); get_tree().quit(2); return
	if role == "host": _host(); return
	var c := str(Config.args.get("connect", "127.0.0.1:0")).split(":")
	_port = int(c[1])
	Game.session_started.connect(_slow_chunks)   # the world exists, the first chunk has not come yet
	_client()

func _slow_chunks() -> void:
	if not Net.is_remote_client(): return
	for msg: int in [Proto.CHUNK, Proto.COLUMN]:
		var orig: Variant = Net._client_h.get(msg)
		if orig == null: continue   # the world registers its handlers again for every session, so a wrapper is never wrapped twice
		Net._client_h[msg] = func(d: Array) -> void:
			var now := Time.get_ticks_msec()
			var at := maxi(now, _next_ms)
			_next_ms = at + STEP_MS
			if at > now: await get_tree().create_timer(float(at - now) * 0.001).timeout
			if (orig as Callable).is_valid(): (orig as Callable).call(d)

func _process(_dt: float) -> void:
	if ui == null or ui.state != "loading": return
	var ld: LoadingScreen = ui.loading
	_series.append([Time.get_ticks_msec() * 0.001, (ld._bar as ProgressBar).value, ld._progress, ld.visible, ld._status.text])

# --- the client ----------------------------------------------------------------------------------------------------------
func _client() -> void:
	# first load: the whole of it is watched
	var t0 := Time.get_ticks_msec()
	for i in 600:
		await _wait(0.1)
		if ui.state == "game": break
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	var vals := {}; var mono := true; var last := -1.0; var shown_all := true; var pct := false; var bar_lo := 9.0; var bar_hi := -9.0
	for r: Array in _series:
		if r[2] >= 0.0:
			vals[snappedf(r[2], 0.01)] = true
			if r[2] < last - 0.001: mono = false
			last = r[2]
		if not r[3]: shown_all = false
		if str(r[4]).contains("%"): pct = true
		bar_lo = minf(bar_lo, r[1]); bar_hi = maxf(bar_hi, r[1])
	values["shell.loading.seconds"] = snappedf(secs, 0.1)
	values["shell.loading.progress_values"] = vals.size()
	values["shell.loading.progress_never_back"] = 1 if mono else 0
	values["shell.loading.visible_all_along"] = 1 if shown_all and not _series.is_empty() else 0
	values["shell.loading.words_with_percent"] = 1 if pct else 0
	values["shell.loading.bar_range"] = snappedf(bar_hi - bar_lo, 0.01) if not _series.is_empty() else 0.0
	values["shell.loading.banner_in_interface"] = 1 if ui.get("link") != null else 0
	print("[gate_shell] first load took %.1f s, %d progress values, bar %.2f to %.2f, words with a percentage %s" % [secs, vals.size(), bar_lo, bar_hi, pct])
	await _wait(2.0)
	# item 94: leaving a loaded world (the button of the pause menu)
	values["shell.leave.client_ms"] = await _leave_ms()
	await _wait(1.0)
	# item 89 part two: Cancel in the middle of a second load
	_series.clear(); _next_ms = 0
	var hit_cancel := Time.get_ticks_msec()
	ui.connect_to("127.0.0.1", _port)
	await _wait(1.0)
	var during: String = ui.state
	values["shell.cancel.was_loading_after_1s"] = 1 if during == "loading" else 0
	var t_c := Time.get_ticks_msec()
	ui.loading.cancel.emit()
	var back := -1
	for i in 200:
		await get_tree().process_frame
		if ui.state == "menu" and not Net.active: back = Time.get_ticks_msec() - t_c; break
	values["shell.cancel.ms_to_menu"] = back if back >= 0 else 9999
	await _wait(2.0)
	values["shell.cancel.stays_in_menu"] = 1 if ui.state == "menu" and Game.world == null and not Net.active else 0
	print("[gate_shell] cancel: state before %s, back in the menu after %d ms, stays there: %s" % [during, back, values["shell.cancel.stays_in_menu"]])
	# the game still works after a cancel: one more normal join
	ui.connect_to("127.0.0.1", _port)
	for i in 600:
		await _wait(0.1)
		if ui.state == "game": break
	values["shell.cancel.rejoin_works"] = 1 if ui.state == "game" else 0
	_finish()

## Presses the button the pause menu has for leaving. Returns the time the game stood still, in ms.
func _leave_ms() -> int:
	await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	ui.pause.disconnect.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var frame_us := Time.get_ticks_usec() - t0
	return int(frame_us / 1000)

# --- the host -------------------------------------------------------------------------------------------------------------
func _host() -> void:
	await _wait(3.0)
	var w := Game.world
	if w == null: printerr("[gate_shell] no world"); _write(); get_tree().quit(2); return
	var here := Game.me().position
	for i in 200:
		w.props.spawn("proto_box_a", Transform3D(Basis(), here + Vector3(-12 + (i % 20) * 1.2, 1.0 + (i / 20) * 1.1, -8 - (i / 20) * 0.5)), 1, true)
	var stone := Registry.block_id("stone")
	for i in 400: w.voxels.set_block(Vector3i(floori(here.x) + 6 + (i % 20), floori(here.y) + (i / 20) % 5, floori(here.z) + 6 + i / 100), stone)
	await _wait(4.0)
	var n_props := w.props.props.size()
	values["shell.leave.host_props"] = n_props
	values["shell.leave.host_ms"] = await _leave_ms()
	print("[gate_shell] host left a world with %d props in %d ms" % [n_props, values["shell.leave.host_ms"]])
	_finish()

func _finish() -> void:
	_write()
	print("[gate_shell] ", role, " RESULT DONE")
	get_tree().quit(0)

func _write() -> void:
	print("[gate_shell] values: ", JSON.stringify(values))
	if out == "": return
	DirAccess.make_dir_recursive_absolute(out)
	FileAccess.open(out.path_join("values.shell.%s.json" % role), FileAccess.WRITE).store_string(JSON.stringify(values, " "))
