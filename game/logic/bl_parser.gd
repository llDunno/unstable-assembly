class_name BLParser
extends RefCounted
## BlockLua parser: tokens to an AST of Dictionaries ("k" = node kind) with variables already resolved
## (local slot / upvalue index / global). Errors set `error` ("line N: ...") and the parser jumps to EOF.
const MAX_NEST := 40
class FS extends RefCounted:
	var parent: FS = null
	var scopes: Array = [{}]
	var nslots := 3            ## 0 upvalues, 1 varargs, 2 return values, then locals
	var ups: Array = []        ## {local: bool, v: VarInfo | idx: int}
	var up_idx := {}
	var vararg := false
	func find_local(name: String) -> Variant:
		for i in range(scopes.size() - 1, -1, -1):
			if scopes[i].has(name): return scopes[i][name]
		return null

var lex: BLLexer
var p := 0
var error := ""
var fs: FS
var nest := 0

func parse(src: String) -> Dictionary:
	lex = BLLexer.new()
	if not lex.tokenize(src):
		error = lex.error; return {}
	fs = FS.new(); fs.vararg = true
	var body := _block()
	if not _at_eof(): _err("'<eof>' expected near '%s'" % _near())
	if error != "": return {}
	return {"k": "function", "fs": fs, "params": [], "body": body, "name": "main chunk", "line": 1}

# --- helpers ---
func _line() -> int: return lex.lines[p]
func _at_eof() -> bool: return lex.kinds[p] == BLLexer.EOF
func _near() -> String:
	var v: Variant = lex.vals[p]
	return str(v) if lex.kinds[p] != BLLexer.NUM else str(v)
func _err(msg: String) -> void:
	if error == "": error = "line %d: %s" % [_line(), msg]
	p = lex.kinds.size() - 1
func _is(s: String) -> bool: return lex.kinds[p] == BLLexer.SYM and lex.vals[p] == s
func _accept(s: String) -> bool:
	if _is(s): p += 1; return true
	return false
func _expect(s: String, what := "") -> void:
	if not _accept(s): _err("'%s' expected near '%s'" % [s, _near()])
func _expect_match(s: String, opener: String, line: int) -> void:
	if _accept(s): return
	if line == _line(): _err("'%s' expected near '%s'" % [s, _near()])
	else: _err("'%s' expected (to close '%s' at line %d) near '%s'" % [s, opener, line, _near()])
func _name() -> String:
	if lex.kinds[p] != BLLexer.NAME:
		_err("<name> expected near '%s'" % _near()); return "?"
	var n: String = lex.vals[p]; p += 1; return n

func _open() -> void: fs.scopes.append({})
func _close() -> void: fs.scopes.pop_back()
func _declare(name: String) -> Dictionary:
	var v := {"name": name, "slot": fs.nslots, "captured": false}
	fs.nslots += 1
	fs.scopes[fs.scopes.size() - 1][name] = v
	return v

func _resolve(f: FS, name: String) -> Variant:
	var v: Variant = f.find_local(name)
	if v != null: return v
	if f.up_idx.has(name): return f.up_idx[name]
	if f.parent == null: return null
	var r: Variant = _resolve(f.parent, name)
	if r == null: return null
	var d := {}
	if r is Dictionary:
		r["captured"] = true
		d = {"local": true, "v": r}
	else:
		d = {"local": false, "idx": r}
	f.ups.append(d)
	var idx := f.ups.size() - 1
	f.up_idx[name] = idx
	return idx

func _var(name: String, line: int) -> Dictionary:
	var r: Variant = _resolve(fs, name)
	if r == null: return {"k": "global", "name": name, "line": line}
	if r is Dictionary: return {"k": "local", "v": r, "name": name, "line": line}
	return {"k": "upval", "idx": r, "name": name, "line": line}

# --- statements ---
func _block_end() -> bool:
	if lex.kinds[p] == BLLexer.EOF: return true
	if lex.kinds[p] != BLLexer.SYM: return false
	var s: String = lex.vals[p]
	return s == "end" or s == "else" or s == "elseif" or s == "until"

func _block() -> Array:
	var out: Array = []
	nest += 1
	if nest > MAX_NEST: _err("chunk has too many syntax levels")
	while not _block_end():
		var last := _is("return") or _is("break")
		var st: Variant = _statement()
		if st != null: out.append(st)
		if last: break
	nest -= 1
	return out

func _scoped_block() -> Array:
	_open()
	var b := _block()
	_close()
	return b

func _statement() -> Variant:
	var line := _line()
	if lex.kinds[p] == BLLexer.SYM:
		match lex.vals[p]:
			";": p += 1; return null
			"if": return _if_stat(line)
			"while":
				p += 1
				var cond := _expr()
				_expect("do")
				var b := _scoped_block()
				_expect_match("end", "while", line)
				return {"k": "while", "cond": cond, "body": b, "line": line}
			"do":
				p += 1
				var b := _scoped_block()
				_expect_match("end", "do", line)
				return {"k": "do", "body": b, "line": line}
			"for": return _for_stat(line)
			"repeat":
				p += 1
				_open()
				var b := _block()
				_expect_match("until", "repeat", line)
				var cond := _expr()
				_close()
				return {"k": "repeat", "cond": cond, "body": b, "line": line}
			"function": return _func_stat(line)
			"local":
				p += 1
				if _accept("function"):
					var nm := _name()
					var v := _declare(nm)
					var fn := _func_body(false, line, nm)
					return {"k": "localfunc", "v": v, "fn": fn, "line": line}
				return _local_stat(line)
			"return":
				p += 1
				var exprs: Array = []
				if not _block_end() and not _is(";"): exprs = _exprlist()
				_accept(";")
				return {"k": "return", "exprs": exprs, "line": line}
			"break":
				p += 1
				return {"k": "break", "line": line}
	return _expr_stat(line)

func _if_stat(line: int) -> Dictionary:
	var conds: Array = []
	var blocks: Array = []
	var else_b: Variant = null
	p += 1
	conds.append(_expr()); _expect("then"); blocks.append(_scoped_block())
	while true:
		if _is("elseif"):
			p += 1
			conds.append(_expr()); _expect("then"); blocks.append(_scoped_block())
		elif _is("else"):
			p += 1
			else_b = _scoped_block()
			_expect_match("end", "if", line)
			break
		else:
			_expect_match("end", "if", line)
			break
	return {"k": "if", "conds": conds, "blocks": blocks, "else": else_b, "line": line}

func _for_stat(line: int) -> Dictionary:
	p += 1
	var n1 := _name()
	if _is("="):
		p += 1
		var a := _expr()
		_expect(",")
		var b := _expr()
		var c: Variant = null
		if _accept(","): c = _expr()
		_expect("do")
		_open()
		var v := _declare(n1)
		var body := _block()
		_close()
		_expect_match("end", "for", line)
		return {"k": "fornum", "v": v, "a": a, "b": b, "c": c, "body": body, "line": line}
	var names: Array = [n1]
	while _accept(","): names.append(_name())
	_expect("in")
	var exprs := _exprlist()
	_expect("do")
	_open()
	var vars: Array = []
	for nm in names: vars.append(_declare(nm))
	var body := _block()
	_close()
	_expect_match("end", "for", line)
	return {"k": "forin", "vars": vars, "exprs": exprs, "body": body, "line": line}

func _func_stat(line: int) -> Dictionary:
	p += 1
	var n := _name()
	var target := _var(n, line)
	var full := n
	var is_method := false
	while _is(".") or _is(":"):
		var colon := _is(":")
		p += 1
		var key := _name()
		full += (":" if colon else ".") + key
		target = {"k": "index", "obj": target, "key": {"k": "const", "v": key}, "line": line, "desc": "field '%s'" % key}
		if colon: is_method = true; break
	var fn := _func_body(is_method, line, full)
	return {"k": "assign", "targets": [target], "exprs": [fn], "line": line}

func _local_stat(line: int) -> Dictionary:
	var names: Array = [_name()]
	while _accept(","): names.append(_name())
	var exprs: Array = []
	if _accept("="): exprs = _exprlist()
	var vars: Array = []
	for nm in names: vars.append(_declare(nm))   # declared after the expressions are parsed
	return {"k": "local", "vars": vars, "exprs": exprs, "line": line}

func _expr_stat(line: int) -> Variant:
	var e := _suffixed()
	if _is("=") or _is(","):
		var targets: Array = [e]
		while _accept(","): targets.append(_suffixed())
		_expect("=")
		var exprs := _exprlist()
		for t in targets:
			if t.k != "local" and t.k != "upval" and t.k != "global" and t.k != "index":
				_err("syntax error near '='"); break
		return {"k": "assign", "targets": targets, "exprs": exprs, "line": line}
	if e.k != "call" and e.k != "method":
		_err("syntax error near '%s'" % _near()); return null
	return {"k": "callstat", "e": e, "line": line}

# --- expressions ---
func _exprlist() -> Array:
	var out: Array = [_expr()]
	while _accept(","): out.append(_expr())
	return out

const BIN_PRI := {"or": [1, 1], "and": [2, 2], "<": [3, 3], ">": [3, 3], "<=": [3, 3], ">=": [3, 3], "~=": [3, 3], "==": [3, 3],
	"..": [5, 4], "+": [6, 6], "-": [6, 6], "*": [7, 7], "/": [7, 7], "%": [7, 7], "^": [10, 9]}
const UNARY_PRI := 8

func _expr(limit := 0) -> Dictionary:
	nest += 1
	if nest > MAX_NEST: _err("chunk has too many syntax levels")
	var line := _line()
	var left: Dictionary
	if lex.kinds[p] == BLLexer.SYM and (lex.vals[p] == "not" or lex.vals[p] == "-" or lex.vals[p] == "#"):
		var op: String = lex.vals[p]
		p += 1
		var operand := _expr(UNARY_PRI)
		if op == "-" and operand.k == "const" and operand.v is float: left = {"k": "const", "v": -operand.v}
		else: left = {"k": "unop", "op": op, "e": operand, "line": line}
	else:
		left = _simple()
	while lex.kinds[p] == BLLexer.SYM and BIN_PRI.has(lex.vals[p]) and BIN_PRI[lex.vals[p]][0] > limit:
		var op: String = lex.vals[p]
		var oline := _line()
		p += 1
		var right := _expr(BIN_PRI[op][1])
		left = {"k": "binop", "op": op, "a": left, "b": right, "line": oline}
	nest -= 1
	return left

func _simple() -> Dictionary:
	var line := _line()
	var k := lex.kinds[p]
	var v: Variant = lex.vals[p]
	if k == BLLexer.NUM: p += 1; return {"k": "const", "v": v}
	if k == BLLexer.STR: p += 1; return {"k": "const", "v": v}
	if k == BLLexer.SYM:
		match v:
			"nil": p += 1; return {"k": "const", "v": null}
			"true": p += 1; return {"k": "const", "v": true}
			"false": p += 1; return {"k": "const", "v": false}
			"...":
				p += 1
				if not fs.vararg: _err("cannot use '...' outside a vararg function")
				return {"k": "vararg", "line": line}
			"{": return _table()
			"function":
				p += 1
				return _func_body(false, line, "anonymous")
	return _suffixed()

func _primary() -> Dictionary:
	var line := _line()
	if lex.kinds[p] == BLLexer.NAME:
		var n: String = lex.vals[p]; p += 1
		return _var(n, line)
	if _is("("):
		p += 1
		var e := _expr()
		_expect_match(")", "(", line)
		return {"k": "paren", "e": e, "line": line}
	_err("unexpected symbol near '%s'" % _near())
	return {"k": "const", "v": null}

func _desc(e: Dictionary) -> String:
	match e.k:
		"local": return "local '%s'" % e.name
		"upval": return "upvalue '%s'" % e.name
		"global": return "global '%s'" % e.name
		"index": return e.get("desc", "")
		"method": return "method '%s'" % e.name
	return ""

func _suffixed() -> Dictionary:
	var e := _primary()
	while true:
		var line := _line()
		if _is("."):
			p += 1
			var key := _name()
			e = {"k": "index", "obj": e, "key": {"k": "const", "v": key}, "line": line, "desc": "field '%s'" % key}
		elif _is("["):
			p += 1
			var key := _expr()
			_expect("]")
			var d := "field '%s'" % key.v if key.k == "const" and key.v is String else "?"
			e = {"k": "index", "obj": e, "key": key, "line": line, "desc": d if d != "?" else ""}
		elif _is(":"):
			p += 1
			var nm := _name()
			var args := _call_args()
			e = {"k": "method", "obj": e, "name": nm, "args": args, "line": line}
		elif _is("(") or _is("{") or lex.kinds[p] == BLLexer.STR:
			var args := _call_args()
			e = {"k": "call", "fn": e, "args": args, "line": line, "desc": _desc(e)}
		else:
			break
	return e

func _call_args() -> Array:
	var line := _line()
	if lex.kinds[p] == BLLexer.STR:
		var s: Variant = lex.vals[p]; p += 1
		return [{"k": "const", "v": s}]
	if _is("{"): return [_table()]
	if not _is("("):
		_err("function arguments expected near '%s'" % _near()); return []
	p += 1
	var args: Array = []
	if not _is(")"): args = _exprlist()
	_expect_match(")", "(", line)
	return args

func _table() -> Dictionary:
	var line := _line()
	_expect("{")
	var items: Array = []
	while not _is("}") and not _at_eof():
		if _is("["):
			p += 1
			var key := _expr()
			_expect("]"); _expect("=")
			items.append({"t": "key", "key": key, "val": _expr()})
		elif lex.kinds[p] == BLLexer.NAME and lex.kinds[p + 1] == BLLexer.SYM and lex.vals[p + 1] == "=":
			var nm: String = lex.vals[p]
			p += 2
			items.append({"t": "key", "key": {"k": "const", "v": nm}, "val": _expr()})
		else:
			items.append({"t": "pos", "val": _expr()})
		if not (_accept(",") or _accept(";")): break
	_expect_match("}", "{", line)
	return {"k": "table", "items": items, "line": line}

func _func_body(is_method: bool, line: int, name: String) -> Dictionary:
	var nf := FS.new()
	nf.parent = fs
	fs = nf
	var saved_nest := nest
	var params: Array = []
	if is_method: params.append(_declare("self"))
	_expect("(")
	if not _is(")"):
		while true:
			if _accept("..."): nf.vararg = true; break
			params.append(_declare(_name()))
			if not _accept(","): break
	_expect(")")
	var body := _block()
	nest = saved_nest
	_expect_match("end", "function", line)
	fs = nf.parent
	return {"k": "function", "fs": nf, "params": params, "body": body, "name": name, "line": line}
