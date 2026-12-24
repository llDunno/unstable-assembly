extends Node
## Q 0.6 unit test: server records (better/worse, high/low), the announcement line, saving and loading, personal bests,
## Tonight. ./gd run -- --server --port=26040 --no-save --test=res://tests/q_records.gd
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	var r := Records.new()
	var a := r.submit("height", "Ben", 11.0, "stackpads", "skystack")
	_check(not a.is_empty() and a.previous.is_empty(), "first result is a record")
	_check(r.submit("height", "Cy", 9.0, "stackpads", "skystack").is_empty(), "a lower height is not")
	var b := r.submit("height", "Ana", 14.2, "stackpads", "skystack")
	_check(not b.is_empty() and b.previous.name == "Ben", "a higher height takes it from Ben")
	_check(Records.announcement(b) == "Ana took the Stack Pads height record from Ben (14.2 m)", "line: " + Records.announcement(b))
	_check(Records.announcement(a).begins_with("Ben set the first"), "first record has its own wording")
	_check(Records.announcement(r.submit("height", "Ana", 15.0, "stackpads", "skystack")).contains("improved their own"), "own record wording")
	_check(not r.submit("core_time", "Red", 95.0, "arena", "fortwars").is_empty() and r.submit("core_time", "Blue", 120.0, "arena", "fortwars").is_empty() and not r.submit("core_time", "Blue", 80.0, "arena", "fortwars").is_empty(), "lower is better for core time")
	_check(r.submit("nonsense", "x", 1.0, "m", "m").is_empty() and r.submit("height", "x", NAN, "m", "m").is_empty(), "unknown category and NaN are refused")
	# persistence
	DirAccess.make_dir_recursive_absolute("user://q_rec_test")
	var saved := Config.args.has("no-save")
	Config.args.erase("no-save")
	var disk := Records.new()
	disk.load_server("user://q_rec_test")
	disk.submit("kill_run", "Dee", 7.0, "arena", "brawl")
	var r2 := Records.new()
	r2.load_server("user://q_rec_test")
	_check(r2.server.has("arena|brawl|kill_run") and r2.server["arena|brawl|kill_run"].name == "Dee" and str(r2.server["arena|brawl|kill_run"].date).length() == 10, "records survive a restart with name and date")
	DirAccess.remove_absolute("user://q_rec_test/records.json"); DirAccess.remove_absolute("user://q_rec_test")
	# payload only for one map
	var p := r.payload_for("stackpads")
	var j: Variant = JSON.parse_string(p.get_string_from_utf8())
	_check(j is Dictionary and j.size() == 1 and j.has("stackpads|skystack|height"), "board payload holds this map only")
	# client side
	var c := Records.new()
	c.personal_path = "user://q_test_personal.json"
	c.personal.clear()
	_check(not c.note_performance("stackpads", "skystack", "height", 6.0), "first performance is stored without fanfare")
	_check(c.note_performance("stackpads", "skystack", "height", 7.5), "a better one is a personal best")
	_check(not c.note_performance("stackpads", "skystack", "height", 7.0), "a worse one is not")
	_check(c.note_performance("arena", "fortwars", "core_time", 100.0) == false and c.note_performance("arena", "fortwars", "core_time", 90.0), "low is better for personal core time")
	var c2 := Records.new(); c2.personal_path = c.personal_path; c2._load_personal()
	_check(float(c2.personal.get("stackpads|skystack|height", 0)) == 7.5, "personal bests are kept on this computer")
	DirAccess.remove_absolute(c.personal_path)
	if saved: Config.args["no-save"] = true
	c.view = JSON.parse_string(p.get_string_from_utf8())
	var lines := c.lines_for("stackpads", "Ana")
	_check(lines.size() == 1 and lines[0][2] == "15.0 m" and lines[0][1] == "Ana" and lines[0][3], "board lines: " + str(lines))
	# Tonight
	r.reset_tonight()
	r.add_round([["a", 10, true], ["b", 5, false], ["c", 7, false]])
	r.add_round([["a", 3, false], ["b", 9, true], ["c", 1, false]])
	var t: Variant = JSON.parse_string(r.tonight_for("a", ["a", "b", "c"]).get_string_from_utf8())
	_check(t is Dictionary and t.size() == 2 and t.b.map(func(x): return int(x)) == [1, 1] and t.c.map(func(x): return int(x)) == [2, 0], "Tonight for a: %s" % str(t))
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " q_records")
	get_tree().quit(1 if _fails else 0)
