extends Node
## Block editing, table and hints (docs/plans/BLOCK_CODING.md section 12: tests 4, 5, 8, 9 and the editor parts of step 3 to 5).
## Run: ./gd run -- --no-ui --no-save --test=res://tests/f_blocks_edit.gd     (no network, nothing opens)
var _pass := 0
var _fail := 0
var _sources: Dictionary = {}

func _ok(name: String, cond: bool, extra := "") -> void:
	if cond: _pass += 1
	else:
		_fail += 1; print("FAIL: ", name, " ", extra)

func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func(): print("[f_blocks_edit] TIMEOUT"); get_tree().quit(2))
	await get_tree().process_frame
	_collect()
	_edit_basics()
	print("moves"); _moves()
	_crlf()
	print("untouched"); _untouched()
	print("hard"); _hard_edits()
	print("fields"); _fields()
	print("table"); _table()
	print("hints"); _hints()
	print("editor"); await _editor()
	print("build"); await _build_door()
	print("drafts"); await _drafts()
	print("fit"); await _fit()
	print("[f_blocks_edit] %d passed, %d failed" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _collect() -> void:
	for k in LogicExamples.EXAMPLES: _sources[k] = String(LogicExamples.EXAMPLES[k]).replace("\r\n", "\n")
	_sources["Template"] = LogicExamples.TEMPLATE.replace("\r\n", "\n")
	var consts: Dictionary = load("res://lessons/lesson_chip.gd").get_script_constant_map()
	for k in ["CODE_COUNT", "CODE_STEP", "CODE_ALARM"]:
		if consts.has(k): _sources["Lesson 3 " + k] = String(consts[k]).replace("\r\n", "\n")

# --- helpers ---
func _noblank(t: String) -> String:
	var keep: PackedStringArray = []
	for l in t.split("\n"): if l.strip_edges() != "": keep.append(l)
	return "\n".join(keep)

func _d(a: String, b: String) -> String:
	var n := mini(a.length(), b.length())
	var i := 0
	while i < n and a.unicode_at(i) == b.unicode_at(i): i += 1
	return "differs at %d: [%s] vs [%s]" % [i, a.substr(maxi(i - 20, 0), 50).c_escape(), b.substr(maxi(i - 20, 0), 50).c_escape()]

func _rows(text: String) -> BlockRows:
	return BlockRows.build(text)

## First row (in text order) whose first item is `word`, optionally the n-th.
func _find(m: BlockRows, word: String, nth := 0) -> int:
	var n := 0
	for i in m.rows.size():
		var r: Dictionary = m.rows[i]
		if (r.type == "block" or r.type == "sub" or r.type == "comment" or r.type == "ports") and not r.items.is_empty() and r.items[0].s == word:
			if n == nth: return i
			n += 1
	return -1

func _slot(m: BlockRows, i: int) -> Dictionary:
	return BlockEdit.slot_of(m.rows[i])

func _edit_basics() -> void:
	var door: String = _sources["Door controller"]
	var m := _rows(door)
	# delete a block, put it back at the same place: the text is the same again
	var i_close := _find(m, "START TIMER")
	_ok("found START TIMER", i_close > 0)
	var clip := BlockEdit.clip_from(m.outline, _slot(m, i_close))
	var d := BlockEdit.delete_block(m.outline, _slot(m, i_close))
	_ok("delete ok", d.ok and d.changed and d.text.length() < door.length(), d.error)
	_ok("delete: the line is gone", not d.text.contains("timer(\"close\", OPEN_TIME"))
	var m2 := _rows(d.text)
	var elseif := _find(m2, "ELSE IF")
	var empty_row := -1
	for i in m2.rows.size(): if m2.rows[i].type == "empty": empty_row = i
	_ok("the emptied body shows as empty", empty_row >= 0)
	var slot := {"list": m2.rows[empty_row].into_body.nodes, "idx": 0, "body": m2.rows[empty_row].into_body, "owner": m2.rows[empty_row].into_owner}
	var back := BlockEdit.insert_clip(m2.outline, slot, clip)
	_ok("insert back ok", back.ok, back.error)
	_ok("delete and put back: same text", back.text == door, _d(back.text, door))
	# duplicate then delete the copy
	var dup := BlockEdit.duplicate_block(m.outline, _slot(m, i_close))
	_ok("duplicate ok", dup.ok and dup.text.length() > door.length(), dup.error)
	var m3 := _rows(dup.text)
	var i2 := _find(m3, "START TIMER", 1)
	var del2 := BlockEdit.delete_block(m3.outline, _slot(m3, i2))
	_ok("duplicate then delete: same text", del2.ok and del2.text == door, del2.error)

func _moves() -> void:
	var door: String = _sources["Door controller"]
	var m := _rows(door)
	var a := _find(m, "SET OUTPUT")
	var b := _find(m, "STOP TIMER")
	var mv := BlockEdit.move_block(m.outline, _slot(m, a), BlockEdit.after_slot(m.rows[b]))
	_ok("move ok", mv.ok and mv.changed, mv.error)
	_ok("move: order swapped", mv.text.find("timer_stop") < mv.text.find("outputs.Open = 1"), mv.text)
	_ok("move: same number of lines", mv.text.count("\n") == door.count("\n"))
	var m2 := _rows(mv.text)
	var a2 := _find(m2, "SET OUTPUT")
	var b2 := _find(m2, "STOP TIMER")
	var back := BlockEdit.move_block(m2.outline, _slot(m2, a2), _slot(m2, b2))   # before the stop timer block
	_ok("move and move back: same text", back.ok and back.text == door, back.error + _d(back.text, door))
	# a block cannot go into itself, and moving it where it is changes nothing
	var iff := _find(m, "IF")
	var inner := _find(m, "SET OUTPUT")
	var into_self := BlockEdit.move_block(m.outline, _slot(m, iff), BlockEdit.into_slot(m.rows[iff].into_body, m.rows[iff].into_owner))
	_ok("move into itself refused", not into_self.ok, str(into_self))
	var noop := BlockEdit.move_block(m.outline, _slot(m, a), _slot(m, a))
	_ok("move onto itself is no change", noop.ok and not noop.changed)
	# out of one body into another, with the indent following
	var oth := _find(m, "STOP TIMER")
	var fn2 := _find(m, "WHEN TIMER FIRES")
	var j := BlockEdit.move_block(m.outline, _slot(m, oth), BlockEdit.into_slot(m.rows[fn2].into_body, m.rows[fn2].into_owner))
	_ok("move into another function", j.ok, j.error)
	_ok("indent follows the new place", j.text.contains("function on_timer(name)\n  timer_stop(\"close\")\n  if name"), j.text.substr(j.text.find("function on_timer"), 120).c_escape())
	_ok("moved text still reads with no unreadable part", _rows(j.text).count_type("lua") == 0)
	# every example: move each block down by one and up again; text is the same at the end
	for k in _sources:
		var src: String = _sources[k]
		var mm := _rows(src)
		var done := 0
		for i in mm.rows.size():
			var r: Dictionary = mm.rows[i]
			if r.type != "block" or r.idx + 1 >= r.list.size(): continue
			var nxt: Dictionary = r.list[r.idx + 1]
			if nxt.kind == "comment": continue
			if r.node.kind == "return" or r.node.kind == "break": continue
			if mm.rows.size() > 0 and r.list[r.idx + 1].kind in ["return", "break"]: continue
			var down := BlockEdit.move_block(mm.outline, BlockEdit.slot_of(r), {"list": r.list, "idx": r.idx + 2, "body": r.body, "owner": r.owner})
			if not down.ok:
				_ok("move down %s line %d" % [k, r.line], false, down.error)
				continue
			if not down.changed: continue
			var m3 := _rows(down.text)
			# find the moved block again: the block that was after it is now before it
			var up_ok := false
			for i3 in m3.rows.size():
				var r3: Dictionary = m3.rows[i3]
				if r3.type == "block" and r3.list.size() == r.list.size() and r3.idx == r.idx + 1 and r3.node.kind == r.node.kind and r3.line > r.line:
					var up := BlockEdit.move_block(m3.outline, BlockEdit.slot_of(r3), {"list": r3.list, "idx": BlockEdit.unit_idx(r3.list, r3.idx) - 1, "body": r3.body, "owner": r3.owner})
					up_ok = up.ok and _noblank(up.text) == _noblank(src)
					if not up_ok:
						_ok("move down and up %s line %d" % [k, r.line], false, up.error + _d(_noblank(up.text), _noblank(src)))
					break
			done += 1
			if done >= 6: break
		_ok("moves tried in " + k, true)

func _untouched() -> void:
	var door: String = _sources["Door controller"]
	var m := _rows(door)
	var i := _find(m, "SET OUTPUT")
	var it: Dictionary = m.rows[i].items[3]
	var r := BlockEdit.set_field(m.outline, it.kind, it.rng, "0")
	_ok("field edit ok", r.ok and r.changed, r.error)
	var a := door.split("\n")
	var b: PackedStringArray = r.text.split("\n")
	var diff := 0
	for k in a.size(): if a[k] != b[k]: diff += 1
	_ok("one field edit changes one line", a.size() == b.size() and diff == 1, str(diff))
	# a wrongly indented end and odd comments stay as they are
	var odd := "--@inputs A\n--@outputs Out\nfunction on_input(n, v)\n  outputs.Out = 1 -- keep\n      end\n-- tail\n"
	var mo := _rows(odd)
	var io := _find(mo, "SET OUTPUT")
	var ito: Dictionary = mo.rows[io].items[3]
	var ro := BlockEdit.set_field(mo.outline, ito.kind, ito.rng, "2")
	_ok("odd text: edit ok", ro.ok, ro.error)
	_ok("odd text: only the field changed", ro.text == odd.replace("outputs.Out = 1 --", "outputs.Out = 2 --"), ro.text)
	# the name of an output, a for variable, a comment
	var ni: Dictionary = mo.rows[io].items[1]
	var rn := BlockEdit.set_field(mo.outline, ni.kind, ni.rng, "Other")
	_ok("rename output field", rn.ok and rn.text.contains("outputs.Other = 1"), rn.error)
	var ic := _find(_rows("-- hello there\nx = 1\n"), "x")
	var mc := _rows("-- hello there\nx = 1\n")
	var cit: Dictionary = mc.rows[0].items[0]
	var rc := BlockEdit.set_field(mc.outline, cit.kind, cit.rng, "changed")
	_ok("comment edit", rc.ok and rc.text == "-- changed\nx = 1\n", rc.text)

func _hard_edits() -> void:
	var one := "local a = 0\nif a == 0 then a = 1 end\n"
	var m := _rows(one)
	var child := -1
	for i in m.rows.size(): if m.rows[i].type == "block" and m.rows[i].node.kind == "set": child = i
	var pr := BlockEdit.clip_of_text("print(\"x\")")
	var before := BlockEdit.insert_clip(m.outline, _slot(m, child), pr)
	_ok("insert before in a one-line if", before.ok and before.text == "local a = 0\nif a == 0 then\n  print(\"x\")\n  a = 1 end\n", before.text)
	var after := BlockEdit.insert_clip(m.outline, BlockEdit.after_slot(m.rows[child]), pr)
	_ok("insert after in a one-line if", after.ok and BlockEdit.parses(after.text) and after.text.contains("a = 1\n  print(\"x\")\n"), after.text)
	var m2 := _rows("if true then end\n")
	var ifrow := _find(m2, "IF")
	var into := BlockEdit.insert_clip(m2.outline, BlockEdit.into_slot(m2.rows[ifrow].into_body, m2.rows[ifrow].into_owner), pr)
	_ok("insert into an empty one-line if", into.ok and into.text == "if true then\n  print(\"x\")\nend\n", into.text)
	var m3 := _rows("a = 1 -- note\nb = 2\n")
	var ra := _find(m3, "SET")
	var cm := BlockEdit.insert_clip(m3.outline, BlockEdit.after_slot(m3.rows[ra]), pr)
	_ok("insert after a line that ends in a comment", cm.ok and cm.text == "a = 1 -- note\nprint(\"x\")\nb = 2\n", cm.text)
	var m4 := _rows("function f()\n  return 1\nend\n")
	var ret := _find(m4, "RETURN")
	var aft := BlockEdit.insert_clip(m4.outline, BlockEdit.after_slot(m4.rows[ret]), pr)
	_ok("nothing after return", not aft.ok and aft.error.contains("return"), str(aft))
	var m5 := _rows("local f = print\nlocal y = 1\n")
	var par := BlockEdit.clip_of_text("(f or print)(\"x\")")
	var pp := BlockEdit.insert_clip(m5.outline, {"list": m5.outline.nodes, "idx": 1, "body": null, "owner": null}, par)
	_ok("a line that starts with ( gets a ;", pp.ok and pp.text.contains(";(f or print)") and BlockEdit.parses(pp.text), pp.text + pp.error)
	# moving a statement in front of one that starts with ( would turn it into a call of the line above: refused or still readable
	var m6 := _rows("local f = print\n;(f or print)(\"x\")\nlocal y = 1\n")
	var y := _find(m6, "LOCAL", 1)
	var mv := BlockEdit.move_block(m6.outline, _slot(m6, y), {"list": m6.outline.nodes, "idx": 1, "body": null, "owner": null})
	_ok("a block moved before a ( line: refused or readable", not mv.ok or BlockEdit.parses(mv.text), str(mv))
	# deleting the last block of a body leaves an empty body, the first of a file leaves the rest
	var m7 := _rows("a = 1\nb = 2")
	var d := BlockEdit.delete_block(m7.outline, _slot(m7, _find(m7, "SET", 1)))
	_ok("delete the last line without a line break", d.ok and d.text == "a = 1", d.text)
	var d2 := BlockEdit.delete_block(m7.outline, _slot(m7, _find(m7, "SET")))
	_ok("delete the first line", d2.ok and d2.text == "b = 2", d2.text)
	# delete takes its comment with it
	var m8 := _rows("-- why\na = 1\nb = 2\n")
	var d3 := BlockEdit.delete_block(m8.outline, _slot(m8, _find(m8, "SET")))
	_ok("delete takes the comment above", d3.ok and d3.text == "b = 2\n", d3.text)
	# a long string inside a moved block keeps its inner spaces
	var m9 := _rows("function f()\n  local s = [[a\n    b]]\n  print(s)\nend\nlocal z = 1\n")
	var ls := _find(m9, "LOCAL")
	var mv9 := BlockEdit.move_block(m9.outline, _slot(m9, ls), {"list": m9.outline.nodes, "idx": 2, "body": null, "owner": null})
	_ok("long string keeps its text when moved out", mv9.ok and mv9.text.contains("local s = [[a\n    b]]"), mv9.text + mv9.error)

func _fields() -> void:
	for bad in ["1, 2", "1;", "", "x -- note", "a) + (b", "(1", "1 +", "f(", "a b"]:
		_ok("expr field refused: '%s'" % bad, BlockEdit.check_field("expr", bad) != "", bad)
	for good in ["a and b", "(a)", "\"x -- not a comment\"", "f(1, 2)", "inputs.A ~= 0", "{1, 2, 3}", "-x", "not a"]:
		_ok("expr field ok: '%s'" % good, BlockEdit.check_field("expr", good) == "", BlockEdit.check_field("expr", good))
	_ok("list field takes two values", BlockEdit.check_field("list", "1, 2") == "")
	_ok("list field refuses a ;", BlockEdit.check_field("list", "1;") != "")
	_ok("name field refuses a word of the language", BlockEdit.check_field("name", "end") != "")
	_ok("name field refuses a digit first", BlockEdit.check_field("name", "1a") != "")
	_ok("params may be empty", BlockEdit.check_field("params", "") == "")
	_ok("params with ...", BlockEdit.check_field("params", "a, ...") == "")
	_ok("port name refuses non ascii", BlockEdit.check_port("Größe") != "")
	_ok("port type list", BlockEdit.check_port("A:string") == "" and BlockEdit.check_port("A:foo") != "")
	_ok("port word of the language", BlockEdit.check_port("then") != "")
	_ok("targets", BlockEdit.check_field("targets", "a.b, c") == "" and BlockEdit.check_field("targets", "1") != "")
	# a refused field leaves the text alone
	var m := _rows("if a then\n  x = 1\nend\n")
	var it: Dictionary = m.rows[0].items[1]
	var r := BlockEdit.set_field(m.outline, it.kind, it.rng, "a then b")
	_ok("a field that would reshape the program is refused", not r.ok, str(r))

func _table() -> void:
	var seen := {}
	for d in BlockDefs.all():
		_ok("unique id " + d.id, not seen.has(d.id))
		seen[d.id] = true
		if d.get("branch", "") != "": continue
		_ok("template parses: " + d.id, BlockEdit.parses(d.tmpl), d.tmpl)
		var empty := _rows("")
		var r := BlockEdit.insert_clip(empty.outline, {"list": empty.outline.nodes, "idx": 0, "body": null, "owner": null}, BlockEdit.clip_of_text(d.tmpl))
		_ok("inserts into an empty program: " + d.id, r.ok, r.error)
		if not r.ok: continue
		var mm := _rows(r.text)
		_ok("no lua text after inserting " + d.id, mm.count_type("lua") == 0, r.text)
		var first: Dictionary = mm.rows[0]
		var word := ""
		if first.type == "comment": word = "COMMENT"
		elif not first.items.is_empty(): word = first.items[0].s
		_ok("%s shows as %s" % [d.id, d.word], word == d.word, "got " + word)
		_ok("selected position of " + d.id, r.sel == 0, str(r.sel))
	_ok("search finds timers", BlockDefs.search("ti").any(func(x): return x.id == "tm_start"))
	_ok("search finds by Lua name", BlockDefs.search("timer_stop").any(func(x): return x.id == "tm_stop"))
	_ok("search finds by an extra word", BlockDefs.search("button").any(func(x): return x.id == "ev_input"))
	_ok("search with nothing typed lists all", BlockDefs.search("").size() == BlockDefs.all().size())
	_ok("search finds nothing for nonsense", BlockDefs.search("qqqzzz").is_empty())
	# every function a template names exists
	var vm := BLVm.new()
	LogicGameApi.attach(null, null, vm)
	var api_src := FileAccess.get_file_as_string("res://logic/logic_api.gd")
	var bad: Array = []
	for d in BlockDefs.all():
		for nm in BlockDefs.called_names(d.tmpl):
			var parts: PackedStringArray = nm.split(".")
			var ok := false
			if parts[0] == "game":
				var g: Variant = vm.globals.get("game")
				ok = g != null and g.hash.has(parts[1])
			elif nm in ["timer", "timer_stop"]: ok = api_src.contains("gl[\"%s\"]" % nm)
			elif nm == "blocks.set" or nm == "blocks.get": ok = api_src.contains("b.hash[\"%s\"]" % parts[1])
			elif parts.size() == 1: ok = vm.globals.has(nm)
			else:
				var t: Variant = vm.globals.get(parts[0])
				ok = t != null and t is BLTable and t.hash.has(parts[1])
			if not ok: bad.append(d.id + ":" + nm)
	_ok("every function a template names exists", bad.is_empty(), str(bad))
	vm.dispose()

func _has_hint(text: String, id: String, ctx := {}) -> bool:
	for h in BlockHints.compute(_rows(text), ctx): if h.id == id: return true
	return false

func _hints() -> void:
	_ok("hint twice", _has_hint("function on_input() end\nfunction on_input() end\n", "twice"))
	_ok("hint bare input", _has_hint("--@inputs Button\nfunction on_input()\n  if inputs.Button then print(1) end\nend\n", "bare_input"))
	_ok("no bare input hint with ~= 0", not _has_hint("--@inputs Button\nfunction on_input()\n  if inputs.Button ~= 0 then print(1) end\nend\n", "bare_input"))
	_ok("hint unknown name", _has_hint("function on_input()\n  print(undefined_thing)\nend\n", "unknown_name"))
	_ok("no hint for a global that is set", not _has_hint("x = 1\nprint(x)\n", "unknown_name"))
	_ok("no hint for a defined function", not _has_hint("function foo() end\nfoo()\n", "unknown_name"))
	_ok("hint timer without handler", _has_hint("timer(\"a\", 1, false)\n", "timer_no_handler"))
	_ok("no hint for a timer with its own function", not _has_hint("timer(\"a\", 1, false, function() print(1) end)\n", "timer_no_handler"))
	_ok("hint handler without timer", _has_hint("function on_timer(n) print(n) end\n", "handler_no_timer"))
	_ok("hint undeclared output", _has_hint("function on_tick() outputs.Zed = 1 end\n", "undeclared_output"))
	_ok("hint unused input", _has_hint("--@inputs X\nprint(1)\n", "unused_port"))
	_ok("hint unused output", _has_hint("--@outputs Y\nprint(1)\n", "unused_port"))
	_ok("no unused hint when the name is used in a string", not _has_hint("--@outputs Y\nlocal n = \"Y\"\nprint(n)\n", "unused_port"))
	_ok("no unused hint with outputs[...]", not _has_hint("--@outputs Y\nlocal n = \"a\"\noutputs[n] = 1\n", "unused_port"))
	_ok("hint while true", _has_hint("while true do\n  print(1)\nend\n", "while_true"))
	_ok("no hint for while true with a break", not _has_hint("while true do\n  break\nend\n", "while_true"))
	_ok("hint a wire would do", _has_hint("--@inputs A\n--@outputs B\nfunction on_input(name, value)\n  outputs.B = value\nend\n", "wire_would_do"))
	_ok("hint wired port gone", _has_hint("--@outputs A\nprint(1)\n", "wired_port", {"wired_out": ["Gone"]}))
	_ok("no hint when the wired port is declared", not _has_hint("--@outputs A\nprint(1)\n", "wired_port", {"wired_out": ["A"]}))
	for k in _sources:
		var hs := BlockHints.compute(_rows(_sources[k]))
		_ok("no hint on the example " + k, hs.is_empty(), str(hs))
	var hl := BlockHints.compute(_rows("function on_input() end\nfunction on_input() end\n"))
	_ok("hint text is plain and short", hl.size() > 0 and hl[0].text.length() < 200 and hl[0].line == 1)

func _crlf() -> void:
	var door: String = String(_sources["Door controller"]).replace("\n", "\r\n")
	var m := _rows(door)
	var a := _find(m, "SET OUTPUT")
	var b := _find(m, "STOP TIMER")
	var mv := BlockEdit.move_block(m.outline, _slot(m, a), BlockEdit.after_slot(m.rows[b]))
	_ok("crlf: move keeps CR LF everywhere", mv.ok and mv.text.count("\r\n") == mv.text.count("\n"), str(mv.text.count("\r\n")) + "/" + str(mv.text.count("\n")))
	var d := BlockEdit.delete_block(m.outline, _slot(m, a))
	_ok("crlf: delete keeps CR LF everywhere", d.ok and d.text.count("\r\n") == d.text.count("\n"))
	var dup := BlockEdit.duplicate_block(m.outline, _slot(m, a))
	_ok("crlf: duplicate keeps CR LF everywhere", dup.ok and dup.text.count("\r\n") == dup.text.count("\n"))

# --- the real editor ---
func _new_editor(text: String, pid := 7) -> CodeEditor:
	var ed := CodeEditor.new()
	add_child(ed)
	ed.setup(null)
	ed.pid = pid
	ed.can_edit = true
	ed.visible = true
	ed.view.editable = true
	ed.code.editable = true
	ed.code.text = text
	ed._accepted_text = text
	ed._prev_lines = text.split("\n")
	ed.code.clear_undo_history()
	ed._first_code = false
	ed._set_view(CodeEditor.VIEW_BLOCKS, false)
	return ed

func _row_of(ed: CodeEditor, word: String, nth := 0) -> int:
	return _find(ed.model, word, nth)

func _editor() -> void:
	var old_view := int(Config.setting("code_view", 2))
	var door: String = _sources["Door controller"]
	var ed := _new_editor(door)
	_ok("editor: blocks shown", ed.view.visible and ed.model != null and ed.model.count_type("lua") == 0)
	# 1 change a field
	var r := _row_of(ed, "SET OUTPUT")
	var err := ed._act("field", [r, 3], "0")
	_ok("editor: field edit", err == "" and ed.code.text.contains("outputs.Open = 0\n    timer_stop"), err)
	_ok("editor: the model was read again", ed.model.source_text() == ed.code.text)
	_ok("editor: dirty after a change", ed.dirty())
	# 2 move, 3 delete, 4 duplicate, 5 palette insert, all one undo step each
	var steps: Array = [door, ed.code.text]
	r = _row_of(ed, "SET OUTPUT")
	err = ed._act("move", r, 1)
	_ok("editor: move down", err == "" and ed.code.text.find("timer_stop") < ed.code.text.find("outputs.Open = 0"), err)
	steps.append(ed.code.text)
	err = ed._act("delete", _row_of(ed, "START TIMER"))
	_ok("editor: delete", err == "" and not ed.code.text.contains("timer(\"close\", OPEN_TIME"), err)
	steps.append(ed.code.text)
	err = ed._act("duplicate", _row_of(ed, "PRINT") if _row_of(ed, "PRINT") >= 0 else _row_of(ed, "STOP TIMER"))
	_ok("editor: duplicate", err == "" and ed.code.text.count("timer_stop") == 2, err)
	steps.append(ed.code.text)
	ed.view.select_row(_row_of(ed, "STOP TIMER"))
	ed._on_palette_chosen("print")
	_ok("editor: palette inserts after the selected block", ed.code.text.contains("timer_stop(\"close\")\n    print(\"hello\")"), ed.code.text)
	_ok("editor: the new block is selected", ed.model.rows[ed.view.selected_row].items[0].s == "PRINT", str(ed.view.selected_row))
	steps.append(ed.code.text)
	_ok("editor: still no unreadable block", ed.model.count_type("lua") == 0)
	# undo all of it, step by step, then redo all
	for k in range(steps.size() - 2, -1, -1):
		err = ed._act("undo", null, null)
		_ok("editor: undo step %d" % k, err == "" and ed.code.text == steps[k], _d(ed.code.text, steps[k]))
	_ok("editor: not dirty again after undoing everything", not ed.dirty())
	for k in range(1, steps.size()):
		err = ed._act("redo", null, null)
		_ok("editor: redo step %d" % k, err == "" and ed.code.text == steps[k], _d(ed.code.text, steps[k]))
	_ok("editor: the result still compiles", BLVm.new().load_source(ed.code.text) == "")
	for i in steps.size() - 1: ed._act("undo", null, null)
	# a refused field changes nothing and says why
	r = _row_of(ed, "SET OUTPUT")
	err = ed._act("field", [r, 3], "a) + (b")
	_ok("editor: refused field", err != "" and ed.code.text == door, err)
	# the view: type in a field, refuse a bad one, Enter commits, Esc cancels
	ed.view.begin_edit(r, 3)
	_ok("view: field editor opens", ed.view.is_editing())
	ed.view._ed.text = "2"
	ed.view._finish_edit(true)
	_ok("view: commit changes the text", ed.code.text.contains("outputs.Open = 2") and not ed.view.is_editing())
	ed._act("undo", null, null)
	ed.view.begin_edit(r, 3)
	ed.view._ed.text = "1 +"
	var okk: bool = ed.view._finish_edit(true)
	_ok("view: a bad field stays open with a message", not okk and ed.view.is_editing() and ed.view._note_err != "" and ed.code.text == door)
	ed.view._cancel_edit()
	_ok("view: cancel leaves the text", ed.code.text == door)
	var ev := InputEventKey.new(); ev.pressed = true; ev.keycode = KEY_ESCAPE
	ed.view.begin_edit(r, 3)
	ed.view._on_ed_input(ev)
	_ok("view: Esc cancels the edit and not the editor", not ed.view.is_editing() and ed.visible)
	# the Delete key and Ctrl+Z through the view
	ed.view.select_row(_row_of(ed, "STOP TIMER"))
	var dk := InputEventKey.new(); dk.pressed = true; dk.keycode = KEY_DELETE
	ed.view._key(dk)
	_ok("view: Delete key removes the selected block", not ed.code.text.contains("timer_stop"))
	var zk := InputEventKey.new(); zk.pressed = true; zk.keycode = KEY_Z; zk.ctrl_pressed = true
	ed.view._key(zk)
	_ok("view: Ctrl+Z brings it back", ed.code.text == door, _d(ed.code.text, door))
	# a drop on the ELSE IF row puts the block inside it
	var src_row := _row_of(ed, "STOP TIMER")
	var dst_row := _row_of(ed, "ELSE IF")
	err = ed._act("drop", src_row, [dst_row, 0])
	_ok("editor: drop into an else branch", err == "" and ed.code.text.contains("then\n    timer_stop(\"close\")\n    timer(\"close\""), ed.code.text.substr(ed.code.text.find("elseif") - 20, 120))
	ed._act("undo", null, null)
	# ports with the plus and minus
	var pr := _row_of(ed, "PORTS IN")
	err = ed._act("ports_add", pr, null)
	_ok("editor: ports plus adds a name", err == "" and ed.code.text.begins_with("--@inputs Button Keypad In1"), ed.code.text.left(40))
	err = ed._act("ports_remove", _row_of(ed, "PORTS IN"), null)
	_ok("editor: ports minus takes the last one away", err == "" and ed.code.text == door, _d(ed.code.text, door))
	err = ed._act("field", [pr, 1], "Keypad")
	_ok("editor: a port name used twice is refused", err.contains("already"), err)
	err = ed._act("field", [pr, 1], "Größe")
	_ok("editor: a non ascii port name is refused", err != "", err)
	# else and else if on the selected if
	var m := _rows("if a then\n  x = 1\nend\n")
	ed.code.text = "local a = 1\nif a then\n  print(1)\nend\n"
	ed._reread()
	ed.view.select_row(_row_of(ed, "IF"))
	ed._on_palette_chosen("else")
	_ok("editor: else is added to the if", ed.code.text == "local a = 1\nif a then\n  print(1)\nelse\nend\n", ed.code.text)
	ed._on_palette_chosen("else_if")
	_ok("editor: no else if after an else", ed.code.text.count("else") == 1)
	# an event is made once
	ed.code.text = ""
	ed._reread()
	ed._on_palette_chosen("ev_input")
	var once1 := ed.code.text
	ed._on_palette_chosen("ev_input")
	_ok("editor: a second when-input block is not made", ed.code.text == once1 and ed.code.text.count("on_input") == 1, ed.code.text)
	# events go to the top level even when a block inside is selected
	ed.view.select_row(_row_of(ed, "WHEN INPUT CHANGES"))
	ed._on_palette_chosen("ev_timer")
	_ok("editor: an event goes to the top level", ed.code.text.contains("end\nfunction on_timer(name)") or ed.code.text.contains("end\nfunction on_timer"), ed.code.text)
	# read only
	ed.can_edit = false
	_ok("editor: read-only refuses edits", ed._act("delete", 0, null) != "")
	ed.can_edit = true
	# the old typing rules still hold: an end typed at the wrong indent is pulled back, undo never re-indents
	ed._set_view(CodeEditor.VIEW_TEXT, false)
	ed.code.text = "function f()\n  x = 1\n"
	ed._prev_lines = ed.code.text.split("\n")
	ed.code.set_caret_line(2); ed.code.set_caret_column(0)
	ed.code.insert_text_at_caret("      end")
	ed._on_text_changed()
	_ok("typing: end is pulled back", ed.code.get_line(2) == "end", ed.code.get_line(2))
	var odd := "--@inputs A\nfunction on_input(n, v)\n  print(1)\n      end\n"
	ed.code.text = odd
	ed._prev_lines = odd.split("\n")
	ed.code.clear_undo_history()
	ed._set_view(CodeEditor.VIEW_BLOCKS, false)
	ed.view.begin_edit(_row_of(ed, "PRINT"), 1)
	ed.view._ed.text = "2"
	ed.view._finish_edit(true)
	ed._on_text_changed()
	_ok("editing a field leaves a wrongly indented end alone", ed.code.text == odd.replace("print(1)", "print(2)"), ed.code.text)
	ed._act("undo", null, null)
	ed.code.set_caret_line(3); ed.code.set_caret_column(ed.code.get_line(3).length())
	ed._on_text_changed()
	_ok("undo leaves a wrongly indented end alone", ed.code.text == odd, ed.code.text)
	remove_child(ed); ed.free()
	Config.set_setting("code_view", old_view)

## The door controller, built from an empty chip with the block list and the fields only.
func _build_door() -> void:
	var ed := _new_editor("")
	ed._on_palette_chosen("ports_in")
	ed._on_palette_chosen("ports_out")
	_ok("build: ports lines are at the top", ed.code.text.begins_with("--@inputs A B\n--@outputs Out"), ed.code.text)
	var pi := _row_of(ed, "PORTS IN")
	_ok("build: rename ports", ed._act("field", [pi, 1], "Button") == "" and ed._act("field", [_row_of(ed, "PORTS IN"), 2], "Keypad") == "" and ed._act("field", [_row_of(ed, "PORTS OUT"), 1], "Open") == "")
	ed.view.select_row(_row_of(ed, "PORTS OUT"))
	ed._on_palette_chosen("ev_input")
	ed._on_palette_chosen("if_else")   # selected: the new event, so it goes inside
	_ok("build: if is inside the event, and tests the value of the event (no made-up input name)", ed.code.text.contains("function on_input(name, value)\n  if value ~= 0 then\n  else\n  end\nend"), ed.code.text)
	var rif := _row_of(ed, "IF")
	_ok("build: condition", ed._act("field", [rif, 1], "value ~= 0") == "")
	# first branch: output on, stop the timer
	ed.view.select_row(_row_of(ed, "IF"))
	ed._on_palette_chosen("set_out")
	_ok("build: set output inside the if", ed.code.text.contains("then\n    outputs.Out = 1\n  else"), ed.code.text)
	ed._act("field", [_row_of(ed, "SET OUTPUT"), 1], "Open")
	ed._on_palette_chosen("tm_stop")
	ed._act("field", [_row_of(ed, "STOP TIMER"), 1], "\"close\"")
	# the else branch: start the timer
	var rel := _row_of(ed, "ELSE")
	ed.view.select_row(rel)
	ed._on_palette_chosen("tm_start")
	var rt := _row_of(ed, "START TIMER")
	ed._act("field", [rt, 1], "\"close\"")
	ed._act("field", [_row_of(ed, "START TIMER"), 3], "3")
	# the timer event
	ed.view.select_row(_row_of(ed, "ELSE"))
	ed._on_palette_chosen("ev_timer")
	ed._on_palette_chosen("set_out")
	ed._act("field", [_row_of(ed, "SET OUTPUT", 1), 1], "Open")
	ed._act("field", [_row_of(ed, "SET OUTPUT", 1), 3], "0")
	var built := ed.code.text
	_ok("build: reads with no unreadable block", ed.model.count_type("lua") == 0)
	_ok("build: parses and compiles", BlockEdit.parses(built) and BLVm.new().load_source(built) == "", built)
	_ok("build: the pieces are there", built.contains("--@inputs Button Keypad") and built.contains("--@outputs Open") and built.contains("timer(\"close\", 3, false)") and built.contains("timer_stop(\"close\")") and built.contains("function on_timer(name)"), built)
	var hs := BlockHints.compute(ed.model)
	_ok("build: only fair hints on the half-built door", hs.size() <= 3, str(hs))
	# it behaves like the recipe: run both on a fresh VM with a button press and a timer
	var a := _run_door(built)
	var b := _run_door(_sources["Door controller"])
	_ok("build: same behaviour as the Door controller recipe", a == b and a == "1,1,0", "built " + a + " recipe " + b)
	remove_child(ed); ed.free()

## Presses the button, lets the timer fire: "open after press,open after release,open after timer"
func _run_door(text: String) -> String:
	var vm := BLVm.new()
	vm.c.depth_max = 60
	var outs := vm.new_table()
	var ins := vm.new_table()
	var timers: Array = []
	vm.globals["outputs"] = outs
	vm.globals["inputs"] = ins
	vm.globals["state"] = vm.new_table()
	vm.globals["timer"] = vm.new_native("timer", func(a: Array): timers.append(a[0]); return BLVm.EMPTY)
	vm.globals["timer_stop"] = vm.new_native("timer_stop", func(_a: Array): timers.clear(); return BLVm.EMPTY)
	if vm.load_source(text) != "": return "compile error"
	vm.c.begin_event(0, 0)
	vm.run_main()
	if not vm.has_function("on_input") or not vm.has_function("on_timer"): return "no events"
	if false or not vm.globals.has("on_timer"): return "no events"
	ins.set_v("Button", 1.0); ins.set_v("Keypad", 0.0)
	vm.c.begin_event(0, 0); vm.call_global("on_input", ["Button", 1.0])
	var s1 := str(int(outs.get_v("Open")))
	ins.set_v("Button", 0.0)
	vm.c.begin_event(0, 0); vm.call_global("on_input", ["Button", 0.0])
	var s2 := str(int(outs.get_v("Open")))
	vm.c.begin_event(0, 0); vm.call_global("on_timer", ["close"])
	var s3 := str(int(outs.get_v("Open")))
	vm.dispose()
	return "%s,%s,%s" % [s1, s2, s3]

func _find_button(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text == text: return root
	for c in root.get_children():
		var f := _find_button(c, text)
		if f != null: return f
	return null

func _drafts() -> void:
	ChipDrafts.dir = "user://chip_drafts_test"
	DirAccess.make_dir_recursive_absolute(ChipDrafts.dir)
	for fn in DirAccess.get_files_at(ChipDrafts.dir): DirAccess.remove_absolute(ChipDrafts.dir + "/" + fn)
	var old: Variant = Config.setting("code_view", 2)
	# closing with unsent changes asks; Keep editing keeps the editor open
	var ed := _new_editor("x = 1\n")
	ed.code.text = "x = 2\n"
	ed._on_text_changed()
	_ok("drafts: dirty after typing", ed.dirty() and ed._title.text.contains("unsent"), ed._title.text)
	ed.close()
	_ok("drafts: closing asks", ed._ask.visible and ed.visible)
	var kb := _find_button(ed._ask, "Keep editing")
	kb.pressed.emit()
	_ok("drafts: keep editing", not ed._ask.visible and ed.visible)
	# Keep draft saves and closes
	var key := ed._draft_key()
	ed.close()
	_find_button(ed._ask, "Keep draft").pressed.emit()
	_ok("drafts: keep draft closes", not ed.visible)
	_ok("drafts: the draft is on disk", ChipDrafts.has(key) and ChipDrafts.load_text(key) == "x = 2\n")
	remove_child(ed); ed.free()
	# a later visit gets it back; the server's text is x = 1
	var ed2 := _new_editor("-- loading...")
	ed2._first_code = true
	ed2.on_code(7, "x = 1\n")
	_ok("drafts: restored after a restart", ed2.code.text == "x = 2\n" and ed2._draft_btn.visible and ed2.dirty(), ed2.code.text)
	_ok("drafts: the server's text is the unsent baseline", ed2._accepted_text == "x = 1\n")
	_find_button(ed2, "Throw the draft away and load the server's version").pressed.emit()
	_ok("drafts: throwing it away loads the server's text", ed2.code.text == "x = 1\n" and not ChipDrafts.has(key) and not ed2.dirty())
	# a good upload clears the draft and the unsent state
	ed2.code.text = "x = 3\n"
	ed2._on_text_changed()
	ed2._save_draft()
	_ok("drafts: saved again", ChipDrafts.has(key))
	ed2._sent_text = "x = 3\n"
	ed2.on_result(7, true, "Running")
	_ok("drafts: a good upload clears the draft", not ChipDrafts.has(key) and not ed2.dirty())
	# Upload from the question closes after the answer
	ed2.code.text = "x = 4\n"
	ed2._on_text_changed()
	ed2.close()
	_find_button(ed2._ask, "Upload").pressed.emit()
	_ok("drafts: Upload waits for the answer", ed2.visible and ed2._close_after_upload)
	ed2._sent_text = "x = 4\n"
	ed2.on_result(7, true, "Running")
	_ok("drafts: and closes after a good answer", not ed2.visible)
	# a bad answer keeps the editor open
	ed2.visible = true; ed2.pid = 7
	ed2.code.text = "x = 5\n"
	ed2._on_text_changed()
	ed2.close()
	_find_button(ed2._ask, "Upload").pressed.emit()
	ed2.on_result(7, false, "line 1: nope")
	_ok("drafts: a bad answer keeps it open", ed2.visible and not ed2._close_after_upload)
	# freed while open saves the draft
	ed2.code.text = "x = 6\n"
	ed2._on_text_changed()
	var key2 := ed2._draft_key()
	remove_child(ed2); ed2.free()
	_ok("drafts: freed while open keeps a draft", ChipDrafts.load_text(key2) == "x = 6\n")
	ChipDrafts.drop(key2)
	# discard
	var ed3 := _new_editor("a = 1\n")
	ed3.code.text = "a = 2\n"
	ed3._on_text_changed()
	var key3 := ed3._draft_key()
	ed3.close()
	_find_button(ed3._ask, "Discard").pressed.emit()
	_ok("drafts: discard closes and keeps nothing", not ed3.visible and not ChipDrafts.has(key3))
	remove_child(ed3); ed3.free()
	# not editable: no draft, no question
	var ed4 := _new_editor("a = 1\n")
	ed4.can_edit = false
	ed4.code.text = "a = 9\n"
	ed4.close()
	_ok("drafts: a chip that is not yours asks nothing", not ed4.visible)
	remove_child(ed4); ed4.free()
	# the disk side: at most 10 files, a size limit, odd names
	for i in 14: ChipDrafts.save("k%d" % i, "t%d" % i)
	_ok("drafts: at most 10 kept", ChipDrafts.count() <= 10, str(ChipDrafts.count()))
	_ok("drafts: the newest is kept", ChipDrafts.has("k13"))
	_ok("drafts: too long is refused", not ChipDrafts.save("big", "x".repeat(ChipDrafts.MAX_CHARS + 1)))
	_ok("drafts: odd name stays inside the folder", ChipDrafts.save("../../evil name", "t") and not FileAccess.file_exists("user://evil_name.lua"))
	for fn in DirAccess.get_files_at(ChipDrafts.dir): DirAccess.remove_absolute(ChipDrafts.dir + "/" + fn)
	# the start page of a new chip
	var ed5 := _new_editor("-- loading...")
	ed5._first_code = true
	ed5.on_code(7, "")
	_ok("start: a new chip shows the recipes", ed5._start.visible and not ed5.view.visible and not ed5.code.visible)
	_ok("start: not dirty before anything is chosen", not ed5.dirty())
	var rb := _find_button(ed5._start, "Door controller\n" + LogicExamples.RECIPES[0].blurb + "\nNeeds: " + LogicExamples.RECIPES[0].gadgets)
	_ok("start: the door recipe has a card", rb != null)
	rb.pressed.emit()
	_ok("start: picking one opens it in blocks", not ed5._start.visible and ed5.view.visible and ed5.code.text.replace("\r", "") == _sources["Door controller"].replace("\r", ""))
	_ok("start: it is a change to upload", ed5.dirty())
	remove_child(ed5); ed5.free()
	for rc in LogicExamples.RECIPES:
		_ok("recipe exists: " + rc.name, LogicExamples.EXAMPLES.has(rc.name) and BlockEdit.parses(LogicExamples.EXAMPLES[rc.name]))
		_ok("recipe has no hint and no grey block: " + rc.name, BlockHints.compute(_rows(LogicExamples.EXAMPLES[rc.name])).is_empty() and _rows(LogicExamples.EXAMPLES[rc.name]).count_type("lua") == 0)
	# the block list
	var ed6 := _new_editor("")
	ed6.palette.open("ti")
	_ok("palette: typing narrows the list", ed6.palette.shown_ids().has("tm_start") and not ed6.palette.shown_ids().has("ev_input"), str(ed6.palette.shown_ids()))
	_ok("palette: open", ed6.palette.visible)
	var esc := InputEventKey.new(); esc.pressed = true; esc.keycode = KEY_ESCAPE
	ed6.palette._on_search_input(esc)
	_ok("palette: Esc closes it", not ed6.palette.visible)
	ed6.palette.open("stop timer")
	var en := InputEventKey.new(); en.pressed = true; en.keycode = KEY_ENTER
	ed6.palette._on_search_input(en)
	_ok("palette: Enter places the first match", ed6.code.text.contains("timer_stop(\"name\")") and not ed6.palette.visible, ed6.code.text)
	ed6.palette.open("")
	_ok("palette: empty search lists every block", ed6.palette.shown_ids().size() == BlockDefs.all().size())
	ed6.palette.close()
	remove_child(ed6); ed6.free()
	ChipDrafts.dir = "user://chip_drafts"
	Config.set_setting("code_view", old)

## The panel must fit the window at every interface size with the start page, the question and the block list open.
func _fit() -> void:
	var ed := _new_editor("x = 1\n")
	ed.visible = true
	for sc in [0.75, 1.0, 1.5]:
		get_tree().root.content_scale_factor = sc
		for state in ["start", "ask", "palette", "hints", "both"]:
			ed._ask.visible = false; ed.palette.visible = false; ed._start.visible = false
			ed.code.text = "--@inputs A\n--@outputs Z\nfunction on_input(n, v)\n  if inputs.A then print(typo) end\nend\nfunction on_input(n, v) end\n"
			ed._accepted_text = ed.code.text
			ed._set_view(CodeEditor.VIEW_BOTH if state == "both" else CodeEditor.VIEW_BLOCKS, false)
			match state:
				"start": ed.show_start()
				"ask":
					ed.code.text += "-- changed\n"; ed._update_dirty(); ed.close()
				"palette": ed.open_palette("")
			await get_tree().process_frame
			await get_tree().process_frame
			var panel: Control = ed._root.get_child(1)
			var need := panel.get_combined_minimum_size().x + 100.0
			_ok("fit at %d%% with %s" % [int(sc * 100), state], need <= ed._root.size.x + 1.0, "needs %.0f of %.0f" % [need, ed._root.size.x])
			if state == "palette":
				_ok("list inside the window at %d%%" % int(sc * 100), ed.palette.position.x >= 0.0 and ed.palette.position.y >= 0.0 and ed.palette.position.x + ed.palette.size.x <= ed._root.size.x + 1.0 and ed.palette.position.y + ed.palette.size.y <= ed._root.size.y + 1.0, "%s %s in %s" % [ed.palette.position, ed.palette.size, ed._root.size])
			if state == "ask":
				_ok("question inside the window at %d%%" % int(sc * 100), ed._ask.position.x >= 0.0 and ed._ask.position.x + ed._ask.size.x <= ed._root.size.x + 1.0 and ed._ask.position.y + ed._ask.size.y <= ed._root.size.y + 1.0, "%s %s in %s" % [ed._ask.position, ed._ask.size, ed._root.size])
			ed.palette.close()
			ed._ask.visible = false
	get_tree().root.content_scale_factor = 1.0
	remove_child(ed); ed.free()
