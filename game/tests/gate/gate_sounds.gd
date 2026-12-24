extends SceneTree
## POLISH gate, items 64 and 65: the sound table. Every name defined (Sfx.MAP, the n_*.wav files NSfx plays, the mat/ files
## MatSound plays) must be played somewhere, and every name played must exist. Reads the source of the game, so no game runs.
##   ./gd run -s res://tests/gate/gate_sounds.gd -- --out=<dir>
## Writes <dir>/values.sounds.json (flat numbers for the rules) and <dir>/md.sounds.md (the tables for the report).
## "direct" = a call with the name as a literal; "indirect" = the literal stands in a line that talks about sound (a table
## the call reads from), which is not proof that it is played; "orphan" = neither. Names handed over in variables cannot
## be followed: they are listed as dynamic calls.
const SKIP_DIRS := ["tests", "addons", ".godot", "tools_dev"]
const FAMILIES := ["wood", "soft", "metal", "glass", "stone", "dirt", "plastic", "liquid"]
var _files: Array = []        # [path relative to game/, lines: PackedStringArray]
var _out := ""

func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var s := a.trim_prefix("--"); var i := s.find("=")
		args[s.substr(0, i) if i >= 0 else s] = s.substr(i + 1) if i >= 0 else "1"
	_out = str(args.get("out", "user://gate"))
	DirAccess.make_dir_recursive_absolute(_out)
	var root := ProjectSettings.globalize_path("res://")
	_scan(root, "")
	var sfx_defs := _read_map()
	var sfx_names: Array = sfx_defs.keys()
	var nsfx_names: Array = []
	var mat_names: Array = []      # base names of the named material sounds (splash, ignite, ...)
	var root_files: Array = []
	var d := DirAccess.open("res://assets/sounds")
	for f in d.get_files():
		if f.ends_with(".import"): continue
		root_files.append(f)
		if f.begins_with("n_") and f.ends_with(".wav"): nsfx_names.append(f.trim_prefix("n_").get_basename())
	var vd := DirAccess.open("res://assets/sounds/voice")   # voices: one folder per name, takes inside (combat/n_sfx.gd)
	if vd != null:
		for sub in vd.get_directories():
			if sub not in nsfx_names: nsfx_names.append(sub)
	var mat_kinds := {}
	var md := DirAccess.open("res://assets/sounds/mat")
	for f in md.get_files():
		if f.ends_with(".import"): continue
		var b := f.get_basename()
		var parts := b.split("_")
		if parts.size() == 3 and FAMILIES.has(parts[0]): mat_kinds[parts[1]] = true
		else:
			var base := b.rstrip("0123456789").rstrip("_")
			if base not in mat_names: mat_names.append(base)
	# --- played names: literals in calls ---------------------------------------------------------
	var re_sfx := RegEx.create_from_string("\\bSfx\\.play\\(\\s*\"([A-Za-z0-9_]+)\"")
	var re_loop := RegEx.create_from_string("\\bSfx\\.start_loop\\([^,()]+,\\s*\"([A-Za-z0-9_]+)\"")
	var re_tool := RegEx.create_from_string("\\bsound\\.play\\(\\s*\"([A-Za-z0-9_]+)\"")
	var re_n := RegEx.create_from_string("\\bNSfx\\.play\\(\\s*\"([A-Za-z0-9_]+)\"")
	var re_named := RegEx.create_from_string("(?:play_named|\\bpick)\\(\\s*\"([A-Za-z0-9_]+?)(?:_\\d+)?\"")
	var re_matkind := RegEx.create_from_string("\\bMatSound\\.(?:play|loop|block|play_family)\\(\\s*\"([a-z]+)\"")
	var re_call := RegEx.create_from_string("(?i)\\b\\w*(?:fx|sound|snd|sfx|play)\\w*\\(")
	var re_lit := RegEx.create_from_string("\"([A-Za-z0-9_]+)\"")
	var via := {}
	var re_dyn_s := RegEx.create_from_string("\\b(?:Sfx\\.play|Sfx\\.start_loop|sound\\.play)\\(")
	var played_sfx := {}; var played_n := {}; var played_mat := {}; var played_kind := {}
	var dynamic: Array = []
	for fe: Array in _files:
		var path: String = fe[0]; var lines: PackedStringArray = fe[1]
		for i in lines.size():
			var ln := lines[i]
			if ln.strip_edges().begins_with("##") or ln.strip_edges().begins_with("#"): continue
			var here := "%s:%d" % [path, i + 1]
			for r: RegEx in [re_sfx, re_loop, re_tool]:
				for m in r.search_all(ln): _add(played_sfx, m.get_string(1), here)
			for m in re_call.search_all(ln):   # every literal after such a call on the line: ternaries pick one of two names
				for lit in re_lit.search_all(ln.substr(m.get_end())): _add(via, lit.get_string(1), here)
			for m in re_n.search_all(ln): _add(played_n, m.get_string(1), here)
			for m in re_named.search_all(ln): _add(played_mat, m.get_string(1), here)
			for m in re_matkind.search_all(ln): _add(played_kind, m.get_string(1), here)
			if re_dyn_s.search(ln) != null and re_sfx.search(ln) == null and re_loop.search(ln) == null and re_tool.search(ln) == null:
				dynamic.append(here + "  " + ln.strip_edges().substr(0, 100))
	# data driven names: weapons.json sfx / snd
	var wj: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	if wj is Dictionary:
		for k: String in wj:
			var wd: Variant = wj[k]
			if wd is Dictionary:
				if wd.has("sfx"): _add(played_sfx, str(wd.sfx), "data/weapons.json:" + k)
				if wd.has("snd"): _add(played_n, str(wd.snd), "data/weapons.json:" + k)
				if wd.has("rsnd"): _add(played_n, str(wd.rsnd), "data/weapons.json:" + k)
	# --- defined vs played ------------------------------------------------------------------------
	var orphan_def: Array = []; var indirect: Array = []; var direct := 0
	var rows: Array = []
	for n: String in sfx_names:
		if n == "music": continue   # started by Sfx.apply_settings itself
		var st := "direct" if played_sfx.has(n) else ("via call" if via.has(n) else _indirect(n, "sfx.gd"))
		rows.append(["Sfx.MAP", n, st, played_sfx[n][0] if played_sfx.has(n) else (via[n][0] if via.has(n) else (st.trim_prefix("indirect ") if st.begins_with("indirect") else ""))])
	for n: String in nsfx_names:
		var st := "direct" if played_n.has(n) else ("via call" if via.has(n) else _indirect(n, "n_sfx.gd"))
		rows.append(["NSfx", n, st, played_n[n][0] if played_n.has(n) else (via[n][0] if via.has(n) else (st.trim_prefix("indirect ") if st.begins_with("indirect") else ""))])
	for n: String in mat_names:
		var st := "direct" if played_mat.has(n) else ("via call" if via.has(n) else _indirect(n, "mat_sound.gd"))
		rows.append(["MatSound", n, st, played_mat[n][0] if played_mat.has(n) else (via[n][0] if via.has(n) else (st.trim_prefix("indirect ") if st.begins_with("indirect") else ""))])
	for k: String in mat_kinds:
		var st := "direct" if played_kind.has(k) else "orphan"
		rows.append(["MatSound kind", k, st, played_kind[k][0] if played_kind.has(k) else ""])
	for r: Array in rows:
		if r[2] == "direct" or r[2] == "via call": direct += 1
		elif str(r[2]).begins_with("indirect"): indirect.append(r)
		else: orphan_def.append(r)
	# --- played but not defined -------------------------------------------------------------------
	var missing: Array = []
	for n: String in played_sfx: if not sfx_defs.has(n): missing.append(["Sfx", n, played_sfx[n][0]])
	for n: String in played_n: if not nsfx_names.has(n): missing.append(["NSfx", n, played_n[n][0]])
	for n: String in played_mat: if not mat_names.has(n): missing.append(["MatSound", n, played_mat[n][0]])
	for k: String in played_kind: if not mat_kinds.has(k): missing.append(["MatSound kind", k, played_kind[k][0]])
	# MAP entries whose file is gone
	var nofile: Array = []
	for n: String in sfx_names:
		for f: String in sfx_defs[n]:
			if not FileAccess.file_exists("res://assets/sounds/" + f): nofile.append([n, f])
	# files on disk that nothing refers to
	var unref: Array = []
	var mapfiles := {}
	for n: String in sfx_names: for f: String in sfx_defs[n]: mapfiles[f] = true
	for f: String in root_files:
		if mapfiles.has(f) or (f.begins_with("n_") and f.ends_with(".wav")): continue
		if not _mentions(f): unref.append(f)
	var values := {
		"sounds.defined": rows.size(), "sounds.direct": direct, "sounds.indirect": indirect.size(), "sounds.orphans_defined": orphan_def.size(),
		"sounds.played_missing": missing.size(), "sounds.map_file_missing": nofile.size(), "sounds.dynamic_calls": dynamic.size(),
		"sounds.unreferenced_files": unref.size()}
	_write("values.sounds.json", JSON.stringify(values, "  "))
	var o := PackedStringArray()
	o.append("### Sound table (items 64, 65)\n")
	o.append("Defined names: %d (Sfx.MAP, NSfx files, MatSound files). Played by a literal call, or a literal handed to a function with fx, sound or play in its name: %d. Only a literal near sound words (not proof): %d. Orphans (defined, never played): **%d**. Played but not defined: **%d**. MAP entries with a missing file: %d. Calls with a name in a variable (cannot be followed): %d.\n" % [rows.size(), direct, indirect.size(), orphan_def.size(), missing.size(), nofile.size(), dynamic.size()])
	o.append("Orphans, defined and never played:\n")
	o.append("| Registry | Name |\n|---|---|")
	for r: Array in orphan_def: o.append("| %s | `%s` |" % [r[0], r[1]])
	if orphan_def.is_empty(): o.append("| (none) | |")
	o.append("\nIndirect only (literal in a sound-related line, call not proven):\n")
	o.append("| Registry | Name | Where |\n|---|---|---|")
	for r: Array in indirect: o.append("| %s | `%s` | %s |" % [r[0], r[1], r[3]])
	if indirect.is_empty(): o.append("| (none) | | |")
	o.append("\nPlayed and not defined:\n")
	o.append("| Registry | Name | Where |\n|---|---|---|")
	for r: Array in missing: o.append("| %s | `%s` | %s |" % [r[0], r[1], r[2]])
	if missing.is_empty(): o.append("| (none) | | |")
	if not nofile.is_empty():
		o.append("\nMAP entries whose file is missing: " + ", ".join(nofile.map(func(x: Array) -> String: return "`%s` (%s)" % [x[0], x[1]])))
	if not unref.is_empty():
		o.append("\nSound files in assets/sounds that no source, data or scene file mentions: " + ", ".join(unref.map(func(x: String) -> String: return "`%s`" % x)))
	o.append("\nDynamic calls (name in a variable; first 12 of %d):\n" % dynamic.size())
	for i in mini(12, dynamic.size()): o.append("- `%s`" % dynamic[i])
	_write("md.sounds.md", "\n".join(o) + "\n")
	print("[gate_sounds] defined %d direct %d indirect %d orphans %d missing %d" % [rows.size(), direct, indirect.size(), orphan_def.size(), missing.size()])
	quit(0)

## The MAP of audio/sfx.gd read as text (loading the autoload's script would drag in the whole game).
func _read_map() -> Dictionary:
	var text := FileAccess.get_file_as_string("res://audio/sfx.gd")
	var a := text.find("const MAP := {"); var b := text.find("const POOL_2D")
	var out := {}
	var re := RegEx.create_from_string("\"([A-Za-z0-9_]+)\":\\s*\\[([^\\]]*)\\]")
	for m in re.search_all(text.substr(a, b - a)):
		var files: Array = []
		for f in re_files(m.get_string(2)): files.append(f)
		out[m.get_string(1)] = files
	return out

func re_files(list: String) -> Array:
	var r: Array = []
	for m in RegEx.create_from_string("\"([^\"]+)\"").search_all(list): r.append(m.get_string(1))
	return r

func _add(dict: Dictionary, name: String, where: String) -> void:
	if not dict.has(name): dict[name] = []
	dict[name].append(where)

## "indirect <file:line>" when the literal of `name` stands in a line about sound (outside the definition), else "orphan".
func _indirect(name: String, def_file: String) -> String:
	var lit := "\"%s\"" % name
	for fe: Array in _files:
		var path: String = fe[0]
		if path.ends_with(def_file) and def_file == "sfx.gd": continue
		var lines: PackedStringArray = fe[1]
		for i in lines.size():
			var ln := lines[i]
			if ln.find(lit) < 0 or ln.strip_edges().begins_with("#"): continue
			var low := ln.to_lower()
			if low.find("sound") >= 0 or low.find("snd") >= 0 or low.find("sfx") >= 0 or low.find("loop") >= 0 or low.find(" play") >= 0 or low.find(".play") >= 0:
				return "indirect %s:%d" % [path, i + 1]
	return "orphan"

func _mentions(token: String) -> bool:
	for fe: Array in _files:
		for ln: String in fe[1]:
			if ln.find(token) >= 0: return true
	return false

func _write(name: String, text: String) -> void:
	var f := FileAccess.open(_out.path_join(name), FileAccess.WRITE)
	if f == null: printerr("cannot write ", _out.path_join(name)); return
	f.store_string(text)

func _scan(abs_root: String, rel: String) -> void:
	var d := DirAccess.open(abs_root.path_join(rel) if rel != "" else abs_root)
	if d == null: return
	for sub in d.get_directories():
		if rel == "" and SKIP_DIRS.has(sub): continue
		if sub.begins_with("."): continue
		_scan(abs_root, rel.path_join(sub) if rel != "" else sub)
	for f in d.get_files():
		if f.get_extension() not in ["gd", "json", "tscn"]: continue
		var rp := rel.path_join(f) if rel != "" else f
		var text := FileAccess.get_file_as_string(abs_root.path_join(rp))
		_files.append([rp, text.split("\n")])
