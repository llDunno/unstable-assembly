extends Node
## Regression tests for the player / items / interface fixes (X_player_items_ui). Needs a running game for the vehicle part:
## ./gd run -- --host --port=28360 --no-save --map=yard --mode=sandbox --no-ui --test=res://tests/x_ui_unit.gd
## Any ERROR line in the log is also a failure (tests/x_ui_unit.sh greps for it).
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[xu] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): print("[xu] TIMEOUT"); get_tree().quit(1))
	_held()
	_mute()
	_byr()
	_clip_store()
	_settings()
	_render_cmd()
	await _wire_view()
	await _free_later()
	await _cancel()
	await _vehicle()
	print("[xu] ", "PASS" if _fails == 0 else "FAIL %d" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)

## What is held travels in 5 bits of the state flags and every weapon and tool maps to its own value.
func _held() -> void:
	var seen := {}
	for k: String in Registry.weapons:
		var h := Avatar.held_for_item("weapon:" + k)
		_check(h == int(Registry.weapons[k].id) and h > 0, "weapon %s is held as its id (%d)" % [k, h])
		seen[h] = true
		var flags := PMsg.F_ALIVE | PMsg.F_GROUND | (h << PMsg.HELD_SHIFT)
		_check((flags >> PMsg.HELD_SHIFT) & PMsg.HELD_MASK == h and flags <= 0xffff, "held %d survives the u16 state flags" % h)
	_check(Avatar.held_for_item("tool:physgun") == 12 and Avatar.held_for_item("tool:gravgun") == 13 and Avatar.held_for_item("tool:weld") == 14, "tools are 12..14")
	_check(Avatar.held_for_item("block:grass") == 0 and Avatar.held_for_item("") == 0, "blocks and nothing are not held")
	_check(Avatar.is_melee(Avatar.held_for_item("weapon:knife")) and not Avatar.is_melee(Avatar.held_for_item("weapon:rifle")), "melee is told from guns")
	_check(PMsg.F_SEATED | PMsg.F_NOCLIP < 1 << PMsg.HELD_SHIFT, "held bits do not overlap the state flags")

## Muted players are also hidden in Turncoat dead chat ("[dead] name").
func _mute() -> void:
	var s: Social = Game.services.social
	var p := PlayerInfo.new(); p.id = 77; p.name = "Spammer"; p.alias = "aliasX1"
	Game.players[77] = p
	s.set_mute(p.alias, p.name, true)
	_check(s.hides_chat_from("Spammer"), "muted player's chat is hidden")
	_check(s.hides_chat_from("[dead] Spammer"), "muted player's dead chat is hidden")
	s.set_mute(p.alias, p.name, false)
	_check(not s.hides_chat_from("[dead] Spammer"), "unmuted player's dead chat shows")
	Game.players.erase(77)

func _byr_base() -> ReplayData:
	var d := ReplayData.new()
	d.meta = {"map": "flatgrass", "mode": "sandbox", "me": 1}
	var chunks: Array = []
	for i in ReplayData.CHUNKS: chunks.append(PackedByteArray())
	d.key = {"t": 0.0, "chunks": chunks, "props": [], "cons": [], "infos": []}
	d.times = PackedFloat64Array([0.0, 0.03])
	var fr := ReplayData.encode_frame(null, 80.0, [], PackedByteArray(), 0, [])
	d.frames = [fr, fr]
	return d

## Hostile replay files are refused instead of allocating or freezing the game.
func _byr() -> void:
	var d := _byr_base()
	_check(d.save("user://xu_ok.byr") == OK and ReplayData.load_file("user://xu_ok.byr") != null, "a normal replay still loads")
	var props: Array = []
	for i in 5000: props.append([i + 1, "proto_box_a", 0, Vector3(i % 100, 20, 0), Quaternion.IDENTITY])
	d.key.props = props
	d.save("user://xu_props.byr")
	_check(ReplayData.load_file("user://xu_props.byr") == null, "a replay with 5000 props is refused")
	var f := FileAccess.open("user://xu_bomb.byr", FileAccess.WRITE)
	f.store_32(300 * 1048576); f.store_buffer(PackedByteArray([1, 2, 3, 4])); f.close()
	_check(ReplayData.load_file("user://xu_bomb.byr") == null, "a header claiming 300 MB is refused before allocating")
	d = _byr_base()
	var big := PackedByteArray(); big.resize(1 << 20)
	d.key.chunks[0] = big
	d.save("user://xu_chunk.byr")
	_check(ReplayData.load_file("user://xu_chunk.byr") == null, "an oversized chunk is refused")
	d = _byr_base(); d.key.props = "text"
	d.save("user://xu_type.byr")
	_check(ReplayData.load_file("user://xu_type.byr") == null, "a props field of the wrong type is refused")
	for n in ["ok", "props", "bomb", "chunk", "type"]: DirAccess.remove_absolute(ProjectSettings.globalize_path("user://xu_%s.byr" % n))

func _clip_store() -> void:
	var a := ClipStore.new_id("xmap"); var b := ClipStore.new_id("xmap")
	_check(a != b, "two clip ids in the same second differ (%s, %s)" % [a, b])
	var d := _byr_base(); d.meta["t_in"] = 0.0; d.meta["t_out"] = 1.0
	var id := ClipStore.save_replay(d, "xu_clip")
	_check(id == "xu_clip", "clip saved")
	ClipStore.set_output("xu_clip", "C:/x/y.mp4")
	_check(str(ClipStore.info("xu_clip").get("output", "")) == "C:/x/y.mp4", "set_output stores the video in the clip file")
	var hub := ReplayHub.new(); add_child(hub)
	hub.render.id = "xu_clip"
	ClipStore.save_meta("xu_clip", ClipStore.info("xu_clip").merged({"output": ""}, true), {})
	hub._render_done(true, "C:/x/z.mp4", "")
	_check(str(ClipStore.info("xu_clip").get("output", "")) == "C:/x/z.mp4", "a finished render marks the clip as rendered")
	for e in ["job", "status", "log", "avi"]:
		var fa := FileAccess.open(ClipStore.path("xu_clip", e), FileAccess.WRITE); fa.store_string("x"); fa.close()
	ClipStore.clean_render_files("xu_clip")
	_check(not FileAccess.file_exists(ClipStore.path("xu_clip", "job")) and not FileAccess.file_exists(ClipStore.path("xu_clip", "avi")), "render leftovers are removed")
	_check(FileAccess.file_exists(ClipStore.path("xu_clip", "byr")) and FileAccess.file_exists(ClipStore.path("xu_clip", "json")), "the clip itself is kept")
	hub.queue_free()
	ClipStore.delete("xu_clip")

func _settings() -> void:
	var lc := FileAccess.get_file_as_string("res://player/local_controller.gd")
	_check(lc.contains('Config.setting("fov", 80)') and SettingsPanel.DEFAULT_FOV == 80.0, "fov slider default is the game default (80)")
	for a: String in ["drop", "inventory", "clip"]:
		_check(InputSetup.KEYS.has(a) and SettingsPanel.BINDS.any(func(b: Array) -> bool: return b[0] == a), "%s can be rebound in settings" % a)
	var seen := {}
	var dup := ""
	for a: String in InputSetup.KEYS:
		var k: int = InputSetup.KEYS[a]
		if seen.has(k) and not (a in ["menu"]): dup = "%s/%s" % [seen[k], a]
		seen[k] = a
	_check(dup == "", "default keys do not clash " + dup)

## The renderer is started with arguments, not a batch file, so Unicode paths work.
func _render_cmd() -> void:
	var src := FileAccess.get_file_as_string("res://clips/clip_render.gd")
	_check(not src.contains(".cmd") and not src.contains("store_string(\"@echo off"), "no batch file is written for the renderer")
	_check(src.contains("-32000"), "the renderer window is kept off-screen")

func _wire_view() -> void:
	var lm := LogicManager.new()
	lm.wires = [[5, "out", 5, "in"], [6, "out", 7, "in"]]   # a self wire and wires to gadgets that do not exist
	var wv := WireView.new(); add_child(wv); wv.setup(lm)
	var cam := Camera3D.new(); add_child(cam); cam.make_current()
	for i in 5: await get_tree().process_frame
	_check(wv._mesh.get_surface_count() == 0, "degenerate wires draw nothing and do not break the mesh")
	wv.queue_free(); cam.queue_free(); lm.free()

func _free_later() -> void:
	var n := Node3D.new(); add_child(n)
	Fx._free_later(n, 0.3)
	n.free()
	await get_tree().create_timer(0.6).timeout
	var m := Node3D.new(); add_child(m)
	Fx._free_later(m, 0.2)
	await get_tree().create_timer(0.5).timeout
	_check(not is_instance_valid(m), "a node with a timer is freed, and a node freed early causes no error")

func _count_procs(marker: String) -> int:
	if OS.get_name() != "Windows": return 0
	var out := []
	OS.execute("powershell", ["-NoProfile", "-Command", "(Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*%s*' -and $_.Name -eq 'PING.EXE' } | Measure-Object).Count" % marker], out, true)
	return int(str(out[0]).strip_edges()) if out.size() > 0 else 0

## Cancel stops the whole process tree (cmd and the program under it), not only the cmd.
func _cancel() -> void:
	if OS.get_name() != "Windows": return
	var cr := ClipRender.new(); add_child(cr)
	var pid := ClipRender.start_low("ping.exe", PackedStringArray(["-n", "47", "127.0.0.1"]), false)
	cr._pid = pid; cr._phase = "render"
	await get_tree().create_timer(1.5).timeout
	var before := _count_procs("-n 47 127")
	cr.cancel()
	await get_tree().create_timer(1.0).timeout
	var after := _count_procs("-n 47 127")
	_check(before >= 1 and after == 0, "cancel kills the program under cmd (running before %d, after %d)" % [before, after])
	cr.queue_free()

## Players can spawn vehicles (props.request_spawn used to drop them silently).
func _vehicle() -> void:
	if Game.world == null: return
	var w := Game.world
	while Game.me() == null or not Game.me().ready: await get_tree().process_frame
	await get_tree().create_timer(1.5).timeout
	var me := Game.me()
	var eye := w.players.eye(me)
	var before := w.props.props.size()
	w.props.request_spawn("vehicle_car_sedan", eye + Vector3(0, -0.5, -6), 0.0)
	await get_tree().create_timer(1.0).timeout
	_check(w.props.props.size() == before + 1, "a vehicle spawn request creates the vehicle (%d -> %d)" % [before, w.props.props.size()])
