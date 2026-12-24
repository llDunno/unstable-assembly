class_name ForgeExpr
extends RefCounted
## Safe arithmetic for recipe fields: numbers with optional units (m, cm, mm), variables, + - * / % ^, parentheses and a
## short list of functions. Hard limits on length, tokens and nesting, so a hostile recipe cannot stall or crash a server.
const MAX_LEN := 160
const MAX_TOKENS := 120
const MAX_DEPTH := 20
const MAX_VARS := 64
const FUNCS := {"sin": 1, "cos": 1, "tan": 1, "asin": 1, "acos": 1, "atan": 1, "atan2": 2, "sqrt": 1, "abs": 1, "min": 2, "max": 2,
	"floor": 1, "ceil": 1, "round": 1, "clamp": 3, "pow": 2, "lerp": 3, "deg": 1, "rad": 1}

var error := ""
var _tok: Array = []
var _i := 0
var _vars: Dictionary
var _depth := 0

## Evaluates `src` (a number or a String). Returns NAN and sets `error` on any problem.
static func eval(src: Variant, vars := {}) -> float:
	if src is float or src is int:
		return float(src) if is_finite(float(src)) else NAN
	if not (src is String): return NAN
	var e := ForgeExpr.new()
	return e.run(src, vars)

func run(src: String, vars: Dictionary) -> float:
	_vars = vars; error = ""
	if src.length() > MAX_LEN: error = "expression too long"; return NAN
	if not _lex(src): return NAN
	_i = 0; _depth = 0
	var v := _expr()
	if error != "": return NAN
	if _i != _tok.size(): error = "unexpected '%s'" % str(_tok[_i][1]); return NAN
	if not is_finite(v): error = "not a finite number"; return NAN
	return v

func _lex(s: String) -> bool:
	_tok.clear()
	var i := 0
	var n := s.length()
	while i < n:
		var c := s.unicode_at(i)
		if c == 32 or c == 9: i += 1; continue
		if _tok.size() >= MAX_TOKENS: error = "expression too complex"; return false
		if (c >= 48 and c <= 57) or c == 46:
			var j := i
			while j < n and ((s.unicode_at(j) >= 48 and s.unicode_at(j) <= 57) or s.unicode_at(j) == 46): j += 1
			var txt := s.substr(i, j - i)
			if not txt.is_valid_float(): error = "bad number '%s'" % txt; return false
			var val := txt.to_float()
			var k := j
			while k < n and ((s.unicode_at(k) >= 97 and s.unicode_at(k) <= 122)): k += 1
			var unit := s.substr(j, k - j)
			match unit:
				"": pass
				"m": pass
				"cm": val *= 0.01
				"mm": val *= 0.001
				"deg": val = deg_to_rad(val)
				_: error = "unknown unit '%s'" % unit; return false
			_tok.append(["n", val]); i = k; continue
		if (c >= 97 and c <= 122) or (c >= 65 and c <= 90) or c == 95:
			var j2 := i
			while j2 < n and ((s.unicode_at(j2) >= 97 and s.unicode_at(j2) <= 122) or (s.unicode_at(j2) >= 65 and s.unicode_at(j2) <= 90) or s.unicode_at(j2) == 95 or (s.unicode_at(j2) >= 48 and s.unicode_at(j2) <= 57)): j2 += 1
			_tok.append(["i", s.substr(i, j2 - i)]); i = j2; continue
		if "+-*/%^(),".contains(char(c)): _tok.append(["o", char(c)]); i += 1; continue
		error = "unexpected character '%s'" % char(c); return false
	return true

func _peek_op(o: String) -> bool:
	return _i < _tok.size() and _tok[_i][0] == "o" and _tok[_i][1] == o

func _expr() -> float:
	_depth += 1
	if _depth > MAX_DEPTH: error = "nested too deeply"; return NAN
	var v := _term()
	while error == "" and (_peek_op("+") or _peek_op("-")):
		var plus: bool = _tok[_i][1] == "+"; _i += 1
		var r := _term()
		v = v + r if plus else v - r
	_depth -= 1
	return v

func _term() -> float:
	var v := _unary()
	while error == "" and (_peek_op("*") or _peek_op("/") or _peek_op("%")):
		var o: String = _tok[_i][1]; _i += 1
		var r := _unary()
		if o == "*": v *= r
		elif r == 0.0: error = "division by zero"; return NAN
		elif o == "/": v /= r
		else: v = fmod(v, r)
	return v

func _unary() -> float:
	if _peek_op("-"): _i += 1; _depth += 1; var v := -_unary(); _depth -= 1; return v
	if _peek_op("+"): _i += 1; return _unary()
	var b := _atom()
	if error == "" and _peek_op("^"):
		_i += 1; _depth += 1
		if _depth > MAX_DEPTH: error = "nested too deeply"; return NAN
		var e := _unary(); _depth -= 1
		if absf(e) > 64.0: error = "exponent too large"; return NAN
		return pow(b, e)
	return b

func _atom() -> float:
	if error != "": return NAN
	if _i >= _tok.size(): error = "unexpected end"; return NAN
	var t: Array = _tok[_i]
	_i += 1
	if t[0] == "n": return t[1]
	if t[0] == "o" and t[1] == "(":
		var v := _expr()
		if error != "": return NAN
		if not _peek_op(")"): error = "missing )"; return NAN
		_i += 1
		return v
	if t[0] == "i":
		var name: String = t[1]
		if _peek_op("("):
			if not FUNCS.has(name): error = "unknown function '%s'" % name; return NAN
			_i += 1
			var args: Array[float] = []
			if not _peek_op(")"):
				while true:
					args.append(_expr())
					if error != "": return NAN
					if _peek_op(","): _i += 1; continue
					break
			if not _peek_op(")"): error = "missing )"; return NAN
			_i += 1
			if args.size() != FUNCS[name]: error = "%s needs %d arguments" % [name, FUNCS[name]]; return NAN
			return _call(name, args)
		match name:
			"pi": return PI
			"tau": return TAU
		if _vars.has(name):
			var vv = _vars[name]
			if (vv is float or vv is int) and is_finite(float(vv)): return float(vv)
		error = "unknown variable '%s'" % name; return NAN
	error = "unexpected '%s'" % str(t[1]); return NAN

func _call(f: String, a: Array[float]) -> float:
	match f:
		"sin": return sin(a[0])
		"cos": return cos(a[0])
		"tan": return tan(a[0])
		"asin": return asin(clampf(a[0], -1, 1))
		"acos": return acos(clampf(a[0], -1, 1))
		"atan": return atan(a[0])
		"atan2": return atan2(a[0], a[1])
		"sqrt":
			if a[0] < 0: error = "sqrt of a negative number"; return NAN
			return sqrt(a[0])
		"abs": return absf(a[0])
		"min": return minf(a[0], a[1])
		"max": return maxf(a[0], a[1])
		"floor": return floorf(a[0])
		"ceil": return ceilf(a[0])
		"round": return roundf(a[0])
		"clamp": return clampf(a[0], a[1], a[2])
		"pow":
			if absf(a[1]) > 64.0: error = "exponent too large"; return NAN
			return pow(a[0], a[1])
		"lerp": return lerpf(a[0], a[1], a[2])
		"deg": return rad_to_deg(a[0])
		"rad": return deg_to_rad(a[0])
	return NAN

## Resolves named variables (name -> expression). Returns {values, errors}. Cycles and bad names are reported.
static func resolve(vars: Dictionary) -> Dictionary:
	var values := {}
	var errors := {}
	var pending: Array = vars.keys()
	if pending.size() > MAX_VARS: pending = pending.slice(0, MAX_VARS)
	for pass_i in pending.size() + 1:
		var left := []
		for name: String in pending:
			var e := ForgeExpr.new()
			var v := e.run(str(vars[name]), values)
			if e.error == "": values[name] = v; errors.erase(name)
			else: left.append(name); errors[name] = e.error
		if left.size() == pending.size() or left.is_empty(): pending = left; break
		pending = left
	for name: String in pending:
		if not errors.has(name): errors[name] = "unresolved"
	return {"values": values, "errors": errors}

static func valid_name(s: String) -> bool:
	if s.is_empty() or s.length() > 24: return false
	if s in ["pi", "tau"] or FUNCS.has(s): return false
	var re := RegEx.new(); re.compile("^[A-Za-z_][A-Za-z0-9_]*$")
	return re.search(s) != null
