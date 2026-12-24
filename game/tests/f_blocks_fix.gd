extends Node
## Faults found in the review of the block editor (offset 0, a field being typed, renaming change-by, drafts of another game, the
## default if, hints of a huge program, edit time, the start page, the close question, call and return fields, drawing).
## Every check here failed on the build that was reviewed; see docs/plans/BLOCK_CODING.md section 18.
## Run: ./gd run -- --no-ui --no-save --rule-scale=0.2 --test=res://tests/f_blocks_fix.gd     (no network, nothing opens)
var _pass := 0
var _fail := 0

func _ok(name: String, cond: bool, extra := "") -> void:
	if cond: _pass += 1
	else:
		_fail += 1; print("FAIL: ", name, " ", extra)

func _ready() -> void:
	get_tree().create_timer(280.0).timeout.connect(func(): print("[f_blocks_fix] TIMEOUT"); get_tree().quit(2))
	await get_tree().process_frame
	ChipDrafts.dir = "user://chip_drafts_fix"
	DirAccess.make_dir_recursive_absolute(ChipDrafts.dir)
	for fn in DirAccess.get_files_at(ChipDrafts.dir): DirAccess.remove_absolute(ChipDrafts.dir + "/" + fn)
	var old_view: Variant = Config.setting("code_view", 2)
	print("offset 0"); _offset_zero()
	print("random edits"); await _random_edits()
	print("open field"); await _open_field()
	print("rename"); _rename()
	print("drafts"); await _drafts()
	print("default if and hints"); _default_if()
	print("big hints"); await _big_hints()
	print("edit time"); await _edit_time()
	print("start page"); await _start_page()
	print("close after upload"); await _close_after_upload()
	print("call and return"); await _call_return()
	print("drawing"); await _drawing()
	print("notes behind a line in view Both"); await _notes_both()
	for fn in DirAccess.get_files_at(ChipDrafts.dir): DirAccess.remove_absolute(ChipDrafts.dir + "/" + fn)
	Config.set_setting("code_view", old_view)
	print("[f_blocks_fix] %d passed, %d failed" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _new_editor(text: String, pid := 7) -> CodeEditor:
	var ed := CodeEditor.new()
	add_child(ed)
	ed.setup(null)
	ed.pid = pid
	ed._open_meta = ed._world_meta()
	ed.can_edit = true
	ed.visible = true
	ed.view.editable = true
	ed.code.editable = true
	ed.code.text = text
	ed._accepted_text = text
	ed._loaded_text = text
	ed._prev_lines = text.split("\n")
	ed.code.clear_undo_history()
	ed._first_code = false
	ed._set_view(CodeEditor.VIEW_BLOCKS, false, false)
	return ed

func _kill(ed: CodeEditor) -> void:
	ed._accepted_text = ed.code.text
	remove_child(ed)
	ed.free()

func _set_t(ed: CodeEditor, t: String) -> void:
	ed.code.text = t
	ed.code.clear_undo_history()
	ed._reread()
	ed.view.selected_row = -1

func _word(ed: CodeEditor, w: String, nth := 0) -> int:
	var n := 0
	for i in ed.model.rows.size():
		var r: Dictionary = ed.model.rows[i]
		if r.type in ["block", "sub", "comment", "ports"] and not r.items.is_empty() and r.items[0].s == w:
			if n == nth: return i
			n += 1
	return -1

# --- 1. an edit at offset 0 ---
func _offset_zero() -> void:
	var ed := _new_editor("")
	_set_t(ed, "print(1)\nlocal x = 2\nfoo(x)\n")
	var err := ed._act("delete", 0)
	_ok("offset 0: delete the first block", err == "" and ed.code.text == "local x = 2\nfoo(x)\n", ed.code.text.c_escape())
	_set_t(ed, "print(1)\nlocal x = 2\nfoo(x)\n")
	err = ed._act("move", 0, 1)
	_ok("offset 0: move the first block down", err == "" and ed.code.text == "local x = 2\nprint(1)\nfoo(x)\n", err + ed.code.text.c_escape())
	_set_t(ed, "foo()\nbar()\nbaz()\n")
	err = ed._act("field", [0, 1], "run")
	_ok("offset 0: change the first call's name", err == "" and ed.code.text == "run()\nbar()\nbaz()\n", err + ed.code.text.c_escape())
	_set_t(ed, "foo()\nbar()\n")
	err = ed._act("duplicate", 0)
	_ok("offset 0: duplicate the first block", err == "" and ed.code.text == "foo()\nfoo()\nbar()\n", err + ed.code.text.c_escape())
	_set_t(ed, "")
	ed._on_palette_chosen("ev_input")
	ed._on_palette_chosen("ports_in")
	_ok("offset 0: PORTS IN goes to the top of a program that starts with an event", ed.code.text.begins_with("--@inputs A B\n") and ed._result.text == "", ed.code.text.c_escape() + "|" + ed._result.text)
	ed._act("undo")
	_ok("offset 0: and one undo takes it away", ed.code.text == "function on_input(name, value)\nend\n", ed.code.text.c_escape())
	_set_t(ed, "-- first\nprint(1)\n")
	err = ed._act("field", [0, 0], "changed")
	_ok("offset 0: a comment on the first line", err == "" and ed.code.text == "-- changed\nprint(1)\n", err + ed.code.text.c_escape())
	# a result that lands is kept
	_set_t(ed, "a()\nb()\n")
	err = ed._apply({"ok": true, "changed": true, "text": "a()\nb()\nc()\n", "sel": -1})
	_ok("landing: a good result lands", err == "" and ed.code.text == "a()\nb()\nc()\n", err)
	# apply_to itself, for many pairs of texts, including those that differ at the first character
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var bad := 0
	var pieces := ["a", "b", "\n", "\n", " ", "foo()", "x = 1", "\n\n", "end"]
	for k in 300:
		var a := ""
		var b := ""
		for j in rng.randi() % 6: a += pieces[rng.randi() % pieces.size()]
		for j in rng.randi() % 6: b += pieces[rng.randi() % pieces.size()]
		if k % 3 == 0 and a.length() > 0: b = a.substr(rng.randi() % a.length())   # a prefix taken off
		if k % 3 == 1: b = pieces[rng.randi() % pieces.size()] + a                   # something put in front
		ed.code.text = a
		BlockEdit.apply_to(ed.code, a, b)
		if ed.code.text != b:
			bad += 1
			if bad < 4: print("  apply_to: [", a.c_escape(), "] -> [", b.c_escape(), "] gave [", ed.code.text.c_escape(), "]")
	_ok("apply_to: 300 random pairs land exactly", bad == 0, str(bad))
	_kill(ed)

# --- 2. random edits through the real editor: nothing that lands differs from what was worked out ---
func _toks(t: String) -> Array:
	var o := BLOutline.new().scan_only(t)
	var r := []
	for i in o.tk.size(): if o.tk[i] != 0: r.append(t.substr(o.ts[i], o.te[i] - o.ts[i]))
	for i in o.cs.size(): r.append(t.substr(o.cs[i], o.ce[i] - o.cs[i]))
	r = r.filter(func(x): return x != ";")
	r.sort()
	return r

func _random_edits() -> void:
	var srcs := []
	for n in ["Counter", "Door controller", "Traffic light", "Trap", "Score counter", "Robot: Rammer"]: srcs.append(String(LogicExamples.EXAMPLES[n]).replace("\r", ""))
	srcs.append("a = 1 b = 2 --[[x]] c = 3; if a then b() end d() -- tail\n;(a or b)()\nlocal s = [[\n  long\n    text]]\nfoo(function(x)\n  bar() -- hi\nend, 2)\nrepeat a = a + 1 until a > 3 -- r\nif a then return end\n")
	srcs.append("print(1)\nlocal x = 2\nfoo(x)\n")
	var ed := _new_editor("")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ops := 0
	var bad := 0
	for src in srcs:
		for round in 4:
			_set_t(ed, src)
			var hist: Array = [ed.code.text]
			for k in 12:
				var n: int = ed.model.rows.size()
				if n == 0: break
				var a := rng.randi() % n
				var before := ed.code.text
				var op: String = ["move", "drop", "drop", "duplicate", "delete", "pal"][rng.randi() % 6]
				var err := ""
				match op:
					"move": err = ed._act("move", a, -1 if rng.randf() < 0.5 else 1)
					"drop": err = ed._act("drop", a, [rng.randi() % n, rng.randi() % 2])
					"pal":
						ed.view.select_row(a)
						ed._result.text = ""
						ed._on_palette_chosen(["if_else", "print", "set_out", "comment", "count", "ports_in"][rng.randi() % 6])
						err = ed._result.text if ed._result.text.contains("did not land") else ""
					_: err = ed._act(op, a)
				ops += 1
				var now := ed.code.text
				if err.contains("did not land"):
					bad += 1
					if bad < 6: print("  did not land: ", op, " on row ", a)
				if err != "" and now != before:
					bad += 1
					if bad < 6: print("  refused but changed: ", op)
				if op in ["move", "drop"] and _toks(before) != _toks(now):
					bad += 1
					if bad < 6: print("  moved tokens were lost:\n", before, "\n=>\n", now)
				if BlockEdit.parses(before) and not BlockEdit.parses(now):
					bad += 1
					if bad < 6: print("  unreadable after ", op)
				if now != before: hist.append(now)
			while hist.size() > 1:
				var want: String = hist[hist.size() - 2]
				hist.pop_back()
				ed._act("undo")
				if ed.code.text != want:
					bad += 1; print("  undo mismatch"); break
	_ok("random edits: %d operations through the real editor, none broke the text" % ops, bad == 0, str(bad))
	_kill(ed)

# --- 3. a value that is being typed ---
func _open_field_editor(text := "--@outputs Out\noutputs.Out = 1\n") -> CodeEditor:
	var ed := _new_editor(text)
	var r := _word(ed, "SET OUTPUT")
	ed.view.begin_edit(r, 3)
	ed.view._ed.text = "42"
	return ed

func _open_field() -> void:
	var ed := _open_field_editor()
	_ok("field: an open changed field makes the chip unsent", ed.dirty())
	ed._reread()
	_ok("field: reading the same text again keeps the open field", ed.view.is_editing() and ed.view._ed.text == "42")
	ed.view._ed.text = "42"
	ed._upload_btn.pressed.emit()
	_ok("field: Upload sends the value that was being typed", ed._sent_text.contains("outputs.Out = 42") and not ed.view.is_editing(), ed._sent_text.c_escape())
	ed.on_result(7, true, "Uploaded")
	_ok("field: and after the answer nothing is unsent", not ed.dirty() and ed._accepted_text.contains("= 42"))
	_kill(ed)
	ed = _open_field_editor()
	ed.close()
	_ok("field: Close commits the field and then asks about the change", ed.code.text.contains("= 42") and ed._ask.visible and ed.visible, ed.code.text.c_escape())
	_kill(ed)
	ed = _open_field_editor()
	ed._mode_btns[1].pressed.emit()
	_ok("field: switching to Text keeps the value", ed.view_mode == CodeEditor.VIEW_TEXT and ed.code.text.contains("= 42"), ed.code.text.c_escape())
	_kill(ed)
	ed = _open_field_editor("--@outputs Out\noutputs.Out = 1\nprint(1)\n")
	ed.view.select_row(_word(ed, "PRINT"))
	ed._bar_press("dup")
	_ok("field: a button of the bar commits the field first", ed.code.text.contains("= 42") and ed.code.text.count("print(1)") == 2, ed.code.text.c_escape())
	_kill(ed)
	ed = _open_field_editor()
	ed.open_palette("")
	_ok("field: opening the block list commits the field first", ed.code.text.contains("= 42") and ed.palette.visible, ed.code.text.c_escape())
	ed.palette.close()
	_kill(ed)
	ed = _open_field_editor()
	ed._save_draft()
	_ok("field: a draft holds the value that was being typed", String(ChipDrafts.load_text(ed._draft_key())).contains("= 42"))
	ChipDrafts.drop(ed._draft_key())
	_kill(ed)
	ed = _open_field_editor()
	var key := ed._draft_key()
	remove_child(ed)
	ed.free()
	_ok("field: closing the game with a field open keeps the value in the draft", String(ChipDrafts.load_text(key)).contains("= 42"))
	ChipDrafts.drop(key)
	ed = _open_field_editor()
	var ke := InputEventKey.new()
	ke.keycode = KEY_ENTER; ke.pressed = true; ke.ctrl_pressed = true
	ed.view._on_ed_input(ke)
	_ok("field: Ctrl+Enter in a field commits and uploads", ed._sent_text.contains("= 42") and not ed.view.is_editing(), ed._sent_text.c_escape())
	_kill(ed)
	ed = _open_field_editor()
	ed.view._ed.text = "((1"
	ed._upload_btn.pressed.emit()
	_ok("field: a refused value stops Upload", ed._sent_text == "" and ed.view.is_editing() and ed.view._ed.text == "((1" and ed._result.text != "", ed._result.text)
	ed.close()
	_ok("field: and stops Close, and the reason is shown", ed.visible and not ed._ask.visible and ed.view.note_error() != "")
	ed._mode_btns[1].pressed.emit()
	_ok("field: and stops the switch to Text", ed.view_mode == CodeEditor.VIEW_BLOCKS and ed._mode_btns[0].button_pressed)
	_kill(ed)

# --- 4. renaming the name in 'change by' and 'start value' ---
func _rename() -> void:
	var ed := _new_editor("")
	for id in ["change_by", "start_value"]:
		_set_t(ed, "")
		ed._on_palette_chosen(id)
		var word := "CHANGE" if id == "change_by" else "START VALUE"
		_ok("rename: %s starts as its own block" % id, ed.model.rows[0].items[0].s == word)
		var err := ed._act("field", [0, 1], "score")
		_ok("rename: %s has no refusal" % id, err == "", err)
		_ok("rename: %s still reads as its own block" % id, ed.model.rows[0].items[0].s == word and ed.model.rows[0].items[1].s == "score", str(ed.model.rows[0].items.map(func(x): return x.s)))
		var want := "state.score = (state.score or 0) + 1" if id == "change_by" else "state.score = state.score or 0"
		_ok("rename: %s changes both places" % id, ed.code.text.strip_edges() == want, ed.code.text.c_escape())
		ed._act("undo")
		_ok("rename: %s undone in one step" % id, ed.code.text.contains("state.count"), ed.code.text.c_escape())
	_set_t(ed, "state.n = state.n + 2\n")
	_ok("rename: the plain sum is CHANGE", ed.model.rows[0].items[0].s == "CHANGE")
	ed._act("field", [0, 1], "total")
	_ok("rename: the plain sum is renamed in both places", ed.code.text.strip_edges() == "state.total = state.total + 2", ed.code.text.c_escape())
	_set_t(ed, "state.n = (state.n or 0) + 1\n")
	var e2 := ed._act("field", [0, 1], "end")
	_ok("rename: a word of the language is refused and the text stays", e2 != "" and ed.code.text.contains("state.n = (state.n or 0) + 1"), e2)
	_kill(ed)

# --- 5. drafts of another game ---
func _drafts() -> void:
	var ed := _new_editor("print('old world chip')\n", 5)
	ed.code.text = "print('old world chip EDITED')\n"
	remove_child(ed)
	ed.free()   # a map change frees the editor with unsent text: a draft is kept
	var key := "%s_5" % String(Game.server_name).md5_text().left(8)
	_ok("drafts: the unsent text was kept", String(ChipDrafts.load_text(key)).contains("EDITED"))
	_ok("drafts: with what it belongs to", ChipDrafts.load_meta(key).get("map", "") == Game.map_id and ChipDrafts.load_meta(key).get("base", "") == "print('old world chip')\n".md5_text(), str(ChipDrafts.load_meta(key)))
	var e1 := _new_editor("-- loading...", 5)
	e1._first_code = true
	e1.on_code(5, "print('old world chip')\n")
	_ok("drafts: in the same world it comes back by itself", e1.code.text.contains("EDITED") and e1._draft_btn.visible and not e1._offer_btn.visible, e1.code.text.c_escape())
	_kill(e1)
	ChipDrafts._run = "another_run"
	var e2 := _new_editor("-- loading...", 5)
	e2._first_code = true
	e2.on_code(5, "print('old world chip')\n")
	_ok("drafts: another run, same map, same server text: it comes back", e2.code.text.contains("EDITED"), e2.code.text.c_escape())
	_kill(e2)
	var e3 := _new_editor("-- loading...", 5)
	e3._first_code = true
	e3.on_code(5, "print('a different chip')\n")
	_ok("drafts: another program under the same number is not replaced by the old draft", e3.code.text == "print('a different chip')\n" and e3._offer_btn.visible and not e3._draft_btn.visible, e3.code.text.c_escape())
	_ok("drafts: and it is not dirty", not e3.dirty())
	e3._offer_btn.pressed.emit()
	_ok("drafts: the offered draft opens when asked for", e3.code.text.contains("EDITED") and e3.dirty())
	_kill(e3)
	var e4 := _new_editor("-- loading...", 5)
	e4._first_code = true
	e4.on_code(5, "")
	_ok("drafts: a new empty chip shows the start page and offers the draft", e4._start.visible and e4._offer_btn.visible and not e4._restored_draft, e4._result.text)
	_ok("drafts: and says nothing about unsent changes", not e4._result.text.contains("back"), e4._result.text)
	_ok("drafts: and Upload is off on the start page", e4._upload_btn.disabled)
	e4._offer_btn.pressed.emit()
	_ok("drafts: the offered draft leaves the start page", not e4._start.visible and e4.code.text.contains("EDITED") and not e4._upload_btn.disabled)
	_kill(e4)
	ChipDrafts.save(key, "print('legacy')\n")
	var e5 := _new_editor("-- loading...", 5)
	e5._first_code = true
	e5.on_code(5, "print('x')\n")
	_ok("drafts: a draft without meta is only offered", e5.code.text == "print('x')\n" and e5._offer_btn.visible)
	_kill(e5)
	ChipDrafts.drop(key)
	_ok("drafts: dropping removes the meta too", not FileAccess.file_exists(ChipDrafts.dir + "/" + key + ".json"))
	# the same server restarts with the same map (a new world, new chips, the same numbers): the old program is offered, not put into the new chip
	ChipDrafts._run = ""
	var ea := _new_editor("print('a')\n", 5)
	ea.code.text = "print('a EDIT')\n"
	remove_child(ea); ea.free()
	Game.world_serial += 1
	var eb := _new_editor("-- loading...", 5)
	eb._first_code = true
	eb.on_code(5, "")
	_ok("drafts: a restarted server (new world, same map and number): the draft is offered, not put in", eb._offer_btn.visible and not eb._restored_draft and not eb.code.text.contains("EDIT"), eb.code.text.c_escape())
	# an offered draft is not overwritten by new work
	eb.code.text = "print('new work')\n"
	eb._save_draft()
	_ok("drafts: new work beside an offered draft goes under another key", String(ChipDrafts.load_text(key)).contains("a EDIT") and String(ChipDrafts.load_text(key + "_b")).contains("new work"), key)
	eb._sent_text = "print('new work')\n"
	eb.on_result(5, true, "Uploaded")
	_ok("drafts: a good upload drops the new work only", String(ChipDrafts.load_text(key)).contains("a EDIT") and not ChipDrafts.has(key + "_b"))
	_kill(eb)
	# the world changes while the editor is open: the draft says which map it was made on
	var old_map := Game.map_id
	var ec := _new_editor("print('c')\n", 6)
	ec.code.text = "print('c EDIT')\n"
	Game.map_id = "map_that_came_after"
	remove_child(ec); ec.free()
	Game.map_id = old_map
	var key6 := "%s_6" % String(Game.server_name).md5_text().left(8)
	_ok("drafts: written while the map changes, it names the map the editor was opened on", ChipDrafts.load_meta(key6).get("map", "") == old_map, str(ChipDrafts.load_meta(key6)))
	# a connection that dropped: the chip got another number, a new empty chip offers the newest draft of this server
	var ed9 := _new_editor("-- loading...", 9)
	ed9._first_code = true
	ed9.on_code(9, "")
	_ok("drafts: a new empty chip with another number is offered the newest draft kept from this server", ed9._start.visible and ed9._offer_btn.visible and ed9._offer_btn.text.contains("newest") and not ed9._restored_draft, ed9._offer_btn.text)
	ed9._offer_btn.pressed.emit()
	_ok("drafts: and opens it, with the check-it note", ed9.code.text.contains("EDIT") and ed9._result.text.contains("check"), ed9._result.text)
	_kill(ed9)
	ChipDrafts.drop(key); ChipDrafts.drop(key + "_b"); ChipDrafts.drop(key6)
	ChipDrafts._run = ""

# --- 6. the default if block and the hint for an input that is not declared ---
func _hint_ids(text: String) -> Array:
	return BlockHints.compute(BlockRows.build(text)).map(func(h): return h.id)

func _default_if() -> void:
	var ed := _new_editor("--@inputs Button\n--@outputs Open\nfunction on_input(name, value)\n  outputs.Open = 0\nend\n")
	ed.view.select_row(_word(ed, "WHEN INPUT CHANGES"))
	ed._on_palette_chosen("if")
	_ok("if: inside an input event it tests the value", ed.code.text.contains("if value ~= 0 then"), ed.code.text.c_escape())
	_ok("if: and there is no hint", ed._hints.is_empty(), str(ed._hints))
	_set_t(ed, "--@inputs Button\n--@outputs Open\nfunction on_tick(dt)\n  outputs.Open = 1\nend\n")
	ed.view.select_row(_word(ed, "PORTS OUT"))
	ed._on_palette_chosen("if_else")
	_ok("if: at the top it tests the first declared input", ed.code.text.contains("if inputs.Button ~= 0 then"), ed.code.text.c_escape())
	_ok("if: and there is no hint", ed._hints.is_empty(), str(ed._hints))
	_set_t(ed, "--@outputs Lamp\n")
	ed._on_palette_chosen("if")
	_ok("if: with only an output it takes the output", ed.code.text.contains("outputs.Lamp ~= 0"), ed.code.text.c_escape())
	_set_t(ed, "")
	ed._on_palette_chosen("if")
	_ok("if: with no ports it makes up no input name", not ed.code.text.contains("inputs.") and ed.code.text.contains("if true then"), ed.code.text.c_escape())
	_kill(ed)
	_ok("hint: reading an input that is not declared", _hint_ids("--@inputs Button\nif inputs.A ~= 0 then\nend\n").has("undeclared_input"))
	_ok("hint: a mistyped input name", _hint_ids("--@inputs Button\nfunction on_input(n, v)\n  if inputs.Buton ~= 0 then print(1) end\nend\n").has("undeclared_input"))
	_ok("hint: an input that is declared gives none", not _hint_ids("--@inputs Button\nfunction on_input(n, v)\n  if inputs.Button ~= 0 then print(1) end\nend\n").has("undeclared_input"))
	_ok("hint: a program without PORTS IN that reads an input", _hint_ids("if inputs.A ~= 0 then\nend\n").has("undeclared_input"))
	var hs := BlockHints.compute(BlockRows.build("--@inputs Button\nprint(1)\nif inputs.A ~= 0 then\nend\n"))
	var found := false
	for h in hs: if h.id == "undeclared_input" and h.line == 3 and h.text.contains("PORTS IN"): found = true
	_ok("hint: it names the line and the PORTS IN line", found, str(hs))
	for n in LogicExamples.NAMES:
		var hh := BlockHints.compute(BlockRows.build(String(LogicExamples.EXAMPLES[n])))
		_ok("hint: the example '%s' still gives no hint" % n, hh.is_empty(), str(hh))

# --- 7. a chip with thousands of hints must not freeze the one who opens it ---
func _gen(per: Callable, limit: int) -> String:
	var t := ""
	var i := 0
	while t.length() < limit - 40:
		t += per.call(i)
		i += 1
	return t

func _big_hints() -> void:
	for gen in [["undeclared outputs", func(i): return "outputs.a%d=1\n" % i], ["unknown names", func(i): return "print(b%d)\n" % i], ["repeated on_input", func(_i): return "function on_input()end\n"]]:
		var t := _gen(gen[1], 65536)
		var ed := _new_editor("")
		ed.code.text = t
		var t0 := Time.get_ticks_usec()
		ed._reread()
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		_ok("big: %s at 65,536 characters: at most %d hints shown (%d)" % [gen[0], BlockHints.MAX, ed._hints.size()], ed._hints.size() <= BlockHints.MAX and ed._hints.size() > 0)
		_ok("big: %s: reading into blocks with the hints takes %.0f ms (limit 3000)" % [gen[0], ms], ms < 3000.0, str(ms))
		ed.can_edit = false   # someone looking at a chip that is not theirs
		ed.view.editable = false
		ed._reread()
		_ok("big: %s: a read-only viewer gets no hints" % gen[0], ed._hints.is_empty() and not ed._hints_label.visible)
		print("  ", gen[0], ": ", ms, " ms")
		_kill(ed)
		await get_tree().process_frame

# --- 8. how long one block edit takes ---
func _edit_time() -> void:
	for lim in [16384, 65536]:
		var t := _gen(func(i): return "state.v%d = %d\n" % [i % 50, i], lim)
		var ed := _new_editor("")
		ed.code.text = t
		ed._reread()
		var best := 1.0e9
		for k in 3:
			var t0 := Time.get_ticks_usec()
			var err := ed._act("duplicate", ed.model.rows.size() / 2)
			best = minf(best, (Time.get_ticks_usec() - t0) / 1000.0)
			if err != "": print("  edit error: ", err)
			ed._act("undo")
		var limit := 250.0 if lim == 16384 else 1000.0
		print("  one Duplicate at %d characters: %.0f ms (best of three)" % [lim, best])
		_ok("edit time: one Duplicate at %d characters takes %.0f ms (limit %.0f)" % [lim, best, limit], best < limit)
		_kill(ed)
		await get_tree().process_frame

# --- 9. the start page ---
func _start_page() -> void:
	var ed := _new_editor("-- loading...", 9)
	ed._first_code = true
	ed.on_code(9, "")
	_ok("start: shown for a new chip", ed._start.visible)
	_ok("start: Upload is off", ed._upload_btn.disabled)
	ed.upload()
	_ok("start: Upload does not send the hidden template", ed._sent_text == "")
	ed._mode_btns[1].pressed.emit()
	_ok("start: the Text button leaves the page with the template as text", not ed._start.visible and ed.code.visible and not ed.view.visible and ed.code.text == LogicExamples.TEMPLATE, str(ed._start.visible))
	_ok("start: Upload is on again", not ed._upload_btn.disabled)
	_kill(ed)
	for m in [0, 2]:
		ed = _new_editor("-- loading...", 9)
		ed._first_code = true
		ed.on_code(9, "")
		ed._mode_btns[m].pressed.emit()
		_ok("start: button %d leaves the page with the template" % m, not ed._start.visible and ed.view_mode == m and ed.code.text == LogicExamples.TEMPLATE)
		_kill(ed)
	Config.set_setting("code_view", CodeEditor.VIEW_TEXT)
	ed = _new_editor("-- loading...", 9)
	ed._first_code = true
	ed.view_mode = CodeEditor.VIEW_TEXT
	ed.on_code(9, "")
	ed._pick_recipe(String(LogicExamples.RECIPES[0].name))
	_ok("start: a recipe opens in blocks", ed.view.visible and ed.view_mode == CodeEditor.VIEW_BLOCKS)
	_ok("start: and the saved view stays Text", int(Config.setting("code_view", 2)) == CodeEditor.VIEW_TEXT, str(Config.setting("code_view", 2)))
	_kill(ed)

# --- 10. the close question ---
func _close_after_upload() -> void:
	var ed := _new_editor("print(1)\n", 11)
	ed.code.text = "print(2)\n"
	ed.close()
	_ok("close: asks", ed._ask.visible)
	ed._ask.visible = false
	ed.upload(true)
	ed.code.text = "print(3)\n"   # typed while the answer is on its way
	ed.on_result(11, true, "Uploaded")
	_ok("close: text typed after Upload keeps the editor open", ed.visible and ed.code.text == "print(3)\n" and ed.dirty(), ed._result.text)
	_ok("close: and says why", ed._result.text.contains("changed after"), ed._result.text)
	ed.code.text = "print(4)\n"
	ed.upload(true)
	_ok("close: the flag is set by the question's Upload", ed._close_after_upload)
	ed.code.text = "print(5)\n"
	ed._on_text_changed()
	_ok("close: any edit clears it", not ed._close_after_upload)
	ed.upload(true)
	ed.upload()
	_ok("close: a normal Upload clears it", not ed._close_after_upload)
	ed.on_result(11, true, "Uploaded")
	_ok("close: so a normal upload does not close the editor", ed.visible)
	for i in 2: ed.on_result(11, true, "Uploaded")   # the answers to the other two uploads sent above (each answer belongs to the oldest text sent)
	ed.code.text = "print(6)\n"
	ed.upload(true)
	ed.on_result(11, true, "Uploaded")
	_ok("close: Upload from the question closes after the answer", not ed.visible)
	# two uploads before the first answer: each answer belongs to the oldest text sent
	var q := _new_editor("print(1)\n", 12)
	q.code.text = "print(good)\n"; q.upload()
	q.code.text = "print(broken\n"; q.upload()
	q.on_result(12, true, "Uploaded"); q.on_result(12, false, "line 1: error")
	_ok("upload: the answer to the first text does not accept the second", q._accepted_text == "print(good)\n" and q.dirty(), q._accepted_text)
	_kill(q)
	# Upload before the program has arrived sends nothing (it would replace the chip's program with the placeholder)
	var q2 := _new_editor("-- loading...", 13)
	q2._first_code = true
	q2.upload()
	_ok("upload: nothing is sent before the program has arrived", q2._sent_q.is_empty() and q2._result.text.contains("not arrived"), q2._result.text)
	_kill(q2)
	_kill(ed)

# --- 11. call and return blocks ---
func _call_return() -> void:
	var ed := _new_editor("")
	_set_t(ed, "function f()\n  return\nend\n")
	var r := _word(ed, "RETURN")
	_ok("return: has a field for the value", ed.model.rows[r].items.size() == 2 and ed.model.rows[r].items[1].kind == "list", str(ed.model.rows[r].items))
	var err := ed._act("field", [r, 1], "5")
	_ok("return: a value can be given", err == "" and ed.code.text == "function f()\n  return 5\nend\n", err + ed.code.text.c_escape())
	err = ed._act("field", [r, 1], "")
	_ok("return: and taken away again", err == "" and ed.code.text == "function f()\n  return\nend\n", err + ed.code.text.c_escape())
	_set_t(ed, "foo()\n")
	var items: Array = ed.model.rows[0].items
	_ok("call: with no argument there is still a field", items.size() == 3 and items[2].kind == "list", str(items))
	err = ed._act("field", [0, 2], "1, 2")
	_ok("call: arguments can be added", err == "" and ed.code.text == "foo(1, 2)\n", err + ed.code.text.c_escape())
	_set_t(ed, "game.chat(\"a\")\n")
	err = ed._act("field", [0, 2], "\"a\", 1")
	_ok("call: a second argument is one list, not refused", err == "" and ed.code.text == "game.chat(\"a\", 1)\n", err + ed.code.text.c_escape())
	_set_t(ed, "foo(function() end, 1)\n")
	_ok("call: a function argument keeps its own items", ed.model.rows[0].items.size() >= 3)
	_set_t(ed, "function on_input(name, value)\n  if value == 0 then\n    print(1)\n  end\n  print(2)\nend\n")
	ed.view.select_row(_word(ed, "IF"))
	var before := ed.code.text
	ed._on_palette_chosen("return")
	_ok("return: into an if that has blocks it says it must be last", ed._result.text.contains("last block") and ed.code.text == before, ed._result.text)
	_set_t(ed, "for i = 1, 3 do\n  print(i)\n  print(2)\nend\n")
	ed.view.select_row(_word(ed, "COUNT"))
	before = ed.code.text
	ed._on_palette_chosen("stop_loop")
	_ok("stop loop: in front of blocks it says it must be last", ed._result.text.contains("last block") and ed.code.text == before, ed._result.text)
	_set_t(ed, "for i = 1, 3 do\n  print(i)\nend\n")
	ed.view.select_row(_word(ed, "PRINT"))
	ed._on_palette_chosen("stop_loop")
	_ok("stop loop: at the end it is placed", ed.code.text.contains("  print(i)\n  break\n"), ed.code.text.c_escape())
	_set_t(ed, "function f()\n  print(1)\n  return 1\nend\n")
	var mv := ed._act("move", _word(ed, "PRINT"), 1)
	_ok("return: moving a block behind a return is refused", mv != "" and ed.code.text.contains("print(1)\n  return 1"), mv)
	_set_t(ed, "function f()\n  print(1)\n  print(2)\n  return 1\nend\n")
	mv = ed._act("move", _word(ed, "RETURN"), -1)
	_ok("return: moving the return in front of other blocks says it must be last", mv.contains("last block"), mv)
	_kill(ed)

# --- 12. drawing ---
func _drawing() -> void:
	var a := CodeBlockView._box("k_test", Color("7f9fc8"))
	var b := CodeBlockView._box("k_test", Color("a493c9"))
	_ok("drawing: boxes of two colours are two boxes", a != b and a.bg_color != b.bg_color)
	var ed := _new_editor("x = 1\n", 412)
	ed.code.text = "x = 2\n"
	ed._on_text_changed()
	_ok("drawing: the unsent mark is at the front of the title", ed._title.text.begins_with("(unsent)"), ed._title.text)
	_kill(ed)

# --- 13. comments behind a line beside the text pane ---
## Row of the first block with a note as its last item, and the rectangle of that note.
func _trail_rects(ed: CodeEditor) -> Array:
	var out := []
	for i in ed.model.rows.size():
		var r: Dictionary = ed.model.rows[i]
		if r.type != "block" or r.items.is_empty() or r.items.back().t != "note": continue
		var l: Dictionary = ed.view._lay[i]
		out.append({"row": i, "rc": l.flow.rects[r.items.size() - 1], "right": l.right, "lines": l.flow.lines})
	return out

func _notes_both() -> void:
	var src := "local T = 3 -- seconds the door stays open after both signals ended and then a lot more words to make it long\nfunction on_input(name, value)\n  if value ~= 0 then\n    outputs.Open = 1 -- open it now please and keep it open for a long while longer than usual\n  end -- hi\nend\n"
	var ed := _new_editor(src, 413)
	for sc in [0.75, 1.0, 1.5]:
		get_tree().root.content_scale_factor = sc
		ed._set_view(CodeEditor.VIEW_BLOCKS, false)
		await get_tree().process_frame; await get_tree().process_frame
		var blocks := _trail_rects(ed)
		_ok("notes: blocks view at %d%% keeps the comments behind a line (%d)" % [int(sc * 100), blocks.size()], blocks.size() == 3 and blocks.all(func(t: Dictionary) -> bool: return not t.rc.get("drop", false)))
		ed._set_view(CodeEditor.VIEW_BOTH, false)
		await get_tree().process_frame; await get_tree().process_frame
		await get_tree().create_timer(0.2).timeout
		var both := _trail_rects(ed)
		var bad := []
		for t: Dictionary in both:
			var rc: Dictionary = t.rc
			if rc.get("drop", false): continue
			# kept: on the line of the block in one piece, inside the block
			if float(rc.wrap) > 0.0 or float(rc.x) + float(rc.w) > float(t.right) + 0.5 or int(t.lines) != 1: bad.append(t.row)
		_ok("notes: view Both at %d%% has no comment that is cut off or wrapped beside the block (rows %s)" % [int(sc * 100), str(bad)], bad.is_empty() and both.size() == 3)
		var wide := both.filter(func(t: Dictionary) -> bool: return not t.rc.get("drop", false))
		var long_left := both.filter(func(t: Dictionary) -> bool: return t.rc.get("drop", false))
		_ok("notes: the long comments are left out at %d%% (%d kept, %d left out)" % [int(sc * 100), wide.size(), long_left.size()], long_left.size() >= 1 and true)
	get_tree().root.content_scale_factor = 1.0
	_kill(ed)
