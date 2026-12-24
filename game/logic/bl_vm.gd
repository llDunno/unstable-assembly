class_name BLVm
extends RefCounted
## BlockLua runtime for one chip: globals, allocation registry (tables and closures, for the cycle collector),
## calls, metatables, conversions. Compiled code lives in BLCompiler closures that capture this object, so call
## dispose() when a VM is thrown away (it breaks the reference cycles).
const EMPTY: Array = []
var c := BLCtl.new()
var globals := {}
var objs: Array = []
var roots: Array = []          ## extra GC roots owned by the host (state, inputs, outputs, handlers)
var since_gc := 0
var gc_epoch := 0
var live_bytes := 0
var string_lib: BLTable
var next_fn: BLFunc
var ipairs_iter: BLFunc
var out := Callable()          ## print sink: func(text: String)
var rng := RandomNumberGenerator.new()
var main: BLFunc
var chunk_name := ""
var keep: Array = []           ## native helper objects that Callables in this VM point to
var std: BLStd            ## keeps the native library object alive (Callables hold no reference)

func _init() -> void:
	BLStd.install(self)

func dispose() -> void:
	for o in objs: _kill(o)
	objs = []; globals = {}; roots = []; main = null; string_lib = null; next_fn = null; ipairs_iter = null
	if std: std.vm = null
	std = null
	keep = []

func _kill(o: Object) -> void:
	if o is BLTable: (o as BLTable).clear_all()
	elif o is BLFunc: (o as BLFunc).ups = []

# --- allocation ---
func new_table() -> BLTable:
	var t := BLTable.new()
	t.ctl = c
	objs.append(t); since_gc += 1
	c.objs += 1
	if c.objs_max > 0 and c.objs > c.objs_max: c.limit = 0
	return t

func new_native(fname: String, fn: Callable) -> BLFunc:
	var f := BLFunc.new()
	f.native = fn; f.is_native = true; f.name = fname
	return f

func new_closure(pr: BLFunc.Code, ups: Array) -> BLFunc:
	var f := BLFunc.new()
	f.proto = pr; f.ups = ups; f.name = pr.name
	objs.append(f); since_gc += 1
	c.objs += 1
	if c.objs_max > 0 and c.objs > c.objs_max: c.limit = 0
	return f

func table_from(a: Array) -> BLTable:
	var t := new_table()
	for v in a: t.set_v(float(t.arr.size() + 1), v)
	return t

# --- loading and calling ---
## Compiles source; returns "" or an error message. The chunk is not run.
func load_source(src: String) -> String:
	var ps := BLParser.new()
	var ast := ps.parse(src)
	if ps.error != "": return ps.error
	var cm := BLCompiler.new(self)
	var pr := cm.compile_main(ast)
	main = new_closure(pr, [])
	return ""

func run_main() -> void:
	if main != null: call_fn(main, [], 0)

func call_global(fname: String, args: Array) -> Array:
	var fv: Variant = globals.get(fname)
	if fv is BLFunc: return call_fn(fv, args, 0)
	return EMPTY

func has_function(fname: String) -> bool:
	return globals.get(fname) is BLFunc

func call_fn(fv: Variant, args: Array, line: int, desc := "") -> Array:
	if fv is BLFunc:
		var fn: BLFunc = fv
		if fn.is_native:
			c.line = line
			return fn.native.call(args)
		return _invoke(fn, args)
	if fv is BLTable and (fv as BLTable).meta != null:
		var h: Variant = (fv as BLTable).meta.hash.get("__call")
		if h is BLFunc:
			var a2: Array = [fv]
			a2.append_array(args)
			return call_fn(h, a2, line, desc)
	c.fail_at(line, "attempt to call a %s value%s" % [type_name(fv), (" (%s)" % desc) if desc != "" else ""])
	return EMPTY

func _invoke(fn: BLFunc, args: Array) -> Array:
	var pr := fn.proto
	c.depth += 1
	if c.depth > c.depth_max:
		c.fail("stack overflow (recursion limit %d)" % c.depth_max, true); c.depth -= 1; return EMPTY
	c.ops += 1
	if c.ops > c.limit and not c.slow():
		c.depth -= 1; return EMPTY
	var f: Array = []
	f.resize(pr.nslots)
	f[0] = fn.ups
	var np := pr.nparams
	var na := args.size()
	for i in np:
		var v: Variant = args[i] if i < na else null
		f[pr.pslots[i]] = [v] if pr.pboxed[i] else v
	if pr.vararg: f[1] = args.slice(np) if na > np else []
	var sig: int = pr.body.call(f)
	c.depth -= 1
	if sig == 2: return f[2]
	return EMPTY

# --- types and conversion ---
static func type_name(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL: return "nil"
		TYPE_BOOL: return "boolean"
		TYPE_FLOAT, TYPE_INT: return "number"
		TYPE_STRING: return "string"
	return "function" if v is BLFunc else "table"

static func fmt_num(x: float) -> String:
	if is_nan(x): return "nan"
	if is_inf(x): return "inf" if x > 0.0 else "-inf"
	var ax := absf(x)
	if x == floorf(x) and ax < 1.0e15: return str(int(x))
	if ax >= 1.0e15 or (ax < 1.0e-4 and x != 0.0):
		var e := int(floorf(log(ax) / log(10.0)))
		var m := x / pow(10.0, e)
		if absf(m) >= 10.0: m /= 10.0; e += 1
		elif absf(m) < 1.0: m *= 10.0; e -= 1
		m = snappedf(m, 1.0e-13)
		if absf(m) >= 10.0: m /= 10.0; e += 1
		var ms := String.num(m, 13)
		if ms.contains("."): ms = ms.rstrip("0").rstrip(".")
		return "%se%s%02d" % [ms, "+" if e >= 0 else "-", absi(e)]
	return str(x)

func tostr(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL: return "nil"
		TYPE_BOOL: return "true" if v else "false"
		TYPE_FLOAT: return fmt_num(v)
		TYPE_INT: return str(v)
		TYPE_STRING: return v
	if v is BLTable:
		var t: BLTable = v
		if t.meta != null:
			var h: Variant = t.meta.hash.get("__tostring")
			if h is BLFunc:
				var r := call_fn(h, [t], c.line)
				if r.size() > 0 and typeof(r[0]) == TYPE_STRING: return r[0]
		return "table: 0x%08x" % (t.get_instance_id() & 0xffffffff)
	if v is BLFunc: return ("function: builtin: 0x%08x" if (v as BLFunc).is_native else "function: 0x%08x") % ((v as BLFunc).get_instance_id() & 0xffffffff)
	return str(v)

## Lua string-to-number coercion; null when not a number.
static func str_to_num(s: String) -> Variant:
	s = s.strip_edges()
	if s == "": return null
	if s.begins_with("0x") or s.begins_with("0X"):
		return float(s.hex_to_int()) if s.substr(2).is_valid_hex_number() else null
	if s.is_valid_float(): return s.to_float()
	return null

static func to_num(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT: return v
		TYPE_INT: return float(v)
		TYPE_STRING: return str_to_num(v)
	return null

static func truthy(v: Variant) -> bool:
	return not (v == null or (typeof(v) == TYPE_BOOL and not v))

static func raw_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b): return false
	return a == b

# --- operators (slow paths; the compiler inlines the float cases) ---
func arith(op: int, x: Variant, y: Variant, line: int, dx: String, dy: String) -> Variant:
	var a: Variant = to_num(x)
	var b: Variant = to_num(y)
	if a == null or b == null:
		var bad: Variant = y if a != null else x
		var d := dy if a != null else dx
		c.fail_at(line, "attempt to perform arithmetic on a %s value%s" % [type_name(bad), (" (%s)" % d) if d != "" else ""])
		return null
	return num_op(op, a, b)

static func num_op(op: int, a: float, b: float) -> float:
	match op:
		0: return a + b
		1: return a - b
		2: return a * b
		3: return a / b
		4: return NAN if b == 0.0 else a - floorf(a / b) * b
	return pow(a, b)

func less(x: Variant, y: Variant, line: int) -> bool:
	if typeof(x) == TYPE_FLOAT and typeof(y) == TYPE_FLOAT: return x < y
	if typeof(x) == TYPE_STRING and typeof(y) == TYPE_STRING: return x < y
	_cmp_fail(x, y, line); return false

func less_eq(x: Variant, y: Variant, line: int) -> bool:
	if typeof(x) == TYPE_FLOAT and typeof(y) == TYPE_FLOAT: return x <= y
	if typeof(x) == TYPE_STRING and typeof(y) == TYPE_STRING: return x <= y
	_cmp_fail(x, y, line); return false

func _cmp_fail(x: Variant, y: Variant, line: int) -> void:
	var tx := type_name(x)
	var ty := type_name(y)
	if tx == ty: c.fail_at(line, "attempt to compare two %s values" % tx)
	else: c.fail_at(line, "attempt to compare %s with %s" % [tx, ty])

func concat(x: Variant, y: Variant, line: int, dx: String, dy: String) -> Variant:
	var tx := typeof(x)
	var ty := typeof(y)
	if (tx == TYPE_STRING or tx == TYPE_FLOAT) and (ty == TYPE_STRING or ty == TYPE_FLOAT):
		var r: String = (x if tx == TYPE_STRING else fmt_num(x)) + (y if ty == TYPE_STRING else fmt_num(y))
		if c.str_len_max > 0 and r.length() > c.str_len_max:
			c.fail_at(line, "string too long (limit %d characters)" % c.str_len_max); return null
		c.add_str(r.length())
		return r
	var bad: Variant = y if (tx == TYPE_STRING or tx == TYPE_FLOAT) else x
	var d := dy if (tx == TYPE_STRING or tx == TYPE_FLOAT) else dx
	c.fail_at(line, "attempt to concatenate a %s value%s" % [type_name(bad), (" (%s)" % d) if d != "" else ""])
	return null

func length(x: Variant, line: int, d: String) -> Variant:
	if x is BLTable: return float((x as BLTable).arr.size())
	if typeof(x) == TYPE_STRING: return float((x as String).length())
	c.fail_at(line, "attempt to get length of a %s value%s" % [type_name(x), (" (%s)" % d) if d != "" else ""])
	return null

func neg(x: Variant, line: int, d: String) -> Variant:
	var a: Variant = to_num(x)
	if a == null:
		c.fail_at(line, "attempt to perform arithmetic on a %s value%s" % [type_name(x), (" (%s)" % d) if d != "" else ""])
		return null
	return -a

# --- indexing ---
func index_slow(o: Variant, k: Variant, line: int, d: String) -> Variant:
	if o is BLTable:
		var t: BLTable = o
		var v: Variant = t.get_v(k)
		if v == null and t.meta != null: return meta_index(t, k, line)
		return v
	if typeof(o) == TYPE_STRING: return string_lib.get_v(k)
	var ks := ""
	if typeof(k) == TYPE_STRING: ks = " (%s)" % d if d != "" else ""
	elif d != "": ks = " (%s)" % d
	c.fail_at(line, "attempt to index a %s value%s" % [type_name(o), ks])
	return null

func meta_index(o: BLTable, k: Variant, line: int) -> Variant:
	var cur: BLTable = o
	for _i in 16:
		if cur.meta == null: return null
		var h: Variant = cur.meta.hash.get("__index")
		if h == null: return null
		if h is BLFunc:
			var r := call_fn(h, [cur, k], line)
			return r[0] if r.size() > 0 else null
		if h is BLTable:
			var v: Variant = (h as BLTable).get_v(k)
			if v != null: return v
			cur = h
			continue
		return null
	return null

func setindex(o: Variant, k: Variant, v: Variant, line: int, d: String) -> void:
	if o is BLTable:
		var t: BLTable = o
		if t.meta != null and t.get_v(k) == null:
			var h: Variant = t.meta.hash.get("__newindex")
			if h is BLFunc: call_fn(h, [t, k, v], line); return
			if h is BLTable: setindex(h, k, v, line, d); return
		if not t.set_v(k, v):
			c.fail_at(line, "table index is nil" if k == null else "table index is NaN")
		return
	c.fail_at(line, "attempt to index a %s value%s" % [type_name(o), (" (%s)" % d) if d != "" else ""])

# --- garbage collector: marks from globals and host roots, empties unreachable tables (breaks cycles) ---
## Returns [entries, string bytes] of live data.
func gc() -> Array:
	gc_epoch += 1
	var ep := gc_epoch
	var stack: Array = [globals]
	stack.append_array(roots)
	var entries := 0
	var bytes := 0
	while not stack.is_empty():
		var o: Variant = stack.pop_back()
		if o is BLTable:
			var t: BLTable = o
			if t.mark == ep: continue
			t.mark = ep
			entries += t.arr.size() + t.hash.size()
			for v in t.arr:
				match typeof(v):
					TYPE_OBJECT: stack.append(v)
					TYPE_STRING: bytes += (v as String).length()
			for k in t.hash:
				match typeof(k):
					TYPE_OBJECT: stack.append(k)
					TYPE_STRING: bytes += (k as String).length()
				var v: Variant = t.hash[k]
				match typeof(v):
					TYPE_OBJECT: stack.append(v)
					TYPE_STRING: bytes += (v as String).length()
			if t.meta != null: stack.append(t.meta)
		elif o is BLFunc:
			var fn: BLFunc = o
			if fn.mark == ep: continue
			fn.mark = ep
			for box in fn.ups: stack.append(box)
		elif o is Array:   # host data: a Dictionary inside an Array (the timers of a chip) holds functions too
			for v in (o as Array):
				if typeof(v) == TYPE_OBJECT or typeof(v) == TYPE_ARRAY or typeof(v) == TYPE_DICTIONARY: stack.append(v)
		elif o is Dictionary:
			for k in (o as Dictionary):
				var v: Variant = o[k]
				if typeof(v) == TYPE_OBJECT or typeof(v) == TYPE_ARRAY or typeof(v) == TYPE_DICTIONARY: stack.append(v)
	var keep: Array = []
	for o in objs:
		if (o is BLTable and (o as BLTable).mark == ep) or (o is BLFunc and (o as BLFunc).mark == ep): keep.append(o)
		else: _kill(o)
	objs = keep
	since_gc = 0
	live_bytes = bytes
	c.live_entries = entries
	return [entries, bytes]

# --- plain-data export for hot swap and saves: tables become {"a": [...], "h": [[k, v], ...]}, functions are dropped ---
func export_val(v: Variant, depth := 0, budget: Array = [20000]) -> Variant:
	if v is BLTable:
		if depth > 12 or budget[0] <= 0: return null
		var t: BLTable = v
		var a: Array = []
		var h: Array = []
		for x in t.arr:
			budget[0] -= 1
			a.append(export_val(x, depth + 1, budget))
		for k in t.hash:
			budget[0] -= 1
			var ev: Variant = export_val(t.hash[k], depth + 1, budget)
			if ev != null: h.append([float(k) if typeof(k) == TYPE_INT else (k if typeof(k) in [TYPE_STRING, TYPE_FLOAT, TYPE_BOOL] else null), ev])
		return {"a": a, "h": h}
	if v is BLFunc: return null
	return v

func import_val(v: Variant, depth := 0) -> Variant:
	if v is Dictionary and v.has("a") and v.has("h") and depth < 14:
		var t := new_table()
		for x in v["a"]: t.set_v(float(t.arr.size() + 1), import_val(x, depth + 1))
		for kv in v["h"]:
			if kv.size() == 2 and kv[0] != null: t.set_v(kv[0], import_val(kv[1], depth + 1))
		return t
	if v is Dictionary: return null
	return v
