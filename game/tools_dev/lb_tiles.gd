class_name LbTiles
extends RefCounted
## Dev tool helper (team V2): paints the 32x32 tiles of the signal blocks for tools_dev/gen_blocks.gd. A graphite body with amber traces; the tile of a gate shows its symbol and an arrow
## to its output, drawn pointing "up" (north) and turned for the other three facings. Everything is drawn here, nothing is loaded.
const T := 32
const BODY := Color("#2b2e35")
const BODY_D := Color("#202228")
const BODY_L := Color("#3c4049")
const AMBER := Color("#ffb347")
const AMBER_M := Color("#b97a22")
const AMBER_D := Color("#6b4a1c")

static func paint(name: String) -> Image:
	match name:
		"lb_body": return _panel(false)
		"lb_gate_side": return _gate_side()
		"lb_wire": return _wire(false)
		"lb_wire_on": return _wire(true)
		"lb_switch_top": return _switch(false)
		"lb_switch_on_top": return _switch(true)
		"lb_switch_on_side": return _switch_side()
		"lb_lamp": return _lamp(false)
		"lb_lamp_on": return _lamp(true)
	for k in ["and", "or", "xor", "not", "delay"]:
		if name.begins_with("lb_%s_" % k):
			var im := _symbol(k)
			var f := int(name.substr(name.length() - 1))
			for i in f: im.rotate_90(CLOCKWISE)
			return im
	return _panel(false)

static func _img(c := BODY) -> Image:
	var im := Image.create(T, T, false, Image.FORMAT_RGBA8); im.fill(c); return im

static func _px(im: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < T and y < T: im.set_pixel(x, y, c)

static func _grain(im: Image, seed_v: int) -> void:
	var r := RandomNumberGenerator.new(); r.seed = seed_v
	for y in T: for x in T:
		var c := im.get_pixel(x, y)
		var d := r.randf_range(-0.018, 0.018)
		im.set_pixel(x, y, Color(clampf(c.r + d, 0, 1), clampf(c.g + d, 0, 1), clampf(c.b + d, 0, 1), c.a))

static func _rect(im: Image, x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	for y in range(y0, y1 + 1): for x in range(x0, x1 + 1): _px(im, x, y, c)

static func _bevel(im: Image) -> void:
	for i in T:
		_px(im, i, 0, BODY_L); _px(im, 0, i, BODY_L)
		_px(im, i, T - 1, BODY_D); _px(im, T - 1, i, BODY_D)
		_px(im, i, 1, BODY_L.lerp(BODY, 0.5)); _px(im, 1, i, BODY_L.lerp(BODY, 0.5))

static func _rivets(im: Image) -> void:
	for p in [[3, 3], [28, 3], [3, 28], [28, 28]]:
		_px(im, p[0], p[1], BODY_L); _px(im, p[0] + 1, p[1] + 1, BODY_D)

static func _panel(_x: bool) -> Image:
	var im := _img(); _grain(im, 11); _bevel(im); _rivets(im)
	return im

static func _gate_side() -> Image:
	var im := _panel(false)
	_rect(im, 2, 14, 29, 15, AMBER_D); _rect(im, 2, 14, 29, 14, AMBER_M)
	return im

static func _line(im: Image, a: Vector2, b: Vector2, c: Color, w := 2) -> void:
	var n := int(maxf(absf(b.x - a.x), absf(b.y - a.y)) * 2.0) + 1
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		for ox in w: for oy in w: _px(im, int(roundf(p.x)) - w / 2 + ox, int(roundf(p.y)) - w / 2 + oy, c)

static func _curve(im: Image, a: Vector2, ctrl: Vector2, b: Vector2, c: Color) -> void:
	var prev := a
	for i in range(1, 21):
		var t := float(i) / 20.0
		var p := a.lerp(ctrl, t).lerp(ctrl.lerp(b, t), t)
		_line(im, prev, p, c); prev = p

static func _arc(im: Image, centre: Vector2, r: float, from_deg: float, to_deg: float, c: Color) -> void:
	var prev := centre + Vector2(cos(deg_to_rad(from_deg)), sin(deg_to_rad(from_deg))) * r
	for i in range(1, 25):
		var a := lerpf(from_deg, to_deg, float(i) / 24.0)
		var p := centre + Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a))) * r
		_line(im, prev, p, c); prev = p

static func _wire(on: bool) -> Image:
	var im := _panel(false)
	var c := AMBER if on else AMBER_D
	if on:
		for y in T: for x in T:
			var d := minf(absf(x - 15.5), absf(y - 15.5))
			if d < 6.0: im.set_pixel(x, y, im.get_pixel(x, y).lerp(Color("#5a3d14"), (1.0 - d / 6.0) * 0.8))
	_rect(im, 14, 2, 17, 29, c); _rect(im, 2, 14, 29, 17, c)
	_rect(im, 12, 12, 19, 19, c.lerp(Color.WHITE, 0.25 if on else 0.0))
	if on: _rect(im, 15, 2, 16, 29, Color("#ffe3b0")); _rect(im, 2, 15, 29, 16, Color("#ffe3b0"))
	return im

static func _switch(on: bool) -> Image:
	var im := _panel(false)
	_rect(im, 6, 12, 25, 19, Color("#14161a"))
	_rect(im, 6, 12, 25, 12, BODY_D)
	var x0 := 17 if on else 7
	_rect(im, x0, 10, x0 + 7, 21, Color("#9aa0ab") if not on else AMBER)
	_rect(im, x0 + 1, 11, x0 + 6, 13, Color("#c9ced6") if not on else Color("#ffe3b0"))
	_rect(im, x0, 21, x0 + 7, 21, BODY_D)
	_rect(im, 24, 25, 27, 28, AMBER if on else AMBER_D)
	return im

static func _switch_side() -> Image:
	var im := _panel(false)
	_rect(im, 5, 14, 26, 17, AMBER); _rect(im, 5, 15, 26, 15, Color("#ffe3b0"))
	return im

static func _lamp(on: bool) -> Image:
	var im := _img(Color("#f2e6c8") if on else Color("#8c8576"))
	_grain(im, 31 if on else 32)
	for y in T: for x in T:
		var d := Vector2(x - 15.5, y - 15.5).length() / 16.0
		var base := im.get_pixel(x, y)
		im.set_pixel(x, y, base.lerp(Color("#ffcf7a") if on else Color("#6a6458"), clampf(d * d, 0.0, 1.0) * 0.8))
	var frame := Color("#b97a22") if on else BODY_L
	for i in T:
		for w in 2: _px(im, i, w, frame); _px(im, w, i, frame); _px(im, i, T - 1 - w, frame); _px(im, T - 1 - w, i, frame)
	_rect(im, 14, 2, 17, 29, frame.lerp(im.get_pixel(15, 15), 0.5)); _rect(im, 2, 14, 29, 17, frame.lerp(im.get_pixel(15, 15), 0.5))
	return im

static func _symbol(kind: String) -> Image:
	var im := _panel(false)
	_rect(im, 3, 3, 28, 28, BODY_D.lerp(BODY, 0.55))
	var c := AMBER
	match kind:
		"and":
			_line(im, Vector2(10, 24), Vector2(22, 24), c); _line(im, Vector2(10, 24), Vector2(10, 15), c); _line(im, Vector2(22, 24), Vector2(22, 15), c)
			_arc(im, Vector2(16, 15), 6.0, 180.0, 360.0, c)
			_line(im, Vector2(13, 24), Vector2(13, 29), c); _line(im, Vector2(19, 24), Vector2(19, 29), c)
			_line(im, Vector2(16, 9), Vector2(16, 3), c); _line(im, Vector2(16, 2), Vector2(12, 6), c); _line(im, Vector2(16, 2), Vector2(20, 6), c)
		"or", "xor":
			var up := 0.0 if kind == "or" else -2.0
			_curve(im, Vector2(9, 24 + up), Vector2(10, 12 + up), Vector2(16, 8 + up), c); _curve(im, Vector2(23, 24 + up), Vector2(22, 12 + up), Vector2(16, 8 + up), c)
			_curve(im, Vector2(9, 24 + up), Vector2(16, 17 + up), Vector2(23, 24 + up), c)
			if kind == "xor": _curve(im, Vector2(9, 28), Vector2(16, 21), Vector2(23, 28), c)
			_line(im, Vector2(13, 21 + up), Vector2(13, 29), c); _line(im, Vector2(19, 21 + up), Vector2(19, 29), c)
			_line(im, Vector2(16, 8 + up), Vector2(16, 3), c); _line(im, Vector2(16, 2), Vector2(12, 6), c); _line(im, Vector2(16, 2), Vector2(20, 6), c)
		"not":
			_line(im, Vector2(9, 23), Vector2(23, 23), c); _line(im, Vector2(9, 23), Vector2(16, 10), c); _line(im, Vector2(23, 23), Vector2(16, 10), c)
			_arc(im, Vector2(16, 8), 2.2, 0.0, 360.0, c)
			_line(im, Vector2(16, 23), Vector2(16, 29), c)
			_line(im, Vector2(16, 5), Vector2(16, 3), c); _line(im, Vector2(16, 2), Vector2(12, 6), c); _line(im, Vector2(16, 2), Vector2(20, 6), c)
		"delay":
			_arc(im, Vector2(16, 16), 8.0, 0.0, 360.0, c)
			_line(im, Vector2(16, 16), Vector2(16, 10), AMBER_M); _line(im, Vector2(16, 16), Vector2(20, 18), AMBER_M)
			_line(im, Vector2(16, 24), Vector2(16, 29), c)
			_line(im, Vector2(16, 8), Vector2(16, 3), c); _line(im, Vector2(16, 2), Vector2(12, 6), c); _line(im, Vector2(16, 2), Vector2(20, 6), c)
	return im
