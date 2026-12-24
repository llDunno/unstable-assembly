class_name ArcadeApi
extends RefCounted
## OWNER P3. The `gfx` table of BlockLua, in every chip. A chip draws on the pixel screens its outputs are wired to (the
## wire goes to the screen's Link input); with several screens, gfx.use(n) picks one. Colours are 0 to 15, the names are in
## gfx.color. Every call costs instructions in proportion to the pixels it touches, so a chip cannot hide a heavy loop in it.
##   gfx.size() -> w, h      gfx.screens() -> count      gfx.use(n)      gfx.clear(c)      gfx.pixel(x, y, c)      gfx.get(x, y) -> c
##   gfx.rect(x, y, w, h, c) (filled)   gfx.box(x, y, w, h, c) (outline)   gfx.line(x0, y0, x1, y1, c)   gfx.disc(x, y, r, c)
##   gfx.text(x, y, "TEXT", c) -> width   gfx.image(x, y, w, rows)   gfx.idle() (back to the NO SIGNAL card)
var lm: LogicManager
var g: Gadget
var vm: BLVm
var c: BLCtl
var _use := 1

static func attach(manager: LogicManager, gadget: Gadget, machine: BLVm) -> void:
	if manager.arcade == null: return
	var a := ArcadeApi.new()
	a.lm = manager; a.g = gadget; a.vm = machine; a.c = machine.c
	machine.keep.append(a)
	a._install()

func _fn(name: String, f: Callable) -> BLFunc: return vm.new_native("gfx." + name, f)

func _install() -> void:
	var t := vm.new_table()
	for pair in [["size", f_size], ["screens", f_screens], ["use", f_use], ["clear", f_clear], ["pixel", f_pixel], ["get", f_get],
			["rect", f_rect], ["box", f_box], ["line", f_line], ["disc", f_disc], ["text", f_text], ["image", f_image], ["idle", f_idle]]:
		t.hash[pair[0]] = _fn(pair[0], pair[1])
	var col := vm.new_table()
	for i in 16: col.hash[PixelBuffer.NAMES[i]] = float(i)
	t.hash["color"] = col
	vm.globals["gfx"] = t

## The picture the chip draws on now, or null (no screen wired).
func _canvas() -> PixelBuffer:
	var list := lm.arcade.screens_of(g.pid)
	if list.is_empty(): return null
	return lm.arcade.canvas(list[clampi(_use - 1, 0, list.size() - 1)])

func _n(a: Array, i: int, fname: String) -> int:
	if i < a.size() and a[i] != null:
		var v: Variant = BLVm.to_num(a[i])
		if v != null: return int(clampf(v, -100000.0, 100000.0))
	c.fail("bad argument #%d to 'gfx.%s' (number expected)" % [i + 1, fname])
	return 0

func _charge(cost: int) -> void:
	c.ops += cost
	if c.ops > c.limit: c.limit = 0

func f_screens(_a: Array) -> Array: return [float(lm.arcade.screens_of(g.pid).size())]

func f_use(a: Array) -> Array:
	_use = maxi(1, _n(a, 0, "use")); return BLVm.EMPTY

func f_size(_a: Array) -> Array:
	var b := _canvas()
	return [float(b.w), float(b.h)] if b != null else [0.0, 0.0]

func f_clear(a: Array) -> Array:
	var b := _canvas()
	if b == null: return BLVm.EMPTY
	b.clear(_n(a, 0, "clear")); _charge(b.px.size() / 32)
	return BLVm.EMPTY

func f_pixel(a: Array) -> Array:
	var b := _canvas()
	if b == null: return BLVm.EMPTY
	b.set_px(_n(a, 0, "pixel"), _n(a, 1, "pixel"), _n(a, 2, "pixel"))
	return BLVm.EMPTY

func f_get(a: Array) -> Array:
	var b := _canvas()
	if b == null: return [0.0]
	return [float(b.get_px(_n(a, 0, "get"), _n(a, 1, "get")))]

func f_rect(a: Array) -> Array:
	var b := _canvas()
	if b == null: return BLVm.EMPTY
	_charge(b.rect(_n(a, 0, "rect"), _n(a, 1, "rect"), _n(a, 2, "rect"), _n(a, 3, "rect"), _n(a, 4, "rect")) / 32)
	return BLVm.EMPTY

func f_box(a: Array) -> Array:
	var b := _canvas()
	if b == null: return BLVm.EMPTY
	b.frame(_n(a, 0, "box"), _n(a, 1, "box"), _n(a, 2, "box"), _n(a, 3, "box"), _n(a, 4, "box")); _charge(4)
	return BLVm.EMPTY

func f_line(a: Array) -> Array:
	var b := _canvas()
	if b == null: return BLVm.EMPTY
	_charge(b.line(_n(a, 0, "line"), _n(a, 1, "line"), _n(a, 2, "line"), _n(a, 3, "line"), _n(a, 4, "line")) / 8)
	return BLVm.EMPTY

func f_disc(a: Array) -> Array:
	var b := _canvas()
	if b == null: return BLVm.EMPTY
	_charge(b.disc(_n(a, 0, "disc"), _n(a, 1, "disc"), _n(a, 2, "disc"), _n(a, 3, "disc")) / 16)
	return BLVm.EMPTY

func f_text(a: Array) -> Array:
	var b := _canvas()
	if b == null: return [0.0]
	var s: String = str(a[2]) if a.size() > 2 and a[2] != null else ""
	if a.size() > 2 and a[2] is float: s = BLVm.fmt_num(a[2])
	var wpx := b.text(_n(a, 0, "text"), _n(a, 1, "text"), s, _n(a, 3, "text"))
	_charge(s.length() / 2 + 1)
	return [float(wpx)]

func f_image(a: Array) -> Array:
	var b := _canvas()
	if b == null: return BLVm.EMPTY
	if a.size() < 4 or typeof(a[3]) != TYPE_STRING: c.fail("bad argument #4 to 'gfx.image' (string expected)"); return BLVm.EMPTY
	_charge(b.image(_n(a, 0, "image"), _n(a, 1, "image"), _n(a, 2, "image"), a[3]) / 32)
	return BLVm.EMPTY

func f_idle(_a: Array) -> Array:
	var b := _canvas()
	if b != null: b.idle()
	return BLVm.EMPTY
