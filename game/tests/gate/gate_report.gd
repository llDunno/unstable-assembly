extends SceneTree
## POLISH gate: puts the measurements together with the per-item rules and writes the report.
##   ./gd run -s res://tests/gate/gate_report.gd -- --dir=<scratch/gate> --rules=<tools/polish_gate_rules.json>
## Reads <dir>/values.*.json (flat key -> number/bool/string), <dir>/md.*.md (tables, in the order of the names below) and
## <dir>/meta.json; writes <dir>/report.md, <dir>/report.json, <dir>/values.json and prints the score.
const MD_ORDER := ["response", "hitches", "caps", "sounds", "probes", "feel", "feel_ammo"]
const VERDICTS := ["pass", "fail", "needs a person", "partly measured", "not measured"]   ## "partly measured": every condition that exists holds, but the rule says what it does not cover (never counted as a pass)
var _values := {}
var _owner := {}      ## item id -> true/false: what the owner answered on docs/polish/JUDGE_SHEET.md (docs/polish/JUDGE_ANSWERS.json); only a "person" item ever reads it

func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var s := a.trim_prefix("--"); var i := s.find("=")
		args[s.substr(0, i) if i >= 0 else s] = s.substr(i + 1) if i >= 0 else "1"
	var dir := str(args.get("dir", ""))
	var outdir := str(args.get("out", dir))
	var jf := str(args.get("judge", ""))
	if jf != "" and FileAccess.file_exists(jf):
		var jv: Variant = JSON.parse_string(FileAccess.get_file_as_string(jf))
		if jv is Dictionary: _owner = jv
	var sf := str(args.get("sheet", ""))   # no answers file: the owner's ticks in the tally table of the sheet itself count
	if _owner.is_empty() and sf != "" and FileAccess.file_exists(sf): _owner = _read_tally(sf)
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(str(args.get("rules", ""))))
	var meta: Dictionary = {}
	if FileAccess.file_exists(dir.path_join("meta.json")): meta = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("meta.json")))
	var d := DirAccess.open(dir)
	for f in d.get_files():
		if f.begins_with("values.") and f != "values.json" and f.ends_with(".json"):
			var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(f)))
			if v is Dictionary: _flat_into(v, "")   # pl9s_play.sh writes {"surv": {"<mode>": {"<check>": 1}}}: the key of the rule is surv.<mode>.<check>
	# --- verdicts -------------------------------------------------------------------------------------
	var items: Array = []
	var counts := {"pass": 0, "fail": 0, "needs a person": 0, "partly measured": 0, "not measured": 0}
	var sec_counts := {}
	var ids: Array = rules.items.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return int(a) < int(b))
	for id: String in ids:
		var r: Dictionary = rules.items[id]
		var res := _judge(r, id)
		var it := {"id": int(id), "sec": r.sec, "sev": r.sev, "proof": r.proof, "title": r.title, "verdict": res[0], "evidence": res[1]}
		items.append(it)
		counts[res[0]] += 1
		var sc: Dictionary = sec_counts.get_or_add(r.sec, {"pass": 0, "total": 0, "open": 0})
		sc.total += 1
		if res[0] == "pass": sc.pass += 1
		else: sc.open += 1
	var undecided: int = counts["needs a person"] + counts["not measured"] + counts["partly measured"]
	var open_a: Array = items.filter(func(it: Dictionary) -> bool: return it.sev == "A" and it.verdict != "pass")
	var open_a_sure: Array = open_a.filter(func(it: Dictionary) -> bool: return it.verdict == "fail")
	var open_b: Array = items.filter(func(it: Dictionary) -> bool: return it.sev == "B" and it.verdict == "fail")
	# --- report.md -------------------------------------------------------------------------------------
	var o := PackedStringArray()
	o.append("# Polish gate report\n")
	o.append("Run: %s, commit `%s`, mode `%s`, took %s s. Game version of the rules: `tools/polish_gate_rules.json`.\n" % [meta.get("date", "?"), meta.get("commit", "?"), meta.get("mode", "?"), meta.get("seconds", "?")])
	if str(meta.get("kept_from", "")) != "": o.append("**Numbers of parts that this run did not make are kept from the run before: %s.** Their verdicts below are not from this commit's code unless the same.\n" % meta.kept_from)
	o.append("Owner's data folder (never read or written by the gate): **%s**\n" % _real_line(str(meta.get("real_data_folder", ""))))
	o.append("## Score (100 items, one point each)\n")
	o.append("**Sure passes: %d. Range: %d to %d of 100** (%d fail, %d need a person, %d partly measured, %d not measured by any script yet). Items that need a person, are only partly measured or are not measured are never counted as passed; the top of the range assumes every one of them passes.\n" % [counts["pass"], counts["pass"], counts["pass"] + undecided, counts["fail"], counts["needs a person"], counts["partly measured"], counts["not measured"]])
	var prev := _prev_verdicts(str(args.get("prev", "")))
	var first_fails: Array = []   # --retry=<retry.json of the first pass>: the items that failed there are redone once (their parts), see tools/polish_gate.sh
	var rf := str(args.get("retry", ""))
	if rf != "" and FileAccess.file_exists(rf):
		var rv: Variant = JSON.parse_string(FileAccess.get_file_as_string(rf))
		if rv is Dictionary: first_fails = (rv.get("ids", []) as Array).map(func(x: Variant) -> int: return int(x))
	if not prev.is_empty(): o.append(_changes(items, prev, str(args.get("prev", "")), str(meta.get("mode", "")), first_fails))
	_write(outdir.path_join("retry.json"), _retry_json(rules, items, prev))
	o.append("Beta bar: every A item and 70 points. A items not passed: **%d** (%d failed for certain, %d undecided). Release bar: every A and B item and 90 points; B items failed for certain: %d.\n" % [open_a.size(), open_a_sure.size(), open_a.size() - open_a_sure.size(), open_b.size()])
	o.append("| Section | Items | Pass | Not pass |\n|---|---|---|---|")
	var secs: Array = sec_counts.keys(); secs.sort()
	for s: String in secs: o.append("| %s | %d | %d | %d |" % [s, sec_counts[s].total, sec_counts[s].pass, sec_counts[s].open])
	o.append("\n## Open A items\n")
	o.append("| # | Item | Verdict | Evidence |\n|---|---|---|---|")
	for it: Dictionary in open_a: o.append("| %d | %s | %s | %s |" % [it.id, _esc(it.title), it.verdict, _esc(it.evidence)])
	o.append("\n" + _pending(rules))
	o.append("\n" + _budgets())
	var mdfiles: Array = d.get_files()
	mdfiles.sort()
	for name: String in MD_ORDER:
		for f: String in mdfiles:
			if f == "md.%s.md" % name or (f.begins_with("md.%s." % name) and f.ends_with(".md")):
				o.append("\n" + FileAccess.get_file_as_string(dir.path_join(f)))
	o.append("\n## All 100 items\n")
	o.append("| # | Sev | Proof | Item | Verdict | Evidence |\n|---|---|---|---|---|---|")
	for it: Dictionary in items: o.append("| %d | %s | %s | %s | %s | %s |" % [it.id, it.sev, it.proof, _esc(it.title), it.verdict, _esc(it.evidence)])
	_write(outdir.path_join("report.md"), "\n".join(o) + "\n")
	var js := {"meta": meta, "score": {"pass": counts["pass"], "fail": counts["fail"], "needs_person": counts["needs a person"], "partly": counts["partly measured"], "not_measured": counts["not measured"], "min": counts["pass"], "max": counts["pass"] + undecided},
		"open_a": open_a.map(func(it: Dictionary) -> int: return it.id), "items": items, "sections": sec_counts}
	_write(outdir.path_join("report.json"), JSON.stringify(js, " "))
	_write(outdir.path_join("values.json"), JSON.stringify(_values, " "))
	print("[gate] score: %d sure passes, range %d to %d of 100 (%d fail, %d need a person, %d partly measured, %d not measured)" % [counts["pass"], counts["pass"], counts["pass"] + undecided, counts["fail"], counts["needs a person"], counts["partly measured"], counts["not measured"]])
	if not prev.is_empty(): print("[gate] ", _changes_line(items, prev))
	print("[gate] open A items (%d): %s" % [open_a.size(), ", ".join(open_a.map(func(it: Dictionary) -> String: return "%d%s" % [it.id, "" if it.verdict == "fail" else "?"]))])
	print("[gate] ('?' = undecided; the rest failed). report: ", outdir.path_join("report.md"))
	quit(0)

## The tally table at the end of docs/polish/JUDGE_SHEET.md: `| 8 | x | | note |` is a yes for item 8, `| 8 | | x | |` a no; a row with both or neither says nothing.
func _read_tally(path: String) -> Dictionary:
	var out := {}
	var inside := false
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		if line.begins_with("## Your tally"): inside = true; continue
		if not inside or not line.begins_with("|"): continue
		var cells := line.split("|")
		if cells.size() < 5 or not cells[1].strip_edges().is_valid_int(): continue
		var yes := cells[2].strip_edges() != ""; var no := cells[3].strip_edges() != ""
		if yes != no: out[cells[1].strip_edges()] = yes
	return out

## The budgets of plan 5.4 as one table each: press to first reaction (3 frames) and the longest frame of each minute (75 ms).
func _budgets() -> String:
	var o := PackedStringArray()
	o.append("## Budgets (plan 5.4)\n")
	o.append("### Response: frames from the input event to the first change of hand, crosshair or sound (budget 3 frames at 60 per second)\n")
	o.append("| Action | No delay (worst of the trials) | 100 ms pretended delay | Budget | Confirmed by the server, median (none / 100 ms) |\n|---|---|---|---|---|")
	var rows := {}
	for k: String in _values:
		if k.begins_with("response.lag0.") and k.ends_with(".first_max"):
			rows[k.trim_prefix("response.lag0.").trim_suffix(".first_max")] = true
	var names: Array = rows.keys(); names.sort()
	var over0 := 0; var over1 := 0
	for n: String in names:
		var a: Variant = _values.get("response.lag0.%s.first_max" % n)
		var b: Variant = _values.get("response.lag100.%s.first_max" % n)
		var ok0: bool = a != null and a <= 3
		var ok1: bool = b != null and b <= 3
		if not ok0: over0 += 1
		if b != null and not ok1: over1 += 1
		var c0: Variant = _values.get("response.lag0.%s.confirm_med" % n)
		var c1: Variant = _values.get("response.lag100.%s.confirm_med" % n)
		o.append("| %s | %s | %s | %s | %s |" % [n.get_slice(".", 1), _fr(a), _fr(b), ("ok" if ok0 else "over") + (" / ok" if ok1 else (" / over" if b != null else " / -")), "" if c0 == null else "%s / %s" % [_fr(c0), _fr(c1)]])
	o.append("\nActions over budget: %d without delay, %d with 100 ms delay. '-' = no reaction seen in the window. Server-confirmed things (spawn a prop, hit marker, use a chair) cannot beat the round trip; they are listed for the record.\n" % [over0, over1])
	o.append("### Hitches: longest frame of each minute (budget 75 ms, first 10 s ignored)\n")
	o.append("| Run | Minute | Longest frame, ms | Budget |\n|---|---|---|---|")
	var worst_by_minute := {}
	var run_ids := {}
	for k: String in _values:
		if k.begins_with("hitch.r") and k.ends_with(".max_ms") and k.count(".") == 3:
			var run := k.get_slice(".", 1); var mn := k.get_slice(".", 2)
			run_ids[run] = true
			var v: float = _values[k]
			if not worst_by_minute.has(mn): worst_by_minute[mn] = []
			worst_by_minute[mn].append(v)
	var ks: Array = _values.keys(); ks.sort()
	for k: String in ks:
		if k.begins_with("hitch.r") and k.ends_with(".max_ms") and k.count(".") == 3:
			o.append("| %s | %s | %.1f | %s |" % [k.get_slice(".", 1).trim_prefix("r"), k.get_slice(".", 2).trim_prefix("m"), _values[k], "ok" if _values[k] <= 75.0 else "over"])
	for mn: String in worst_by_minute:
		var arr: Array = worst_by_minute[mn]
		if arr.size() > 1: o.append("\nMinute %s over %d runs: %.1f to %.1f ms (spread %.1f ms)." % [mn.trim_prefix("m"), arr.size(), arr.min(), arr.max(), arr.max() - arr.min()])
	for k: String in ks:
		if k.begins_with("hitch.r") and k.ends_with(".avg_fps"):
			o.append("\nRun %s: %.0f frames/s on average (Medium, scripted busy play), 99th percentile frame %.1f ms, frames over 75 ms: %d." % [k.get_slice(".", 1).trim_prefix("r"), _values[k], _values.get(k.replace("avg_fps", "p99_ms"), 0.0), int(_values.get(k.replace("avg_fps", "over75"), 0))])
	return "\n".join(o) + "\n"

func _fr(v: Variant) -> String:
	if v == null: return "n/a"
	return "-" if int(v) >= 999 else str(int(v))

func _esc(t: String) -> String: return t.replace("|", "/").replace("\n", " ")

func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: printerr("cannot write ", path); return
	f.store_string(text)

## [verdict, evidence] of one item.
func _judge(r: Dictionary, id := "") -> Array:
	match str(r.how):
		"person":
			if _owner.has(id) and _owner[id] is bool: return ["pass" if _owner[id] else "fail", "judged by the owner on docs/polish/JUDGE_SHEET.md: " + ("yes" if _owner[id] else "no") + " (" + str(r.get("note", "")) + ")"]
			return ["needs a person", str(r.get("note", "")) + _plan(r) + "; the picture strip and the question are in docs/polish/JUDGE_SHEET.md"]
		"unmeasured": return ["not measured", str(r.get("note", "no script yet")) + _plan(r)]
	var pass_n := 0; var fail_n := 0; var miss_n := 0
	var ev: Array = []
	for c: Array in r.get("conds", []):
		var o := _cond(c)
		if o[0] == 1: pass_n += 1
		elif o[0] == 0: fail_n += 1
		else: miss_n += 1
		ev.append(o[1])
	var any_list: Array = r.get("any", [])
	if not any_list.is_empty():
		var any_pass := false; var any_miss := false
		var evs: Array = []
		for c: Array in any_list:
			var o := _cond(c)
			if o[0] == 1: any_pass = true
			elif o[0] == -1: any_miss = true
			evs.append(o[1])
		ev.append("any of: " + "; ".join(evs))
		if any_pass: pass_n += 1
		elif any_miss: miss_n += 1
		else: fail_n += 1
	var text := "; ".join(ev)
	if r.has("note") and str(r.note) != "": text += " (" + str(r.note) + ")"
	if fail_n > 0:
		# a proxy (a measurement that stands in for one that cannot be made here, like a machine we do not have) never fails an item: below its limit it says so
		if bool(r.get("proxy", false)): return ["partly measured", text + " [PROXY BELOW ITS LIMIT, the target machine decides: " + str(r.get("partial", "")) + "]"]
		return ["fail", text]
	if miss_n > 0 or pass_n == 0: return ["not measured", text + " [missing measurement]"]
	if str(r.get("partial", "")) != "": return ["partly measured", text + " [PARTLY MEASURED: " + str(r.partial) + "]"]
	return ["pass", text]

func _plan(r: Dictionary) -> String:
	return "; plan: " + str(r.plan) if str(r.get("plan", "")) != "" else ""

## [1 holds | 0 fails | -1 missing, text] for one condition [key, op, value].
func _cond(c: Array) -> Array:
	var key := str(c[0]); var op := str(c[1]); var want: Variant = c[2]
	var keys: Array = []
	if key.contains("*") or key.contains("?"):
		for k: String in _values.keys(): if k.match(key): keys.append(k)
		keys.sort()
	elif _values.has(key): keys = [key]
	if keys.is_empty(): return [-1, "%s missing" % key]
	var bad: Array = []; var worst: Variant = null; var worst_key := ""
	for k: String in keys:
		var v: Variant = _values[k]
		if v == null: return [-1, "%s null" % k]
		if not _holds(v, op, want): bad.append(k)
		if worst == null or (op in ["<=", "<"] and v > worst) or (op in [">=", ">"] and v < worst): worst = v; worst_key = k
	var single := keys.size() == 1 and not (key.contains("*") or key.contains("?"))
	var shown: String
	if single: shown = "%s = %s" % [key, _fmt(_values[keys[0]])]
	else: shown = "%d value%s of %s, worst %s = %s" % [keys.size(), "" if keys.size() == 1 else "s", key, worst_key.get_slice(".", worst_key.count(".")) if worst_key.count(".") > 1 else worst_key, _fmt(worst)]
	shown += " (needs %s %s)" % [op, _fmt(want)]
	if not bad.is_empty():
		if not single: shown += "; failing: " + ", ".join(bad.slice(0, 5).map(func(k: String) -> String: return "%s=%s" % [k, _fmt(_values[k])]))
		return [0, shown]
	# a wildcard that found fewer rows than the rule lists (a part that was skipped, a target that never came) is not a pass
	if c.size() > 3 and keys.size() < int(c[3]): return [-1, "only %d of the %d values of %s were measured, the rest are missing" % [keys.size(), int(c[3]), key]]
	return [1, shown]

func _holds(v: Variant, op: String, want: Variant) -> bool:
	match op:
		"<=": return v <= want
		">=": return v >= want
		"<": return v < want
		">": return v > want
		"==": return v == want
		"!=": return v != want
	return false

func _fmt(v: Variant) -> String:
	if v is float:
		return str(int(v)) if is_equal_approx(v, roundf(v)) else (str(snappedf(v, 0.01)) if absf(v) < 1000.0 else str(int(v)))
	return str(v)

## id -> verdict of an earlier report: report.json (items) or the table "All 100 items" of a report.md. Empty when there is none.
func _prev_verdicts(path: String) -> Dictionary:
	var out := {}
	if path == "" or not FileAccess.file_exists(path): return out
	var txt := FileAccess.get_file_as_string(path)
	if path.ends_with(".json"):
		var j: Variant = JSON.parse_string(txt)
		if j is Dictionary and j.has("items"):
			for it: Dictionary in j.items: out[int(it.id)] = str(it.verdict)
		return out
	var inside := false
	for line: String in txt.split("\n"):
		if line.begins_with("## All 100 items"): inside = true; continue
		if not inside or not line.begins_with("| "): continue
		var cells := line.split(" | ")
		if cells.size() >= 6 and cells[0].trim_prefix("| ").is_valid_int(): out[int(cells[0].trim_prefix("| "))] = cells[4]
	return out

## [newly passes, newly fails, no longer measured, newly measured only partly, first measured: passes, first measured: fails]
## "Newly" means a verdict that CHANGED (it was a pass or a fail, or partly measured, before). An item an earlier report could not measure at all and that now
## passes or fails changed nothing in the game: it is listed apart ("first measured") and is never a regression.
func _diff(items: Array, prev: Dictionary) -> Array:
	var up: Array = []; var down: Array = []; var gone: Array = []; var seen: Array = []; var first_up: Array = []; var first_down: Array = []
	for it: Dictionary in items:
		var was: String = prev.get(it.id, "")
		if was == "": continue
		var now: String = it.verdict
		if now == was: continue
		var fresh := was in ["not measured", "needs a person"]
		if now == "pass": (first_up if fresh else up).append(it.id)
		elif now == "fail": (first_down if fresh else down).append(it.id)
		elif was in ["pass", "fail"]: gone.append(it.id)
		elif fresh and now == "partly measured": seen.append(it.id)
	return [up, down, gone, seen, first_up, first_down]

func _ids(a: Array) -> String: return ", ".join(a.map(func(i: int) -> String: return str(i))) if not a.is_empty() else "none"

func _changes_line(items: Array, prev: Dictionary) -> String:
	var d := _diff(items, prev)
	return "against the last report: newly pass %d, newly fail %d, not measured this time %d, first measured %d pass / %d fail" % [d[0].size(), d[1].size(), d[2].size(), d[4].size(), d[5].size()]

func _changes(items: Array, prev: Dictionary, path: String, mode: String, first_fails: Array) -> String:
	var d := _diff(items, prev)
	var o := PackedStringArray()
	var verdict_of := {}
	for it: Dictionary in items: verdict_of[it.id] = it.verdict
	var unstable: Array = first_fails.filter(func(i: int) -> bool: return verdict_of.get(i, "") != "fail")
	var confirmed: Array = first_fails.filter(func(i: int) -> bool: return verdict_of.get(i, "") == "fail")
	o.append("## Changes since the last report (`%s`)\n" % path.get_file())
	o.append("- **Newly passes (%d):** %s (the verdict changed from fail or partly measured)" % [d[0].size(), _ids(d[0])])
	o.append("- **Newly fails (%d):** %s (was a pass or partly measured before%s)" % [d[1].size(), _ids(_minus(d[1], unstable)), "; each of these failed twice: the parts were run again alone" if not first_fails.is_empty() else ""])
	if not first_fails.is_empty(): o.append("- **Unstable (%d):** %s failed in the first pass and did not fail when its part was run again alone: the value moves without a change of the game (a busy PC); not counted as newly failing. Confirmed on the second run: %s" % [unstable.size(), _ids(unstable), _ids(confirmed)])
	o.append("- First measured on this tree, passes (%d): %s; fails (%d): %s (earlier reports had no number for them: not a change of the game)" % [d[4].size(), _ids(d[4]), d[5].size(), _ids(d[5])])
	o.append("- Was a sure pass or fail, not measured this time (%d)%s: %s" % [d[2].size(), " (this lane does not run all parts)" if mode == "quick" else "", _ids(d[2])])
	o.append("- Newly measured by a script, only partly (%d): %s\n" % [d[3].size(), _ids(d[3])])
	return "\n".join(o)

func _minus(a: Array, b: Array) -> Array: return a.filter(func(i: int) -> bool: return not b.has(i))

## retry.json: the items that were a pass before and fail now, and the parts of the gate whose numbers they read (tools/polish_gate.sh runs those once more, alone).
func _retry_json(rules: Dictionary, items: Array, prev: Dictionary) -> String:
	var ids: Array = _diff(items, prev)[1]
	var parts: Array = []
	for id: int in ids:
		var r: Dictionary = rules.items[str(id)]
		for c: Array in (r.get("conds", []) as Array) + (r.get("any", []) as Array):
			var p := _part_of(str(c[0]))
			if p != "" and not parts.has(p): parts.append(p)
	return JSON.stringify({"ids": ids, "parts": parts})

## The part of the gate (a name of --only=) that writes a value key. "" = not rerunnable alone.
func _part_of(key: String) -> String:
	if key.begins_with("response.lag0.reload.reload_real") or key.begins_with("response.lag100.reload.reload_real"): return "reload_real"
	if key.begins_with("response.lag0."): return "resp0"
	if key.begins_with("response.lag100."): return "resp100"
	for pre: String in ["snd.", "sounds."]:
		if key.begins_with(pre): return "sounds"
	if key.begins_with("ui."): return "ui"
	if key.begins_with("denials.") or key.begins_with("steps.") or key.begins_with("world."): return "world"
	return ""

## One line for the owner's data folder: "unchanged" or, if the newest file time moved, that it is NOT shown to be untouched (others may have written there).
func _real_line(note: String) -> String:
	if note.begins_with("unchanged"): return "newest file time not moved during the run (" + note + ")"
	if note == "": return "not checked"
	return "NOT SHOWN UNTOUCHED: " + note

## Rules written for tests that live on other teams' branches (tools/polish_gate_rules.json, "pending"): shown, never counted. A value that
## exists on this tree is judged and listed so the integrator sees at once what the merge brought.
func _pending(rules: Dictionary) -> String:
	var list: Array = rules.get("pending", [])
	var o := PackedStringArray()
	o.append("## Pending rules for tests of other teams (not counted)\n")
	if list.is_empty(): return "\n".join(o) + "none\n"
	o.append("| Team | Item | Test | Rule | Now |\n|---|---|---|---|---|")
	for r: Dictionary in list:
		var c := _cond([r.key, r.op, r.value, int(r.count)] if r.has("count") else [r.key, r.op, r.value])
		var now := "pending: not on this tree" if c[0] == -1 else ("holds: " if c[0] == 1 else "FAILS: ") + str(c[1])
		var item: Variant = r.get("item", "-")
		o.append("| %s | %s | %s | %s | %s |" % [r.team, str(int(item)) if item is float else item, _esc(str(r.get("test", ""))), _esc("%s %s %s" % [r.key, r.op, _fmt(r.value)]), _esc(now)])
	return "\n".join(o) + "\n"

## Merges a values file into _values; a nested dictionary becomes dotted keys (a flat file is taken as it is).
func _flat_into(v: Dictionary, prefix: String) -> void:
	for k: String in v.keys():
		if v[k] is Dictionary: _flat_into(v[k], prefix + k + ".")
		else: _values[prefix + k] = v[k]
