class_name BLOutline
extends RefCounted
## Second reader of BlockLua text for the block view. Client side only, the server never loads it.
## It has its own scanner that keeps what BLLexer throws away (the start and end offset of every token, and the comments)
## and it finds statements without building an expression tree. Every character of the text belongs to exactly one node
## or to the white space between nodes, so reading can never change or lose text.
##
## A node is a Dictionary:
##   kind      "if" "while" "repeat" "do" "for_num" "for_in" "function" "local_function" "local" "set" "call" "return" "break"
##             "comment" (a comment of its own) "lua" (text the reader could not bound; it is shown as plain text)
##   s, e      character range [s, e) of the whole statement, a comment after it on its last line and a trailing ";" included
##   line, end_line   first and last line (1-based)
##   bodies    Array of {kind, s, e, nodes, [cond], [params]}; the nodes inside, comments included. Function values in
##             arguments (timer("t", 1, false, function() ... end)) are bodies of their statement too
##   and per kind the ranges [s, e] of the header fields: conds, cond, var/a/b/c, names, exprs, targets, name, params, callee, args
## The statement kinds and line numbers agree with BLParser (tests/f_blocks.gd).
const MAX_NEST := 40
const T_EOF := 0
const T_NAME := 1
const T_NUM := 2
const T_STR := 3
const T_SYM := 4
const T_BAD := 5
const BINOPS := {"or": 1, "and": 1, "<": 1, ">": 1, "<=": 1, ">=": 1, "~=": 1, "==": 1, "..": 1, "+": 1, "-": 1, "*": 1, "/": 1, "%": 1, "^": 1}
const SINGLES := "+-*/%^#<>=(){}[];:,."

var src := ""
var nodes: Array = []
var time_us := 0
var gave_up := false
var parse_ok := -1       ## 1 / 0 when the client's parser has said whether the text parses (set by BlockRows.build and BlockEdit), -1 not asked yet
var tokens := 0
# tokens: kind, start, end, first line, last line, text of names and symbols
var tk := PackedInt32Array()
var ts := PackedInt32Array()
var te := PackedInt32Array()
var tl := PackedInt32Array()
var tel := PackedInt32Array()
var tv: Array = []
var line_starts := PackedInt32Array()
# comments
var cs := PackedInt32Array()
var ce := PackedInt32Array()
var cl := PackedInt32Array()
var cel := PackedInt32Array()
var c_long: Array = []
var p := 0
var bad := false
var _nest := 0
var _steps := 0
var _depth_hits := 0          ## how often the nesting limit was met
var _dead := {}               ## statement starts (token index) that failed for a reason of their own: they are not read again
var _after_end := PackedInt32Array()     ## per token: how many `end` tokens come at or after it (a block statement with none cannot be closed)
var _after_until := PackedInt32Array()   ## the same for `until`
var _max_steps := 0
var _blist: Array = []

func read(text: String) -> BLOutline:
	var t0 := Time.get_ticks_usec()
	src = text
	_scan()
	tokens = tk.size()
	_count_closers()
	_max_steps = 20000 + tokens * 30
	p = 0
	var top := _block(true)
	nodes = _with_comments(top, 0, src.length() + 1)
	_mark_attached(nodes)
	time_us = Time.get_ticks_usec() - t0
	return self

func _count_closers() -> void:
	var n := tk.size()
	_after_end.resize(n + 1)
	_after_until.resize(n + 1)
	var e := 0
	var u := 0
	_after_end[n] = 0
	_after_until[n] = 0
	for i in range(n - 1, -1, -1):
		if tk[i] == T_SYM:
			if tv[i] == "end": e += 1
			elif tv[i] == "until": u += 1
		_after_end[i] = e
		_after_until[i] = u

# --- scanner ---
func _tok(kind: int, s: int, e: int, line: int, val: String, end_line := -1) -> void:
	tk.append(kind); ts.append(s); te.append(e); tl.append(line); tel.append(line if end_line < 0 else end_line); tv.append(val)

func _comment(s: int, e: int, line: int, end_line: int, long: bool) -> void:
	cs.append(s); ce.append(e); cl.append(line); cel.append(end_line); c_long.append(long)

static func _alpha(c: int) -> bool: return (c >= 97 and c <= 122) or (c >= 65 and c <= 90) or c == 95
static func _digit(c: int) -> bool: return c >= 48 and c <= 57
static func _hex(c: int) -> bool: return _digit(c) or (c >= 97 and c <= 102) or (c >= 65 and c <= 70)

func _scan() -> void:
	var s := src
	var n := s.length()
	var i := 0
	var line := 1
	line_starts.append(0)
	while i < n:
		var c := s.unicode_at(i)
		if c == 10:
			line += 1; i += 1; line_starts.append(i); continue
		if c == 32 or c == 9 or c == 13: i += 1; continue
		if c == 45 and i + 1 < n and s.unicode_at(i + 1) == 45:
			var st := i
			i += 2
			if i < n and s.unicode_at(i) == 91:
				var lvl := BLLexer._long_level(s, i)
				if lvl >= 0:
					var close := "]" + "=".repeat(lvl) + "]"
					var f := s.find(close, i + lvl + 2)
					if f < 0:
						_tok(T_BAD, st, n, line, "", line + s.count("\n", st, n))
						_nl_starts(st, n)
						line += s.count("\n", st, n); i = n; continue
					var endp := f + close.length()
					var nl := s.count("\n", st, endp)
					_comment(st, endp, line, line + nl, true)
					_nl_starts(st, endp)
					line += nl; i = endp; continue
			var e2 := s.find("\n", i)
			if e2 < 0: e2 = n
			var ee := e2
			if ee > i and s.unicode_at(ee - 1) == 13: ee -= 1
			_comment(st, ee, line, line, false)
			i = e2; continue
		if _alpha(c):
			var j := i + 1
			while j < n and (_alpha(s.unicode_at(j)) or _digit(s.unicode_at(j))): j += 1
			var w := s.substr(i, j - i)
			_tok(T_SYM if BLLexer.KEYWORDS.has(w) else T_NAME, i, j, line, w)
			i = j; continue
		if _digit(c) or (c == 46 and i + 1 < n and _digit(s.unicode_at(i + 1))):
			var j := i
			var ok := true
			if c == 48 and i + 1 < n and (s.unicode_at(i + 1) == 120 or s.unicode_at(i + 1) == 88):
				j = i + 2
				while j < n and _hex(s.unicode_at(j)): j += 1
				if j == i + 2: ok = false
			else:
				while j < n and _digit(s.unicode_at(j)): j += 1
				if j < n and s.unicode_at(j) == 46:
					j += 1
					while j < n and _digit(s.unicode_at(j)): j += 1
				if j < n and (s.unicode_at(j) == 101 or s.unicode_at(j) == 69):
					var k := j + 1
					if k < n and (s.unicode_at(k) == 43 or s.unicode_at(k) == 45): k += 1
					if k < n and _digit(s.unicode_at(k)):
						while k < n and _digit(s.unicode_at(k)): k += 1
						j = k
					else: ok = false
			if j < n and (_alpha(s.unicode_at(j)) or (s.unicode_at(j) == 46 and j + 1 < n and _digit(s.unicode_at(j + 1)))): ok = false
			if ok: _tok(T_NUM, i, j, line, "")
			else:
				while j < n and (_alpha(s.unicode_at(j)) or _digit(s.unicode_at(j)) or s.unicode_at(j) == 46): j += 1
				_tok(T_BAD, i, maxi(j, i + 1), line, "")
				j = maxi(j, i + 1)
			i = j; continue
		if c == 34 or c == 39:
			var j := i + 1
			var l2 := line
			var closed := false
			while j < n:
				var d := s.unicode_at(j)
				if d == c: j += 1; closed = true; break
				if d == 10: break
				if d == 92:
					j += 1
					if j >= n: break
					if s.unicode_at(j) == 10: l2 += 1; line_starts.append(j + 1)
				j += 1
			j = mini(j, n)
			if closed: _tok(T_STR, i, j, line, "", l2); line = l2
			else: _tok(T_BAD, i, j, line, "", l2); line = l2
			i = j; continue
		if c == 91:
			var lvl := BLLexer._long_level(s, i)
			if lvl >= 0:
				var close := "]" + "=".repeat(lvl) + "]"
				var f := s.find(close, i + lvl + 2)
				if f < 0:
					var nl0 := s.count("\n", i, n)
					_tok(T_BAD, i, n, line, "", line + nl0)
					_nl_starts(i, n)
					line += nl0; i = n; continue
				var endp := f + close.length()
				var nl := s.count("\n", i, endp)
				_tok(T_STR, i, endp, line, "", line + nl)
				_nl_starts(i, endp)
				line += nl; i = endp; continue
		if c == 46 and s.substr(i, 3) == "...": _tok(T_SYM, i, i + 3, line, "..."); i += 3; continue
		var two := s.substr(i, 2)
		if two == "==" or two == "~=" or two == "<=" or two == ">=" or two == "..":
			_tok(T_SYM, i, i + 2, line, two); i += 2; continue
		if SINGLES.contains(char(c)): _tok(T_SYM, i, i + 1, line, char(c)); i += 1; continue
		_tok(T_BAD, i, i + 1, line, ""); i += 1
	_tok(T_EOF, n, n, line, "<eof>")

## Records the start of every line inside [a, b) (after the first one) for the columns of recovery.
func _nl_starts(a: int, b: int) -> void:
	var f := src.find("\n", a)
	while f >= 0 and f < b:
		line_starts.append(f + 1)
		f = src.find("\n", f + 1)

# --- helpers of the parser ---
func _sym(s: String) -> bool: return tk[p] == T_SYM and tv[p] == s
func _accept(s: String) -> bool:
	if tk[p] == T_SYM and tv[p] == s: p += 1; return true
	return false
func _expect(s: String) -> void:
	if not bad and not _accept(s): bad = true
func _name() -> void:
	if bad: return
	if tk[p] != T_NAME: bad = true; return
	p += 1
func _at_block_end() -> bool:
	if tk[p] == T_EOF: return true
	if tk[p] != T_SYM: return false
	var v: String = tv[p]
	return v == "end" or v == "else" or v == "elseif" or v == "until"
func _rng(a: int) -> Array: return [ts[a], te[p - 1]]

func _node(kind: String) -> Dictionary:
	return {"kind": kind, "s": ts[p], "e": ts[p], "line": tl[p], "end_line": tl[p], "bodies": []}

func _done(nd: Dictionary) -> Dictionary:
	nd.e = te[p - 1]
	nd.end_line = tel[p - 1]
	return nd

# --- blocks and statements ---
func _block(top: bool) -> Array:
	var out: Array = []
	_nest += 1
	if _nest > MAX_NEST: bad = true; _depth_hits += 1
	while not bad:
		if tk[p] == T_EOF: break
		if not top and _at_block_end(): break
		var save := p
		if _sym(";"):
			p += 1
			if not out.is_empty():
				out.back().e = te[save]
				out.back().end_line = tl[save]
			else:
				out.append({"kind": "lua", "s": ts[save], "e": te[save], "line": tl[save], "end_line": tl[save], "bodies": []})
			continue
		var st: Variant = _statement()
		if bad:
			if gave_up:
				if top:
					bad = false
					out.append(_lua_node(save, tk.size() - 2 if tk.size() > 1 else 0, true))
					p = tk.size() - 1
				break
			bad = false
			st = _recover(save)
		else:
			while _sym(";"):
				st.e = te[p]; p += 1
			_attach_trail(st)
		out.append(st)
	_nest -= 1
	return out

func _statement() -> Variant:
	_steps += 1
	if _steps > _max_steps:
		gave_up = true; bad = true; return null
	# A statement that failed for a reason of its own (not because the nesting limit was met, which depends on where it is read) fails
	# the same way every time it is read again, which every level above it does when it recovers: it is remembered, and not read again.
	if _dead.has(p):
		bad = true; return null
	var start := p
	var hits := _depth_hits
	_blist.append([])
	var nd: Variant = _statement_inner()
	var bodies: Array = _blist.pop_back()
	if nd is Dictionary and not bad: nd.bodies = bodies
	if bad and not gave_up and _depth_hits == hits: _dead[start] = true
	return nd

func _statement_inner() -> Variant:
	if tk[p] == T_SYM:
		# a statement that opens a block needs a closing word later in the text: when there is none it cannot be read, and its body is
		# not read to find that out (400 unclosed ifs would otherwise be read again by every level above each of them)
		match tv[p]:
			"if", "while", "do", "for", "function":
				if _after_end[p] == 0: bad = true; return null
			"repeat":
				if _after_until[p] == 0: bad = true; return null
		match tv[p]:
			"if": return _if_stat()
			"while":
				var nd := _node("while")
				p += 1
				nd.cond = _expr_range()
				_expect("do")
				var bs := te[p - 1]
				var inner := _block(false)
				var be := ts[p]
				_expect("end")
				if bad: return null
				_add_body("do", bs, be, inner)
				return _done(nd)
			"do":
				var nd := _node("do")
				p += 1
				var bs := te[p - 1]
				var inner := _block(false)
				var be := ts[p]
				_expect("end")
				if bad: return null
				_add_body("do", bs, be, inner)
				return _done(nd)
			"for": return _for_stat()
			"repeat":
				var nd := _node("repeat")
				p += 1
				var bs := te[p - 1]
				var inner := _block(false)
				var be := ts[p]
				_expect("until")
				if bad: return null
				_add_body("repeat", bs, be, inner)
				nd.cond = _expr_range()
				if bad: return null
				return _done(nd)
			"function":
				var nd := _node("function")
				p += 1
				var a := p
				_name()
				while not bad and (_sym(".") or _sym(":")):
					var colon := _sym(":")
					p += 1
					_name()
					if colon: break
				if bad: return null
				nd.name = _rng(a)
				var body := _func_rest()
				if bad: return null
				nd.params = body.params
				body.kind = "func"
				_blist.back().append(body)
				return _done(nd)
			"local":
				p += 1
				if _sym("function"):
					var lf := _node("local_function")
					lf.s = ts[p - 1]; lf.line = tl[p - 1]
					p += 1
					var a := p
					_name()
					if bad: return null
					lf.name = _rng(a)
					var body := _func_rest()
					if bad: return null
					lf.params = body.params
					body.kind = "func"
					_blist.back().append(body)
					return _done(lf)
				var nd := _node("local")
				nd.s = ts[p - 1]; nd.line = tl[p - 1]
				var names: Array = []
				while true:
					var a := p
					_name()
					if bad: return null
					names.append(_rng(a))
					if not _accept(","): break
				nd.names = names
				nd.exprs = []
				if _accept("="): nd.exprs = _exprlist()
				if bad: return null
				return _done(nd)
			"return":
				var nd := _node("return")
				p += 1
				nd.exprs = []
				nd.exprs_at = te[p - 1]
				if not _at_block_end() and not _sym(";"): nd.exprs = _exprlist()
				if bad: return null
				return _done(nd)
			"break":
				var nd := _node("break")
				p += 1
				return _done(nd)
	return _expr_stat()

func _if_stat() -> Variant:
	var nd := _node("if")
	p += 1
	var conds: Array = []
	var cond_i := 0
	var kind := "then"
	conds.append(_expr_range())
	_expect("then")
	if bad: return null
	var bs := te[p - 1]
	while true:
		var inner := _block(false)
		if bad: return null
		var be := ts[p]
		var b := _add_body(kind, bs, be, inner)
		if kind != "else": b.cond = cond_i
		if _sym("elseif"):
			p += 1
			conds.append(_expr_range())
			cond_i += 1
			kind = "elseif"
			_expect("then")
			if bad: return null
			bs = te[p - 1]
		elif _sym("else"):
			p += 1
			kind = "else"
			bs = te[p - 1]
		else:
			_expect("end")
			break
	if bad: return null
	nd.conds = conds
	return _done(nd)

func _for_stat() -> Variant:
	var nd := _node("for_num")
	p += 1
	var a := p
	_name()
	if bad: return null
	var first := _rng(a)
	if _sym("="):
		p += 1
		nd.ivar = first
		nd.a = _expr_range()
		_expect(",")
		nd.b = _expr_range()
		nd.c = null
		if _accept(","): nd.c = _expr_range()
	else:
		nd.kind = "for_in"
		var names: Array = [first]
		while _accept(","):
			var a2 := p
			_name()
			if bad: return null
			names.append(_rng(a2))
		nd.names = names
		_expect("in")
		nd.exprs = _exprlist()
	_expect("do")
	if bad: return null
	var bs := te[p - 1]
	var inner := _block(false)
	var be := ts[p]
	_expect("end")
	if bad: return null
	_add_body("do", bs, be, inner)
	return _done(nd)

func _expr_stat() -> Variant:
	var nd := _node("call")
	var info := _suffixed()
	if bad: return null
	if _sym("=") or _sym(","):
		nd.kind = "set"
		var targets: Array = [[info.s, info.e]]
		var ok: bool = info.last == "name" or info.last == "index"
		while _accept(","):
			var t := _suffixed()
			if bad: return null
			targets.append([t.s, t.e])
			if not (t.last == "name" or t.last == "index"): ok = false
		_expect("=")
		if bad or not ok: bad = true; return null
		nd.targets = targets
		nd.exprs = _exprlist()
		if bad: return null
		return _done(nd)
	if info.last != "call" and info.last != "method": bad = true; return null
	nd.callee = info.callee
	nd.args = info.args
	nd.args_at = int(info.get("args_at", -1))
	nd.method = info.last == "method"
	return _done(nd)

func _add_body(kind: String, s: int, e: int, inner: Array) -> Dictionary:
	var b := {"kind": kind, "s": s, "e": e, "nodes": _with_comments(inner, s, e)}
	_mark_attached(b.nodes)
	_blist.back().append(b)
	return b

## `(params) body end` of a function. Returns the body (not yet added to a list) with "params".
func _func_rest() -> Dictionary:
	var bodyd := {"kind": "fn", "s": 0, "e": 0, "nodes": [], "params": [0, 0]}
	_expect("(")
	if bad: return bodyd
	var ps := ts[p]
	if not _sym(")"):
		while true:
			if _accept("..."): break
			_name()
			if bad: return bodyd
			if not _accept(","): break
	var pe := ts[p]
	_expect(")")
	if bad: return bodyd
	var bs := te[p - 1]
	var inner := _block(false)
	var be := ts[p]
	_expect("end")
	if bad: return bodyd
	bodyd.params = [ps, pe]
	bodyd.s = bs; bodyd.e = be
	bodyd.nodes = _with_comments(inner, bs, be)
	_mark_attached(bodyd.nodes)
	return bodyd

# --- expressions (read, not built) ---
func _expr_range() -> Array:
	var a := p
	_expr()
	if bad: return [ts[a], ts[a]]
	return _rng(a)

func _exprlist() -> Array:
	var out: Array = []
	while not bad:
		out.append(_expr_range())
		if bad or not _accept(","): break
	return out

func _expr() -> void:
	if bad: return
	_nest += 1
	_steps += 1
	if _nest > MAX_NEST or _steps > _max_steps:
		if _nest > MAX_NEST: _depth_hits += 1
		if _steps > _max_steps: gave_up = true
		bad = true; _nest -= 1; return
	_operand()
	while not bad and tk[p] == T_SYM and BINOPS.has(tv[p]):
		p += 1
		_operand()
	_nest -= 1

func _operand() -> void:
	while tk[p] == T_SYM and (tv[p] == "not" or tv[p] == "-" or tv[p] == "#"): p += 1
	_simple()

func _simple() -> void:
	if bad: return
	match tk[p]:
		T_NUM, T_STR: p += 1; return
		T_SYM:
			match tv[p]:
				"nil", "true", "false", "...": p += 1; return
				"{": _table(); return
				"function":
					p += 1
					var b := _func_rest()
					if bad: return
					b.kind = "fn"
					_blist.back().append(b)
					return
		T_BAD, T_EOF: bad = true; return
	_suffixed()

func _suffixed() -> Dictionary:
	var info := {"last": "name", "s": ts[p], "e": ts[p], "callee": [0, 0], "args": []}
	var a := p
	if tk[p] == T_NAME: p += 1
	elif _sym("("):
		p += 1
		_expr()
		_expect(")")
		info.last = "paren"
	else:
		bad = true; return info
	while not bad:
		if _sym("."):
			p += 1; _name(); info.last = "index"
		elif _sym("["):
			p += 1; _expr(); _expect("]"); info.last = "index"
		elif _sym(":"):
			p += 1; _name()
			if bad: break
			info.callee = [ts[a], te[p - 1]]
			info.args = _call_args()
			info.args_at = _args_at
			info.last = "method"
		elif _sym("(") or _sym("{") or tk[p] == T_STR:
			info.callee = [ts[a], te[p - 1]]
			info.args = _call_args()
			info.args_at = _args_at
			info.last = "call"
		else: break
	if not bad:
		info.s = ts[a]; info.e = te[p - 1]
	return info

var _args_at := -1   ## where the arguments of the call read last start (right behind its "("), -1 for a call without brackets

func _call_args() -> Array:
	_args_at = -1
	if tk[p] == T_STR:
		var r := [ts[p], te[p]]
		p += 1
		return [r]
	if _sym("{"):
		var a := p
		_table()
		return [] if bad else [_rng(a)]
	if not _sym("("):
		bad = true; return []
	var at := te[p]
	p += 1
	var out: Array = []
	if not _sym(")"): out = _exprlist()
	_expect(")")
	_args_at = at
	return out

func _table() -> void:
	_nest += 1
	if _nest > MAX_NEST: bad = true; _depth_hits += 1
	p += 1
	while not bad and not _sym("}") and tk[p] != T_EOF:
		if _sym("["):
			p += 1; _expr(); _expect("]"); _expect("="); _expr()
		elif tk[p] == T_NAME and tk[p + 1] == T_SYM and tv[p + 1] == "=":
			p += 2; _expr()
		else:
			_expr()
		if bad or not (_accept(",") or _accept(";")): break
	_expect("}")
	_nest -= 1

# --- recovery ---
func _col(q: int) -> int:
	return ts[q] - line_starts[mini(tl[q], line_starts.size()) - 1]

func _indent_of_line(q: int) -> int:
	var ls := line_starts[mini(tl[q], line_starts.size()) - 1]
	var i := ls
	while i < src.length() and (src.unicode_at(i) == 32 or src.unicode_at(i) == 9): i += 1
	return i - ls

func _lua_node(from_tok: int, to_tok: int, _to_end: bool) -> Dictionary:
	to_tok = maxi(to_tok, from_tok)
	return {"kind": "lua", "s": ts[from_tok], "e": te[to_tok], "line": tl[from_tok], "end_line": tel[to_tok], "bodies": []}

## A statement that cannot be read: text from its first token to the next line that starts at the same or a smaller indent.
func _recover(save: int) -> Dictionary:
	var line0 := tl[save]
	var indent := _indent_of_line(save)
	var q := save + 1
	var last := tk.size() - 1   # the EOF token
	while q < last:
		if tl[q] > line0 and tl[q] > tel[q - 1] and _col(q) <= indent: break
		q += 1
	p = q
	return _lua_node(save, q - 1, false)

func _bisect(arr: PackedInt32Array, v: int) -> int:
	var lo := 0
	var hi := arr.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if arr[mid] < v: lo = mid + 1
		else: hi = mid
	return lo

## A comment on the last line of a statement belongs to it and moves with it.
func _attach_trail(nd: Dictionary) -> void:
	var i: int = nd.e
	var n := src.length()
	while i < n and (src.unicode_at(i) == 32 or src.unicode_at(i) == 9): i += 1
	if i >= n: return
	var k := _bisect(cs, i)
	if k < cs.size() and cs[k] == i and cl[k] == nd.end_line:
		nd.trail = [cs[k], ce[k]]
		nd.e = ce[k]
		nd.end_line = cel[k]

## Puts the comments inside [s, e) that are not inside a node between the nodes, as nodes of their own.
func _with_comments(list: Array, s: int, e: int) -> Array:
	var i := _bisect(cs, s)
	var out: Array = []
	var j := 0
	var m := list.size()
	while i < cs.size() and cs[i] < e:
		var c := cs[i]
		while j < m and list[j].e <= c:
			out.append(list[j]); j += 1
		if j < m and list[j].s < c:
			i += 1; continue
		var long: bool = c_long[i]
		var kind := ""
		if not long:
			var head := src.substr(c, 10)
			if head.begins_with("--@inputs"): kind = "inputs"
			elif head.begins_with("--@outputs"): kind = "outputs"
		out.append({"kind": "comment", "s": c, "e": ce[i], "line": cl[i], "end_line": cel[i], "bodies": [], "long": long, "ports": kind, "attached": false})
		i += 1
	while j < m:
		out.append(list[j]); j += 1
	return out

## Comments on the lines directly above a statement belong to it.
func _mark_attached(list: Array) -> void:
	var nxt: Variant = null
	for i in range(list.size() - 1, -1, -1):
		var nd: Dictionary = list[i]
		if nd.kind == "comment":
			nd.attached = nd.ports == "" and nxt != null and nxt.line == nd.end_line + 1 and (nxt.kind != "comment" or nxt.attached)
		nxt = nd

# --- queries ---
var _prot: Variant = null

## Only the scanner: tokens and comments, no statements (used to check a field a player typed).
func scan_only(text: String) -> BLOutline:
	src = text
	_scan()
	tokens = tk.size()
	return self

## 1-based line of a character offset.
func line_of(pos: int) -> int:
	var lo := 0
	var hi := line_starts.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if line_starts[mid] <= pos: lo = mid + 1
		else: hi = mid
	return lo

## Lines (1-based) that begin inside a long string or long comment: their leading spaces belong to that text.
func inside_token_lines() -> Dictionary:
	if _prot != null: return _prot
	var d := {}
	for i in tk.size():
		if tel[i] > tl[i]:
			for ln in range(tl[i] + 1, tel[i] + 1): d[ln] = true
	for i in cs.size():
		if cel[i] > cl[i]:
			for ln in range(cl[i] + 1, cel[i] + 1): d[ln] = true
	_prot = d
	return d

func text_of(r: Array) -> String:
	return src.substr(r[0], r[1] - r[0])

## The source rebuilt from the ranges alone (gaps, node text, bodies). Equals the source when the outline is sound.
func reassemble() -> String:
	return _tile(nodes, 0, src.length())

func _tile(list: Array, s: int, e: int) -> String:
	var out := ""
	var pos := s
	for nd in list:
		out += src.substr(pos, nd.s - pos)
		out += _node_text(nd)
		pos = nd.e
	return out + src.substr(pos, e - pos)

func _node_text(nd: Dictionary) -> String:
	var out := ""
	var pos: int = nd.s
	for b in nd.bodies:
		out += src.substr(pos, b.s - pos) + _tile(b.nodes, b.s, b.e)
		pos = b.e
	return out + src.substr(pos, nd.e - pos)

## "" when the ranges are in order, nest properly and the gaps hold only white space; else what is wrong.
func validate() -> String:
	return _check(nodes, 0, src.length())

func _check(list: Array, s: int, e: int) -> String:
	var pos := s
	for nd in list:
		if nd.s < pos or nd.e < nd.s or nd.e > e: return "node %s at %d..%d outside %d..%d" % [nd.kind, nd.s, nd.e, pos, e]
		if src.substr(pos, nd.s - pos).strip_edges() != "": return "text between nodes at %d: '%s'" % [pos, src.substr(pos, nd.s - pos).strip_edges().left(30)]
		var inner: int = nd.s
		for b in nd.bodies:
			if b.s < inner or b.e < b.s or b.e > nd.e: return "body of %s at %d outside the node" % [nd.kind, nd.s]
			var r := _check(b.nodes, b.s, b.e)
			if r != "": return r
			inner = b.e
		pos = nd.e
	if src.substr(pos, e - pos).strip_edges() != "": return "text after the last node at %d" % pos
	return ""

## Every statement (comments left out) as "line:kind" in text order, nested ones included.
func kinds() -> Array:
	var out: Array = []
	_collect(nodes, out)
	return out

func _collect(list: Array, out: Array) -> void:
	for nd in list:
		if nd.kind != "comment": out.append("%d:%s" % [nd.line, nd.kind])
		for b in nd.bodies: _collect(b.nodes, out)

func count_kind(kind: String) -> int:
	var n := 0
	var st: Array = [nodes]
	while not st.is_empty():
		for nd in st.pop_back():
			if nd.kind == kind: n += 1
			for b in nd.bodies: st.append(b.nodes)
	return n
