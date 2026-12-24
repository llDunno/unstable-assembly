extends Node
## Loads every stored build of tests/stored/ (made by older versions of the game) the way the game does, spawns it and compares what it
## holds with manifest.json: counts and a content hash. Any difference, or a file that no longer loads, is a FAIL line and exit code 1.
## When a change of the game is meant to alter how an old file reads, that is a migration to write and say so; the manifest is not edited to
## make the test pass. Use tests/stored_builds.sh (isolated data folder). Listen host on flatgrass:
## ./gd run -- --host --map=flatgrass --seed=4242 --port=34021 --no-ui --no-save --test=res://tests/stored_check.gd [--stored-dir=res://tests/stored/]
const U := preload("res://tests/stored_util.gd")
var fails := 0

func _check(ok: bool, what: String) -> void:
	if ok: return
	fails += 1; print("[stored] FAIL ", what)

## Counts and hashes come back as JSON numbers; compare them in that form.
func _same(a: Variant, b: Variant) -> bool:
	return JSON.stringify(a, "", true) == JSON.stringify(JSON.parse_string(JSON.stringify(b)), "", true)

func _ready() -> void:
	get_tree().create_timer(110.0).timeout.connect(func(): print("[stored] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _files(path: String, base: String, out: Array) -> void:
	for f in DirAccess.get_files_at(path): out.append(base + f)
	for d in DirAccess.get_directories_at(path): _files(path + d + "/", base + d + "/", out)

func _run() -> void:
	await get_tree().create_timer(2.0).timeout
	var w: World = Game.world
	U.dir = str(Config.args.get("stored-dir", "res://tests/stored/"))
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(U.dir + "manifest.json"))
	if not m is Dictionary: print("[stored] FAIL manifest.json is missing or damaged"); get_tree().quit(1); return
	var listed := {}
	var total := 0
	var kinds := {}
	for e: Dictionary in m.files:
		listed[e.file] = true
		if e.has("props"): listed[e.props] = true
		var r := U.load_entry(e, w, true)
		var tag := "%s (%s)" % [e.file, e.note]
		if not r.ok: _check(false, "%s no longer loads: %s" % [tag, r.err]); continue
		_check(_same(e.counts, r.counts), "%s holds something else now: counts %s, were %s" % [tag, r.counts, e.counts])
		_check(_same(e.hash, r.hash), "%s has other content now: hash %s, was %s" % [tag, str(r.hash).left(12), str(e.hash).left(12)])
		_check(_same(e.spawn, r.spawn), "%s spawns differently: %s, was %s" % [tag, r.spawn, e.spawn])
		if r.spawn.has("leftover"): _check(int(r.spawn.leftover) == 0, "%s left things in the world" % tag)
		if e.has("same_blocks_as"):
			for o: Dictionary in m.files: if o.file == e.same_blocks_as: _check(o.hash == r.hash, "%s reads as other blocks than %s" % [tag, o.file])
		kinds[e.kind] = int(kinds.get(e.kind, 0)) + 1
	var all := []
	_files(U.dir, "", all)
	for f: String in all:
		total += FileAccess.get_file_as_bytes(U.dir + f).size()
		if f != "manifest.json" and f != "README.md": _check(listed.has(f), "%s is in the folder but not in the manifest" % f)
	_check(all.size() - 2 >= 20 and all.size() - 2 <= 60, "the folder holds %d files, expected 20 to 60" % (all.size() - 2))
	_check(total < 5 * 1024 * 1024, "the stored builds take %d bytes, the limit is 5 MB" % total)
	print("[stored] made with ", m.get("made_with", "?"), " commit ", m.get("commit", "?"), ", read by ", U.version_text())
	print("[stored] %d builds, %d files, %d KB: %s" % [(m.files as Array).size(), all.size(), total / 1024, kinds])
	print("[stored] ", "PASS" if fails == 0 else "FAIL (%d problems)" % fails)
	get_tree().quit(0 if fails == 0 else 1)
