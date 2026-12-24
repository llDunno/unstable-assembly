class_name BLStd
extends RefCounted
## BlockLua standard library: base functions, math, string, table, vec, bit. Everything here is pure: no engine, file or OS access.
const EMPTY: Array = BLVm.EMPTY
var vm: BLVm
var c: BLCtl

static func install(v: BLVm) -> void:
	var s := BLStd.new()
	s.vm = v; s.c = v.c; v.std = s
	s._install()

func _fn(name: String, fn: Callable) -> BLFunc: return vm.new_native(name, fn)

func _lib(name: String, fns: Dictionary) -> BLTable:
	var t := vm.new_table()
	for k in fns: t.hash[k] = _fn(name + "." + k, fns[k])
	vm.globals[name] = t
	return t

func _install() -> void:
	var g := vm.globals
	for pair in [["print", f_print], ["type", f_type], ["tostring", f_tostring], ["tonumber", f_tonumber], ["pairs", f_pairs],
			["ipairs", f_ipairs], ["select", f_select], ["unpack", f_unpack], ["error", f_error], ["assert", f_assert],
			["pcall", f_pcall], ["rawget", f_rawget], ["rawset", f_rawset], ["rawequal", f_rawequal],
			["setmetatable", f_setmetatable], ["getmetatable", f_getmetatable]]:
		g[pair[0]] = _fn(pair[0], pair[1])
	vm.next_fn = _fn("next", f_next)
	g["next"] = vm.next_fn
	vm.ipairs_iter = _fn("ipairs_iter", f_ipairs_iter)
	var m := _lib("math", {"floor": m_floor, "ceil": m_ceil, "abs": m_abs, "min": m_min, "max": m_max, "sqrt": m_sqrt,
		"sin": m_sin, "cos": m_cos, "tan": m_tan, "asin": m_asin, "acos": m_acos, "atan": m_atan, "atan2": m_atan2,
		"random": m_random, "randomseed": m_randomseed, "clamp": m_clamp, "fmod": m_fmod, "exp": m_exp, "log": m_log,
		"pow": m_pow, "sign": m_sign, "lerp": m_lerp, "round": m_round, "deg": m_deg, "rad": m_rad})
	m.hash["pi"] = PI
	m.hash["huge"] = INF
	vm.string_lib = _lib("string", {"len": s_len, "sub": s_sub, "upper": s_upper, "lower": s_lower, "format": s_format,
		"rep": s_rep, "find": s_find, "split": s_split, "byte": s_byte, "char": s_char, "reverse": s_reverse,
		"trim": s_trim, "replace": s_replace})
	_lib("table", {"insert": t_insert, "remove": t_remove, "concat": t_concat, "sort": t_sort, "unpack": f_unpack,
		"copy": t_copy, "clear": t_clear})
	_lib("vec", {"new": v_new, "add": v_add, "sub": v_sub, "mul": v_mul, "dot": v_dot, "cross": v_cross, "len": v_len,
		"dist": v_dist, "normalize": v_norm, "lerp": v_lerp})
	_lib("bit", {"band": b_and, "bor": b_or, "bxor": b_xor, "lshift": b_lsh, "rshift": b_rsh, "bnot": b_not})

# --- argument helpers (errors set c.failed and return a default) ---
func _bad(i: int, fname: String, want: String, v: Variant, present: bool) -> void:
	c.fail("bad argument #%d to '%s' (%s expected, got %s)" % [i + 1, fname, want, BLVm.type_name(v) if present else "no value"])

func _num(a: Array, i: int, fname: String, def: Variant = null) -> float:
	if i >= a.size() or a[i] == null:
		if def != null: return def
		_bad(i, fname, "number", null, i < a.size()); return 0.0
	var n: Variant = BLVm.to_num(a[i])
	if n == null: _bad(i, fname, "number", a[i], true); return 0.0
	return n

func _str(a: Array, i: int, fname: String, def: Variant = null) -> String:
	if i >= a.size() or a[i] == null:
		if def != null: return def
		_bad(i, fname, "string", null, i < a.size()); return ""
	var v: Variant = a[i]
	if typeof(v) == TYPE_STRING: return v
	if typeof(v) == TYPE_FLOAT: return BLVm.fmt_num(v)
	_bad(i, fname, "string", v, true); return ""

func _tab(a: Array, i: int, fname: String) -> BLTable:
	if i >= a.size() or not (a[i] is BLTable):
		_bad(i, fname, "table", a[i] if i < a.size() else null, i < a.size()); return null
	return a[i]

func _charge(n: int) -> void:
	c.ops += n
	if c.ops > c.limit: c.slow()

func _chk_str(s: String) -> String:
	if c.str_len_max > 0 and s.length() > c.str_len_max:
		c.fail("string too long (limit %d characters)" % c.str_len_max); return ""
	c.add_str(s.length())
	return s

# --- base ---
func f_print(a: Array) -> Array:
	var parts: PackedStringArray = []
	for v in a: parts.append(vm.tostr(v))
	if vm.out.is_valid(): vm.out.call("\t".join(parts))
	return EMPTY

func f_type(a: Array) -> Array:
	if a.is_empty(): _bad(0, "type", "value", null, false); return EMPTY
	return [BLVm.type_name(a[0])]

func f_tostring(a: Array) -> Array:
	return [vm.tostr(a[0] if a.size() > 0 else null)]

func f_tonumber(a: Array) -> Array:
	var v: Variant = a[0] if a.size() > 0 else null
	if a.size() > 1 and a[1] != null and typeof(v) == TYPE_STRING:
		var base := int(_num(a, 1, "tonumber"))
		if base < 2 or base > 36: c.fail("bad argument #2 to 'tonumber' (base out of range)"); return EMPTY
		var acc := 0.0
		var s := (v as String).strip_edges().to_lower()
		if s == "": return [null]
		for ch in s:
			var d := "0123456789abcdefghijklmnopqrstuvwxyz".find(ch)
			if d < 0 or d >= base: return [null]
			acc = acc * base + d
		return [acc]
	return [BLVm.to_num(v)]

func f_pairs(a: Array) -> Array:
	var t := _tab(a, 0, "pairs")
	return [vm.next_fn, t, null]

func f_ipairs(a: Array) -> Array:
	var t := _tab(a, 0, "ipairs")
	return [vm.ipairs_iter, t, 0.0]

func f_ipairs_iter(a: Array) -> Array:
	var t: BLTable = a[0]
	var i := int(a[1]) + 1
	var v: Variant = t.get_v(float(i))
	if v == null: return [null]
	return [float(i), v]

func f_next(a: Array) -> Array:
	var t := _tab(a, 0, "next")
	if t == null: return EMPTY
	var ks := t.keys()
	_charge(ks.size() >> 4)
	var k: Variant = a[1] if a.size() > 1 else null
	var idx := 0
	if k != null:
		idx = -1
		for i in ks.size():
			if typeof(ks[i]) == typeof(k) and ks[i] == k: idx = i + 1; break
		if idx < 0: c.fail("invalid key to 'next'"); return EMPTY
	if idx >= ks.size(): return [null]
	return [ks[idx], t.get_v(ks[idx])]

func f_select(a: Array) -> Array:
	if a.is_empty(): _bad(0, "select", "number", null, false); return EMPTY
	if typeof(a[0]) == TYPE_STRING and a[0] == "#": return [float(a.size() - 1)]
	var n := int(_num(a, 0, "select"))
	if n < 0: n = a.size() + n
	if n < 1: c.fail("bad argument #1 to 'select' (index out of range)"); return EMPTY
	return a.slice(n)

func f_unpack(a: Array) -> Array:
	var t := _tab(a, 0, "unpack")
	if t == null: return EMPTY
	var i := int(_num(a, 1, "unpack", 1.0))
	var j := int(_num(a, 2, "unpack", float(t.arr.size())))
	if j - i > 255: c.fail("too many results to unpack"); return EMPTY
	var out: Array = []
	for k in range(i, j + 1): out.append(t.get_v(float(k)))
	return out

func f_error(a: Array) -> Array:
	var v: Variant = a[0] if a.size() > 0 else null
	if typeof(v) == TYPE_STRING:
		c.fail(v)
		c.err = "line %d: %s" % [c.line, v] if not c.failed else c.err
	else:
		c.fail(vm.tostr(v))
	c.err_value = v if typeof(v) != TYPE_STRING else c.err
	return EMPTY

func f_assert(a: Array) -> Array:
	var v: Variant = a[0] if a.size() > 0 else null
	if not BLVm.truthy(v):
		c.fail(vm.tostr(a[1]) if a.size() > 1 and a[1] != null else "assertion failed!")
		return EMPTY
	return a

func f_pcall(a: Array) -> Array:
	if a.is_empty(): _bad(0, "pcall", "value", null, false); return EMPTY
	var r := vm.call_fn(a[0], a.slice(1), c.line)
	if c.failed:
		if c.fatal: return EMPTY
		var msg: Variant = c.err_value if c.err_value != null else c.err
		c.failed = false; c.err = ""; c.err_value = null
		return [false, msg]
	var out: Array = [true]
	out.append_array(r)
	return out

func f_rawget(a: Array) -> Array:
	var t := _tab(a, 0, "rawget")
	return [t.get_v(a[1] if a.size() > 1 else null)] if t else EMPTY

func f_rawset(a: Array) -> Array:
	var t := _tab(a, 0, "rawset")
	if t and not t.set_v(a[1] if a.size() > 1 else null, a[2] if a.size() > 2 else null): c.fail("table index is nil or NaN")
	return [t]

func f_rawequal(a: Array) -> Array:
	return [BLVm.raw_eq(a[0] if a.size() > 0 else null, a[1] if a.size() > 1 else null)]

func f_setmetatable(a: Array) -> Array:
	var t := _tab(a, 0, "setmetatable")
	if t == null: return EMPTY
	var m: Variant = a[1] if a.size() > 1 else null
	if m != null and not (m is BLTable): _bad(1, "setmetatable", "nil or table", m, true); return EMPTY
	t.meta = m
	return [t]

func f_getmetatable(a: Array) -> Array:
	if a.size() > 0 and a[0] is BLTable: return [(a[0] as BLTable).meta]
	return [null]

# --- math ---
func m_floor(a: Array) -> Array: return [floorf(_num(a, 0, "floor"))]
func m_ceil(a: Array) -> Array: return [ceilf(_num(a, 0, "ceil"))]
func m_abs(a: Array) -> Array: return [absf(_num(a, 0, "abs"))]
func m_sqrt(a: Array) -> Array: return [sqrt(_num(a, 0, "sqrt"))]
func m_sin(a: Array) -> Array: return [sin(_num(a, 0, "sin"))]
func m_cos(a: Array) -> Array: return [cos(_num(a, 0, "cos"))]
func m_tan(a: Array) -> Array: return [tan(_num(a, 0, "tan"))]
func m_asin(a: Array) -> Array: return [asin(_num(a, 0, "asin"))]
func m_acos(a: Array) -> Array: return [acos(_num(a, 0, "acos"))]
func m_atan(a: Array) -> Array: return [atan(_num(a, 0, "atan"))]
func m_atan2(a: Array) -> Array: return [atan2(_num(a, 0, "atan2"), _num(a, 1, "atan2"))]
func m_exp(a: Array) -> Array: return [exp(_num(a, 0, "exp"))]
func m_pow(a: Array) -> Array: return [pow(_num(a, 0, "pow"), _num(a, 1, "pow"))]
func m_deg(a: Array) -> Array: return [rad_to_deg(_num(a, 0, "deg"))]
func m_rad(a: Array) -> Array: return [deg_to_rad(_num(a, 0, "rad"))]
func m_sign(a: Array) -> Array: return [signf(_num(a, 0, "sign"))]
func m_round(a: Array) -> Array: return [roundf(_num(a, 0, "round"))]
func m_fmod(a: Array) -> Array:
	var y := _num(a, 1, "fmod")
	return [NAN if y == 0.0 else fmod(_num(a, 0, "fmod"), y)]
func m_log(a: Array) -> Array:
	var x := _num(a, 0, "log")
	if a.size() > 1 and a[1] != null: return [log(x) / log(_num(a, 1, "log"))]
	return [log(x)]
func m_lerp(a: Array) -> Array: return [lerpf(_num(a, 0, "lerp"), _num(a, 1, "lerp"), _num(a, 2, "lerp"))]
func m_clamp(a: Array) -> Array: return [clampf(_num(a, 0, "clamp"), _num(a, 1, "clamp"), _num(a, 2, "clamp"))]
func m_min(a: Array) -> Array:
	var r := _num(a, 0, "min")
	for i in range(1, a.size()): r = minf(r, _num(a, i, "min"))
	return [r]
func m_max(a: Array) -> Array:
	var r := _num(a, 0, "max")
	for i in range(1, a.size()): r = maxf(r, _num(a, i, "max"))
	return [r]
func m_randomseed(a: Array) -> Array:
	vm.rng.seed = int(_num(a, 0, "randomseed")); return EMPTY
func m_random(a: Array) -> Array:
	if a.is_empty(): return [vm.rng.randf()]
	var lo := 1
	var hi := int(_num(a, 0, "random"))
	if a.size() > 1:
		lo = hi; hi = int(_num(a, 1, "random"))
	if hi < lo: c.fail("bad argument #%d to 'random' (interval is empty)" % a.size()); return EMPTY
	return [float(vm.rng.randi_range(lo, hi))]

# --- string ---
func s_len(a: Array) -> Array: return [float(_str(a, 0, "len").length())]
func s_upper(a: Array) -> Array: return [_str(a, 0, "upper").to_upper()]
func s_lower(a: Array) -> Array: return [_str(a, 0, "lower").to_lower()]
func s_reverse(a: Array) -> Array:
	var s := _str(a, 0, "reverse")
	var out := ""
	for i in range(s.length() - 1, -1, -1): out += s[i]
	return [out]
func s_trim(a: Array) -> Array: return [_str(a, 0, "trim").strip_edges()]

func s_sub(a: Array) -> Array:
	var s := _str(a, 0, "sub")
	var n := s.length()
	var i := int(_num(a, 1, "sub", 1.0))
	var j := int(_num(a, 2, "sub", -1.0))
	if i < 0: i = maxi(n + i + 1, 1)
	elif i == 0: i = 1
	if j < 0: j = n + j + 1
	elif j > n: j = n
	if i > j: return [""]
	return [s.substr(i - 1, j - i + 1)]

func s_rep(a: Array) -> Array:
	var s := _str(a, 0, "rep")
	var n := int(_num(a, 1, "rep"))
	if n <= 0 or s == "": return [""]
	if c.str_len_max > 0 and s.length() * n > c.str_len_max: c.fail("string too long (limit %d characters)" % c.str_len_max); return EMPTY
	_charge(s.length() * n >> 6)
	return [_chk_str(s.repeat(n))]

func s_find(a: Array) -> Array:
	var s := _str(a, 0, "find")
	var p := _str(a, 1, "find")
	var init := int(_num(a, 2, "find", 1.0))
	if init < 0: init = maxi(s.length() + init + 1, 1)
	elif init == 0: init = 1
	if init > s.length() + 1: return [null]
	var pos := s.find(p, init - 1)
	if pos < 0: return [null]
	return [float(pos + 1), float(pos + p.length())]

func s_split(a: Array) -> Array:
	var s := _str(a, 0, "split")
	var sep := _str(a, 1, "split", ",")
	if sep == "": c.fail("bad argument #2 to 'split' (empty separator)"); return EMPTY
	var parts := s.split(sep)
	_charge(parts.size() >> 3)
	var t := vm.table_from(Array(parts))
	return [t]

func s_byte(a: Array) -> Array:
	var s := _str(a, 0, "byte")
	var i := int(_num(a, 1, "byte", 1.0))
	if i < 0: i = s.length() + i + 1
	if i < 1 or i > s.length(): return EMPTY
	return [float(s.unicode_at(i - 1))]

func s_char(a: Array) -> Array:
	var out := ""
	for i in a.size(): out += char(int(_num(a, i, "char")))
	return [_chk_str(out)]

func s_replace(a: Array) -> Array:
	var s := _str(a, 0, "replace")
	var from := _str(a, 1, "replace")
	var to := _str(a, 2, "replace", "")
	if from == "": return [s]
	_charge(s.length() >> 6)
	return [_chk_str(s.replace(from, to))]

func s_format(a: Array) -> Array:
	var fmt := _str(a, 0, "format")
	var out := ""
	var i := 0
	var n := fmt.length()
	var arg := 1
	while i < n:
		var ch := fmt[i]
		if ch != "%":
			out += ch; i += 1; continue
		i += 1
		if i >= n: c.fail("invalid format string to 'format'"); return EMPTY
		if fmt[i] == "%": out += "%"; i += 1; continue
		var flags := ""
		while i < n and fmt[i] in "-+ #0": flags += fmt[i]; i += 1
		var width := ""
		while i < n and fmt[i] in "0123456789": width += fmt[i]; i += 1
		var prec := ""
		var has_prec := false
		if i < n and fmt[i] == ".":
			has_prec = true; i += 1
			while i < n and fmt[i] in "0123456789": prec += fmt[i]; i += 1
		if i >= n: c.fail("invalid format string to 'format'"); return EMPTY
		var conv := fmt[i]
		i += 1
		if width.length() > 3 or prec.length() > 2: c.fail("invalid format (width or precision too long)"); return EMPTY
		var piece := ""
		match conv:
			"d", "i":
				piece = ("%" + flags + width + "d") % int(_num(a, arg, "format"))
			"x", "X", "o":
				piece = ("%" + flags.replace("#", "") + width + conv) % int(_num(a, arg, "format"))
			"c": piece = char(int(_num(a, arg, "format")))
			"f", "F":
				piece = ("%" + flags + width + "." + (prec if has_prec else "6") + "f") % _num(a, arg, "format")
			"e", "E", "g", "G":
				var x := _num(a, arg, "format")
				var txt := BLVm.fmt_num(x) if not has_prec else String.num(x, int(prec))
				piece = ("%" + ("-" if flags.contains("-") else "") + width + "s") % txt
			"s":
				var sv := vm.tostr(a[arg] if arg < a.size() else null)
				if arg >= a.size(): _bad(arg, "format", "string", null, false); return EMPTY
				if has_prec: sv = sv.substr(0, int(prec))
				piece = ("%" + ("-" if flags.contains("-") else "") + width + "s") % sv
			"q":
				piece = "\"" + vm.tostr(a[arg] if arg < a.size() else null).c_escape() + "\""
			_:
				c.fail("invalid option '%%%s' to 'format'" % conv); return EMPTY
		if c.failed: return EMPTY
		out += piece
		arg += 1
		if c.str_len_max > 0 and out.length() > c.str_len_max: c.fail("string too long (limit %d characters)" % c.str_len_max); return EMPTY
	return [_chk_str(out)]

# --- table ---
func t_insert(a: Array) -> Array:
	var t := _tab(a, 0, "insert")
	if t == null: return EMPTY
	if a.size() == 2:
		t.set_v(float(t.arr.size() + 1), a[1]); return EMPTY
	if a.size() != 3: c.fail("wrong number of arguments to 'insert'"); return EMPTY
	var pos := int(_num(a, 1, "insert"))
	var n := t.arr.size()
	if pos < 1 or pos > n + 1: c.fail("bad argument #2 to 'insert' (position out of bounds)"); return EMPTY
	_charge(n >> 5)
	t.arr.insert(pos - 1, a[2]); c.add_entry()
	return EMPTY

func t_remove(a: Array) -> Array:
	var t := _tab(a, 0, "remove")
	if t == null: return EMPTY
	var n := t.arr.size()
	if n == 0: return [null]
	var pos := int(_num(a, 1, "remove", float(n)))
	if pos < 1 or pos > n: return [null]
	_charge(n >> 5)
	var v: Variant = t.arr[pos - 1]
	t.arr.remove_at(pos - 1)
	while not t.arr.is_empty() and t.arr[t.arr.size() - 1] == null: t.arr.pop_back()
	return [v]

func t_concat(a: Array) -> Array:
	var t := _tab(a, 0, "concat")
	if t == null: return EMPTY
	var sep := _str(a, 1, "concat", "")
	var i := int(_num(a, 2, "concat", 1.0))
	var j := int(_num(a, 3, "concat", float(t.arr.size())))
	var parts := PackedStringArray()
	_charge((j - i) >> 4)
	for k in range(i, j + 1):
		var v: Variant = t.get_v(float(k))
		if typeof(v) == TYPE_STRING: parts.append(v)
		elif typeof(v) == TYPE_FLOAT: parts.append(BLVm.fmt_num(v))
		else: c.fail("invalid value (at index %d) in table for 'concat'" % k); return EMPTY
		if c.str_len_max > 0 and parts.size() * 1 > c.str_len_max: break
	return [_chk_str(sep.join(parts))]

func t_copy(a: Array) -> Array:
	var t := _tab(a, 0, "copy")
	if t == null: return EMPTY
	_charge(t.entry_count() >> 3)
	var r := vm.new_table()
	for v in t.arr: r.arr.append(v); c.add_entry()
	for k in t.hash: r.hash[k] = t.hash[k]; c.add_entry()
	return [r]

func t_clear(a: Array) -> Array:
	var t := _tab(a, 0, "clear")
	if t: t.arr = []; t.hash = {}
	return EMPTY

func _lt(cmp: Variant, x: Variant, y: Variant) -> bool:
	if cmp == null: return vm.less(x, y, c.line)
	var r := vm.call_fn(cmp, [x, y], c.line)
	return r.size() > 0 and BLVm.truthy(r[0])

func t_sort(a: Array) -> Array:
	var t := _tab(a, 0, "sort")
	if t == null: return EMPTY
	var cmp: Variant = a[1] if a.size() > 1 else null
	if cmp != null and not (cmp is BLFunc): _bad(1, "sort", "function", cmp, true); return EMPTY
	var n := t.arr.size()
	if n < 2: return EMPTY
	_charge(n * (int(log(n) / log(2.0)) + 1) >> 3)
	if c.failed: return EMPTY
	var src: Array = t.arr.duplicate()
	if cmp == null:
		var all_num := true
		var all_str := true
		for v in src:
			if typeof(v) != TYPE_FLOAT: all_num = false
			if typeof(v) != TYPE_STRING: all_str = false
		if all_num or all_str:
			src.sort(); t.arr = src; return EMPTY
	var dst: Array = src.duplicate()
	var width := 1
	while width < n:
		var i := 0
		while i < n:
			var mid := mini(i + width, n)
			var hi := mini(i + 2 * width, n)
			var l := i
			var r := mid
			var k := i
			while l < mid and r < hi:
				c.ops += 1
				if c.ops > c.limit and not c.slow(): return EMPTY
				if _lt(cmp, src[r], src[l]):
					dst[k] = src[r]; r += 1
				else:
					dst[k] = src[l]; l += 1
				k += 1
				if c.failed: return EMPTY
			while l < mid: dst[k] = src[l]; l += 1; k += 1
			while r < hi: dst[k] = src[r]; r += 1; k += 1
			i += 2 * width
		var tmp := src; src = dst; dst = tmp
		width *= 2
	t.arr = src
	return EMPTY

# --- vec: {x,y,z} tables ---
func _v3(a: Array, i: int, fname: String) -> Vector3:
	if i >= a.size() or not (a[i] is BLTable): _bad(i, fname, "vector table", a[i] if i < a.size() else null, i < a.size()); return Vector3.ZERO
	var t: BLTable = a[i]
	var x: Variant = BLVm.to_num(t.hash.get("x"))
	var y: Variant = BLVm.to_num(t.hash.get("y"))
	var z: Variant = BLVm.to_num(t.hash.get("z"))
	return Vector3(x if x != null else 0.0, y if y != null else 0.0, z if z != null else 0.0)

func _mk(v: Vector3) -> Array:
	var t := vm.new_table()
	t.hash["x"] = v.x; t.hash["y"] = v.y; t.hash["z"] = v.z
	c.entries += 3
	return [t]

func v_new(a: Array) -> Array:
	return _mk(Vector3(_num(a, 0, "new", 0.0), _num(a, 1, "new", 0.0), _num(a, 2, "new", 0.0)))
func v_add(a: Array) -> Array: return _mk(_v3(a, 0, "add") + _v3(a, 1, "add"))
func v_sub(a: Array) -> Array: return _mk(_v3(a, 0, "sub") - _v3(a, 1, "sub"))
func v_mul(a: Array) -> Array: return _mk(_v3(a, 0, "mul") * _num(a, 1, "mul"))
func v_dot(a: Array) -> Array: return [_v3(a, 0, "dot").dot(_v3(a, 1, "dot"))]
func v_cross(a: Array) -> Array: return _mk(_v3(a, 0, "cross").cross(_v3(a, 1, "cross")))
func v_len(a: Array) -> Array: return [_v3(a, 0, "len").length()]
func v_dist(a: Array) -> Array: return [_v3(a, 0, "dist").distance_to(_v3(a, 1, "dist"))]
func v_norm(a: Array) -> Array: return _mk(_v3(a, 0, "normalize").normalized())
func v_lerp(a: Array) -> Array: return _mk(_v3(a, 0, "lerp").lerp(_v3(a, 1, "lerp"), _num(a, 2, "lerp")))

# --- bit (32 bit) ---
func _i32(a: Array, i: int, fname: String) -> int: return int(_num(a, i, fname)) & 0xffffffff
func b_and(a: Array) -> Array: return [float(_i32(a, 0, "band") & _i32(a, 1, "band"))]
func b_or(a: Array) -> Array: return [float(_i32(a, 0, "bor") | _i32(a, 1, "bor"))]
func b_xor(a: Array) -> Array: return [float(_i32(a, 0, "bxor") ^ _i32(a, 1, "bxor"))]
func b_lsh(a: Array) -> Array: return [float((_i32(a, 0, "lshift") << clampi(int(_num(a, 1, "lshift")), 0, 31)) & 0xffffffff)]
func b_rsh(a: Array) -> Array: return [float(_i32(a, 0, "rshift") >> clampi(int(_num(a, 1, "rshift")), 0, 31))]
func b_not(a: Array) -> Array: return [float((~_i32(a, 0, "bnot")) & 0xffffffff)]
