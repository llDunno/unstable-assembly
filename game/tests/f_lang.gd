extends Node
## BlockLua language test suite. Run: ./gd run -- --no-ui --test=res://tests/f_lang.gd
var _pass := 0
var _fail := 0

func _ready() -> void:
	_run()
	print("[f_lang] %d passed, %d failed" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _ok(name: String, cond: bool, extra := "") -> void:
	if cond: _pass += 1
	else:
		_fail += 1; print("FAIL: ", name, " ", extra)

## Runs code; returns {out: String (prints joined by |), err: String, vm}
func ev(code: String, ops := 0, time_us := 0) -> Dictionary:
	var vm := BLVm.new()
	vm.c.depth_max = 60
	vm.c.str_len_max = 100000
	var lines: PackedStringArray = []
	vm.out = func(s: String): lines.append(s)
	var e := vm.load_source(code)
	if e != "": vm.dispose(); return {"out": "", "err": e, "vm": null, "phase": "compile"}
	vm.c.begin_event(ops, time_us)
	vm.run_main()
	var res := {"out": "|".join(lines), "err": vm.c.err if vm.c.failed else "", "vm": vm, "phase": "run"}
	return res

func eq(name: String, code: String, want: String) -> void:
	var r := ev(code)
	_ok(name, r.err == "" and r.out == want, "got '%s' err '%s' want '%s'" % [r.out, r.err, want])
	if r.vm: r.vm.dispose()

func err(name: String, code: String, want_part: String) -> void:
	var r := ev(code)
	_ok(name, r.err != "" or r.phase == "compile", "expected error, got out '%s'" % r.out)
	var msg: String = r.err if r.phase == "run" else r.get("err", "")
	_ok(name + " msg", msg.contains(want_part), "msg '%s' lacks '%s'" % [msg, want_part])
	if r.vm: r.vm.dispose()

func _run() -> void:
	for sec in ["_basics", "_strings", "_tables", "_functions", "_control", "_errors", "_limits", "_lib"]:
		print("[f_lang] ", sec)
		call(sec)

# [code, expected output] pairs
func _cases(prefix: String, cases: Array) -> void:
	var n := 0
	for cs in cases:
		n += 1
		eq("%s#%d %s" % [prefix, n, str(cs[0]).substr(0, 60)], cs[0], cs[1])

func _basics() -> void:
	_cases("basic", [
		["print(1)", "1"], ["print(1+2*3, 7%3, 2^10, 10/4)", "7\t1\t1024\t2.5"], ["print(-3%5, 5.5%2, -2^2, 2^3^2)", "2\t1.5\t-4\t512"],
		["print(1e3, 0x10, 0xff, .5, 3., 1e-2)", "1000\t16\t255\t0.5\t3\t0.01"], ["print(7/2, 8/2, 1/3)", "3.5\t4\t0.33333333333333"],
		["print(-0.5, 100000000000000, 123456.789)", "-0.5\t100000000000000\t123456.789"], ["print(2^53, 1e15, 1e100)", "9.007199254741e+15\t1e+15\t1e+100"],
		["print(1/0, -1/0)", "inf\t-inf"], ["print(0/0 ~= 0/0)", "true"],
		["print(1 == 1, 1 == 2, 'a' == 'a', 'a' == 'b', 1 == '1', nil == false, nil == nil)", "true\tfalse\ttrue\tfalse\tfalse\tfalse\ttrue"],
		["print(1 < 2, 2 < 1, 1 <= 1, 2 >= 3, 'a' < 'b', 'b' < 'a', 'abc' < 'abd')", "true\tfalse\ttrue\tfalse\ttrue\tfalse\ttrue"],
		["print(1 ~= 2, 'x' ~= 'x')", "true\tfalse"],
		["print(not nil, not false, not 0, not 'x', not not nil)", "true\ttrue\tfalse\tfalse\tfalse"],
		["print(1 and 2, nil and 2, false and 2, 1 or 2, nil or 2, false or nil)", "2\tnil\tfalse\t1\t2\tnil"],
		["print(nil and nil or 3, 1 and nil or 5)", "3\t5"],
		["local a = 5 local b = a > 3 and 'big' or 'small' print(b)", "big"],
		["print(type(nil), type(true), type(1), type('s'), type({}), type(print), type(function() end))", "nil\tboolean\tnumber\tstring\ttable\tfunction\tfunction"],
		["print(tostring(nil), tostring(true), tostring(12), tostring('x'), tostring(1.5))", "nil\ttrue\t12\tx\t1.5"],
		["print(tonumber('12'), tonumber('0x1f'), tonumber('1e2'), tonumber('abc'), tonumber(' 5 '), tonumber('10', 2), tonumber('ff', 16), tonumber(nil))", "12\t31\t100\tnil\t5\t2\t255\tnil"],
		["print('10' + 5, '3' * '4', 10 .. '')", "15\t12\t10"],
		["local x = 1 x = x + 1 x = x * 10 print(x)", "20"],
		["a = 1 b = a + 1 print(a, b, c)", "1\t2\tnil"],
		["local a, b, c = 1, 2 print(a, b, c)", "1\t2\tnil"], ["local a, b = 1, 2, 3 print(a, b)", "1\t2"],
		["local a, b = 1, 2 a, b = b, a print(a, b)", "2\t1"],
		["-- comment\nprint(1) --[[ block\ncomment ]] print(2) --[==[ x ]==] print(3)", "1|2|3"],
		["print(#'hello', #'', #{1,2,3})", "5\t0\t3"], ["print(- -3, -(-3), - - -3)", "3\t3\t-3"],
		["print(2*3+4, 2+3*4, (2+3)*4, 10-2-3, 2^2*3, 100/10/5)", "10\t14\t20\t5\t12\t2"],
		["print(1 .. 2 == '12', 'a'..'b' == 'ab')", "true\ttrue"], ["print(5 % -3, -5 % 3, 5.5 % -2)", "-1\t1\t-0.5"],
		["print(1 < 2 == true, not 1 == 2)", "true\tfalse"], ["print(3 - -2, 3 + -2)", "5\t1"],
		["do local a = 1 do local a = 2 print(a) end print(a) end", "2|1"], [";;; print(1);", "1"],
		["local t = {} t.x = 1 t['y'] = 2 print(t.x + t.y)", "3"],
	])

func _strings() -> void:
	_cases("str", [
		["print('a\\nb' == 'a' .. '\\n' .. 'b', 'tab\\there', \"q\\\"q\", 'it\\'s')", "true\ttab\there\tq\"q\tit's"], ["print('\\65\\066\\x43')", "ABC"],
		["print([[long\nstring]], [==[a]]b]==])", "long\nstring\ta]]b"], ["print(#[[\nx]])", "1"],
		["print(('abc'):upper(), ('ABC'):lower(), ('abc'):len(), ('abc'):rep(3), ('abc'):reverse())", "ABC\tabc\t3\tabcabcabc\tcba"],
		["local s = 'hello' print(s:sub(2, 3), s:sub(-3), s:sub(2), s:sub(0), s:sub(10), s:sub(-100, 2), s:sub(3, 2))", "el\tllo\tello\thello\t\the\t"],
		["print(string.sub('hello', 1, 1), string.len('abc'), string.upper('x'))", "h\t3\tX"],
		["print(string.find('hello world', 'o w'), string.find('hello', 'z'), string.find('hello', 'l', 4), string.find('a.b', '.', 1, true))", "5\tnil\t4\t2\t2"],
		["print(string.rep('ab', 0), string.rep('x', 3), #string.rep('abc', 100))", "\txxx\t300"],
		["print(string.format('%d %s %5.2f %x %05d %-4s| %%', 42, 'hi', 3.14159, 255, 7, 'ab'))", "42 hi  3.14 ff 00007 ab  | %"],
		["print(string.format('%s %s %s', nil, true, 1.5), string.format('%d', 3.9), string.format('%3d|%-3d|', 5, 5))", "nil true 1.5\t3\t  5|5  |"],
		["print(string.format('%q', 'a\"b'), string.format('%c%c', 72, 105))", "\"a\\\"b\"\tHi"],
		["local t = string.split('a,b,c', ',') print(#t, t[1], t[3])", "3\ta\tc"], ["local t = ('a b  c'):split(' ') print(#t)", "4"],
		["print(string.byte('A'), string.byte('abc', 2), string.char(72, 105), ('x'):byte(5))", "65\t98\tHi"],
		["print(string.trim('  hi  ') .. '|', ('a-b-c'):replace('-', '+'))", "hi|\ta+b+c"], ["print(('abc'):find('c'))", "3\t3"],
		["print(#'äö')", "2"], ["local s = 'x' for i = 1, 3 do s = s .. i end print(s)", "x123"],
		["print(1 .. '', 1.5 .. '|', -0 .. '')", "1\t1.5|\t0"], ["print(('%d items'):format(3))", "3 items"],
		["print(tostring(12345678901234), 2^31, 1234.5)", "12345678901234\t2147483648\t1234.5"],
		["print(#tostring({}) > 7, tostring(print):sub(1, 9))", "true\tfunction:"],
	])

func _tables() -> void:
	_cases("tab", [
		["local t = {10, 20, 30} print(#t, t[1], t[3], t[4])", "3\t10\t30\tnil"], ["local t = {} t[1] = 'a' t[2] = 'b' t[4] = 'd' print(#t, t[4])", "2\td"],
		["local t = {1, 2, 3} t[#t + 1] = 4 t[#t] = nil print(#t)", "3"], ["local t = {x = 1, y = 2, ['z w'] = 3} print(t.x, t.y, t['z w'])", "1\t2\t3"],
		["local t = {1, 2, nil, 4} print(t[4])", "4"], ["local t = {[1] = 'a', [2] = 'b'} print(#t, t[2])", "2\tb"], ["local t = {} t[1.0] = 'x' print(t[1], #t)", "x\t1"],
		["local t = {} t[2^53] = 1 t[1.5] = 2 print(t[1.5], t[2^53])", "2\t1"], ["local t = {} t[true] = 1 t[false] = 2 print(t[true], t[false])", "1\t2"],
		["local k = {} local t = {[k] = 5} print(t[k], t[{}])", "5\tnil"], ["local t = {{1, 2}, {3, 4}} print(t[2][1], #t[1])", "3\t2"],
		["local t = {a = {b = {c = 'deep'}}} print(t.a.b.c)", "deep"], ["local t = {f = function(self, x) return x * 2 end} print(t:f(4), t.f(t, 5))", "8\t10"],
		["local t = {1, 2, 3} local s = 0 for i, v in ipairs(t) do s = s + i * v end print(s)", "14"],
		["local t = {a = 1, b = 2, c = 3} local n, s = 0, 0 for k, v in pairs(t) do n = n + 1 s = s + v end print(n, s)", "3\t6"],
		["local t = {1, 2, x = 'a'} local ks = {} for k in pairs(t) do ks[#ks + 1] = tostring(k) end print(table.concat(ks, ','))", "1,2,x"],
		["local t = {1, 2, nil, 4} local n = 0 for _ in ipairs(t) do n = n + 1 end print(n)", "2"],
		["local t = {} for i = 1, 100 do t[i] = i end local s = 0 for _, v in ipairs(t) do s = s + v end print(#t, s)", "100\t5050"],
		["local t = {1, 2, 3} for i = 1, 3 do t[i] = nil end print(#t, next(t))", "0\tnil"], ["local t = {x = 1} t.x = nil print(next(t))", "nil"],
		["local t = {5, 6} print(next(t))", "1\t5"], ["local t = {5, 6} print(next(t, 1))", "2\t6"], ["local t = {5} print(next(t, 1))", "nil"],
		["local t = {1, 2, 3} table.insert(t, 4) table.insert(t, 1, 0) print(table.concat(t, ','))", "0,1,2,3,4"],
		["local t = {1, 2, 3} print(table.remove(t), table.remove(t, 1), #t, t[1])", "3\t1\t1\t2"], ["local t = {} print(table.remove(t), #t)", "nil\t0"],
		["local t = {'b', 'c', 'a'} table.sort(t) print(table.concat(t))", "abc"], ["local t = {3, 1, 2} table.sort(t, function(a, b) return a > b end) print(table.concat(t, ' '))", "3 2 1"],
		["local t = {5, 2, 8, 1, 9, 3, 7} table.sort(t) print(table.concat(t, ' '))", "1 2 3 5 7 8 9"],
		["local t = {{n = 2}, {n = 1}, {n = 3}} table.sort(t, function(a, b) return a.n < b.n end) print(t[1].n, t[2].n, t[3].n)", "1\t2\t3"],
		["local t = {} for i = 1, 200 do t[i] = (i * 37) % 101 end table.sort(t) local ok = true for i = 2, 200 do if t[i - 1] > t[i] then ok = false end end print(ok)", "true"],
		["print(table.concat({1, 2, 3}, '-'), table.concat({}, 'x') .. '|', table.concat({'a', 'b', 'c'}, ',', 2, 3))", "1-2-3\t|\tb,c"],
		["print(unpack({1, 2, 3}))", "1\t2\t3"], ["print(table.unpack({1, 2, 3}, 2))", "2\t3"], ["print(select('#', 1, nil, 3), select(2, 'a', 'b', 'c'))", "3\tb\tc"],
		["local t = {1, 2} local c = table.copy(t) c[1] = 9 print(t[1], c[1])", "1\t9"], ["local t = {1,2} table.clear(t) print(#t)", "0"],
		["local t = setmetatable({}, {__index = function(t, k) return k .. '!' end}) print(t.foo, t.bar)", "foo!\tbar!"],
		["local base = {hi = function() return 'hi' end} local o = setmetatable({}, {__index = base}) print(o.hi())", "hi"],
		["local C = {} C.__index = C function C.new(x) return setmetatable({x = x}, C) end function C:get() return self.x end print(C.new(7):get())", "7"],
		["local t = setmetatable({}, {__newindex = function(t, k, v) rawset(t, k, v * 2) end}) t.a = 5 print(t.a)", "10"],
		["local t = setmetatable({}, {__tostring = function() return 'OBJ' end}) print(tostring(t))", "OBJ"],
		["local t = setmetatable({}, {__call = function(self, a) return a + 1 end}) print(t(4))", "5"],
		["local t = {} print(rawget(t, 'x'), rawequal(t, t), rawequal(t, {}), getmetatable(t))", "nil\ttrue\tfalse\tnil"],
		["local t = {1, 2, 3} local n = 0 for k, v in pairs(t) do n = n + 1 t[k] = nil end print(n, #t)", "3\t0"],
		["local a = {} local b = a a.x = 1 print(b.x, a == b, a == {})", "1\ttrue\tfalse"],
		["local t = {n = 0} function t.inc() t.n = t.n + 1 end t.inc() t.inc() print(t.n)", "2"],
		["local v = vec.new(1, 2, 3) local w = vec.add(v, vec.new(1, 1, 1)) print(w.x, w.y, w.z, vec.len(vec.new(3, 4, 0)), vec.dot(v, v))", "2\t3\t4\t5\t14"],
		["local t = {...} print(#t)", "0"],
	])

func _functions() -> void:
	_cases("fn", [
		["local function f(a, b) return a + b end print(f(1, 2))", "3"], ["function f(a) return a * 2 end print(f(4))", "8"],
		["local function f(a, b) return a, b end print(f(1)) print(f(1, 2, 3))", "1\tnil|1\t2"],
		["local function f() return 1, 2, 3 end print(f()) print((f())) print(f(), 10) print(10, f())", "1\t2\t3|1|1\t10|10\t1\t2\t3"],
		["local function f() return 1, 2 end local a, b, c = f() print(a, b, c) local t = {f(), f()} print(#t)", "1\t2\tnil|3"],
		["local function fact(n) if n <= 1 then return 1 end return n * fact(n - 1) end print(fact(10))", "3628800"],
		["local function fib(n) if n < 2 then return n end return fib(n - 1) + fib(n - 2) end print(fib(15))", "610"],
		["function fib(n) if n < 2 then return n end return fib(n - 1) + fib(n - 2) end print(fib(12))", "144"],
		["local function mk() local n = 0 return function() n = n + 1 return n end end local a, b = mk(), mk() a() a() print(a(), b())", "3\t1"],
		["local fs = {} for i = 1, 3 do fs[i] = function() return i end end print(fs[1](), fs[2](), fs[3]())", "1\t2\t3"],
		["local fs = {} local i = 0 while i < 3 do i = i + 1 local j = i fs[i] = function() j = j + 10 return j end end print(fs[1](), fs[1](), fs[2]())", "11\t21\t12"],
		["local x = 1 local function f() return x end x = 2 print(f())", "2"], ["local x = 1 local function f() x = x + 1 end f() f() print(x)", "3"],
		["local function counter() local c = 0 return function() c = c + 1 return c end, function() return c end end local inc, get = counter() inc() inc() print(get())", "2"],
		["local function f(...) return select('#', ...) end print(f(), f(1), f(1, nil, nil))", "0\t1\t3"],
		["local function f(...) local a, b = ... return a, b end print(f(1, 2, 3))", "1\t2"],
		["local function f(...) return {...} end print(#f(1, 2, 3))", "3"], ["local function f(...) return ... end print(f(1, 2, 3))", "1\t2\t3"],
		["local function f(a, ...) return a, select('#', ...) end print(f(1, 2, 3))", "1\t2"],
		["local function sum(...) local s = 0 for _, v in ipairs({...}) do s = s + v end return s end print(sum(1, 2, 3, 4))", "10"],
		["local t = {} function t.a() return 1 end function t:b() return self == t end print(t.a(), t:b())", "1\ttrue"],
		["local t = {x = {}} function t.x.f() return 'deep' end print(t.x.f())", "deep"],
		["local o = {v = 5} function o:add(n) self.v = self.v + n return self end print(o:add(1):add(2).v)", "8"],
		["print((function(a) return a + 1 end)(2))", "3"], ["print(type(function() end))", "function"],
		["local f = function(...) return select('#', ...) end print(f(nil, nil))", "2"],
		["local function f(f) return f end print(f(3))", "3"], ["local a = 1 local function f(a) a = a + 1 return a end print(f(5), a)", "6\t1"],
		["local function even(n) if n == 0 then return true end return odd(n - 1) end function odd(n) if n == 0 then return false end return even(n - 1) end print(even(4))", "true"],
		["local f = print f('via local')", "via local"], ["local s = 0 local function add(n) s = s + n end for i = 1, 5 do add(i) end print(s)", "15"],
		["local t = {f = print} t.f('x')", "x"], ["print(pcall(function() return 1, 2 end))", "true\t1\t2"],
		["print(pcall(function() error('boom') end))", "false\tline 1: boom"], 
		["print(select(-1, 'a', 'b', 'c'))", "c"], ["print(type(print), type(math.floor))", "function\tfunction"],
		["local function f() return f end print(f() == f)", "true"],
		["print(pcall(function() local x = nil; return x.y end))", "false\tline 1: attempt to index a nil value (local 'x')"],
		["local ok, e = pcall(function() error('a') end) local ok2 = pcall(function() end) print(ok, ok2)", "false\ttrue"],
		["print(assert(1, 'm'), pcall(assert, false, 'bad'))", "1\tfalse\tline 1: bad"],
		["print(pcall(assert, nil))", "false\tline 1: assertion failed!"],
	])

func _control() -> void:
	_cases("ctl", [
		["for i = 1, 3 do print(i) end", "1|2|3"], ["for i = 3, 1, -1 do print(i) end", "3|2|1"], ["for i = 1, 0 do print(i) end print('none')", "none"],
		["for i = 0, 1, 0.5 do print(i) end", "0|0.5|1"], ["for i = 10, 1, -3 do print(i) end", "10|7|4|1"], ["for i = 1, 3 do local i = i * 2 print(i) end", "2|4|6"],
		["local n = 0 for i = 1, 10 do if i % 2 == 0 then n = n + i end end print(n)", "30"],
		["for i = 1, 10 do if i > 3 then break end print(i) end", "1|2|3"], ["local i = 0 while true do i = i + 1 if i == 5 then break end end print(i)", "5"],
		["local i = 0 repeat i = i + 1 until i >= 3 print(i)", "3"], ["local i = 0 repeat local j = i + 1 i = j until j > 2 print(i)", "3"],
		["local i = 0 while i < 3 do i = i + 1 end print(i)", "3"], ["local n = 0 for i = 1, 3 do for j = 1, 3 do if j == 2 then break end n = n + 1 end end print(n)", "3"],
		["local function f() for i = 1, 10 do if i == 4 then return i end end end print(f())", "4"],
		["local function f() while true do return 'x' end end print(f())", "x"], ["local function f() repeat return 'r' until false end print(f())", "r"],
		["local x = 5 if x > 3 then print('a') end if x > 9 then print('b') end", "a"], ["local x = 0 if x then print('zero is true') end", "zero is true"],
		["if nil then print('no') elseif false then print('no') else print('yes') end", "yes"],
		["local x = 7 if x < 5 then print('lt5') elseif x < 10 then print('lt10') elseif x < 20 then print('lt20') end", "lt10"],
		["for k, v in pairs({10, 20}) do print(k, v) end", "1\t10|2\t20"], ["for i, v in ipairs({'a', 'b'}) do print(i, v) end", "1\ta|2\tb"],
		["local function iter(s, c) if c < s then return c + 1, c * c end end for i, sq in iter, 3, 0 do print(i, sq) end", "1\t0|2\t1|3\t4"],
		["local t = {} for i = 1, 3 do t[#t + 1] = function() return i end end print(t[1](), t[3]())", "1\t3"],
		["local s = 0 for i = 1, 3 do for j = i, 3 do s = s + 1 end end print(s)", "6"],
		["local i = 1 while i <= 3 do local x = i * 2 i = i + 1 if x == 4 then goto_skip = true end end print(goto_skip)", "true"],
		["do local a = 1 end print(a)", "nil"], ["local a = 1 do local a = 2 end print(a)", "1"],
		["for i = 1, 3 do end print(i)", "nil"], ["local r = {} for i = 1, 3 do r[#r + 1] = i end for i = #r, 1, -1 do io = i end print(io)", "1"],
		["local n = 0 for i = 1, 1e3 do n = n + 1 end print(n)", "1000"], ["local x = 0 repeat x = x + 1 if x == 2 then break end until false print(x)", "2"],
		["print(((((((1)))))))", "1"], ["local t = {} for i = 1, 5 do t[i] = i end local r = 0 for i, v in ipairs(t) do if v == 4 then break end r = r + v end print(r)", "6"],
	])

func _errors() -> void:
	var cases := [
		["x = ", "unexpected symbol"], ["local = 1", "<name> expected"], ["if x then", "'end' expected"], ["print('a'", "')' expected"], ["print(1))", "unexpected symbol"],
		["x = 1 +", "unexpected symbol"], ["for i = 1 do end", "',' expected"], ["local t = {1, 2", "'}' expected"], ["x = 'abc", "unfinished string"],
		["x = [[abc", "unfinished long string"], ["x = 1 @ 2", "unexpected symbol"], ["x = 3x", "malformed number"], ["return 1 print(2)", "<eof>"],
		["function f( end", "<name> expected"], ["local x <const> = 1", "unexpected symbol"], ["break_here()\n\n\nx = = 1", "line 4"], ["print(...)\nlocal function f() return ... end", "line 2"],
		["a.b:c = 1", "function arguments expected"], ["x = }", "unexpected symbol"], ["1 = 2", "unexpected symbol"], ["f() = 1", "syntax error"], ["x", "syntax error"],
		["--[[ unfinished", "unfinished long comment"], ["x = '\\q'", "invalid escape"], ["x = '\\300'", "escape sequence too large"], ["while true do", "'end' expected"],
		["repeat x = 1", "'until' expected"], ["if x then else elseif y then end", "'end' expected"],
	]
	for cs in cases: err("syntax " + str(cs[0]).substr(0, 24).replace("\n", " "), cs[0], cs[1])
	var rt := [
		["local x = nil\nprint(x.y)", "line 2: attempt to index a nil value (local 'x')"], ["print(undefinedfn())", "attempt to call a nil value (global 'undefinedfn')"],
		["local t = {} t.a.b = 1", "attempt to index a nil value (field 'a')"], ["local t = {} t.f()", "attempt to call a nil value (field 'f')"],
		["local t = {} t:m()", "attempt to call a nil value (method 'm')"], ["print(1 + nil)", "attempt to perform arithmetic on a nil value"],
		["local a = 'x' print(a + 1)", "attempt to perform arithmetic on a string value (local 'a')"], ["print({} + 1)", "attempt to perform arithmetic on a table value"],
		["print(1 < 'x')", "attempt to compare number with string"], ["print({} < {})", "attempt to compare two table values"], ["print(nil < 1)", "attempt to compare nil with number"],
		["print('a' .. nil)", "attempt to concatenate a nil value"], ["print('a' .. {})", "attempt to concatenate a table value"], ["print(#nil)", "attempt to get length of a nil value"],
		["print(-{})", "attempt to perform arithmetic on a table value"], ["local t = {} t[nil] = 1", "table index is nil"], ["local t = {} t[0/0] = 1", "table index is NaN"],
		["for i = 1, 'x' do end", "'for' limit must be a number"], ["for i = 'a', 2 do end", "'for' initial value must be a number"], ["for i = 1, 2, 0 do end", "'for' step is zero"],
		["error('custom')", "line 1: custom"], ["\n\nerror('third')", "line 3: third"], ["assert(false, 'nope')", "nope"], ["assert(nil)", "assertion failed!"],
		["string.rep()", "bad argument #1 to 'rep'"], ["math.floor('x')", "bad argument #1 to 'floor' (number expected, got string)"], ["math.floor()", "bad argument #1 to 'floor' (number expected, got no value)"],
		["setmetatable(1, {})", "bad argument #1 to 'setmetatable' (table expected"], ["ipairs()", "bad argument #1 to 'ipairs'"], ["local s = 5 s.x = 1", "attempt to index a number value (local 's')"],
		["local f = 5 f()", "attempt to call a number value (local 'f')"], ["x = nil + 1", "arithmetic on a nil value"], ["table.insert(nil, 1)", "bad argument #1 to 'insert'"],
		["table.concat({{}})", "invalid value (at index 1) in table for 'concat'"], ["string.format('%d', 'x')", "bad argument #2 to 'format'"], ["string.format('%y', 1)", "invalid option"],
		["local t = setmetatable({}, {__index = function() error('in meta') end}) print(t.x)", "in meta"], ["return 1 < nil", "attempt to compare"],
		["local function f() error('deep') end local function g() f() end g()", "line 1: deep"], ["table.sort({3, 'a', 1})", "attempt to compare"],
		["(nil)()", "attempt to call a nil value"], ["print(math.random(5, 1))", "interval is empty"], ["print(select(0))", "index out of range"],
		["print(next({}, 'nokey'))", "invalid key to 'next'"], ["print(('x'):rep(1e9))", "string too long"] ,
	]
	for cs in rt:
		var r := ev(cs[0], 0)
		_ok("rt " + str(cs[0]).substr(0, 30).replace("\n", " "), r.phase == "run" and r.err.contains(cs[1]), "err '%s' want '%s'" % [r.err, cs[1]])
		if r.vm: r.vm.dispose()
	# error values and pcall
	eq("pcall msg", "local ok, m = pcall(function() local t = nil; return t.x end) print(ok, m)", "false\tline 1: attempt to index a nil value (local 't')")
	eq("pcall nested", "print(pcall(pcall, error, 'x'))", "true\tfalse\tline 1: x")
	eq("error table", "local ok, e = pcall(function() error({code = 7}) end) print(ok, type(e), e.code)", "false\ttable\t7")
	eq("error continues", "local ok = pcall(function() error('a') end) print('after', ok)", "after\tfalse")
	eq("tostring in err", "print(pcall(function() return 1 + {} end))", "false\tline 1: attempt to perform arithmetic on a table value")
	# error statements do not run after failure
	var r1 := ev("print('a')\nerror('x')\nprint('b')")
	_ok("stops after error", r1.out == "a" and r1.err.contains("line 2: x"), r1.out + " " + r1.err)

func _limits() -> void:
	# instruction budget
	var r := ev("while true do end", 20000, 0)
	_ok("budget while", r.err.contains("instruction budget"), r.err)
	r = ev("for i = 1, 1e9 do end", 5000, 0)
	_ok("budget for", r.err.contains("instruction budget"), r.err)
	r = ev("repeat until false", 5000, 0)
	_ok("budget repeat", r.err.contains("instruction budget"), r.err)
	r = ev("local t = {} for k, v in pairs({1,2,3}) do while true do end end", 5000, 0)
	_ok("budget in for-in", r.err.contains("instruction budget"), r.err)
	r = ev("local function f() return f() end f()", 20000, 0)
	_ok("recursion limit", r.err.contains("stack overflow"), r.err)
	_ok("budget ops counted", r.vm.c.ops < 100, str(r.vm.c.ops))
	r = ev("local function f(n) if n == 0 then return 0 end return 1 + f(n - 1) end print(f(50))", 0, 0)
	_ok("recursion 50 ok", r.err == "" and r.out == "50", r.err)
	r = ev("local function f(n) if n == 0 then return 0 end return 1 + f(n - 1) end print(f(58))", 0, 0)
	_ok("recursion 58 ok at limit 60", r.err == "" and r.out == "58", r.err)
	r = ev("local function f(n) if n == 0 then return 0 end return 1 + f(n - 1) end print(f(100))", 0, 0)
	_ok("recursion 100 refused", r.err.contains("stack overflow"), r.err)
	r = ev("local function f(n) if n > 0 then for i = 1, 1 do if true then while true do local x = f(n - 1) do return x end end end end end return 1 end print(f(58))", 0, 0)
	_ok("nested-body recursion does not crash the engine", r.err == "" or r.err.contains("stack overflow"), r.err)
	r = ev("local t = {} for i = 1, 1e6 do t[i] = i end", 0, 0)
	_ok("unbounded alloc without limits finishes", r.err == "")
	r.vm.c.entries_max = 1000
	var vm := BLVm.new()
	vm.c.entries_max = 1000
	vm.load_source("local t = {} for i = 1, 100000 do t[i] = i end")
	vm.c.begin_event(0, 0); vm.run_main()
	_ok("entry cap", vm.c.err.contains("memory limit"), vm.c.err)
	vm.dispose()
	vm = BLVm.new()
	vm.c.entries_max = 1000
	vm.load_source("local t = {} for i = 1, 100000 do t['k' .. i] = i end")
	vm.c.begin_event(0, 0); vm.run_main()
	_ok("hash entry cap", vm.c.err.contains("memory limit"), vm.c.err)
	vm.dispose()
	vm = BLVm.new()
	vm.c.str_len_max = 1000
	vm.load_source("local s = 'x' for i = 1, 20 do s = s .. s end")
	vm.c.begin_event(0, 0); vm.run_main()
	_ok("string length cap", vm.c.err.contains("string too long"), vm.c.err)
	vm.dispose()
	vm = BLVm.new()
	vm.c.str_len_max = 1000
	vm.load_source("local s = string.rep('abc', 1000)")
	vm.c.begin_event(0, 0); vm.run_main()
	_ok("rep cap", vm.c.err.contains("string too long"), vm.c.err)
	vm.dispose()
	vm = BLVm.new()
	vm.c.str_max = 5000; vm.c.str_len_max = 2000
	vm.load_source("local s = string.rep('a', 1500) for i = 1, 100 do local t = s .. 'b' end")
	vm.c.begin_event(0, 0); vm.run_main()
	_ok("string bytes per event cap", vm.c.err.contains("memory limit"), vm.c.err)
	vm.dispose()
	vm = BLVm.new()
	vm.c.objs_max = 500
	vm.load_source("for i = 1, 100000 do local t = {} end")
	vm.c.begin_event(0, 0); vm.run_main()
	_ok("allocation cap", vm.c.err.contains("memory limit"), vm.c.err)
	vm.dispose()
	# time limit
	vm = BLVm.new()
	vm.load_source("while true do end")
	vm.c.begin_event(0, 1500)
	var t0 := Time.get_ticks_usec()
	vm.run_main()
	var dt := Time.get_ticks_usec() - t0
	_ok("time limit stops loop", vm.c.err.contains("time limit"), vm.c.err)
	_ok("infinite loop costs under 3 ms (took %d us)" % dt, dt < 3000, str(dt))
	print("[f_lang] while true do end with a 1.5 ms limit cost %d us" % dt)
	vm.dispose()
	# fatal errors are not catchable
	r = ev("print(pcall(function() while true do end end)) print('after')", 3000, 0)
	_ok("pcall cannot swallow budget", r.err.contains("instruction budget") and r.out == "", r.out + r.err)
	# GC and cycles
	vm = BLVm.new()
	vm.load_source("function churn() for i = 1, 300 do local a = {} local b = {a} a[1] = b end end keep = {1, 2, 3}")
	vm.c.begin_event(0, 0); vm.run_main()
	for i in 5:
		vm.c.begin_event(0, 0); vm.call_global("churn", [])
	_ok("objs grow before gc", vm.objs.size() > 1000, str(vm.objs.size()))
	var live := vm.gc()
	_ok("gc collects cyclic garbage", vm.objs.size() < 20, str(vm.objs.size()))
	_ok("gc keeps globals", (vm.globals["keep"] as BLTable).arr.size() == 3)
	_ok("gc counts entries", live[0] >= 3 and live[0] < 400, str(live))
	vm.dispose()
	# upload of a compile error does not run
	var bad := ev("print(1) x = = 2")
	_ok("compile error reports line", bad.err.contains("line 1"), bad.err)
	_ok("deep nesting refused", ev("x = " + "(".repeat(100) + "1" + ")".repeat(100)).err.contains("too many syntax levels"))
	_ok("deep blocks refused", ev("do ".repeat(100) + " end".repeat(100)).err.contains("too many syntax levels"))

func _lib() -> void:
	_cases("math", [
		["print(math.floor(3.7), math.floor(-3.2), math.ceil(3.2), math.ceil(-3.7), math.abs(-4), math.abs(4))", "3\t-4\t4\t-3\t4\t4"],
		["print(math.min(3, 1, 2), math.max(3, 1, 2), math.min(5), math.max(-1, -5))", "1\t3\t5\t-1"], ["print(math.sqrt(16), math.sqrt(2) > 1.414, math.pi > 3.14, math.huge)", "4\ttrue\ttrue\tinf"],
		["print(math.sin(0), math.cos(0), math.floor(math.sin(math.pi / 2) + 0.5))", "0\t1\t1"], ["print(math.atan2(1, 1) > 0.78, math.atan(1) > 0.78)", "true\ttrue"],
		["print(math.clamp(5, 0, 3), math.clamp(-1, 0, 3), math.clamp(2, 0, 3))", "3\t0\t2"], ["print(math.fmod(7, 3), math.fmod(-7, 3), math.sign(-3), math.sign(0), math.round(2.5))", "1\t-1\t-1\t0\t3"],
		["print(math.lerp(0, 10, 0.5), math.deg(math.pi), math.rad(180) > 3.14, math.exp(0), math.log(1), math.log(8, 2), math.pow(2, 3))", "5\t180\ttrue\t1\t0\t3\t8"],
		["math.randomseed(1) local a = math.random() local ok = a >= 0 and a < 1 for i = 1, 100 do local r = math.random(1, 6) ok = ok and r >= 1 and r <= 6 and r == math.floor(r) end print(ok)", "true"],
		["math.randomseed(5) local a = math.random(100) math.randomseed(5) print(a == math.random(100))", "true"], ["print(math.random(3, 3), math.random(1) )", "3\t1"],
		["print(bit.band(12, 10), bit.bor(12, 10), bit.bxor(12, 10), bit.lshift(1, 4), bit.rshift(256, 4), bit.bnot(0))", "8\t14\t6\t16\t16\t4294967295"],
		["local c = vec.cross(vec.new(1, 0, 0), vec.new(0, 1, 0)) print(c.x, c.y, c.z, vec.dist(vec.new(0, 0, 0), vec.new(0, 3, 4)))", "0\t0\t1\t5"],
		["local n = vec.normalize(vec.new(0, 5, 0)) print(n.y, vec.mul(vec.new(1, 2, 3), 2).z, vec.lerp(vec.new(0,0,0), vec.new(10,0,0), 0.5).x, vec.sub(vec.new(5,5,5), vec.new(1,2,3)).y)", "1\t6\t5\t3"],
		["print(next == next, pairs({}) == next)", "true\ttrue"], ["print(tostring(1e15), tostring(-1e-5), tostring(123.456e5))", "1e+15\t-1e-05\t12345600"],
	])
	# sandboxing: no engine access
	for name in ["os", "io", "require", "load", "loadstring", "dofile", "debug", "package", "OS", "Engine", "ProjectSettings", "game", "world", "_G", "getfenv", "collectgarbage"]:
		eq("sandbox no " + name, "print(%s)" % name, "nil")
	eq("sandbox string metatable not exposed", "print(getmetatable('x'))", "nil")
	# several results, deep data
	eq("big script", "local t = {} for i = 1, 50 do t[i] = {id = i, name = 'n' .. i} end table.sort(t, function(a, b) return a.id > b.id end) print(t[1].name, t[50].name, #t)", "n50\tn1\t50")
	var r := ev("local x = 0 for i = 1, 100 do x = x + i end print(x)")
	_ok("ops counted", r.vm.c.ops >= 100 and r.vm.c.ops < 120, str(r.vm.c.ops))
	r.vm.dispose()
