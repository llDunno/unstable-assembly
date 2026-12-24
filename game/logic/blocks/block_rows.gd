class_name BlockRows
extends RefCounted
## Turns the outline of a program (BLOutline) into the rows the block view draws. No drawing here, so it can be tested.
## Every word that is ours is in WORDS. Everything a player wrote (names, numbers, strings, comments, error text) comes
## through `clean()` and is only ever drawn as plain text: item type "f" (inset field), "m" (muted mono) or "note" (comment).
## Row: {type, depth, group, items, hint, line, end_line, [text], [err], [foot], [container]}
##   type   "block" (a statement), "sub" (else, else if, a function value), "foot" (closes a container), "comment", "ports",
##          "lua" (text the reader could not bound), "empty" (a body with nothing in it)
##   items  [{t: "w"|"f"|"m"|"tag"|"note", s: text, [rng: [s, e] range in the program, kind: what the field holds]}]
##   An item with `rng` is a field a player may edit (BlockEdit). Rows also carry node (the outline node), list/idx (where it sits),
##   body/owner (the body its list belongs to, null at top level); sub and empty rows carry into_body/into_owner instead.
const WORDS := ["IF", "THEN", "ELSE IF", "ELSE", "WHILE", "DO", "REPEAT", "UNTIL", "COUNT", "FROM", "TO", "STEP", "FOR EACH", "IN",
	"FUNCTION", "LOCAL FUNCTION", "LOCAL", "SET", "=", "SET OUTPUT", "REMEMBER", "AS", "CALL", "RETURN", "STOP LOOP", "START TIMER", "REPEAT EVERY",
	"STOP TIMER", "PRINT", "WHEN INPUT CHANGES", "EVERY TICK", "WHEN USED", "WHEN TIMER FIRES", "ON GAME EVENT", "PORTS IN", "PORTS OUT", "NEEDS TRUST",
	"LUA TEXT", "COMMENT", "NOTHING HERE YET", "START VALUE", "CHANGE", "BY", "IS"]
const EVENTS := {"on_input": "WHEN INPUT CHANGES", "on_tick": "EVERY TICK", "on_use": "WHEN USED", "on_timer": "WHEN TIMER FIRES", "on_game": "ON GAME EVENT"}
const MAX_FIELD := 1500
const MAX_LINES := 40
const MAX_ERR := 200
static var _bad_chars: RegEx

var outline: BLOutline
var rows: Array = []
var error := ""          ## the client's own parser said this about the whole program ("" when it reads fine)
var big := false
var tree: Dictionary = {}   ## the client's own parse (empty when the program does not parse)
var read_us := 0
var parse_us := 0
var _src := ""

## Player text made safe to draw: control and text direction characters become a small box, tabs two spaces, cut to a limit.
static func clean(s: String, max_len := MAX_FIELD) -> String:
	if _bad_chars == null:
		_bad_chars = RegEx.new()
		_bad_chars.compile("[\\x{1}-\\x{8}\\x{B}-\\x{1F}\\x{7F}\\x{80}-\\x{9F}\\x{61C}\\x{200B}-\\x{200F}\\x{202A}-\\x{202E}\\x{2066}-\\x{2069}\\x{FEFF}]")
	s = s.replace("\r", "").replace("\t", "  ")
	if s.length() > max_len: s = s.left(max_len) + " ..."
	if _bad_chars.search(s) != null: s = _bad_chars.sub(s, "\u25A1", true)
	var parts := s.split("\n")
	if parts.size() > MAX_LINES:
		s = "\n".join(parts.slice(0, MAX_LINES)) + "\n..."
	return s

static func explain(msg: String) -> String:
	msg = clean(msg, MAX_ERR)
	if msg.contains("unfinished string"): return msg + "\nA quote mark is missing at the end of a piece of text."
	if msg.contains("unfinished long"): return msg + "\nA long text or comment (between [[ and ]]) is never closed."
	if msg.contains("to close '(") or msg.contains("')' expected") or msg.contains("']' expected"): return msg + "\nA bracket is still open."
	if msg.contains("to close '{"): return msg + "\nA curly bracket is still open."
	if msg.contains("'end' expected"): return msg + "\nAn end is missing. Every if, for, while and function needs its own end."
	if msg.contains("'then' expected"): return msg + "\nAn if needs the word then after its test. To compare two things use == (two equal signs)."
	if msg.contains("'do' expected"): return msg + "\nA while or for needs the word do after its test."
	if msg.contains("near '='"): return msg + "\nTo compare two things use == (two equal signs); one = stores a value."
	return msg

## `pre` may hold the outline and the parse of exactly this text ({ol, tree, error}) that a block edit made while it checked its result.
static func build(text: String, pre := {}) -> BlockRows:
	var r := BlockRows.new()
	r._src = text
	if pre.has("ol") and pre.ol.src == text:
		r.outline = pre.ol
	else:
		r.outline = BLOutline.new().read(text)
	r.read_us = r.outline.time_us
	r._emit_list(r.outline.nodes, 0)
	if pre.has("tree") and pre.ol == r.outline:
		r.tree = pre.tree
		r._attach_error(str(pre.get("error", "")))
		r.outline.parse_ok = 1
		return r
	var t0 := Time.get_ticks_usec()
	var ps := BLParser.new()
	r.tree = ps.parse(text)
	r.parse_us = Time.get_ticks_usec() - t0
	r.outline.parse_ok = 1 if ps.error == "" else 0
	r._attach_error(ps.error)
	return r

# --- helpers ---
func _w(s: String) -> Dictionary: return {"t": "w", "s": s}
func _f(r: Array, kind := "expr") -> Dictionary: return {"t": "f", "s": _text(r), "rng": r, "kind": kind}
func _m(s: String) -> Dictionary: return {"t": "m", "s": clean(s)}

## The text of a range with the indent of its line taken off the following lines.
func _text(r: Array) -> String:
	var s := outline.text_of(r).strip_edges()
	if s.contains("\n"):
		var ls := _src.rfind("\n", r[0]) + 1
		var ind := 0
		while ls + ind < _src.length() and _src.unicode_at(ls + ind) == 32: ind += 1
		var lines := s.split("\n")
		for i in range(1, lines.size()):
			var l := lines[i]
			var k := 0
			while k < ind and k < l.length() and l.unicode_at(k) == 32: k += 1
			lines[i] = l.substr(k)
		s = "\n".join(lines)
	return clean(s)

func _span(rs: Array) -> Array:
	return [rs[0][0], rs[rs.size() - 1][1]]

func _row(type: String, depth: int, group: String, items: Array, nd: Dictionary, hint := "") -> Dictionary:
	var r := {"type": type, "depth": depth, "group": group, "items": items, "hint": hint, "line": nd.line, "end_line": nd.end_line, "node": nd}
	r.list = _ctx.list; r.idx = _ctx.idx; r.body = _ctx.body; r.owner = _ctx.owner
	rows.append(r)
	return r

var _ctx := {"list": [], "idx": 0, "body": null, "owner": null}

func _emit_list(list: Array, depth: int, body: Variant = null, owner: Variant = null) -> void:
	for i in list.size():
		_ctx = {"list": list, "idx": i, "body": body, "owner": owner}
		_emit(list[i], depth, _ctx)

func _emit(nd: Dictionary, depth: int, ctx: Dictionary) -> void:
	match nd.kind:
		"comment": _comment(nd, depth)
		"lua":
			var r := _row("lua", depth, "text", [], nd)
			r.text = _text([nd.s, nd.e])
			r.rng = [nd.s, nd.e]
		_:
			var h := _header(nd)
			var items: Array = h.items
			if nd.has("trail"):
				items.append({"t": "note", "s": _comment_text(nd.trail[0], nd.trail[1], false)})
			var hi := rows.size()
			var head := _row("block", depth, h.group, items, nd, h.hint)
			if nd.bodies.is_empty(): return
			head.container = true
			head.into_body = nd.bodies[0]; head.into_owner = nd
			for b in nd.bodies: _body(nd, b, depth)
			_ctx = ctx
			var foot := _row("foot", depth, h.group, h.get("foot", []), nd)
			head.foot = rows.size() - 1
			foot.head = hi

func _body(nd: Dictionary, b: Dictionary, depth: int) -> void:
	var r: Dictionary = {}
	match b.kind:
		"elseif": r = _row("sub", depth, "control", [_w("ELSE IF"), _f(nd.conds[b.cond]), _w("THEN")], nd, "elseif … then")
		"else": r = _row("sub", depth, "control", [_w("ELSE")], nd, "else")
		"fn": r = _row("sub", depth, "func", [_w("FUNCTION"), _m("("), _f(b.params, "params"), _m(")")], nd, "function(…)")
	if not r.is_empty(): r.into_body = b; r.into_owner = nd
	if b.nodes.is_empty():
		var e := _row("empty", depth + 1, "note", [_w("NOTHING HERE YET")], nd)
		e.into_body = b; e.into_owner = nd
	else: _emit_list(b.nodes, depth + 1, b, nd)

func _comment_text(s: int, e: int, long: bool) -> String:
	var t := _src.substr(s, e - s)
	if long:
		t = t.substr(2)
		var lvl := 0
		while lvl + 1 < t.length() and t.unicode_at(lvl + 1) == 61: lvl += 1
		t = t.substr(lvl + 2)
		if t.length() >= lvl + 2: t = t.left(t.length() - lvl - 2)
	else: t = t.substr(2)
	return clean(t.strip_edges())

func _comment(nd: Dictionary, depth: int) -> void:
	if nd.ports != "":
		var t := _src.substr(nd.s, nd.e - nd.s)
		var rest := t.substr(t.find(" ") + 1) if t.contains(" ") else ""
		var items: Array = [_w("PORTS IN" if nd.ports == "inputs" else "PORTS OUT")]
		var n := 0
		var pos: int = nd.s + (t.find(" ") + 1 if t.contains(" ") else t.length())
		var rx := RegEx.new()
		rx.compile("[^ \\t\\r\\n]+")
		for m in rx.search_all(t.substr(pos - nd.s)):
			n += 1
			if n > 16: break
			items.append({"t": "f", "s": clean(m.get_string(), 60), "rng": [pos + m.get_start(), pos + m.get_end()], "kind": "port"})
		var pr := _row("ports", depth, "ports", items, nd, "--@" + nd.ports)
		pr.ports_end = nd.s + t.rstrip(" \t\r").length()
		return
	var cit := {"t": "note", "s": _comment_text(nd.s, nd.e, nd.long)}
	if not nd.long:
		var cs: int = nd.s + 2
		while cs < nd.e and _src.unicode_at(cs) == 32: cs += 1
		var ce: int = nd.e
		while ce > cs and (_src.unicode_at(ce - 1) == 32 or _src.unicode_at(ce - 1) == 13): ce -= 1
		cit.rng = [cs, ce]; cit.kind = "comment"
	_row("comment", depth, "note", [cit], nd)

# --- the header of a statement ---
func _join_exprs(rs: Array) -> Array:
	return [] if rs.is_empty() else [{"t": "f", "s": _text(_span(rs)), "rng": _span(rs), "kind": "list"}]

## One list field for values (call arguments, return values). With none yet it is an empty field at the place where they go.
func _list_item(rs: Array, at: int) -> Dictionary:
	if rs.is_empty(): return {"t": "f", "s": "", "rng": [at, at], "kind": "list", "empty": true}
	return {"t": "f", "s": _text(_span(rs)), "rng": _span(rs), "kind": "list"}

func _is_fn_arg(nd: Dictionary, r: Array) -> Variant:
	for b in nd.bodies:
		if b.kind == "fn" and b.s >= r[0] and b.e <= r[1] and _src.substr(r[0], 8) == "function": return b
	return null

func _arg_items(nd: Dictionary, args: Array) -> Array:
	var items: Array = []
	for a in args:
		var fn: Variant = _is_fn_arg(nd, a)
		if fn != null: items.append(_m("function(" + _text(fn.params) + ")"))
		else: items.append(_f(a))
	return items

func _names_item(rs: Array) -> Dictionary:
	var sp := _span(rs)
	return {"t": "f", "s": clean(", ".join(PackedStringArray(rs.map(func(r): return outline.text_of(r))))), "rng": sp, "kind": "names"}

## The range of the name in a match of the two regexes below (the first group that took part).
static func _group_range(base: int, m: RegExMatch) -> Array:
	for g in range(1, m.get_group_count() + 1):
		if m.get_start(g) >= 0: return [base + m.get_start(g), base + m.get_end(g)]
	return [base, base]

static var _rxs := {}
static func _rx_start(key: String) -> RegEx:
	return _cached_rx("start:" + key, "^state\\s*\\.\\s*(" + key + ")\\s+or\\s+")
static func _rx_change(key: String) -> RegEx:
	return _cached_rx("change:" + key, "^(?:\\(\\s*state\\s*\\.\\s*(" + key + ")\\s+or\\s+0\\s*\\)|state\\s*\\.\\s*(" + key + "))\\s*\\+\\s*")
static func _cached_rx(k: String, pat: String) -> RegEx:
	if not _rxs.has(k):
		var r := RegEx.new()
		r.compile(pat)
		_rxs[k] = r
	return _rxs[k]

func _header(nd: Dictionary) -> Dictionary:
	var items: Array = []
	var group := "action"
	var hint := ""
	var foot: Array = []
	match nd.kind:
		"if":
			group = "control"; hint = "if … then"
			items = [_w("IF"), _f(nd.conds[0]), _w("THEN")]
		"while":
			group = "control"; hint = "while … do"
			items = [_w("WHILE"), _f(nd.cond), _w("DO")]
		"repeat":
			group = "control"; hint = "repeat … until"
			items = [_w("REPEAT")]
			foot = [_w("UNTIL"), _f(nd.cond)]
		"do":
			group = "control"; hint = "do … end"
			items = [_w("DO")]
		"for_num":
			group = "control"; hint = "for i = a, b do"
			items = [_w("COUNT"), _f(nd.ivar, "name"), _w("FROM"), _f(nd.a), _w("TO"), _f(nd.b)]
			if nd.c != null: items.append_array([_w("STEP"), _f(nd.c)])
		"for_in":
			group = "control"; hint = "for k, v in … do"
			items = [_w("FOR EACH"), _names_item(nd.names), _w("IN")]
			items.append_array(_join_exprs(nd.exprs))
		"function":
			var name := outline.text_of(nd.name)
			if EVENTS.has(name):
				group = "event"; hint = "function " + name
				items = [_w(EVENTS[name]), _m("("), _f(nd.params, "params"), _m(")")]
			else:
				group = "func"; hint = "function " + name.left(30)
				items = [_w("FUNCTION"), _f(nd.name, "fname"), _m("("), _f(nd.params, "params"), _m(")")]
		"local_function":
			group = "func"; hint = "local function"
			items = [_w("LOCAL FUNCTION"), _f(nd.name, "name"), _m("("), _f(nd.params, "params"), _m(")")]
		"local":
			group = "data"; hint = "local"
			items = [_w("LOCAL"), _names_item(nd.names)]
			if not nd.exprs.is_empty():
				items.append(_w("="))
				items.append_array(_join_exprs(nd.exprs))
		"set":
			group = "data"
			var tgt := outline.text_of(_span(nd.targets)).strip_edges()
			var t0: int = nd.targets[0][0]
			if nd.targets.size() == 1 and nd.exprs.size() == 1 and tgt.begins_with("outputs.") and tgt.substr(8).is_valid_identifier():
				hint = tgt + " = …"
				items = [_w("SET OUTPUT"), {"t": "f", "s": clean(tgt.substr(8), 60), "rng": [t0 + 8, nd.targets[0][1]], "kind": "ident"}, _w("TO"), _f(nd.exprs[0])]
			elif nd.targets.size() == 1 and nd.exprs.size() == 1 and tgt.begins_with("state.") and tgt.substr(6).is_valid_identifier():
				var key := tgt.substr(6)
				var kit := {"t": "f", "s": clean(key, 60), "rng": [t0 + 6, nd.targets[0][1]], "kind": "ident"}
				var ex: Array = nd.exprs[0]
				var etxt := outline.text_of(ex)
				var m1 := _rx_start(key).search(etxt)
				var m2 := _rx_change(key).search(etxt)
				if m2 != null and etxt.length() > m2.get_end():
					hint = "state." + key + " = … + n"
					kit["rng2"] = [_group_range(ex[0], m2)]   # the name inside the sum is renamed with the one in front
					items = [_w("CHANGE"), kit, _w("BY"), _f([ex[0] + m2.get_end(), ex[1]])]
				elif m1 != null and etxt.length() > m1.get_end():
					hint = "state." + key + " or …"
					kit["rng2"] = [_group_range(ex[0], m1)]
					items = [_w("START VALUE"), kit, _w("IS"), _f([ex[0] + m1.get_end(), ex[1]])]
				else:
					hint = tgt + " = …"
					items = [_w("REMEMBER"), kit, _w("AS"), _f(ex)]
			else:
				hint = "="
				items = [_w("SET"), _f(_span(nd.targets), "targets"), _w("=")]
				items.append_array(_join_exprs(nd.exprs))
		"call":
			var callee := outline.text_of(nd.callee).strip_edges()
			var args: Array = nd.args
			if callee == "timer" and (args.size() == 2 or args.size() == 3) and _is_fn_arg(nd, args[args.size() - 1]) == null:
				hint = "timer(…)"
				if args.size() == 3 and outline.text_of(args[2]).strip_edges() == "true":
					items = [_w("REPEAT EVERY"), _f(args[1]), _w("AS"), _f(args[0])]
				else:
					items = [_w("START TIMER"), _f(args[0]), _w("IN"), _f(args[1])]
			elif callee == "timer_stop" and args.size() == 1:
				hint = "timer_stop(…)"
				items = [_w("STOP TIMER"), _f(args[0])]
			elif callee == "print" and not args.is_empty():
				hint = "print(…)"
				items = [_w("PRINT")]
				items.append_array(_join_exprs(args))
			else:
				hint = callee.left(40) + "(…)"
				items = [_w("CALL"), _f(nd.callee, "callee")]
				var has_fn := false
				for a in args: if _is_fn_arg(nd, a) != null: has_fn = true
				if not has_fn and (not args.is_empty() or int(nd.get("args_at", -1)) >= 0):
					items.append(_list_item(args, int(nd.args_at)))   # one list field, also when there is no argument yet
				else: items.append_array(_arg_items(nd, args))
				if callee.begins_with("game.") or callee.begins_with("game:"): items.append({"t": "tag", "s": "NEEDS TRUST"})
		"return":
			group = "flow"; hint = "return"
			items = [_w("RETURN"), _list_item(nd.exprs, int(nd.get("exprs_at", -1)))]
		"break":
			group = "flow"; hint = "break"
			items = [_w("STOP LOOP")]
	return {"items": items, "group": group, "hint": hint, "foot": foot}

# --- errors ---
func _attach_error(msg: String) -> void:
	error = ""
	var luas: Array = []
	for r in rows: if r.type == "lua": luas.append(r)
	if msg == "":
		for r in luas: r.err = "The block view cannot read this part, but it may still run. It stays exactly as written."
		return
	var rx := RegEx.new()
	rx.compile("^line (\\d+)")
	var m := rx.search(msg)
	var ln := int(m.get_string(1)) if m else -1
	var text := explain(msg)
	var best: Variant = null
	var span := 1 << 30
	for r in luas:
		if ln >= r.line and ln <= r.end_line:
			best = r; break
	if best == null:
		for r in luas:   # the parser notices a broken statement at the line after it: the nearest one before
			if r.line <= ln: best = r
	if best == null:
		for r in rows:
			if r.type == "block" and ln >= r.line and ln <= r.end_line and r.end_line - r.line < span:
				best = r; span = r.end_line - r.line
	if best == null and not luas.is_empty(): best = luas[0]
	if best == null: error = text
	else: best.err = text
	for r in luas:
		if not r.has("err"): r.err = "Not readable as blocks. It stays exactly as written."

func source_text() -> String: return _src

func count_type(type: String) -> int:
	var n := 0
	for r in rows: if r.type == type: n += 1
	return n
