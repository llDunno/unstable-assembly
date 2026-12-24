extends Node
## Wave A part one, everything that needs no window: the graphics check with injected frame times, the safe-start counter, quick
## worlds (untouched, kept, never overwritten, limit, Continue after a deleted file), the first-launch decision, join texts.
## Always with an isolated data folder (it writes saves and settings):
##   APPDATA=<fresh folder> ./gd run -- --no-ui --test=res://tests/pl0a_unit.gd --start-guard   (--test-port=N: it hosts on N to N+4, default 34041)
var fails := 0
var told: Array[String] = []
var _hosts := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl0a-unit] ", "ok   " if ok else "FAIL ", what)

func _ready() -> void:
	get_tree().create_timer(360.0).timeout.connect(func(): print("[pl0a-unit] FAIL timeout"); get_tree().quit(1))
	var ud := OS.get_user_data_dir()
	check("scratch" in ud, "runs in an isolated data folder: " + ud)
	if fails > 0: get_tree().quit(1); return
	_import_cache()
	_gfx_pure()
	await _gfx_injected()
	_gfx_again()
	_guard()
	_first_launch_rules()
	_join_texts()
	await _worlds()
	await _load_by_name()
	await _continue_world()
	await _mode_round_trip()
	await _unseen_changes()
	_limit_protects()
	await _damaged_saves()
	print("[pl0a-unit] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)

## The cases that build a crate need its model imported. A work folder whose import cache was copied half (or not imported at all) printed
## "Failed loading resource crate.gltf" from deep inside the damaged-saves case and went on: the cause is the cache, not the saves, so it is said here, first.
func _import_cache() -> void:
	var path: String = str(Registry.prop("kitchen_crate").get("path", ""))
	var res: Variant = load(path) if path != "" and ResourceLoader.exists(path) else null
	check(res != null, "the model of the test crate loads (%s): a failure here means the import cache of this folder is incomplete (run ./gd import), not that a save is broken" % path)

# --- first-run graphics check -----------------------------------------------------------------
func _frames(ms: float, n := 100) -> Array:
	var a := []; for i in n: a.append(ms)
	return a

func _gfx_pure() -> void:
	check(GfxCheck.pick(_frames(3.0)) == 2, "3 ms frames: High")
	check(GfxCheck.pick(_frames(12.0)) == 1, "12 ms frames: Medium")
	check(GfxCheck.pick(_frames(40.0)) == 0, "40 ms frames: Low")
	check(GfxCheck.pick(_frames(5.0, 3)) == 0, "three frames in the whole window: Low")
	var mixed := _frames(4.0, 90) + _frames(300.0, 10)   # a few hitches do not decide it
	check(GfxCheck.pick(mixed) == 2, "a few long hitches among fast frames: still High")
	check(GfxCheck.step_down(2, 25.0) == 1 and GfxCheck.step_down(1, 25.0) == 0 and GfxCheck.step_down(0, 5.0) == 0, "under 30 fps steps down one level, never below Low")
	check(GfxCheck.step_down(2, 45.0) == 2, "45 fps keeps the level")
	check(is_equal_approx(GfxCheck.fps_of(_frames(20.0)), 50.0), "20 ms frames are 50 fps")
	check(GfxCheck.fps_of([2000.0, 16.0, 16.0, 16.0, 16.0]) > 55.0, "one two-second hitch does not make 0 fps")
	check(not GfxCheck.should_run(true, false, false), "a level the player chose is never checked")
	check(not GfxCheck.should_run(false, true, false), "the check runs once")
	check(not GfxCheck.should_run(false, false, true), "not in safe graphics")
	check(GfxCheck.should_run(false, false, false), "a fresh install is checked")

func _run_check(mode: String, ms: float, seconds: float) -> Array:
	var g := GfxCheck.new(); add_child(g); g.set_process(false)
	var out := []
	g.finished.connect(func(l: int, t: String): out.append([l, t]))
	g.start(mode); g.set_process(false)
	var t := 0.0
	while out.is_empty() and t < 30.0: g.feed(ms / 1000.0); t += ms / 1000.0
	g.queue_free()
	return out[0] if not out.is_empty() else [-1, ""]

func _gfx_injected() -> void:
	Config.settings.clear()
	var r := _run_check("menu", 3.0, 2.4)
	check(r[0] == 2 and int(Config.setting("quality", -1)) == 2 and Config.setting("quality_auto", false) == true and Config.setting("gfx_checked", false) == true, "fast machine: High, stored as automatic (%s)" % r[1])
	r = _run_check("menu", 12.0, 2.4)
	check(r[0] == 1 and int(Config.setting("quality", -1)) == 1 and r[1].contains("Medium"), "middle machine: Medium, and the line says so: %s" % r[1])
	r = _run_check("menu", 45.0, 2.4)
	check(r[0] == 0 and r[1].contains("Low"), "slow machine: Low")
	# the Yard itself runs slow: one step down, again, then stop
	Config.set_setting("quality", 2); Config.set_setting("quality_auto", true); Config.set_setting("gfx_watched", false)
	r = _run_check("world", 50.0, 6.0)
	check(r[0] == 1 and r[1].contains("20 frames"), "the first world at 20 fps: High -> Medium: %s" % r[1])
	check(Config.setting("gfx_watched", false) == false, "watching goes on after a step down")
	r = _run_check("world", 50.0, 6.0)
	check(r[0] == 0 and Config.setting("gfx_watched", false) == true, "again at 20 fps: Medium -> Low, then watching ends")
	Config.set_setting("quality", 2); Config.set_setting("gfx_watched", false)
	r = _run_check("world", 16.0, 6.0)
	check(r[0] == 2 and r[1] == "" and Config.setting("gfx_watched", false) == true, "a world at 60 fps keeps High and says nothing")
	# loading hitches are not the speed of the world; a single slow window is not enough; a tiny fps is said in words
	Config.set_setting("quality", 2); Config.set_setting("gfx_watched", false)
	var g := GfxCheck.new(); add_child(g); g.set_process(false)
	var out := []
	g.finished.connect(func(l: int, t: String): out.append([l, t]))
	g.start("world"); g.set_process(false)
	for ms in [6000.0, 700.0, 50.0, 40.0, 50.0, 40.0, 50.0, 40.0, 50.0]: g.feed(ms / 1000.0)   # the hitch and the first frames after it
	for i in 1500: g.feed(0.006)
	check(out.size() == 1 and out[0][0] == 2 and out[0][1] == "" and Config.setting("gfx_watched", false) == true, "a loading hitch then 6 ms frames: High stays (%s)" % str(out))
	g.queue_free()
	Config.set_setting("quality", 2); Config.set_setting("gfx_watched", false)
	g = GfxCheck.new(); add_child(g); g.set_process(false)
	out = []
	g.finished.connect(func(l: int, t: String): out.append([l, t]))
	g.start("world"); g.set_process(false)
	for i in 120: g.feed(0.05)   # slow window ...
	check(out.is_empty() and Config.setting("quality", -1) == 2, "one slow window alone does not step down")
	for i in 600: g.feed(0.006)   # ... but the second one is fast
	check(out.size() == 1 and out[0][0] == 2, "second window fast: High stays")
	g.queue_free()
	Config.set_setting("quality", 2); Config.set_setting("gfx_watched", false)
	g = GfxCheck.new(); add_child(g); g.set_process(false)
	out = []
	g.finished.connect(func(l: int, t: String): out.append([l, t]))
	g.start("world"); g.set_process(false)
	for i in 400: g.feed(1.2)
	check(out.size() == 1 and out[0][0] == 1 and out[0][1].contains("under 1 frame") and not out[0][1].contains(" 0 frames"), "a world under 1 fps says so in words: %s" % str(out))
	g.queue_free()
	# the player's own level is never touched by the setting call of the panel
	GfxCheck.chosen_by_player()
	check(GfxCheck.is_auto() == false and not GfxCheck.should_run(true, true, false), "a level chosen by the player stays theirs")

# --- safe start ------------------------------------------------------------------------------
func _guard() -> void:
	check(not StartGuard.decide(0, false) and not StartGuard.decide(1, false) and StartGuard.decide(2, false) and StartGuard.decide(5, false), "two unfinished starts in a row make the next one safe")
	check(StartGuard.decide(0, true), "--safe-graphics asks for it by hand")
	check(StartGuard.active(), "the counter is on in this test (--start-guard)")
	DirAccess.remove_absolute(StartGuard.FILE)
	StartGuard.pending_now = 0
	var s1 := StartGuard.begin()     # start 1 (this process counts as one in real life)
	var s2 := StartGuard.begin()     # start 2: the first never finished
	var s3 := StartGuard.begin()     # start 3: two unfinished starts before it
	check(not s1 and not s2 and s3, "third start after two that never finished is safe (%s %s %s)" % [s1, s2, s3])
	check(Quality.safe and Quality.level() == 0 and StartGuard.notice.contains("last 2 starts"), "safe graphics are on and the line says why: %s" % StartGuard.notice)
	check(not Quality.shadows(), "no shadows in safe graphics")
	Config.set_setting("quality", 2)
	check(Quality.level() == 0 and int(Config.setting("quality", -1)) == 2, "the saved level is not overwritten by a safe start")
	StartGuard.reached()
	check(not StartGuard.begin() and not Quality.safe, "a start that finished clears the count: the next start is normal")
	StartGuard.reached()
	var quit_node := StartGuard.new()
	StartGuard.begin()
	var cf := ConfigFile.new(); cf.load(StartGuard.FILE)
	var counted := int(cf.get_value("start", "pending", -1)) > 0
	quit_node._notification(NOTIFICATION_WM_CLOSE_REQUEST)   # the player closed the window during start-up
	cf.load(StartGuard.FILE)
	check(counted and int(cf.get_value("start", "pending", -1)) == 0, "closing the window normally does not count as a failed start")
	quit_node.free()
	Config.args["safe-graphics"] = true
	check(StartGuard.begin() and Quality.safe and StartGuard.notice.begins_with("Safe graphics, as you asked"), "--safe-graphics: safe, and the line says as asked")
	Config.args.erase("safe-graphics"); StartGuard.reached(); StartGuard.begin(); StartGuard.reached()
	Quality.safe = false

# --- first launch ---------------------------------------------------------------------------------
func _first_launch_rules() -> void:
	var ur: GDScript = load("res://ui/ui_root.gd")
	var saved_args := Config.args.duplicate()
	Config.args.clear(); Config.settings.clear()
	check(ur.first_launch_wanted(), "a fresh start with nothing special: first launch")
	Config.args["connect"] = "1.2.3.4:5"
	check(not ur.first_launch_wanted(), "starting by joining (--connect) skips the Yard")
	Config.args.erase("connect"); Config.args["connect-code"] = "K7Q-M4D"
	check(not ur.first_launch_wanted(), "starting by joining with a code skips the Yard")
	Config.args.erase("connect-code")
	Config.set_setting("launched", true)
	check(not ur.first_launch_wanted(), "the second launch shows the menu")
	Config.settings.clear(); Config.set_setting("yard_seen", true)
	check(not ur.first_launch_wanted(), "someone who already played (an existing install) gets the menu")
	Config.settings.clear(); Config.set_setting("launched", true)
	check(Config.setting("yard_seen", false) == false, "a joiner's own first Play still opens the Yard (yard_seen stays unset)")
	Config.args = saved_args

# --- join texts ------------------------------------------------------------------------------------
func _join_texts() -> void:
	var cases := {
		Net.UNREACHABLE: "nobody", "Server is full": "full", "Wrong password": "password", "You are banned from this server": "banned",
		"You were voted out a few minutes ago. Try again later.": "voted", "Kicked by an admin": "kicked", Game.version_text(Proto.VERSION - 1): "version",
		Game.version_text(Proto.VERSION + 1): "version", "Game content mismatch: x": "content", "Handshake timed out": "handshake",
		"Too many wrong passwords. Try again in 5 minutes": "lockout", "something unexpected happened on the server": "other"}
	for reason: String in cases:
		var e := JoinError.explain(reason, {"host": "h", "port": 1})
		check(e.kind == cases[reason] and str(e.text).length() > 20, "'%s' -> %s" % [reason.left(40), e.kind])
	var nobody: String = JoinError.explain(Net.UNREACHABLE, {"host": "h", "port": 1}).text
	check(Services.relay_address() != "" or (not nobody.contains("join code") and nobody.contains("forward UDP port 1")), "with no relay, 'nobody answered' does not advise a join code (it needs the same forwarding): %s" % nobody.right(70))
	check(JoinError.explain("Lost connection to the server", {"phase": "loading"}).kind == "loading", "lost while loading")
	check(JoinError.explain("Lost connection to the server", {"phase": "playing"}).kind == "lost", "lost while playing")
	check(Game.version_text(Proto.VERSION - 1).contains("your game") and Game.version_text(Proto.VERSION - 1).contains("older"), "an older player is told their game is older")
	check(Game.version_text(Proto.VERSION + 1).contains("server") and Game.version_text(Proto.VERSION + 1).contains("older"), "a newer player is told the server is older")

# --- quick worlds -----------------------------------------------------------------------------------
func _host(map := "flatgrass") -> void:
	Game.services.want_quick = true
	_hosts += 1
	var err := Game.host_game(map, "sandbox", int(Config.args.get("test-port", 34041)) + _hosts % 5)   # a fresh port each time: the last one may not be released yet
	check(err == OK, "host_game(%s)" % map)
	await get_tree().create_timer(0.3).timeout

func _saves() -> Array:
	var out := []
	for f in DirAccess.get_files_at(Game.services.save_dir()): if f.ends_with(".props"): out.append(f.get_basename())
	out.sort()
	return out

func _mine() -> int:
	var n := 0
	for p: Prop in Game.world.props.props.values(): if p.owner_peer == 1: n += 1
	return n

func _build() -> void:
	Game.world.props.spawn("kitchen_crate", Transform3D(Basis(), Vector3(64, 40, 64)), 1)

func _worlds() -> void:
	for f in DirAccess.get_files_at(Game.services.save_dir()): DirAccess.remove_absolute(Game.services.save_dir().path_join(f))   # a clean saves folder
	Config.settings.clear()
	Game.services.world_kept.connect(func(t: String): told.append(t))
	await _host()
	# an untouched world leaves nothing behind
	var q: Dictionary = Game.services.quick
	check(not q.is_empty() and q.slug.begins_with("q") and str(q.name).begins_with("Flatgrass"), "Play makes a quick world with a name: %s" % q.get("name", "?"))
	Game.services.autosave()
	Game.leave("")
	check(_saves().is_empty() and WorldKeep.last().is_empty() and told.is_empty(), "left untouched: nothing saved, no Continue")
	# a built world is saved when the player leaves, and its name is told once with the limit
	await _host()
	var first: String = Game.services.quick.slug
	_build(); _build()
	Game.leave("")
	check(_saves() == [first] and WorldKeep.last().get("slug", "") == first, "built, then left: saved as %s and Continue knows it" % first)
	check(told.size() == 1 and told[0].contains("Saved as") and told[0].contains("Continue"), "the player is told the name and how to get it back, once, in one line: %s" % (told[0] if not told.is_empty() else "-"))
	var before := FileAccess.get_file_as_bytes(Game.services.save_dir().path_join(first + ".props")).hex_encode().sha256_text()
	# another Play: a new name, the old world stays as it was
	OS.delay_msec(1100)   # slugs carry the second
	await _host("flatgrass")
	var second: String = Game.services.quick.slug
	check(second != first, "a new Play gets a new name (%s)" % second)
	_build()
	Game.services.autosave()
	var after := FileAccess.get_file_as_bytes(Game.services.save_dir().path_join(first + ".props")).hex_encode().sha256_text()
	check(before == after and _saves().size() == 2, "the first world was not overwritten; two worlds on disk")
	# on quit: the window close request saves the changes made since
	_build()
	Game.services._notification(NOTIFICATION_WM_CLOSE_REQUEST)
	Game.leave("")
	# Continue brings the latest build back, with the props that were in it
	Game.services.quick_resume = WorldKeep.last().duplicate()
	var slug: String = Game.services.quick_resume.slug
	await _host()
	check(slug == second and _mine() == 2, "Continue opens the last world (%s) with its %d props" % [slug, _mine()])
	Game.leave("")
	# a deleted file: Continue still works, as a new world under the same name
	for ext in [".blocks", ".props", ".sig"]: DirAccess.remove_absolute(Game.services.save_dir().path_join(second + ext))
	var l := WorldKeep.last()
	check(l.get("slug", "") == second and l.get("fresh", false) == true, "files of the last world deleted: Continue still offered, marked fresh")
	Game.services.quick_resume = l.duplicate()
	await _host()
	check(Game.services.quick.slug == second and _mine() == 0, "Continue starts a new world under the old name")
	_build()
	Game.leave("")
	check(_saves().has(second) and WorldKeep.last().get("fresh", true) == false, "and the new world is kept under that name")
	# the note in the settings is gone: the newest quick world on disk is found
	Config.settings.clear()
	check(WorldKeep.last().get("slug", "") == second, "settings lost: Continue finds the newest quick world on disk")
	# the limit: the 10 newest, the oldest makes room, named saves stay
	var dir: String = Game.services.save_dir()
	for ext in [".blocks", ".props"]:
		var f := FileAccess.open(dir.path_join("named" + ext), FileAccess.WRITE); f.store_buffer(PackedByteArray([1])); f.close()
	for i in 12:
		var w := {"slug": "q_old%02d" % i, "name": "Old %d" % i, "map": "flatgrass", "mode": "sandbox"}
		for ext in [".blocks", ".props", ".sig"]:
			var f := FileAccess.open(dir.path_join(w.slug + ext), FileAccess.WRITE); f.store_buffer(PackedByteArray([1])); f.close()
		var m := FileAccess.open(dir.path_join(w.slug + ".quick"), FileAccess.WRITE)
		m.store_string(JSON.stringify({"name": w.name, "map": "flatgrass", "mode": "sandbox", "time": 1000 + i})); m.close()
	WorldKeep.trim("")
	var kept := WorldKeep.list()
	check(kept.size() == WorldKeep.KEEP, "twelve extra quick worlds: only the %d newest stay (%d)" % [WorldKeep.KEEP, kept.size()])
	check(not FileAccess.file_exists(dir.path_join("q_old00.props")) and FileAccess.file_exists(dir.path_join("q_old11.props")), "the oldest is the one removed")
	check(FileAccess.file_exists(dir.path_join("named.props")), "a world saved by name is never removed")
	check(WorldKeep.limit_text().contains("10"), "the limit is explained in words: %s" % WorldKeep.limit_text())
	# a save made while the world is dirty only: a clean quick world is not saved again
	Config.settings.clear()
	var stamp := FileAccess.get_modified_time(dir.path_join(second + ".props"))
	Game.services.quick_resume = {"slug": second, "name": "x", "map": "flatgrass", "mode": "sandbox"}
	await _host()
	OS.delay_msec(1100)
	Game.services.autosave()
	check(FileAccess.get_modified_time(dir.path_join(second + ".props")) == stamp, "a continued world with no change is not written again")
	Game.leave("")

## A second run on the same node (Check again after the first check, the watch in the world after both) starts clean.
func _gfx_again() -> void:
	var g := GfxCheck.new(); add_child(g); g.set_process(false)
	var out := []
	g.finished.connect(func(l: int, t: String): out.append(l))
	g.start("menu"); g.set_process(false)
	var n := 0
	while out.is_empty() and n < 5000: g.feed(0.004); n += 1
	g.set_meta("last", Time.get_ticks_usec() / 1000000.0 - 600.0)   # what _process would have left: a run ten minutes ago
	g.start("menu"); g.set_process(false)
	check(not g.has_meta("last"), "a new run forgets the time of the last one")
	n = 0
	while out.size() < 2 and n < 5000: g.feed(0.004); n += 1
	check(out == [2, 2] and n >= 400, "the second run on the same node measures a whole window (%d frames)" % n)
	g.queue_free()

## /load inside a quick world: the loaded world is its own file, the quick world is not overwritten by it.
func _load_by_name() -> void:
	for f in DirAccess.get_files_at(Game.services.save_dir()): DirAccess.remove_absolute(Game.services.save_dir().path_join(f))
	Config.settings.clear()
	await _host()
	var q: String = Game.services.quick.slug
	_build(); _build()
	Game.services.autosave()
	var dir: String = Game.services.save_dir()
	var props_before := FileAccess.get_file_as_bytes(dir.path_join(q + ".props")).hex_encode().sha256_text()
	check(Game.services.save_world("named") == OK, "a world saved by name")
	Game.services.load_world_next("named")
	await get_tree().create_timer(2.0).timeout   # /load restarts the session (deferred)
	check(Game.services.quick.is_empty(), "after /load the world is not a quick world any more")
	_build(); _build(); _build()
	Game.services.autosave()
	Game.leave("")
	check(FileAccess.get_file_as_bytes(dir.path_join(q + ".props")).hex_encode().sha256_text() == props_before, "the quick world's file is not overwritten by what was loaded on top")

# --- review fixes ---------------------------------------------------------------------------------
func _fresh_saves() -> void:
	for f in DirAccess.get_files_at(Game.services.save_dir()): DirAccess.remove_absolute(Game.services.save_dir().path_join(f))
	Config.settings.clear()

func _count() -> int: return Game.world.props.props.size()

func _continue_last(map := "yard") -> void:
	Game.services.quick_resume = WorldKeep.last().duplicate()
	await _host(map)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

## Continue puts the saved props where they were: it does not add them to the ones the map makes (props went 56, 112, 168, 224).
func _continue_world() -> void:
	_fresh_saves()
	await _host("yard")
	var from_map := _count()
	check(from_map > 20, "the Yard makes %d props of its own" % from_map)
	_build()
	var expect := _count()
	Game.leave("")
	for i in 3:
		await _continue_last()
		check(_count() == expect, "Continue %d: %d props, as they were left (%d)" % [i + 1, _count(), expect])
		_build(); expect += 1
		Game.leave("")
	await _continue_last()
	check(_count() == expect and _mine() == 4, "and what was built on the way is there: %d props, %d of mine" % [_count(), _mine()])
	Game.leave("")

## /map yard barricade and back: the Sandbox is the same quick world again, and keeps being saved.
func _mode_round_trip() -> void:
	_fresh_saves()
	await _host("flatgrass")
	var slug: String = Game.services.quick.slug
	_build()
	Game.change_session("flatgrass", "barricade")
	await _wait(0.3)
	check(Game.services.quick.is_empty() and Game.services.quick_aside.slug == slug, "in a round of another mode nothing is saved into the quick world")
	Game.change_session("flatgrass", "sandbox")
	await _wait(0.3)
	check(Game.services.quick.get("slug", "") == slug and _mine() == 1, "back in a Sandbox: the same quick world with its build (%d of mine)" % _mine())
	_build()
	var t0 := FileAccess.get_modified_time(Game.services.save_dir().path_join(slug + ".props"))
	OS.delay_msec(1100)
	Game.services.autosave()
	check(FileAccess.get_modified_time(Game.services.save_dir().path_join(slug + ".props")) > t0, "and an edit after the round is saved")
	# another map in between is a new world, and leaving ends it
	Game.change_session("flatgrass", "barricade"); await _wait(0.3)
	Game.change_session("meadow", "sandbox"); await _wait(0.3)
	check(Game.services.quick.get("slug", slug) != slug, "a Sandbox on another map after a round is a new quick world")
	Game.leave("")
	check(Game.services.quick.is_empty() and Game.services.quick_aside.is_empty(), "leaving ends it")

## Changes that are not a block or a spawn: removing, painting, freezing, moving. An untouched Yard stays untouched.
func _unseen_changes() -> void:
	_fresh_saves()
	await _host("yard")
	var sv: Services = Game.services
	await _wait(3.0)
	sv._check_moved()   # places at rest
	await _wait(3.0)
	sv._check_moved(true)
	check(not sv.quick.dirty, "the Yard left alone for 6 s, props settling included, is not a change")
	var ps: PropManager = Game.world.props
	var list: Array = ps.props.values().filter(func(p: Prop) -> bool: return p.def_id.begins_with("proto_box") or p.def_id.begins_with("kitchen"))
	check(list.size() >= 4, "crates to play with: %d" % list.size())
	ps.set_tint(list[0], 2)
	check(sv.quick.dirty, "painting a prop is a change")
	sv.quick["dirty"] = false
	ps.set_user_frozen(list[1], true)
	check(sv.quick.dirty, "freezing a prop is a change")
	sv.quick["dirty"] = false
	ps.remove(list[2].pid)
	check(sv.quick.dirty, "removing a prop is a change")
	sv.quick["dirty"] = false
	var mover: Prop = list[3]
	mover.global_position += Vector3(2.0, 0.5, 0.0)
	sv._check_moved(true)
	check(sv.quick.dirty, "a prop carried two metres away is found by where it stands")
	sv.quick["dirty"] = false
	sv._base_xf[mover.pid] = mover.global_transform
	mover.global_transform = Transform3D(mover.global_transform.basis.rotated(Vector3.UP, 1.2), mover.global_position)
	sv._check_moved(true)
	check(sv.quick.dirty, "a prop turned over is a change too")
	Game.leave("")
	check(_saves().size() == 1, "and the world with those changes was kept when leaving: %s" % str(_saves()))
	# the same through leaving: a world whose only change is a moved prop is saved, with no help from the test (the one-second look does it)
	_fresh_saves()
	await _host("yard")
	await _wait(3.5)
	var box: Prop = Game.world.props.props.values().filter(func(p: Prop) -> bool: return p.def_id.begins_with("proto_box") and Game.services._base_xf.has(p.pid))[0]
	check(not Game.services.quick.dirty, "a Yard that has settled is still not a change")
	box.global_position += Vector3(3.0, 0.0, 0.0)
	await _wait(2.5)
	check(Game.services.quick.dirty, "a crate moved three metres is noticed within a few seconds, with nobody asking")
	Game.leave("")
	check(_saves().size() == 1 and not WorldKeep.last().is_empty(), "a world where only a prop was moved is saved on leaving and Continue offers it")

## The limit: worlds with real building and worlds the player kept are not removed, and what is removed is named.
func _limit_protects() -> void:
	_fresh_saves()
	var dir: String = Game.services.save_dir()
	for i in 14:
		var big := i == 0
		var w := {"slug": "q_w%02d" % i, "name": "World %d" % i, "map": "flatgrass", "mode": "sandbox", "edits": 500 if big else 3, "kept": i == 1}
		for ext in [".blocks", ".props", ".sig"]:
			var f := FileAccess.open(dir.path_join(w.slug + ext), FileAccess.WRITE); f.store_buffer(PackedByteArray([1])); f.close()
		var m := FileAccess.open(dir.path_join(w.slug + ".quick"), FileAccess.WRITE)
		m.store_string(JSON.stringify({"name": w.name, "map": "flatgrass", "mode": "sandbox", "time": 1000 + i, "edits": w.edits, "kept": w.kept})); m.close()
	var gone := WorldKeep.trim("q_w13")
	check(FileAccess.file_exists(dir.path_join("q_w00.props")) and FileAccess.file_exists(dir.path_join("q_w01.props")), "the oldest world, which holds 500 edits, and the one marked kept stay")
	check(gone == ["World 2", "World 3"] and not FileAccess.file_exists(dir.path_join("q_w02.props")), "the two oldest that were only tried go, and they are named: %s" % str(gone))
	check(WorldKeep.list().size() == 12, "12 worlds remain: 10 that were tried and two that matter (%d)" % WorldKeep.list().size())

## A kill or a power cut in the middle of a save, or a file that is cut short, does not cost the world.
func _damaged_saves() -> void:
	_fresh_saves()
	told.clear()
	await _host("flatgrass")
	var slug: String = Game.services.quick.slug
	var base: String = Game.services.save_dir().path_join(slug)
	_build(); Game.services.autosave()
	_build(); Game.services.autosave()
	for ext in [".blocks", ".props", ".sig"]: check(FileAccess.file_exists(base + ext + ".bak") and not FileAccess.file_exists(base + ext + ".tmp"), "the save before is kept as %s.bak, no temporary file is left" % ext)
	Game.leave("")
	# half-written temporary files of a save that was killed are ignored and replaced by the next save
	for ext in [".blocks.tmp", ".props.tmp"]:
		var t := FileAccess.open(base + ext, FileAccess.WRITE); t.store_buffer(PackedByteArray([1, 2, 3])); t.close()
	await _continue_last("flatgrass")
	check(_mine() == 2, "leftovers of a killed save do not matter: both builds are there (%d)" % _mine())
	Game.leave("")
	# the live .blocks was cut to nothing: the copy from the save before takes over, the damaged file is kept
	FileAccess.open(base + ".blocks", FileAccess.WRITE).close()
	await _continue_last("flatgrass")
	check(_mine() == 1, "a damaged .blocks: the save before is loaded (%d of the 2 builds)" % _mine())
	check(told.any(func(t: String) -> bool: return t.contains("damaged")), "and the player is told: %s" % (told.back() if not told.is_empty() else "-"))
	check(Array(DirAccess.get_files_at(Game.services.save_dir())).any(func(f: String) -> bool: return ".blocks.damaged_" in f), "the damaged file is kept under a new name")
	check(FileAccess.get_file_as_bytes(base + ".blocks").size() > 100, "the good copy is the .blocks again")
	_build(); Game.services.autosave()
	Game.leave("")
	# both the file and its copy are gone: nothing is written over the damaged files, the world starts from the map
	var cut := PackedByteArray(); cut.resize(1000)
	for ext in [".blocks", ".blocks.bak"]:
		var f := FileAccess.open(base + ext, FileAccess.WRITE); f.store_buffer(cut); f.close()
	told.clear()
	await _continue_last("flatgrass")
	check(_mine() == 0 and told.any(func(t: String) -> bool: return t.contains("could not be read")), "both copies damaged: a world from the map, and the player is told: %s" % (told.back() if not told.is_empty() else "-"))
	var aside: Array = Array(DirAccess.get_files_at(Game.services.save_dir())).filter(func(f: String) -> bool: return ".damaged_" in f)
	var sizes: Array = aside.filter(func(f: String) -> bool: return f.contains(".blocks.")).map(func(f: String) -> int: return FileAccess.get_file_as_bytes(Game.services.save_dir().path_join(f)).size())
	check(sizes.size() >= 2 and sizes.count(1000) == 2, "the damaged files are all kept, as they were (%s)" % str(sizes))
	_build()
	Game.leave("")
	check(FileAccess.get_file_as_bytes(base + ".blocks").size() > 1000 and Array(DirAccess.get_files_at(Game.services.save_dir())).filter(func(f: String) -> bool: return ".damaged_" in f).size() == aside.size(), "the next save is a new file; nothing aside was touched")
