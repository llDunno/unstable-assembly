class_name BlockHints
extends RefCounted
## Hints on a program (docs/plans/BLOCK_CODING.md 5.4). They state facts about the text and never score, nag or reward. All of them are
## worked out on the client from the outline and the client's own parse; the server is still the only judge. A hint is
## {id, line, text}. The built-in examples give none (tests/f_blocks_edit.gd), so a hint is worth reading when it shows up.
const KNOWN := ["inputs", "outputs", "state", "chip", "timer", "timer_stop", "time", "blocks", "factory", "game", "gfx", "print", "type", "tostring",
	"tonumber", "pairs", "ipairs", "next", "select", "unpack", "error", "assert", "pcall", "rawget", "rawset", "setmetatable", "getmetatable", "math",
	"string", "table", "vec", "bit", "rawequal", "rawlen", "xpcall", "_G", "arcade", "robot", "sound", "input", "screen", "w", "h", "ui"]
const MAX := 50   ## no program is shown more hints than this; the rest would only be noise, and a huge one must not freeze the editor
const EVENT_NAMES := ["on_input", "on_tick", "on_use", "on_timer", "on_game"]
static var _rx_bare: RegEx

static func _each(list: Array, cb: Callable) -> void:
	for nd in list:
		cb.call(nd)
		for b in nd.bodies: _each(b.nodes, cb)

static func _hint(id: String, line: int, text: String) -> Dictionary:
	return {"id": id, "line": line, "text": text}

static func _declared(ol: BLOutline, kind: String) -> Array:
	return BlockEdit.port_names(ol, kind)

## ctx: {wired_in: [names], wired_out: [names]} the ports of this chip that a wire uses now (from the server's wire list).
static func compute(model: BlockRows, ctx := {}) -> Array:
	var out: Array = []
	if model == null: return out
	var ol: BLOutline = model.outline
	var src: String = model.source_text()
	if ol.gave_up: return out
	if _rx_bare == null:
		_rx_bare = RegEx.new()
		_rx_bare.compile("^\\s*(?:not\\s+)?inputs\\s*(?:\\.\\s*([A-Za-z_][A-Za-z0-9_]*)|\\[[^\\]]*\\])\\s*$")
	# 1. the same event or function twice at the top level
	var seen := {}
	var lines_of := {}
	for nd in ol.nodes:
		if nd.kind == "function":
			var nm := ol.text_of(nd.name).strip_edges()
			if not lines_of.has(nm): lines_of[nm] = []
			lines_of[nm].append(nd.line)
	for nm in lines_of:
		var ls: Array = lines_of[nm]
		for i in ls.size() - 1:
			if out.size() >= MAX * 2: break
			out.append(_hint("twice", ls[i], "'%s' is defined again on line %d. Only the last one runs, the first one never does." % [BlockRows.clean(nm, 40), ls[ls.size() - 1]]))
	var has_on_timer: bool = lines_of.has("on_timer")
	var st := {"timer_calls": 0}
	var plain_timers: Array = []
	var writes: Array = []
	_each(ol.nodes, func(nd: Dictionary):
		match nd.kind:
			"if", "while":
				var conds: Array = nd.conds if nd.kind == "if" else [nd.cond]
				for c in conds:
					var m := _rx_bare.search(ol.text_of(c))
					if m != null:
						var what := ol.text_of(c).replace("not", "").strip_edges()
						out.append(_hint("bare_input", nd.line, "%s is a number, and 0 counts as true here. To test it write %s ~= 0." % [BlockRows.clean(what, 40), BlockRows.clean(what, 40)]))
			"repeat":
				var m2 := _rx_bare.search(ol.text_of(nd.cond))
				if m2 != null:
					var what2 := ol.text_of(nd.cond).replace("not", "").strip_edges()
					out.append(_hint("bare_input", nd.end_line, "%s is a number, and 0 counts as true here. To test it write %s ~= 0." % [BlockRows.clean(what2, 40), BlockRows.clean(what2, 40)]))
			"call":
				if ol.text_of(nd.callee).strip_edges() == "timer":
					st.timer_calls += 1
					var own := false
					for b in nd.bodies: if b.kind == "fn": own = true
					if not own: plain_timers.append(nd.line)
			"set":
				if nd.targets.size() == 1:
					var tgt := ol.text_of(nd.targets[0]).strip_edges()
					if tgt.begins_with("outputs.") and tgt.substr(8).is_valid_identifier(): writes.append([tgt.substr(8), nd.line])
	)
	# 4. timers and on_timer
	if not has_on_timer and not plain_timers.is_empty():
		out.append(_hint("timer_no_handler", plain_timers[0], "A timer is started here, but there is no 'when timer fires' block, so nothing happens when it ends."))
	if has_on_timer and int(st.timer_calls) == 0 and not _mentions_timer(ol):
		out.append(_hint("handler_no_timer", lines_of["on_timer"][0], "'when timer fires' never runs: no timer is started anywhere in this program."))
	# 5. an output that PORTS does not declare
	var outs := _declared(ol, "outputs")
	var reported := {}
	for w in writes:
		if reported.size() >= MAX: break
		if not outs.has(w[0]) and not reported.has(w[0]):
			reported[w[0]] = true
			out.append(_hint("undeclared_output", w[1], "Output '%s' is not in the PORTS OUT line. Without it the program uploads, but nothing is sent out of '%s'." % [BlockRows.clean(w[0], 40), BlockRows.clean(w[0], 40)]))
	# 5b. reading an input that PORTS IN does not declare: it is always nil
	if out.size() < MAX:
		var ins0 := _declared(ol, "inputs")
		var seen_in := {}
		var n_tok := ol.tk.size()
		for i in n_tok - 2:
			if ol.tk[i] != BLOutline.T_NAME or ol.tv[i] != "inputs": continue
			if i > 0 and ol.tk[i - 1] == BLOutline.T_SYM and ol.tv[i - 1] == ".": continue
			if ol.tk[i + 1] != BLOutline.T_SYM or ol.tv[i + 1] != "." or ol.tk[i + 2] != BLOutline.T_NAME: continue
			var nm_in: String = ol.tv[i + 2]
			if ins0.has(nm_in) or seen_in.has(nm_in): continue
			seen_in[nm_in] = true
			var what_in := "'inputs.%s' is not in the PORTS IN line, so nothing can be wired to it and it is always empty (nil)." % BlockRows.clean(nm_in, 40)
			if ins0.is_empty(): what_in = "'inputs.%s' is read here, but this program has no PORTS IN line, so nothing can be wired to it and it is always empty (nil)." % BlockRows.clean(nm_in, 40)
			out.append(_hint("undeclared_input", ol.line_of(ol.ts[i]), what_in))
			if out.size() >= MAX * 2: break
	# 6. ports nobody uses
	var body_text := _without_port_lines(src)
	var uses_out_idx := body_text.contains("outputs[") or body_text.contains("outputs [")
	var uses_in_idx := body_text.contains("inputs[") or body_text.contains("inputs [")
	var reads_inputs := uses_in_idx or body_text.contains("inputs.") or body_text.contains("inputs .") or lines_of.has("on_input")
	for row in model.rows:
		if row.type != "ports": continue
		var is_out: bool = row.node.ports == "outputs"
		if not is_out:
			if not reads_inputs and row.line == _first_ports_line(model, "inputs"):
				out.append(_hint("unused_port", row.line, "This program declares inputs but never reads one: nothing uses inputs.Name, and there is no 'when input changes' block."))
			continue
		for it in row.items:
			if it.t != "f": continue
			var nm: String = String(it.s).split(":")[0]
			if nm == "" or uses_out_idx: continue
			if not _has_word(body_text, nm):
				out.append(_hint("unused_port", row.line, "Output '%s' is declared but nothing in the program writes it." % BlockRows.clean(nm, 40)))
	# 7. while true without a way out
	_each(ol.nodes, func(nd: Dictionary):
		if nd.kind == "while" and ol.text_of(nd.cond).strip_edges() == "true":
			var has_exit := false
			for b in nd.bodies: if _has_exit(b.nodes): has_exit = true
			if not has_exit: out.append(_hint("while_true", nd.line, "This loop never ends and has no stop-loop or return, so the server will halt the chip when it runs out of its time budget."))
	)
	# 8. a wire would do
	var real: Array = []
	for nd in ol.nodes: if nd.kind != "comment": real.append(nd)
	if real.size() == 1 and real[0].kind == "function" and ol.text_of(real[0].name).strip_edges() == "on_input" and real[0].bodies.size() == 1:
		var inner: Array = []
		for nd2 in real[0].bodies[0].nodes: if nd2.kind != "comment": inner.append(nd2)
		if inner.size() == 1 and inner[0].kind == "set" and inner[0].exprs.size() == 1 and inner[0].targets.size() == 1:
			var tg := ol.text_of(inner[0].targets[0]).strip_edges()
			var ex := ol.text_of(inner[0].exprs[0]).strip_edges()
			var params := ol.text_of(real[0].params).replace(" ", "").split(",")
			if tg.begins_with("outputs.") and params.size() == 2 and ex == params[1] and params[1] != "":
				out.append(_hint("wire_would_do", real[0].line, "This program only copies an input to an output. A wire from the input to that output does the same without a chip."))
	# 3. names that are not defined anywhere
	if not model.tree.is_empty():
		var defined := {}
		var refs: Array = []
		_walk_ast(model.tree, defined, refs, 0)
		var shown := {}
		for r in refs:
			if shown.size() >= MAX: break
			var nm: String = r[0]
			if KNOWN.has(nm) or defined.has(nm) or shown.has(nm): continue
			shown[nm] = true
			out.append(_hint("unknown_name", r[1], "'%s' is not made anywhere in this program (no local, no set, not a known name). Check the spelling, or that the block that makes it is above this place." % BlockRows.clean(nm, 40)))
	# 10. a wire uses a port that the text no longer declares
	var ins := _declared(ol, "inputs")
	for nm in ctx.get("wired_in", []):
		if not ins.has(nm): out.append(_hint("wired_port", 1, "A wire is connected to input '%s'. After Upload that port is gone, and the wire stops working." % BlockRows.clean(str(nm), 40)))
	for nm in ctx.get("wired_out", []):
		if not outs.has(nm): out.append(_hint("wired_port", 1, "A wire is connected to output '%s'. After Upload that port is gone, and the wire stops working." % BlockRows.clean(str(nm), 40)))
	out.sort_custom(func(a, b): return a.line < b.line)
	if out.size() > MAX: out.resize(MAX)
	return out

static func _first_ports_line(model: BlockRows, kind: String) -> int:
	for row in model.rows:
		if row.type == "ports" and row.node.ports == kind: return row.line
	return -1

static func _mentions_timer(ol: BLOutline) -> bool:
	for i in ol.tk.size():
		if ol.tk[i] == BLOutline.T_NAME and ol.tv[i] == "timer": return true
	return false

static func _has_exit(list: Array) -> bool:
	for nd in list:
		if nd.kind == "break" or nd.kind == "return": return true
		for b in nd.bodies: if _has_exit(b.nodes): return true
	return false

static func _without_port_lines(src: String) -> String:
	var keep: PackedStringArray = []
	for l in src.split("\n"):
		if not l.strip_edges().begins_with("--@"): keep.append(l)
	return "\n".join(keep)

static func _has_word(text: String, w: String) -> bool:
	var from := 0
	while true:
		var i := text.find(w, from)
		if i < 0: return false
		var before := text.unicode_at(i - 1) if i > 0 else 32
		var after := text.unicode_at(i + w.length()) if i + w.length() < text.length() else 32
		if not (BLOutline._alpha(before) or BLOutline._digit(before)) and not (BLOutline._alpha(after) or BLOutline._digit(after)): return true
		from = i + 1
	return false

## Names that are made (assigned or declared as a function) and names that are only read: [name, line].
static func _walk_ast(n: Variant, defined: Dictionary, refs: Array, depth: int) -> void:
	if depth > 200: return
	if n is Array:
		for x in n: _walk_ast(x, defined, refs, depth + 1)
	elif n is Dictionary:
		var k: String = str(n.get("k", ""))
		if k == "assign":
			for t in n.targets:
				if t is Dictionary and t.get("k", "") == "global": defined[t.name] = true
		elif k == "global":
			refs.append([str(n.name), int(n.get("line", 0))])
		for key in n:
			if key == "v" or key == "vars": continue
			var v: Variant = n[key]
			if v is Array or v is Dictionary: _walk_ast(v, defined, refs, depth + 1)
