class_name BLCompiler
extends RefCounted
## Compiles a BlockLua AST into a tree of GDScript closures. Expressions are `func(f: Array) -> Variant`
## (f = frame: 0 upvalues, 1 varargs, 2 return values, 3.. locals; captured locals live in one-element boxes).
## Statements are `func(f) -> int` returning SIG_*. Errors never unwind: they set vm.c.failed and return nil.
const SIG_NONE := 0
const SIG_BREAK := 1
const SIG_RETURN := 2
const SIG_ERROR := 3
var vm: BLVm
var c: BLCtl

func _init(v: BLVm) -> void:
	vm = v; c = v.c

func compile_main(ast: Dictionary) -> BLFunc.Code:
	return _proto(ast)

func _proto(e: Dictionary) -> BLFunc.Code:
	var pr := BLFunc.Code.new()
	var fs: BLParser.FS = e.fs
	pr.nslots = fs.nslots
	pr.nparams = e.params.size()
	pr.vararg = fs.vararg
	pr.name = e.name
	pr.line = e.line
	var slots := PackedInt32Array()
	for v in e.params:
		slots.append(v.slot); pr.pboxed.append(v.captured)
	pr.pslots = slots
	pr.body = _block(e.body)
	return pr

# --- statements ---
func _block(stmts: Array) -> Callable:
	var cs: Array[Callable] = []
	for s in stmts: cs.append(_stmt(s))
	match cs.size():
		0: return func(_f: Array) -> int: return 0
		1: return cs[0]
		2:
			var a: Callable = cs[0]
			var b: Callable = cs[1]
			return func(f: Array) -> int:
				var s: int = a.call(f)
				if s != 0: return s
				return b.call(f)
	return func(f: Array) -> int:
		for st in cs:
			var s: int = st.call(f)
			if s != 0: return s
		return 0

func _stmt(s: Dictionary) -> Callable:
	match s.k:
		"local": return _local(s)
		"localfunc": return _localfunc(s)
		"assign": return _assign(s)
		"callstat":
			var m := _multi(s.e)
			return func(f: Array) -> int:
				m.call(f)
				return 3 if c.failed else 0
		"do": return _block(s.body)
		"while": return _while(s)
		"repeat": return _repeat(s)
		"if": return _if(s)
		"fornum": return _fornum(s)
		"forin": return _forin(s)
		"return": return _return(s)
		"break": return func(_f: Array) -> int: return 1
	push_error("BLCompiler: unknown statement " + str(s.k))
	return func(_f: Array) -> int: return 0

func _setter_local(v: Dictionary) -> Callable:
	var slot: int = v.slot
	if v.captured: return func(f: Array, x: Variant) -> void: f[slot][0] = x
	return func(f: Array, x: Variant) -> void: f[slot] = x

func _local(s: Dictionary) -> Callable:
	var vars: Array = s.vars
	var exprs: Array = s.exprs
	if vars.size() == 1 and exprs.size() == 1 and not _is_multi(exprs[0]):
		var e := _expr(exprs[0])
		var slot: int = vars[0].slot
		if vars[0].captured:
			return func(f: Array) -> int:
				var v: Variant = e.call(f)
				if c.failed: return 3
				f[slot] = [v]
				return 0
		return func(f: Array) -> int:
			var v: Variant = e.call(f)
			if c.failed: return 3
			f[slot] = v
			return 0
	var slots := PackedInt32Array()
	var caps: Array = []
	for v in vars: slots.append(v.slot); caps.append(v.captured)
	var lst := _list(exprs)
	var n := vars.size()
	return func(f: Array) -> int:
		var vals: Array = lst.call(f)
		if c.failed: return 3
		var nv := vals.size()
		for i in n:
			var v: Variant = vals[i] if i < nv else null
			f[slots[i]] = [v] if caps[i] else v
		return 0

func _localfunc(s: Dictionary) -> Callable:
	var slot: int = s.v.slot
	var captured: bool = s.v.captured
	var fe := _expr(s.fn)
	if captured:
		return func(f: Array) -> int:
			var box: Array = [null]
			f[slot] = box
			box[0] = fe.call(f)
			return 0
	return func(f: Array) -> int:
		f[slot] = fe.call(f)
		return 0

func _setter(t: Dictionary) -> Callable:
	match t.k:
		"local": return _setter_local(t.v)
		"upval":
			var idx: int = t.idx
			return func(f: Array, x: Variant) -> void: f[0][idx][0] = x
		"global":
			var nm: String = t.name
			return func(f: Array, x: Variant) -> void:
				if x == null: vm.globals.erase(nm)
				else: vm.globals[nm] = x
		"index":
			var oc := _expr(t.obj)
			var kc := _expr(t.key)
			var line: int = t.line
			var d: String = _desc_of(t.obj)
			return func(f: Array, x: Variant) -> void:
				var o: Variant = oc.call(f)
				var k: Variant = kc.call(f)
				if o is BLTable and (o as BLTable).meta == null:
					if not (o as BLTable).set_v(k, x):
						c.fail_at(line, "table index is nil" if k == null else "table index is NaN")
				else: vm.setindex(o, k, x, line, d)
	return func(_f: Array, _x: Variant) -> void: pass

func _assign(s: Dictionary) -> Callable:
	var targets: Array = s.targets
	var exprs: Array = s.exprs
	if targets.size() == 1 and exprs.size() == 1:
		var st := _setter(targets[0])
		var e := _expr(exprs[0])
		var t0: Dictionary = targets[0]
		if t0.k == "local" and not t0.v.captured:
			var slot: int = t0.v.slot
			return func(f: Array) -> int:
				var v: Variant = e.call(f)
				if c.failed: return 3
				f[slot] = v
				return 0
		return func(f: Array) -> int:
			var v: Variant = e.call(f)
			if c.failed: return 3
			st.call(f, v)
			return 3 if c.failed else 0
	var sets: Array[Callable] = []
	for t in targets: sets.append(_setter(t))
	var lst := _list(exprs)
	var n := sets.size()
	return func(f: Array) -> int:
		var vals: Array = lst.call(f)
		if c.failed: return 3
		var nv := vals.size()
		for i in n: (sets[i] as Callable).call(f, vals[i] if i < nv else null)
		return 3 if c.failed else 0

func _while(s: Dictionary) -> Callable:
	var cond := _expr(s.cond)
	var body := _block(s.body)
	return func(f: Array) -> int:
		while true:
			var x: Variant = cond.call(f)
			if c.failed: return 3
			if x == null or (typeof(x) == TYPE_BOOL and not x): break
			c.ops += 1
			if c.ops > c.limit and not c.slow(): return 3
			var sg: int = body.call(f)
			if sg != 0:
				if sg == 1: break
				return sg
		return 0

func _repeat(s: Dictionary) -> Callable:
	var cond := _expr(s.cond)
	var body := _block(s.body)
	return func(f: Array) -> int:
		while true:
			c.ops += 1
			if c.ops > c.limit and not c.slow(): return 3
			var sg: int = body.call(f)
			if sg != 0:
				if sg == 1: break
				return sg
			var x: Variant = cond.call(f)
			if c.failed: return 3
			if not (x == null or (typeof(x) == TYPE_BOOL and not x)): break
		return 0

func _if(s: Dictionary) -> Callable:
	var conds: Array[Callable] = []
	var blocks: Array[Callable] = []
	for x in s.conds: conds.append(_expr(x))
	for b in s.blocks: blocks.append(_block(b))
	var els: Callable = _block(s["else"]) if s["else"] != null else Callable()
	var has_else: bool = s["else"] != null
	if conds.size() == 1:
		var cd: Callable = conds[0]
		var bl: Callable = blocks[0]
		return func(f: Array) -> int:
			var x: Variant = cd.call(f)
			if c.failed: return 3
			if not (x == null or (typeof(x) == TYPE_BOOL and not x)): return bl.call(f)
			if has_else: return els.call(f)
			return 0
	return func(f: Array) -> int:
		for i in conds.size():
			var x: Variant = (conds[i] as Callable).call(f)
			if c.failed: return 3
			if not (x == null or (typeof(x) == TYPE_BOOL and not x)): return (blocks[i] as Callable).call(f)
		if has_else: return els.call(f)
		return 0

func _fornum(s: Dictionary) -> Callable:
	var ea := _expr(s.a)
	var eb := _expr(s.b)
	var ec: Callable = _expr(s.c) if s.c != null else Callable()
	var has_step: bool = s.c != null
	var body := _block(s.body)
	var slot: int = s.v.slot
	var boxed: bool = s.v.captured
	var line: int = s.line
	return func(f: Array) -> int:
		var a: Variant = BLVm.to_num(ea.call(f))
		var b: Variant = BLVm.to_num(eb.call(f))
		var st: Variant = BLVm.to_num(ec.call(f)) if has_step else 1.0
		if c.failed: return 3
		if a == null: c.fail_at(line, "'for' initial value must be a number"); return 3
		if b == null: c.fail_at(line, "'for' limit must be a number"); return 3
		if st == null: c.fail_at(line, "'for' step must be a number"); return 3
		if st == 0.0: c.fail_at(line, "'for' step is zero"); return 3
		var i: float = a
		var lim: float = b
		var step: float = st
		while (i <= lim) if step > 0.0 else (i >= lim):
			c.ops += 1
			if c.ops > c.limit and not c.slow(): return 3
			f[slot] = [i] if boxed else i
			var sg: int = body.call(f)
			if sg != 0:
				if sg == 1: break
				return sg
			i += step
		return 0

func _forin(s: Dictionary) -> Callable:
	var lst := _list(s.exprs)
	var body := _block(s.body)
	var vars: Array = s.vars
	var slots := PackedInt32Array()
	var caps: Array = []
	for v in vars: slots.append(v.slot); caps.append(v.captured)
	var nv := vars.size()
	var line: int = s.line
	return func(f: Array) -> int:
		var init: Array = lst.call(f)
		if c.failed: return 3
		var fn: Variant = init[0] if init.size() > 0 else null
		var state: Variant = init[1] if init.size() > 1 else null
		var ctl: Variant = init[2] if init.size() > 2 else null
		if fn is BLFunc and fn == vm.next_fn and state is BLTable and ctl == null:
			var t: BLTable = state
			var i := 0
			while i < t.arr.size():
				var v: Variant = t.arr[i]
				i += 1
				if v == null: continue
				c.ops += 1
				if c.ops > c.limit and not c.slow(): return 3
				_bind2(f, slots, caps, nv, float(i), v)
				var sg: int = body.call(f)
				if sg != 0:
					if sg == 1: return 0
					return sg
			for k in t.hash.keys():
				var v: Variant = t.hash.get(k)
				if v == null: continue
				c.ops += 1
				if c.ops > c.limit and not c.slow(): return 3
				_bind2(f, slots, caps, nv, float(k) if typeof(k) == TYPE_INT else k, v)
				var sg: int = body.call(f)
				if sg != 0:
					if sg == 1: return 0
					return sg
			return 0
		if fn is BLFunc and fn == vm.ipairs_iter and state is BLTable:
			var t: BLTable = state
			var i := 0
			while i < t.arr.size():
				var v: Variant = t.arr[i]
				i += 1
				if v == null: break
				c.ops += 1
				if c.ops > c.limit and not c.slow(): return 3
				_bind2(f, slots, caps, nv, float(i), v)
				var sg: int = body.call(f)
				if sg != 0:
					if sg == 1: return 0
					return sg
			return 0
		while true:
			c.ops += 1
			if c.ops > c.limit and not c.slow(): return 3
			var r: Array = vm.call_fn(fn, [state, ctl], line, "for iterator")
			if c.failed: return 3
			if r.is_empty() or r[0] == null: break
			ctl = r[0]
			var nr := r.size()
			for i in nv:
				var v: Variant = r[i] if i < nr else null
				f[slots[i]] = [v] if caps[i] else v
			var sg: int = body.call(f)
			if sg != 0:
				if sg == 1: break
				return sg
		return 0

func _bind2(f: Array, slots: PackedInt32Array, caps: Array, nv: int, k: Variant, v: Variant) -> void:
	f[slots[0]] = [k] if caps[0] else k
	if nv > 1: f[slots[1]] = [v] if caps[1] else v
	for i in range(2, nv): f[slots[i]] = [null] if caps[i] else null

func _return(s: Dictionary) -> Callable:
	var exprs: Array = s.exprs
	if exprs.size() == 0: return func(f: Array) -> int: f[2] = BLVm.EMPTY; return 2
	if exprs.size() == 1 and not _is_multi(exprs[0]):
		var e := _expr(exprs[0])
		return func(f: Array) -> int:
			var v: Variant = e.call(f)
			if c.failed: return 3
			f[2] = [v]
			return 2
	var lst := _list(exprs)
	return func(f: Array) -> int:
		var vals: Array = lst.call(f)
		if c.failed: return 3
		f[2] = vals
		return 2

# --- expressions ---
func _is_multi(e: Dictionary) -> bool: return e.k == "call" or e.k == "method" or e.k == "vararg"

func _desc_of(e: Dictionary) -> String:
	match e.k:
		"local": return "local '%s'" % e.name
		"upval": return "upvalue '%s'" % e.name
		"global": return "global '%s'" % e.name
		"index": return e.get("desc", "")
		"method": return "method '%s'" % e.name
		"const": return "constant" if e.v is String else ""
	return ""

## Expression list as one Array, the last call or vararg expanded.
func _list(exprs: Array) -> Callable:
	var n := exprs.size()
	if n == 0: return func(_f: Array) -> Array: return []
	var cs: Array[Callable] = []
	var multi := Callable()
	var has_multi := _is_multi(exprs[n - 1])
	for i in n - 1: cs.append(_expr(exprs[i]))
	if has_multi: multi = _multi(exprs[n - 1])
	else: cs.append(_expr(exprs[n - 1]))
	if has_multi:
		return func(f: Array) -> Array:
			var out: Array = []
			for x in cs: out.append(x.call(f))
			out.append_array(multi.call(f))
			return out
	if cs.size() == 1:
		var only: Callable = cs[0]
		return func(f: Array) -> Array: return [only.call(f)]
	return func(f: Array) -> Array:
		var out: Array = []
		for x in cs: out.append(x.call(f))
		return out

## Multi-value expression: returns an Array.
func _multi(e: Dictionary) -> Callable:
	match e.k:
		"vararg": return func(f: Array) -> Array: return f[1]
		"call":
			var fc := _expr(e.fn)
			var args := _list(e.args)
			var line: int = e.line
			var d: String = e.get("desc", "")
			return func(f: Array) -> Array:
				var fv: Variant = fc.call(f)
				var a: Array = args.call(f)
				if c.failed: return BLVm.EMPTY
				return vm.call_fn(fv, a, line, d)
		"method":
			var oc := _expr(e.obj)
			var args := _list(e.args)
			var line: int = e.line
			var nm: String = e.name
			var d := "method '%s'" % nm
			var od := _desc_of(e.obj)
			return func(f: Array) -> Array:
				var o: Variant = oc.call(f)
				if c.failed: return BLVm.EMPTY
				var fv: Variant
				if o is BLTable and (o as BLTable).meta == null: fv = (o as BLTable).hash.get(nm)
				else: fv = vm.index_slow(o, nm, line, od)
				var a: Array = args.call(f)
				if c.failed: return BLVm.EMPTY
				a.push_front(o)
				return vm.call_fn(fv, a, line, d)
	var one := _expr(e)
	return func(f: Array) -> Array: return [one.call(f)]

func _first(m: Callable) -> Callable:
	return func(f: Array) -> Variant:
		var r: Array = m.call(f)
		return r[0] if r.size() > 0 else null

func _expr(e: Dictionary) -> Callable:
	match e.k:
		"const":
			var v: Variant = e.v
			return func(_f: Array) -> Variant: return v
		"local":
			var slot: int = e.v.slot
			if e.v.captured: return func(f: Array) -> Variant: return f[slot][0]
			return func(f: Array) -> Variant: return f[slot]
		"upval":
			var idx: int = e.idx
			return func(f: Array) -> Variant: return f[0][idx][0]
		"global":
			var nm: String = e.name
			return func(_f: Array) -> Variant: return vm.globals.get(nm)
		"vararg":
			return func(f: Array) -> Variant:
				var a: Array = f[1]
				return a[0] if a.size() > 0 else null
		"paren": return _expr(e.e)
		"call", "method": return _first(_multi(e))
		"function": return _closure(e)
		"table": return _table(e)
		"index": return _index(e)
		"binop": return _binop(e)
		"unop": return _unop(e)
	push_error("BLCompiler: unknown expression " + str(e.k))
	return func(_f: Array) -> Variant: return null

func _closure(e: Dictionary) -> Callable:
	var pr := _proto(e)
	var fs: BLParser.FS = e.fs
	var is_local := PackedInt32Array()
	var refs := PackedInt32Array()
	for d in fs.ups:
		is_local.append(1 if d.local else 0)
		refs.append(d.v.slot if d.local else d.idx)
	var n := refs.size()
	return func(f: Array) -> Variant:
		var ups: Array = []
		for i in n: ups.append(f[refs[i]] if is_local[i] == 1 else f[0][refs[i]])
		return vm.new_closure(pr, ups)

func _table(e: Dictionary) -> Callable:
	var items: Array = e.items
	var keys: Array[Callable] = []
	var vals: Array[Callable] = []
	var pos: Array[Callable] = []
	var multi := Callable()
	var has_multi := false
	var line: int = e.line
	for i in items.size():
		var it: Dictionary = items[i]
		if it.t == "key":
			keys.append(_expr(it.key)); vals.append(_expr(it.val))
		elif i == items.size() - 1 and _is_multi(it.val):
			multi = _multi(it.val); has_multi = true
		else: pos.append(_expr(it.val))
	return func(f: Array) -> Variant:
		var t := vm.new_table()
		for x in pos:
			var v: Variant = x.call(f)
			t.arr.append(v); c.add_entry()
		if has_multi:
			for v in multi.call(f):
				t.arr.append(v); c.add_entry()
		while not t.arr.is_empty() and t.arr[t.arr.size() - 1] == null: t.arr.pop_back()
		for i in keys.size():
			var k: Variant = (keys[i] as Callable).call(f)
			var v: Variant = (vals[i] as Callable).call(f)
			if not t.set_v(k, v): c.fail_at(line, "table index is nil" if k == null else "table index is NaN")
		return t

func _index(e: Dictionary) -> Callable:
	var oc := _expr(e.obj)
	var line: int = e.line
	var d := _desc_of(e.obj)
	if e.key.k == "const" and e.key.v is String:
		var key: String = e.key.v
		return func(f: Array) -> Variant:
			var o: Variant = oc.call(f)
			if o is BLTable:
				var t: BLTable = o
				var v: Variant = t.hash.get(key)
				if v != null or t.meta == null: return v
				return vm.meta_index(t, key, line)
			return vm.index_slow(o, key, line, d)
	var kc := _expr(e.key)
	return func(f: Array) -> Variant:
		var o: Variant = oc.call(f)
		var k: Variant = kc.call(f)
		if o is BLTable:
			var t: BLTable = o
			var v: Variant = t.get_v(k)
			if v != null or t.meta == null: return v
			return vm.meta_index(t, k, line)
		return vm.index_slow(o, k, line, d)

func _unop(e: Dictionary) -> Callable:
	var a := _expr(e.e)
	var line: int = e.line
	var d := _desc_of(e.e)
	match e.op:
		"not":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				return x == null or (typeof(x) == TYPE_BOOL and not x)
		"-":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				if typeof(x) == TYPE_FLOAT: return -x
				return vm.neg(x, line, d)
	return func(f: Array) -> Variant:
		var x: Variant = a.call(f)
		if x is BLTable: return float((x as BLTable).arr.size())
		return vm.length(x, line, d)

func _binop(e: Dictionary) -> Callable:
	var op: String = e.op
	var a := _expr(e.a)
	var b := _expr(e.b)
	var line: int = e.line
	var da := _desc_of(e.a)
	var db := _desc_of(e.b)
	match op:
		"and":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				if x == null or (typeof(x) == TYPE_BOOL and not x): return x
				return b.call(f)
		"or":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				if x == null or (typeof(x) == TYPE_BOOL and not x): return b.call(f)
				return x
		"==":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				var y: Variant = b.call(f)
				if typeof(x) != typeof(y): return false
				return x == y
		"~=":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				var y: Variant = b.call(f)
				if typeof(x) != typeof(y): return true
				return x != y
		"<":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				var y: Variant = b.call(f)
				if typeof(x) == TYPE_FLOAT and typeof(y) == TYPE_FLOAT: return x < y
				return vm.less(x, y, line)
		">":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				var y: Variant = b.call(f)
				if typeof(x) == TYPE_FLOAT and typeof(y) == TYPE_FLOAT: return x > y
				return vm.less(y, x, line)
		"<=":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				var y: Variant = b.call(f)
				if typeof(x) == TYPE_FLOAT and typeof(y) == TYPE_FLOAT: return x <= y
				return vm.less_eq(x, y, line)
		">=":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				var y: Variant = b.call(f)
				if typeof(x) == TYPE_FLOAT and typeof(y) == TYPE_FLOAT: return x >= y
				return vm.less_eq(y, x, line)
		"..":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				var y: Variant = b.call(f)
				if typeof(x) == TYPE_STRING and typeof(y) == TYPE_STRING:
					var r: String = x + y
					if c.str_len_max > 0 and r.length() > c.str_len_max:
						c.fail_at(line, "string too long (limit %d characters)" % c.str_len_max); return null
					c.add_str(r.length())
					return r
				return vm.concat(x, y, line, da, db)
		"+":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				var y: Variant = b.call(f)
				if typeof(x) == TYPE_FLOAT and typeof(y) == TYPE_FLOAT: return x + y
				return vm.arith(0, x, y, line, da, db)
		"-":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				var y: Variant = b.call(f)
				if typeof(x) == TYPE_FLOAT and typeof(y) == TYPE_FLOAT: return x - y
				return vm.arith(1, x, y, line, da, db)
		"*":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				var y: Variant = b.call(f)
				if typeof(x) == TYPE_FLOAT and typeof(y) == TYPE_FLOAT: return x * y
				return vm.arith(2, x, y, line, da, db)
		"/":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				var y: Variant = b.call(f)
				if typeof(x) == TYPE_FLOAT and typeof(y) == TYPE_FLOAT: return x / y
				return vm.arith(3, x, y, line, da, db)
		"%":
			return func(f: Array) -> Variant:
				var x: Variant = a.call(f)
				var y: Variant = b.call(f)
				if typeof(x) == TYPE_FLOAT and typeof(y) == TYPE_FLOAT:
					return NAN if y == 0.0 else x - floorf(x / y) * y
				return vm.arith(4, x, y, line, da, db)
	return func(f: Array) -> Variant:
		var x: Variant = a.call(f)
		var y: Variant = b.call(f)
		if typeof(x) == TYPE_FLOAT and typeof(y) == TYPE_FLOAT: return pow(x, y)
		return vm.arith(5, x, y, line, da, db)
