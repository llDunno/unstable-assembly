extends Node
## Block view test (docs/plans/BLOCK_CODING.md section 12, tests 1, 2, 3, 6, 7, 10 for steps 1 and 2) and the editor fix.
## Run: ./gd run -- --no-ui --no-save --test=res://tests/f_blocks.gd
## No network. The game never opens a window for this test.
var _pass := 0
var _fail := 0
var _sources: Dictionary = {}

func _ok(name: String, cond: bool, extra := "") -> void:
	if cond: _pass += 1
	else:
		_fail += 1; print("FAIL: ", name, " ", extra)

func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func(): print("[f_blocks] TIMEOUT"); get_tree().quit(2))
	await get_tree().process_frame
	_collect()
	_coverage()
	_agreement()
	_no_grey()
	_recovery()
	_random_text()
	_fake_chrome()
	_rows_shapes()
	await _view_layout()
	await _editor()
	await _modal_fix()
	_timing()
	print("[f_blocks] %d passed, %d failed" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _collect() -> void:
	for k in LogicExamples.EXAMPLES: _sources[k] = LogicExamples.EXAMPLES[k]
	_sources["Template"] = LogicExamples.TEMPLATE
	var consts: Dictionary = load("res://lessons/lesson_chip.gd").get_script_constant_map()
	for k in ["CODE_COUNT", "CODE_STEP", "CODE_ALARM"]:
		if consts.has(k): _sources["Lesson 3 " + k] = consts[k]
	_ok("sources found", _sources.size() >= 15, str(_sources.size()))

# --- 1: every range, byte for byte ---
func _coverage() -> void:
	for k in _sources:
		var src: String = _sources[k]
		var o := BLOutline.new().read(src)
		_ok("coverage " + k, o.reassemble() == src)
		_ok("ranges " + k, o.validate() == "", o.validate())
	# odd line ends and characters
	for src in ["a = 1\r\nb = 2\r\n", "\n\n  \t x = 1 -- t\n\n", "", "   ", "-- only a comment", "x = [[long\nstring]] y = 2", "--[==[ c\n]==] z = 3"]:
		var o := BLOutline.new().read(src)
		_ok("odd coverage " + src.left(10).c_escape(), o.reassemble() == src and o.validate() == "", o.validate())

# --- 2: same statements as the server's parser ---
static func _parser_kinds(node: Variant, out: Array) -> void:
	if node is Array:
		for x in node: _parser_kinds(x, out)
	elif node is Dictionary:
		var k: String = str(node.get("k", ""))
		var line: int = int(node.get("line", 0))
		match k:
			"if", "while", "do", "repeat", "return", "break": out.append("%d:%s" % [line, k])
			"local":
				if node.has("vars"): out.append("%d:local" % line)   # a variable read has the same kind but no "vars"
			"fornum": out.append("%d:for_num" % line)
			"forin": out.append("%d:for_in" % line)
			"localfunc": out.append("%d:local_function" % line)
			"callstat": out.append("%d:call" % line)
			"assign":
				var is_fn: bool = node.exprs.size() == 1 and node.exprs[0] is Dictionary and node.exprs[0].get("k", "") == "function" and node.exprs[0].get("name", "") != "anonymous"
				out.append("%d:%s" % [line, "function" if is_fn else "set"])
		for key in node:
			if key == "fs" or key == "v" or key == "vars": continue
			_parser_kinds(node[key], out)

func _agreement() -> void:
	for k in _sources:
		var src: String = _sources[k]
		var ps := BLParser.new()
		var ast := ps.parse(src)
		_ok("parser accepts " + k, ps.error == "", ps.error)
		var want: Array = []
		_parser_kinds(ast.body, want)
		want.sort()
		var got: Array = BLOutline.new().read(src).kinds()
		got.sort()
		_ok("agreement " + k, want == got, "parser %d, outline %d" % [want.size(), got.size()])
		if want != got:
			for x in want: if not got.has(x): print("  only parser: ", x)
			for x in got: if not want.has(x): print("  only outline: ", x)
	# a few shapes the examples do not have
	var shapes := "function a.b(x) return x end\nlocal t = {1, 2, f = function() end}\nfor i = 1, 3 do break end\nrepeat local z = 1 until z\ncall(function() x = 1 end, 2)\nobj:m(1)\nfoo{1}\nbar'x';\n(f or g)()\nlocal a, b = 1, 2\nx, y = y, x\nif a then elseif b then else end\n"
	var ps2 := BLParser.new()
	var ast2 := ps2.parse(shapes)
	_ok("shapes parse", ps2.error == "", ps2.error)
	var w2: Array = []
	_parser_kinds(ast2.body, w2); w2.sort()
	var g2: Array = BLOutline.new().read(shapes).kinds(); g2.sort()
	_ok("shapes agree", w2 == g2, "%s vs %s" % [str(w2), str(g2)])

# --- 3: no grey blocks in built-in programs ---
func _no_grey() -> void:
	for k in _sources:
		var o := BLOutline.new().read(_sources[k])
		_ok("no lua text " + k, o.count_kind("lua") == 0)
		var m := BlockRows.build(_sources[k])
		_ok("rows without lua " + k, m.count_type("lua") == 0 and m.error == "", m.error)
		_ok("rows exist " + k, m.rows.size() > 3)
	# the door controller as the plan draws it
	var m2 := BlockRows.build(LogicExamples.EXAMPLES["Door controller"])
	var words: Array = []
	for r in m2.rows:
		for it in r.items: if it.t == "w": words.append(it.s)
	_ok("door: events and set output", words.has("WHEN INPUT CHANGES") and words.has("WHEN TIMER FIRES") and words.has("SET OUTPUT") and words.has("START TIMER") and words.has("STOP TIMER") and words.has("PORTS IN"))

# --- 6: broken programs ---
func _recovery() -> void:
	var tails := ["outputs.Out = (a and b and 1 or 0\nprint(1)\n", "if x then\n  y = 1\n", "local = 5\n", "x = = 2\n", "foo(\n", "print(\"abc)\n", "end\n", "x = [[never closed", "--[[ never closed", "function f(\n  return 1\nend\n", "a.b.c\n", "@@@\n"]
	var n := 0
	for k in ["Counter", "Door controller", "Gate logic"]:
		var base: String = _sources[k]
		var want: Array = BLOutline.new().read(base).kinds()
		for t in tails:
			n += 1
			var src: String = base + "\n" + t
			var o := BLOutline.new().read(src)
			_ok("recovery source %d" % n, o.reassemble() == src and o.validate() == "", o.validate())
			var got: Array = o.kinds()
			_ok("recovery before %d" % n, got.size() >= want.size() and got.slice(0, want.size()) == want, "%s vs %s" % [str(got.slice(0, want.size())), str(want)])
			if t not in ["end\n"]: _ok("recovery has lua text %d" % n, o.count_kind("lua") >= 1 or t == "", t)
			var rows := BlockRows.build(src)
			_ok("recovery rows %d" % n, rows.rows.size() > 0 and (rows.count_type("lua") == 0 or rows.error != "" or _any_err(rows)))
	# cuts: drop a line, drop an `end`, add a bracket
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var names: Array = _sources.keys()
	for i in 30:
		var src: String = _sources[names[i % names.size()]]
		var lines := src.split("\n")
		var at := rng.randi_range(0, lines.size() - 1)
		match i % 3:
			0: lines.remove_at(at)
			1:
				for j in lines.size():
					var q := (j + at) % lines.size()
					if lines[q].strip_edges() == "end": lines.remove_at(q); break
			2: lines[at] = lines[at] + " ("
		var bad := "\n".join(lines)
		var o := BLOutline.new().read(bad)
		_ok("cut variant %d" % i, o.reassemble() == bad and o.validate() == "", o.validate())

func _any_err(rows: BlockRows) -> bool:
	for r in rows.rows: if r.type == "lua" and r.get("err", "") != "": return true
	return false

# --- 7: random text, must never crash or hang ---
func _random_text() -> void:
	var frags := ["if", "then", "else", "elseif", "end", "while", "do", "for", "in", "repeat", "until", "function", "local", "return", "break", "(", ")", "{", "}", "[", "]", "=", "==", ",", ";", ":", ".", "..", "...", "\"", "'", "--", "--[[", "]]", "[[", "x", "y", "1", "2.5", "0x1F", "\n", "\n  ", " ", "not", "-", "#", "and", "or", "~=", "\\", "@", "$"]
	var rng := RandomNumberGenerator.new(); rng.seed = 12345
	var t0 := Time.get_ticks_msec()
	var worst := 0
	var bad := 0
	for i in 2000:
		var s := ""
		for j in rng.randi_range(1, 60): s += frags[rng.randi() % frags.size()] + (" " if rng.randf() < 0.5 else "")
		var o := BLOutline.new().read(s)
		worst = maxi(worst, o.time_us)
		if o.reassemble() != s or o.validate() != "": bad += 1; if bad < 4: print("  random failure: ", s.c_escape())
	_ok("random strings keep the source", bad == 0, "%d bad" % bad)
	var names: Array = _sources.keys()
	bad = 0
	for i in 400:
		var src: String = _sources[names[i % names.size()]]
		var a := rng.randi_range(0, src.length())
		var b := rng.randi_range(a, src.length())
		var s := src.substr(0, a) + src.substr(b) if i % 2 == 0 else src.substr(a, b - a)
		var o := BLOutline.new().read(s)
		worst = maxi(worst, o.time_us)
		if o.reassemble() != s or o.validate() != "": bad += 1; if bad < 4: print("  cut failure at ", a, " ", b)
	_ok("random cuts keep the source", bad == 0, "%d bad" % bad)
	# deep nesting and one huge line
	var deep := "x = " + "(".repeat(300) + "1" + ")".repeat(300)
	var od := BLOutline.new().read(deep)
	_ok("deep brackets", od.reassemble() == deep and od.validate() == "")
	var deep2 := "if a then\n".repeat(200) + "end\n".repeat(200)
	var od2 := BLOutline.new().read(deep2)
	_ok("deep blocks", od2.reassemble() == deep2 and od2.validate() == "")
	var unclosed := "if a then\n  b()\n".repeat(400)
	var ou := BLOutline.new().read(unclosed)
	_ok("many unclosed blocks", ou.reassemble() == unclosed and ou.validate() == "")
	var ou_best := ou.time_us
	for rep in 2: ou_best = mini(ou_best, BLOutline.new().read(unclosed).time_us)   # a timing: the best of three, other jobs share this PC
	print("[f_blocks] deep blocks %d us, unclosed blocks %d us (best of three), deep brackets %d us" % [od2.time_us, ou_best, od.time_us])
	worst = maxi(worst, maxi(ou_best, od2.time_us))
	print("[f_blocks] random: %d ms for 2400 reads, slowest %d us" % [Time.get_ticks_msec() - t0, worst])
	_ok("nothing slow", worst < 400000, str(worst))

# --- 10: text from scripts is only ever drawn as text ---
func _fake_chrome() -> void:
	var evil := "-- [b]hi[/b] [color=red]x[/color] [url=http://x]u[/url]\nlocal s = \"[b]bold[/b] \u202e RLO and \u0007 bell\"\nprint(\"WHEN INPUT CHANGES\", \"NEEDS TRUST\") -- [img]x[/img]\nfunction on_input(\"x\")\nend\n--@inputs A [b]B\n"
	var m := BlockRows.build(evil)
	var allowed: Array = BlockRows.WORDS
	var seen_markup := false
	var seen_rlo := false
	for r in m.rows:
		for it in r.items:
			if it.t == "w" or it.t == "tag": _ok("only our words: " + str(it.s), allowed.has(it.s))
			else:
				if str(it.s).contains("[b]") or str(it.s).contains("[color=red]") or str(it.s).contains("[url="): seen_markup = true
				if str(it.s).contains("\u202e") or str(it.s).contains("\u0007"): seen_rlo = true
		if r.has("text") and str(r.text).contains("\u202e"): seen_rlo = true
		if r.has("err") and str(r.err).contains("\u202e"): seen_rlo = true
	_ok("markup stays as text", seen_markup)
	_ok("text direction and control characters are gone", not seen_rlo)
	_ok("clean cuts long text", BlockRows.clean("x".repeat(5000)).length() < 1600)
	_ok("clean cuts many lines", BlockRows.clean("a\n".repeat(500)).count("\n") <= BlockRows.MAX_LINES + 1)
	var long_err := BlockRows.explain("line 1: " + "q".repeat(900))
	_ok("error text is cut", long_err.length() < 600)

func _rows_shapes() -> void:
	var m := BlockRows.build("--@inputs A B:string\n--@outputs Out\nfunction on_input(name, value)\n  if value ~= 0 then\n    outputs.Out = 1 -- on\n  elseif name == \"x\" then\n  else\n    timer(\"t\", 2, true)\n  end\nend\ntimer(\"later\", 1, false, function(p)\n  print(p)\nend)\n")
	var types: Array = []
	for r in m.rows: types.append(r.type)
	_ok("rows: ports, event, if, sub rows, foot", types.count("ports") == 2 and types.count("sub") >= 2 and types.count("foot") >= 3, str(types))
	var heads := 0
	for r in m.rows:
		if r.type == "block" and r.get("container", false):
			heads += 1
			_ok("container has a foot after it", int(r.foot) > m.rows.find(r) and m.rows[int(r.foot)].type == "foot")
	_ok("containers found", heads == 3, str(heads))
	var has_trail := false
	for r in m.rows:
		for it in r.items: if it.t == "note" and it.s == "on": has_trail = true
	_ok("comment after a statement stays with it", has_trail)

# --- the view lays out inside its width, at every interface size ---
func _view_layout() -> void:
	var v := CodeBlockView.new()
	add_child(v)
	for ww in [380.0, 640.0, 1000.0, 1900.0]:
		v.size = Vector2(ww, 600)
		await get_tree().process_frame
		for k in ["Door controller", "Traffic light", "Arcade: Pong", "Robot: Hunter", "King of the hill (trusted)"]:
			v.set_model(BlockRows.build(_sources[k]))
			var ok := true
			var prev_end := 0.0
			var why := ""
			for i in v.row_count():
				var l: Dictionary = v.row_layout(i)
				if l.y < prev_end - 0.01 or l.h <= 0.0: ok = false; why = "row %d y %.1f h %.1f prev %.1f" % [i, l.y, l.h, prev_end]
				prev_end = l.y + l.h
				if l.has("flow"):
					for rc in l.flow.rects:
						if rc.x + rc.w > l.right + 1.0 or rc.x < l.x0: ok = false; why = "row %d item %s..%s right %s" % [i, rc.x, rc.x + rc.w, l.right]
			_ok("layout %s at %d" % [k, int(ww)], ok, why)
		v.queue_redraw()
		await get_tree().process_frame
	# keys and selection never change anything but the selection
	v.set_model(BlockRows.build(_sources["Counter"]))
	var got: Array = []
	v.selected.connect(func(a: int, b: int): got.append([a, b]))
	v._move(1); v._move(1); v._move(5); v._move(-1)
	_ok("selection moves", got.size() == 4 and v.selected_row >= 0, str(got))
	var before: int = v.selected_row
	v._move(1000000)
	_ok("End goes to the last block", v.selected_row >= before)
	v.free()

# --- the editor: switch between the views, text never changes ---
func _editor() -> void:
	var old: Variant = Config.setting("code_view", 1)
	var ed := CodeEditor.new()
	add_child(ed)
	ed.setup(null)
	ed.can_edit = true
	_ok("editor builds the view", ed.view != null and ed.view.get_parent() == ed.code.get_parent())
	for k in _sources:
		var src: String = _sources[k]
		ed.code.text = src
		ed._set_view(CodeEditor.VIEW_BLOCKS, false)
		_ok("blocks shown %s" % k, ed.view.visible and not ed.code.visible and ed.model != null and ed.model.rows.size() > 3)
		_ok("blocks: no lua text %s" % k, ed.model.count_type("lua") == 0)
		ed._set_view(CodeEditor.VIEW_BOTH, false)
		_ok("both shown %s" % k, ed.view.visible and ed.code.visible)
		ed._set_view(CodeEditor.VIEW_TEXT, false)
		_ok("text shown %s" % k, not ed.view.visible and ed.code.visible)
		_ok("text unchanged after switching %s" % k, ed.code.text == src)
	# a selected block lights its lines in the text
	ed.code.text = LogicExamples.EXAMPLES["Door controller"]
	ed._set_view(CodeEditor.VIEW_BOTH, false)
	var r := -1
	for i in ed.model.rows.size():
		if ed.model.rows[i].type == "block" and ed.model.rows[i].get("container", false) and ed.model.rows[i].line > 4: r = i; break
	ed.view._select(r)
	var first_line: int = ed.model.rows[r].line - 1
	_ok("selected block lights its first line", ed.code.get_line_background_color(first_line).a > 0.05)
	_ok("and not the line above", ed.code.get_line_background_color(first_line - 1).a < 0.01)
	_ok("text still unchanged by selecting", ed.code.text == LogicExamples.EXAMPLES["Door controller"])
	# typing in the text re-reads the blocks
	ed.code.text = "x = 1\n"
	ed.code.set_caret_line(0)
	ed.code.insert_text_at_caret("print(2)\n")
	ed._on_text_changed()
	await get_tree().create_timer(0.4).timeout
	var kinds: Array = []
	for row in ed.model.rows: if row.type == "block": kinds.append(row.items[0].s)
	_ok("blocks follow typed text", kinds.has("PRINT"), str(kinds))
	# a long program waits for a click
	ed.code.text = "x = 1\n".repeat(CodeEditor.BIG_PROGRAM / 6 + 10)
	ed._set_view(CodeEditor.VIEW_BLOCKS, false)
	_ok("long program is not read at once", ed.model == null and ed.view.big_length > 0)
	ed._big_ok = true
	ed._reread()
	_ok("long program is read on request", ed.model != null and ed.model.rows.size() > 1000)
	ed._set_view(CodeEditor.VIEW_TEXT, false)
	# a program that breaks keeps all the text
	var broken := "function on_input(name)\n  outputs.Out = (1 +\n  print(name)\nend\n"
	ed.code.text = broken
	ed._set_view(CodeEditor.VIEW_BLOCKS, false)
	_ok("broken program: a lua text block with a message", ed.model.count_type("lua") >= 1 and _any_err(ed.model))
	ed._set_view(CodeEditor.VIEW_TEXT, false)
	_ok("broken program: text untouched", ed.code.text == broken)
	# the top bar and the panel fit the window at every interface size
	ed.visible = true
	for sc in [0.75, 1.0, 1.5]:
		get_tree().root.content_scale_factor = sc
		for m in 3:
			ed._set_view(m, false)
			await get_tree().process_frame
			await get_tree().process_frame
			var panel: Control = ed._root.get_child(1)
			var need := panel.get_combined_minimum_size().x + 100.0
			_ok("editor fits at %d%% in view %d" % [int(sc * 100), m], need <= ed._root.size.x + 1.0, "needs %.0f of %.0f" % [need, ed._root.size.x])
	get_tree().root.content_scale_factor = 1.0
	ed.visible = false
	Config.set_setting("code_view", old)
	remove_child(ed); ed.free()

# --- ui_modal must not stay set when the editor is freed while open ---
func _modal_fix() -> void:
	var ed := CodeEditor.new()
	add_child(ed)
	ed.setup(null)
	ed.visible = true
	Engine.set_meta("ui_modal", true)
	remove_child(ed); ed.free()
	_ok("freed while open clears ui_modal", not bool(Engine.get_meta("ui_modal", false)))
	var ed2 := CodeEditor.new()
	add_child(ed2)
	ed2.setup(null)
	Engine.set_meta("ui_modal", true)   # another window's flag, editor was never opened
	remove_child(ed2); ed2.free()
	_ok("freed while closed leaves ui_modal alone", bool(Engine.get_meta("ui_modal", false)))
	Engine.set_meta("ui_modal", false)

# --- the time to read ---
func _timing() -> void:
	for target in [16384, 65536]:
		var src := ""
		var keys: Array = _sources.keys()
		var i := 0
		while src.length() < target:
			src += _sources[keys[i % keys.size()]] + "\n"
			i += 1
		src = src.left(target)
		var best := 1 << 30
		var best_rows := 1 << 30
		var rows := 0
		for rep in 3:
			var o := BLOutline.new().read(src)
			best = mini(best, o.time_us)
			var t0 := Time.get_ticks_usec()
			var m := BlockRows.build(src)
			best_rows = mini(best_rows, Time.get_ticks_usec() - t0)
			rows = m.rows.size()
		print("[f_blocks] timing: %d characters: outline %.1f ms, outline + rows + parser %.1f ms (%d rows)" % [target, best / 1000.0, best_rows / 1000.0, rows])
