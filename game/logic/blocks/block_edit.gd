class_name BlockEdit
extends RefCounted
## Block edits as surgery on the program text (docs/plans/BLOCK_CODING.md section 4.3). Text is the only program: every
## function works out a few replacements of character ranges and gives back the new text. Nothing else in the text is touched.
## Every result is a Dictionary {ok, text, error, changed, sel}: sel is the offset of the changed block in the new text
## (-1 for none). Before a result is handed out it is checked: the blocks of the new text must be the blocks of the old text,
## with only the edited ones added, taken away or changed, and a program that the parser accepted must still be accepted.
const IND := 2
const MAX_PORTS := 16
const PORT_TYPES := ["number", "string", "vector"]

static func _fail(msg: String) -> Dictionary:
	return {"ok": false, "text": "", "error": msg, "changed": false, "sel": -1}

static func _same() -> Dictionary:
	return {"ok": true, "text": "", "error": "", "changed": false, "sel": -1}

# --- small text helpers ---
static func line_start(src: String, pos: int) -> int:
	if pos <= 0: return 0
	return src.rfind("\n", pos - 1) + 1

static func line_end(src: String, pos: int) -> int:
	var i := src.find("\n", pos)
	return src.length() if i < 0 else i

static func blank(src: String, a: int, b: int) -> bool:
	for i in range(a, b):
		var c := src.unicode_at(i)
		if c != 32 and c != 9 and c != 13: return false
	return true

static func line_indent(src: String, pos: int) -> int:
	var i := line_start(src, pos)
	var n := 0
	while i + n < src.length() and src.unicode_at(i + n) == 32: n += 1
	return n

static func sp(n: int) -> String:
	return " ".repeat(maxi(n, 0))

## First and last index of a block with the comments that belong to it. A comment on its own counts alone.
static func unit_idx(list: Array, idx: int) -> int:
	var i := idx
	if list[idx].kind != "comment":
		while i > 0 and list[i - 1].kind == "comment" and list[i - 1].attached: i -= 1
	return i

static func unit_range(list: Array, idx: int) -> Array:
	return [list[unit_idx(list, idx)].s, list[idx].e]

static func lines_of(src: String, a: int, b: int) -> Dictionary:
	var ls := line_start(src, a)
	var le := line_end(src, b)
	var front := blank(src, ls, a)
	var back := blank(src, b, le)
	return {"ls": ls, "le": le, "front": front, "back": back, "whole": front and back}

static func parses(text: String) -> bool:
	var ps := BLParser.new()
	ps.parse(text)
	return ps.error == ""

## kind -> how many, comments and unreadable text included.
static func counts_of(ol: BLOutline) -> Dictionary:
	var d := {}
	var st: Array = [ol.nodes]
	while not st.is_empty():
		for nd in st.pop_back():
			d[nd.kind] = int(d.get(nd.kind, 0)) + 1
			for b in nd.bodies: st.append(b.nodes)
	return d

static func counts_text(text: String) -> Dictionary:
	return counts_of(BLOutline.new().read(text))

static func _add_counts(a: Dictionary, b: Dictionary, sign: int) -> Dictionary:
	var d := a.duplicate()
	for k in b: d[k] = int(d.get(k, 0)) + sign * int(b[k])
	for k in d.keys(): if d[k] == 0: d.erase(k)
	return d

static func _clean_counts(d: Dictionary) -> Dictionary:
	var r := d.duplicate()
	for k in r.keys(): if r[k] == 0: r.erase(k)
	return r

# --- a piece of program to move, copy or insert ---
## {lines: [text], prot: [bool], main: line of the statement itself (after comments), counts}
static func extract(ol: BLOutline, a: int, b: int) -> Dictionary:
	var src := ol.src
	var L := lines_of(src, a, b)
	var ind := line_indent(src, a)
	var raw := src.substr(a, b - a).replace("\r", "")
	var parts := raw.split("\n")
	var prot := ol.inside_token_lines()
	var first_line := ol.line_of(a)
	var lines: Array = []
	var pr: Array = []
	for k in parts.size():
		var t: String = parts[k]
		var is_prot: bool = k > 0 and prot.has(first_line + k)
		if k > 0 and not is_prot:
			var n := 0
			while n < ind and n < t.length() and t.unicode_at(n) == 32: n += 1
			t = t.substr(n)
		lines.append(t); pr.append(is_prot)
	# the statement itself: the first line that is not a comment line at the start
	var main := 0
	var st := ol.src.substr(a, b - a)
	var nd_main := -1
	for k in lines.size():
		var tt: String = lines[k].strip_edges()
		if tt != "" and not tt.begins_with("--") and not pr[k]: nd_main = k; break
	if nd_main >= 0: main = nd_main
	var counts := counts_text("\n".join(PackedStringArray(lines)))
	return {"lines": lines, "prot": pr, "main": main, "counts": counts, "whole": L.whole}

static func clip_of_text(text: String) -> Dictionary:
	var lines: Array = []
	var pr: Array = []
	for t in text.replace("\r", "").split("\n"):
		lines.append(t); pr.append(false)
	var main := 0
	for k in lines.size():
		var tt: String = lines[k].strip_edges()
		if tt != "" and not tt.begins_with("--"): main = k; break
	return {"lines": lines, "prot": pr, "main": main, "counts": counts_text(text)}

static func clip_text(clip: Dictionary) -> String:
	return "\n".join(PackedStringArray(clip.lines))

## The clip as text with `ind` spaces on every line after the first (not inside long strings). main = offset of the statement.
static func render(clip: Dictionary, ind: int) -> Dictionary:
	var out := ""
	var main := 0
	var lines: Array = clip.lines
	var text0: String = lines[0] if not lines.is_empty() else ""
	if text0.begins_with("("): text0 = ";" + text0
	for k in lines.size():
		var t: String = text0 if k == 0 else lines[k]
		if k > 0:
			out += "\n"
			if not clip.prot[k] and t != "": t = sp(ind) + t
		if k == int(clip.main): main = out.length() + (1 if (k == 0 and text0 != lines[0]) else 0)
		out += t
	return {"text": out, "main": main}

# --- where things go ---
static func slot_indent(src: String, slot: Dictionary) -> int:
	var list: Array = slot.list
	var idx: int = slot.idx
	for k in [idx, idx - 1, idx + 1]:
		if k >= 0 and k < list.size():
			var u := unit_range(list, k)
			var ls := line_start(src, u[0])
			if blank(src, ls, u[0]): return line_indent(src, u[0])
	var owner: Variant = slot.get("owner")
	if owner == null: return 0
	return line_indent(src, owner.s) + IND

## The edit {s, e, t, sel} that puts a clip at slot {list, idx, body, owner}; idx in 0..list.size().
static func _insert_edit_lf(src: String, slot: Dictionary, clip: Dictionary) -> Dictionary:
	var list: Array = slot.list
	var idx: int = slot.idx
	while idx > 0 and idx < list.size() and list[idx - 1].kind == "comment" and list[idx - 1].attached: idx -= 1
	var ind := slot_indent(src, slot)
	var r := render(clip, ind)
	var text: String = r.text
	var owner: Variant = slot.get("owner")
	var body: Variant = slot.get("body")
	if list.is_empty():
		if owner == null:
			return {"s": 0, "e": src.length(), "t": text + "\n", "sel": r.main}
		var bs: int = body.s
		var be: int = body.e
		var between := src.substr(bs, be - bs)
		var owner_ind := line_indent(src, owner.s)
		var nl := between.find("\n")
		if nl >= 0:
			var p := bs + nl + 1
			return {"s": p, "e": p, "t": sp(ind) + text + "\n", "sel": ind + r.main}
		return {"s": bs, "e": be, "t": "\n" + sp(ind) + text + "\n" + sp(owner_ind), "sel": 1 + ind + r.main}
	if idx < list.size():
		var u := unit_range(list, idx)
		var L := lines_of(src, u[0], u[1])
		if L.front:
			return {"s": L.ls, "e": L.ls, "t": sp(ind) + text + "\n", "sel": ind + r.main}
		var ws: int = u[0]
		while ws > L.ls and (src.unicode_at(ws - 1) == 32 or src.unicode_at(ws - 1) == 9): ws -= 1
		return {"s": ws, "e": u[0], "t": "\n" + sp(ind) + text + "\n" + sp(ind), "sel": 1 + ind + r.main}
	var last := unit_range(list, list.size() - 1)
	var L2 := lines_of(src, last[0], last[1])
	if L2.back:
		if L2.le < src.length():
			return {"s": L2.le + 1, "e": L2.le + 1, "t": sp(ind) + text + "\n", "sel": ind + r.main}
		return {"s": last[1], "e": last[1], "t": "\n" + sp(ind) + text, "sel": 1 + ind + r.main}
	var we: int = last[1]
	while we < src.length() and (src.unicode_at(we) == 32 or src.unicode_at(we) == 9): we += 1
	var close_ind := (line_indent(src, owner.s) if owner != null else ind)
	return {"s": last[1], "e": we, "t": "\n" + sp(ind) + text + "\n" + sp(close_ind), "sel": 1 + ind + r.main}

## The same, with the line breaks the program already uses (a program that came with CR LF keeps them).
static func insert_edit(src: String, slot: Dictionary, clip: Dictionary) -> Dictionary:
	return _crlf(src, _insert_edit_lf(src, slot, clip))

static func _crlf(src: String, ed: Dictionary) -> Dictionary:
	if not src.contains("\r\n"): return ed
	var t: String = ed.t
	var before := t.left(int(ed.get("sel", 0))).count("\n")
	ed.t = t.replace("\n", "\r\n")
	if ed.has("sel"): ed.sel = int(ed.sel) + before
	return ed

## The edit that takes the block (and its comments) out. Whole lines go; on a shared line only the block and one gap.
static func delete_edit(src: String, list: Array, idx: int) -> Dictionary:
	var u := unit_range(list, idx)
	var L := lines_of(src, u[0], u[1])
	if L.whole:
		if L.le < src.length(): return {"s": L.ls, "e": L.le + 1, "t": ""}
		if L.ls > 1 and src.unicode_at(L.ls - 2) == 13: return {"s": L.ls - 2, "e": src.length(), "t": ""}
		if L.ls > 0: return {"s": L.ls - 1, "e": src.length(), "t": ""}
		return {"s": 0, "e": src.length(), "t": ""}
	var s: int = u[0]
	var e: int = u[1]
	if not L.back:
		while e < src.length() and (src.unicode_at(e) == 32 or src.unicode_at(e) == 9): e += 1
	else:
		while s > L.ls and (src.unicode_at(s - 1) == 32 or src.unicode_at(s - 1) == 9): s -= 1
	return {"s": s, "e": e, "t": ""}

# --- applying edits and checking the result ---
static func _apply(src: String, edits: Array) -> Variant:
	var es := edits.duplicate()
	es.sort_custom(func(x, y): return x.s > y.s)
	for i in es.size() - 1:
		if es[i + 1].e > es[i].s: return null
	var out := src
	for e in es: out = out.substr(0, e.s) + e.t + out.substr(e.e)
	return out

## Offset of a position of the old text in the new text.
static func _shift(edits: Array, pos: int, skip: Variant) -> int:
	var d := 0
	for e in edits:
		if is_same(e, skip): continue
		if e.e <= pos: d += e.t.length() - (e.e - e.s)
	return pos + d

static func _src_parses(ol: BLOutline) -> bool:
	if ol.parse_ok < 0: ol.parse_ok = 1 if parses(ol.src) else 0
	return ol.parse_ok == 1

static func _result(src: String, edits: Array, sel_edit: Variant, expect: Dictionary, old_counts: Dictionary, check_parse := true, old_ol: BLOutline = null) -> Dictionary:
	var out: Variant = _apply(src, edits)
	if out == null: return _fail("Those two places overlap.")
	var new_ol := BLOutline.new().read(out)
	var want := _clean_counts(_add_counts(old_counts, expect, 1))
	var got := _clean_counts(counts_of(new_ol))
	if want != got:
		return _fail("That would change other blocks, so it was not done.")
	var pre := {"ol": new_ol}
	if check_parse and (_src_parses(old_ol) if old_ol != null else parses(src)):
		var ps := BLParser.new()
		var tree := ps.parse(out)
		if ps.error != "":
			return _fail("That would make the program unreadable, so it was not done. A line that starts with ( may need a ; before it.")
		new_ol.parse_ok = 1
		pre.tree = tree
		pre.error = ps.error
	var sel := -1
	if sel_edit != null: sel = _shift(edits, sel_edit.s, sel_edit) + int(sel_edit.sel)
	return {"ok": true, "text": out, "error": "", "changed": out != src, "sel": sel, "pre": pre}

static func _ctx(ol: BLOutline) -> Dictionary:
	return counts_of(ol)

# --- the operations ---
static func _neg(d: Dictionary) -> Dictionary:
	var r := {}
	for k in d: r[k] = -int(d[k])
	return r

static func slot_of(row: Dictionary) -> Dictionary:
	return {"list": row.list, "idx": row.idx, "body": row.body, "owner": row.owner}

## The slot right behind a block (or its first place inside it, for `into`).
static func after_slot(row: Dictionary) -> Dictionary:
	return {"list": row.list, "idx": int(row.idx) + 1, "body": row.body, "owner": row.owner}

static func into_slot(body: Dictionary, owner: Dictionary) -> Dictionary:
	return {"list": body.nodes, "idx": 0, "body": body, "owner": owner}

## The clip is a return or a stop-loop block: it has to be the last block of its body.
static func _must_be_last(clip: Dictionary) -> bool:
	var lines: Array = clip.lines
	if lines.is_empty(): return false
	var t: String = String(lines[int(clip.main)]).strip_edges()
	if t == "break" or t.begins_with("break ") or t.begins_with("break;"): return true
	return t == "return" or t.begins_with("return ") or t.begins_with("return;") or t.begins_with("return(")

## True when real blocks (not only comments) come after the slot.
static func _blocks_after(slot: Dictionary) -> bool:
	var list: Array = slot.list
	for i in range(int(slot.idx), list.size()):
		if list[i].kind != "comment": return true
	return false

const LAST_MSG := "This must be the last block here: nothing can come after a return or a stop-loop block."

## Nothing may follow a return or break in the same body.
static func _can_follow(slot: Dictionary) -> bool:
	var list: Array = slot.list
	var i: int = mini(int(slot.idx), list.size()) - 1
	while i >= 0 and list[i].kind == "comment": i -= 1
	if i >= 0 and (list[i].kind == "return" or list[i].kind == "break"): return false
	return true

static func clip_from(ol: BLOutline, slot: Dictionary) -> Dictionary:
	var u := unit_range(slot.list, slot.idx)
	return extract(ol, u[0], u[1])

static func delete_block(ol: BLOutline, slot: Dictionary) -> Dictionary:
	var src := ol.src
	var clip := clip_from(ol, slot)
	var ed := delete_edit(src, slot.list, slot.idx)
	return _result(src, [ed], null, _neg(clip.counts), counts_of(ol), true, ol)

static func insert_clip(ol: BLOutline, slot: Dictionary, clip: Dictionary) -> Dictionary:
	if not _can_follow(slot): return _fail("Nothing can be placed after a return or a stop-loop block in the same place.")
	if _must_be_last(clip) and _blocks_after(slot): return _fail(LAST_MSG)
	var src := ol.src
	var ed := insert_edit(src, slot, clip)
	return _result(src, [ed], ed, clip.counts, counts_of(ol), true, ol)

static func duplicate_block(ol: BLOutline, slot: Dictionary) -> Dictionary:
	var clip := clip_from(ol, slot)
	var s2 := {"list": slot.list, "idx": int(slot.idx) + 1, "body": slot.body, "owner": slot.owner}
	return insert_clip(ol, s2, clip)

## Moves a block (with its comments) to `to`, a slot in the same program. Not into itself.
static func move_block(ol: BLOutline, from: Dictionary, to: Dictionary) -> Dictionary:
	var src := ol.src
	var u := unit_range(from.list, from.idx)
	var u0: int = unit_idx(from.list, from.idx)
	if to.list == from.list and int(to.idx) >= u0 and int(to.idx) <= int(from.idx) + 1: return _same()
	if not _can_follow(to): return _fail("Nothing can be placed after a return or a stop-loop block in the same place.")
	var clip := extract(ol, u[0], u[1])
	if _must_be_last(clip) and _blocks_after(to):
		var rest := false   # blocks that follow only because the block itself is still there do not count
		for i in range(int(to.idx), to.list.size()):
			if to.list[i].kind != "comment" and not is_same(to.list[i], from.list[from.idx]): rest = true
		if rest: return _fail(LAST_MSG)
	var ins := insert_edit(src, to, clip)
	if ins.s > u[0] and ins.s < u[1] or ins.e > u[0] and ins.e < u[1]: return _fail("A block cannot be moved into itself.")
	var del := delete_edit(src, from.list, from.idx)
	if ins.s < del.e and ins.e > del.s: return _fail("A block cannot be moved into itself.")
	return _result(src, [ins, del], ins, {}, counts_of(ol), true, ol)

# --- fields ---
static func field_text(ol: BLOutline, rng: Array) -> String:
	return ol.text_of(rng)

## "" when the text may stand in a field of this kind, else what is wrong (plain words).
static func check_field(kind: String, s: String) -> String:
	var t := s.strip_edges()
	match kind:
		"name", "ident", "port":
			if kind == "port": return check_port(t)
			if t == "": return "A name is needed here."
			if not t.is_valid_identifier() or BLLexer.KEYWORDS.has(t): return "A name is letters, digits and _ and does not start with a digit. It cannot be a word of the language like end or then."
			return ""
		"names", "params":
			if t == "": return "" if kind == "params" else "A name is needed here."
			for part in t.split(","):
				var q := part.strip_edges()
				if kind == "params" and q == "...": continue
				if not q.is_valid_identifier() or BLLexer.KEYWORDS.has(q): return "'%s' is not a name. Names are letters, digits and _, separated by commas." % q.left(30)
			return ""
		"fname":
			if t == "": return "A name is needed here."
			var rx := RegEx.new()
			rx.compile("^[A-Za-z_][A-Za-z0-9_]*(?:[.:][A-Za-z_][A-Za-z0-9_]*)*$")
			if rx.search(t) == null: return "A function name is letters, digits and _, and may have parts like a.b or a:b."
			for part in t.replace(":", ".").split("."): if BLLexer.KEYWORDS.has(part): return "'%s' is a word of the language and cannot be a name." % part
			return ""
		"comment":
			if t.contains("\n"): return "A comment is one line."
			return ""
	if t == "": return "" if kind == "list" else "This cannot be empty."
	var o := BLOutline.new().scan_only(t)
	if o.cs.size() > 0 and kind != "luatext": return "A comment (--) cannot go in here: it would hide the rest of the line."
	var depth := 0
	var stack: Array = []
	for i in o.tk.size():
		if o.tk[i] == BLOutline.T_BAD: return "That is not readable here."
		if o.tk[i] != BLOutline.T_SYM: continue
		var v: String = o.tv[i]
		if v == "(" or v == "[" or v == "{": stack.append(v)
		elif v == ")" or v == "]" or v == "}":
			var want := "(" if v == ")" else ("[" if v == "]" else "{")
			if stack.is_empty() or stack.back() != want: return "The brackets do not match: there is a %s too many." % v
			stack.pop_back()
		elif v == ";" and stack.is_empty(): return "A ; cannot go in here."
	if not stack.is_empty(): return "A bracket %s is still open." % stack.back()
	match kind:
		"expr", "callee":
			var src := "return (" + t + ")" if kind == "expr" else t + "()"
			if not parses(src): return "That is not one value. Check it for a missing operator or a stray comma."
		"list":
			if not parses("return " + t): return "That is not a list of values. Values are separated by commas."
		"targets":
			if not parses(t + " = nil"): return "That cannot be stored into. Use a name, or a table field like a.b."
	return ""

static func check_port(t: String) -> String:
	var kv := t.split(":")
	if kv.size() > 2 or kv[0] == "": return "A port is Name or Name:type."
	if not kv[0].is_valid_identifier() or BLLexer.KEYWORDS.has(kv[0]): return "Port names are plain letters, digits and _, not a word of the language."
	if kv.size() == 2 and kv[1] not in PORT_TYPES: return "The type is number, string or vector."
	return ""

## Replaces a field. kind and rng come from the row item. `extra` are more ranges that hold the same name and are renamed with it
## (the name in 'change by' stands twice: state.count = (state.count or 0) + 1).
static func set_field(ol: BLOutline, kind: String, rng: Array, new_text: String, extra := []) -> Dictionary:
	var src := ol.src
	var old := src.substr(rng[0], rng[1] - rng[0])
	var t := new_text.strip_edges() if kind != "luatext" else new_text
	if kind == "comment": t = t.replace("\n", " ")
	if t == old.strip_edges() and kind != "luatext": return _same()
	var msg := check_field(kind, t)
	if msg != "": return _fail(msg)
	var s: int = rng[0]
	var e: int = rng[1]
	var put := t
	if s == e and kind == "list" and t != "":   # a value where there was none: keep it apart from the word or bracket before and after it
		if s > 0 and not _is_gap(src.unicode_at(s - 1)): put = " " + put
		if s < src.length() and (BLOutline._alpha(src.unicode_at(s)) or BLOutline._digit(src.unicode_at(s))): put += " "
	if t == "" and kind == "list":   # a value taken away takes the gap in front of it along: "return 5" becomes "return"
		while s > 0 and (src.unicode_at(s - 1) == 32 or src.unicode_at(s - 1) == 9): s -= 1
	var ed := {"s": s, "e": e, "t": put, "sel": 0}
	var edits := [ed]
	for x in extra: edits.append({"s": x[0], "e": x[1], "t": t, "sel": 0})
	var counts := counts_of(ol)
	if kind == "luatext":
		var out: String = src.substr(0, s) + t + src.substr(e)
		return {"ok": true, "text": out, "error": "", "changed": out != src, "sel": s}
	return _result(src, edits, null, {}, counts, true, ol)

static func _is_gap(c: int) -> bool:
	return c == 32 or c == 9 or c == 10 or c == 13 or c == 40 or c == 44 or c == 123 or c == 91   # space, tab, line break, ( , { [

# --- else and else if ---
static func add_branch(ol: BLOutline, node: Dictionary, with_cond: bool) -> Dictionary:
	if node.kind != "if": return _fail("Else and else if go on an if block.")
	var src := ol.src
	var last: Dictionary = node.bodies.back()
	if last.kind == "else": return _fail("This if already ends with an else.")
	var pos: int = last.e
	var ind := line_indent(src, node.s)
	var text := "elseif true then\n" if with_cond else "else\n"
	var ls := line_start(src, pos)
	var ed: Dictionary
	if blank(src, ls, pos):
		ed = {"s": ls, "e": ls, "t": sp(ind) + text, "sel": ind}
	else:
		var ws := pos
		while ws > ls and (src.unicode_at(ws - 1) == 32 or src.unicode_at(ws - 1) == 9): ws -= 1
		ed = {"s": ws, "e": pos, "t": "\n" + sp(ind) + text + sp(ind), "sel": 1 + ind}
	ed = _crlf(src, ed)
	var out: Variant = _apply(src, [ed])
	var o2 := BLOutline.new().read(out)
	if counts_of(o2).get("lua", 0) > counts_of(ol).get("lua", 0): return _fail("That would change other blocks, so it was not done.")
	if _src_parses(ol) and not parses(out): return _fail("That would make the program unreadable, so it was not done.")
	return {"ok": true, "text": out, "error": "", "changed": true, "sel": ed.s + int(ed.sel)}

# --- PORTS ---
static func port_names(ol: BLOutline, kind: String) -> Array:
	var out: Array = []
	var st: Array = [ol.nodes]
	while not st.is_empty():
		for nd in st.pop_back():
			if nd.kind == "comment" and nd.ports == kind:
				var t := ol.src.substr(nd.s, nd.e - nd.s)
				var rest := t.substr(t.find(" ") + 1) if t.contains(" ") else ""
				for tok in rest.split(" ", false): out.append(String(tok).split(":")[0])
	return out

## Adds a port at the end of a PORTS line.
static func ports_add(ol: BLOutline, row: Dictionary) -> Dictionary:
	var kind: String = row.node.ports
	var have := port_names(ol, kind)
	if have.size() >= MAX_PORTS: return _fail("At most %d inputs and %d outputs." % [MAX_PORTS, MAX_PORTS])
	var all := port_names(ol, "inputs") + port_names(ol, "outputs")
	var base := "In" if kind == "inputs" else "Out"
	var n := 1
	while all.has("%s%d" % [base, n]): n += 1
	var pos: int = row.ports_end
	var ed := {"s": pos, "e": pos, "t": " %s%d" % [base, n], "sel": 0}
	return _result(ol.src, [ed], null, {}, counts_of(ol), true, ol)

static func ports_remove(ol: BLOutline, row: Dictionary) -> Dictionary:
	var toks: Array = []
	for it in row.items: if it.t == "f": toks.append(it)
	if toks.is_empty(): return _fail("There is no port to take away.")
	var last: Dictionary = toks.back()
	var s: int = last.rng[0]
	while s > row.node.s and ol.src.unicode_at(s - 1) == 32: s -= 1
	var ed := {"s": s, "e": last.rng[1], "t": "", "sel": 0}
	return _result(ol.src, [ed], null, {}, counts_of(ol), true, ol)

## A port name used twice in one kind (the server refuses it at upload).
static func port_taken(ol: BLOutline, kind: String, name: String, except: Array) -> bool:
	var n := 0
	var st: Array = [ol.nodes]
	while not st.is_empty():
		for nd in st.pop_back():
			if nd.kind == "comment" and nd.ports == kind:
				var t := ol.src.substr(nd.s, nd.e - nd.s)
				var base: int = nd.s + (t.find(" ") + 1 if t.contains(" ") else t.length())
				var rx := RegEx.new()
				rx.compile("[^ \\t\\r\\n]+")
				for m in rx.search_all(t.substr(base - nd.s)):
					if base + m.get_start() == except[0]: continue
					if m.get_string().split(":")[0] == name: n += 1
	return n > 0

## Applies a result to a CodeEdit as one undo step, touching only the characters that differ.
static func apply_to(code: CodeEdit, old_text: String, new_text: String) -> void:
	if old_text == new_text: return
	var n := mini(old_text.length(), new_text.length())
	var p := 0
	while p < n and old_text.unicode_at(p) == new_text.unicode_at(p): p += 1
	var q := 0
	while q < n - p and old_text.unicode_at(old_text.length() - 1 - q) == new_text.unicode_at(new_text.length() - 1 - q): q += 1
	var a := _lc(old_text, p)
	var b := _lc(old_text, old_text.length() - q)
	var ins := new_text.substr(p, new_text.length() - q - p)
	code.begin_complex_operation()
	code.select(a.x, a.y, b.x, b.y)
	if ins == "": code.delete_selection()
	else: code.insert_text_at_caret(ins)
	code.end_complex_operation()

static func _lc(text: String, pos: int) -> Vector2i:
	if pos <= 0: return Vector2i(0, 0)   # count(.., 0, 0) means "to the end" in Godot, so offset 0 must not go through it
	var line := text.count("\n", 0, pos)
	var col := pos - (text.rfind("\n", pos - 1) + 1 if pos > 0 else 0)
	return Vector2i(line, col)
