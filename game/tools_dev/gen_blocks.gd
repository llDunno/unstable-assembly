extends SceneTree
## Dev tool: paints the 32x32 block tiles into assets/blocks/atlas.png (tile order = BlockAtlas.tile_names()).
## Soft, tileable, natural palette. Run: ./gd run --script res://tools_dev/gen_blocks.gd     (then ./gd import)

const T := 32
var _rng := RandomNumberGenerator.new()
var _colors := {}
var _alpha := {}
var _nz := FastNoiseLite.new()
var _seed := 0

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	for b: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/blocks.json")):
		_colors[b.key] = Color(b.color); _alpha[b.key] = float(b.alpha)
	_nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; _nz.frequency = 1.0
	var names := BlockAtlas.tile_names()
	var rows := ceili(names.size() / float(BlockAtlas.COLUMNS))
	var atlas := Image.create(BlockAtlas.COLUMNS * T, rows * T, false, Image.FORMAT_RGBA8)
	for i in names.size():
		_rng.seed = hash(names[i]); _seed = hash(names[i]) & 0xffff
		atlas.blit_rect(_paint(names[i]), Rect2i(0, 0, T, T), BlockAtlas.tile_origin(i))
	DirAccess.make_dir_recursive_absolute("res://assets/blocks")
	var err := atlas.save_png("res://assets/blocks/atlas.png")
	print("[gen_blocks] %d tiles, save: %s" % [names.size(), error_string(err)])
	quit(0 if err == OK else 1)

# --- helpers ---------------------------------------------------------------------------------------

func _img(c := Color.BLACK) -> Image:
	var im := Image.create(T, T, false, Image.FORMAT_RGBA8); im.fill(c); return im

func _put(im: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < T and y < T: im.set_pixel(x, y, c)

func _shade(c: Color, f: float) -> Color:
	return Color(clampf(c.r * f, 0, 1), clampf(c.g * f, 0, 1), clampf(c.b * f, 0, 1), c.a)

## Tileable noise in 0..1 with `cycles` features per tile.
func _n(x: float, y: float, cycles: float, salt := 0) -> float:
	_nz.seed = _seed + salt * 131
	_nz.frequency = cycles / T
	var fx := fposmod(x, T); var fy := fposmod(y, T)
	var a := _nz.get_noise_2d(fx, fy); var b := _nz.get_noise_2d(fx - T, fy)
	var c := _nz.get_noise_2d(fx, fy - T); var d := _nz.get_noise_2d(fx - T, fy - T)
	var wx := fx / T; var wy := fy / T
	return (a * (1 - wx) * (1 - wy) + b * wx * (1 - wy) + c * (1 - wx) * wy + d * wx * wy) * 0.5 / 0.5 * 0.9 + 0.5

func _fbm(x: float, y: float, cycles: float, salt := 0) -> float:
	return _n(x, y, cycles, salt) * 0.6 + _n(x, y, cycles * 2.0, salt + 1) * 0.28 + _n(x, y, cycles * 4.0, salt + 2) * 0.12

## Three-colour ramp by t in 0..1.
func _ramp(a: Color, b: Color, c: Color, t: float) -> Color:
	t = clampf((t - 0.5) * 1.6 + 0.5, 0.0, 1.0)
	return a.lerp(b, t * 2.0) if t < 0.5 else b.lerp(c, (t - 0.5) * 2.0)

func _noise_fill(im: Image, a: Color, b: Color, c: Color, cycles: float, grain := 0.04) -> void:
	for y in T: for x in T:
		var col := _ramp(a, b, c, _fbm(x, y, cycles))
		im.set_pixel(x, y, _shade(col, 1.0 + (_rng.randf() - 0.5) * grain * 2.0))

func _speckle(im: Image, c: Color, chance: float, a := 1.0) -> void:
	for y in T: for x in T: if _rng.randf() < chance: im.set_pixel(x, y, im.get_pixel(x, y).lerp(c, a))

func _voronoi(n: int) -> Array:
	var sites := []
	for i in n: sites.append(Vector2(_rng.randf() * T, _rng.randf() * T))
	return sites

func _region(sites: Array, x: float, y: float) -> int:
	var best := 0; var bd := 1e9
	for i in sites.size():
		var s: Vector2 = sites[i]
		var dx := absf(x + 0.5 - s.x); var dy := absf(y + 0.5 - s.y)
		dx = minf(dx, T - dx); dy = minf(dy, T - dy)
		var d := dx * dx + dy * dy
		if d < bd: bd = d; best = i
	return best

func _bevel(im: Image, light: float, dark: float, w := 1) -> void:
	for k in w:
		for i in T:
			im.set_pixel(i, k, _shade(im.get_pixel(i, k), light)); im.set_pixel(k, i, _shade(im.get_pixel(k, i), light))
			im.set_pixel(i, T - 1 - k, _shade(im.get_pixel(i, T - 1 - k), dark)); im.set_pixel(T - 1 - k, i, _shade(im.get_pixel(T - 1 - k, i), dark))

# --- tiles -----------------------------------------------------------------------------------------

func _paint(n: String) -> Image:
	match n:
		"grass_top": return _grass_top()
		"grass_side": return _grass_side()
		"dirt": return _dirt()
		"stone": return _stone()
		"cobble": return _cobble()
		"sand": return _sand()
		"snow": return _snow()
		"ice": return _ice()
		"log_top": return _log_top()
		"log_side": return _log_side()
		"planks": return _planks()
		"leaves": return _leaves()
		"brick": return _brick()
		"concrete": return _concrete()
		"metal": return _metal()
		"glass": return _glass()
		"obsidian": return _obsidian()
		"lamp": return _lamp()
		"neon_pink", "neon_cyan": return _neon(_colors[n])
		"tnt_side": return _tnt_side()
		"tnt_top": return _tnt_top()
		"tnt_bottom": return _tnt_bottom()
		"bounce_top": return _bounce_top()
		"bounce_side": return _bounce_side()
		"bedrock": return _bedrock()
		"core_red", "core_blue": return _core(_colors[n])
		"water": return _water()
		"gravel": return _gravel()
		"charcoal": return _charcoal()
		"ladder": return _ladder()
		"iron_ore": return _ore(Color("#c58a62"), Color("#8b5a3f"))
		"copper_ore": return _ore(Color("#d98b4a"), Color("#4f9f86"))
		"coal_ore": return _ore(Color("#26262b"), Color("#46464d"))
		"clay": return _clay()
	if n.begins_with("lb_"): return LbTiles.paint(n)   # the signal blocks (tools_dev/lb_tiles.gd)
	return _colored(_colors.get(n, Color.MAGENTA))

func _grass_top() -> Image:
	var im := _img()
	_noise_fill(im, Color("#4b7632"), Color("#5c8a3b"), Color("#7ba24d"), 3.0, 0.03)
	for i in 70:   # blades: short vertical strokes
		var x := _rng.randi_range(0, T - 1); var y := _rng.randi_range(0, T - 1); var l := _rng.randi_range(2, 4)
		var c := Color("#8bb257") if _rng.randf() < 0.5 else Color("#3f6a2b")
		for k in l: _put(im, x, posmod(y - k, T), im.get_pixel(x, posmod(y - k, T)).lerp(c, 0.55 - k * 0.1))
	return im

func _dirt() -> Image:
	var im := _img()
	_noise_fill(im, Color("#6b4d37"), Color("#7b5a41"), Color("#8f6d52"), 3.5, 0.04)
	for i in 6:
		var x := _rng.randi_range(0, T - 2); var y := _rng.randi_range(0, T - 2)
		var c := Color("#9b8a76") if _rng.randf() < 0.6 else Color("#52392a")
		_put(im, x, y, c); _put(im, x + 1, y, _shade(c, 0.9)); _put(im, x, y + 1, _shade(c, 0.85))
	return im

func _grass_side() -> Image:
	var im := _dirt()
	var prev := 7.0
	for x in T:
		prev = clampf(prev + _rng.randf_range(-1.6, 1.6), 5.0, 10.0)
		var edge := int(prev + (_n(x, 3, 6.0, 9) - 0.5) * 3.0)
		for y in edge:
			var c := _ramp(Color("#4b7632"), Color("#5c8a3b"), Color("#7ba24d"), _fbm(x, y, 3.0))
			_put(im, x, y, c)
		_put(im, x, edge, Color("#4b7632").lerp(im.get_pixel(x, mini(edge, T - 1)), 0.4))
		_put(im, x, edge + 1, im.get_pixel(x, mini(edge + 1, T - 1)).lerp(Color("#3f6a2b"), 0.35))
	return im

func _stone() -> Image:
	var im := _img()
	_noise_fill(im, Color("#7f7f7d"), Color("#8d8d8a"), Color("#a0a09c"), 2.5, 0.035)
	for i in 3:   # hairline cracks
		var x := _rng.randf_range(2, T - 2); var y := _rng.randf_range(2, T - 2); var a := _rng.randf() * TAU
		for k in _rng.randi_range(5, 10):
			a += _rng.randf_range(-0.5, 0.5); x += cos(a); y += sin(a)
			_put(im, int(x), int(y), im.get_pixel(clampi(int(x), 0, T - 1), clampi(int(y), 0, T - 1)).lerp(Color("#5d6164"), 0.7))
	_speckle(im, Color("#b0b4b6"), 0.015, 0.6)
	return im

## Stone with clustered veins of ore: blobs of two shades of the ore colour.
func _ore(main: Color, second: Color) -> Image:
	var im := _stone()
	for blob in 7:
		var cx := _rng.randf_range(2, T - 3); var cy := _rng.randf_range(2, T - 3); var r := _rng.randf_range(1.6, 3.2)
		for y in range(int(cy - r - 1), int(cy + r + 2)):
			for x in range(int(cx - r - 1), int(cx + r + 2)):
				var d := Vector2(x - cx, y - cy).length() + _rng.randf_range(-0.5, 0.5)
				if d > r: continue
				var c := main if _rng.randf() < 0.65 else second
				_put(im, posmod(x, T), posmod(y, T), c.lightened(0.15) if d < r * 0.35 else (c if d < r * 0.8 else c.darkened(0.25)))
	return im

func _clay() -> Image:
	var im := _img()
	_noise_fill(im, Color("#a8663f"), Color("#b9774f"), Color("#c98a5f"), 3.0, 0.025)
	_speckle(im, Color("#8f5232"), 0.02, 0.7)
	return im

func _cobble() -> Image:
	var im := _img()
	var sites := _voronoi(9)
	var tone := []
	for i in sites.size(): tone.append(_rng.randf_range(0.82, 1.12))
	for y in T: for x in T:
		var r := _region(sites, x, y)
		var base := _ramp(Color("#777572"), Color("#898784"), Color("#9c9a96"), _fbm(x, y, 3.0, 3))
		var c := _shade(base, tone[r])
		var edge := _region(sites, x + 1, y) != r or _region(sites, x, y + 1) != r
		var edge2 := _region(sites, posmod(x - 1, T), y) != r or _region(sites, x, posmod(y - 1, T)) != r
		if edge: c = Color("#4d4b49")
		elif edge2: c = _shade(c, 0.78)
		else:
			var inner := _region(sites, x + 2, y + 2) != r
			if not inner: c = _shade(c, 1.08)
		im.set_pixel(x, y, c)
	return im

func _sand() -> Image:
	var im := _img()
	_noise_fill(im, Color("#cdbb86"), Color("#d9c993"), Color("#e4d6a4"), 4.0, 0.035)
	_speckle(im, Color("#a99763"), 0.03, 0.5); _speckle(im, Color("#f0e6bc"), 0.025, 0.5)
	return im

func _snow() -> Image:
	var im := _img()
	_noise_fill(im, Color("#dce6ee"), Color("#eaf1f6"), Color("#f8fbfd"), 3.0, 0.02)
	_speckle(im, Color("#c5d6e3"), 0.02, 0.5)
	return im

func _ice() -> Image:
	var a: float = _alpha["ice"]
	var im := _img()
	_noise_fill(im, Color("#8fc4de"), Color("#a6d4ea"), Color("#c3e4f3"), 2.0, 0.015)
	for i in 5:
		var x := _rng.randf_range(0, T); var y := _rng.randf_range(0, T); var ang := _rng.randf() * TAU
		for k in _rng.randi_range(6, 14):
			ang += _rng.randf_range(-0.4, 0.4); x += cos(ang); y += sin(ang)
			_put(im, posmod(int(x), T), posmod(int(y), T), Color("#e6f6fd"))
	for y in T: for x in T:
		var c := im.get_pixel(x, y); c.a = a; im.set_pixel(x, y, c)
	return im

func _log_side() -> Image:
	var im := _img()
	for y in T: for x in T:
		var f := _n(x * 0.5, y * 0.12, 8.0, 5) * 0.7 + _n(x, y, 3.0, 6) * 0.3
		var c := _ramp(Color("#4f3822"), Color("#634529"), Color("#7a5733"), f)
		var furrow := _n(x, y * 0.15, 5.0, 7)
		if furrow > 0.62: c = _shade(c, 0.78)
		im.set_pixel(x, y, _shade(c, 1.0 + (_rng.randf() - 0.5) * 0.06))
	return im

func _log_top() -> Image:
	var im := _img()
	for y in T: for x in T:
		var dx := x - 15.5; var dy := y - 15.5
		var d := sqrt(dx * dx + dy * dy)
		var edge := maxf(absf(dx), absf(dy))
		var c: Color
		if edge > 13.2: c = _shade(_ramp(Color("#4f3822"), Color("#634529"), Color("#7a5733"), _fbm(x, y, 4.0)), 0.95)
		else:
			var ring := 0.5 + 0.5 * sin(d * 1.55 + _n(x, y, 3.0) * 3.0)
			c = Color("#b48b55").lerp(Color("#97703f"), ring)
			c = _shade(c, 0.95 + _rng.randf() * 0.1)
		im.set_pixel(x, y, c)
	return im

func _planks() -> Image:
	var im := _img()
	var tones := [Color("#b58a55"), Color("#a97f4b"), Color("#bc9360"), Color("#a07746")]
	for r in 4:
		var base: Color = tones[(r + _rng.randi() % 2) % 4]
		var joint := 6 + (r % 2) * 14 + _rng.randi_range(0, 4)
		for y in 8: for x in T:
			var g := _n(x * 0.2, (r * 8 + y) * 1.4, 6.0, r + 20)
			var c := _shade(base, 0.9 + g * 0.2)
			if y == 7: c = _shade(base, 0.62)
			elif y == 0: c = _shade(c, 1.07)
			elif x == joint: c = _shade(base, 0.6)
			im.set_pixel(x, r * 8 + y, c)
	return im

func _leaves() -> Image:
	var im := _img()
	for y in T: for x in T:
		var f := _fbm(x, y, 5.0, 2)
		var c := _ramp(Color("#2b5a26"), Color("#3a7230"), Color("#559245"), f)
		var hole := _n(x, y, 7.0, 4) * 0.7 + _rng.randf() * 0.3
		c.a = 0.0 if hole > 0.74 else 1.0
		if c.a == 0.0: c = Color(0.17, 0.35, 0.15, 0.0)
		elif hole > 0.66: c = _shade(c, 0.7)
		im.set_pixel(x, y, c)
	return im

func _brick() -> Image:
	var im := _img()
	for y in T: for x in T:
		im.set_pixel(x, y, _shade(Color("#a9a398"), 0.9 + _n(x, y, 8.0, 3) * 0.15))
	for r in 8:
		var off := (r % 2) * 8
		for bx in 3:
			var x0 := bx * 16 - off
			var base := Color("#9a4e3d").lerp(Color("#b5614a"), _rng.randf())
			for y in 3: for x in 15:
				var c := _shade(base, 0.92 + _n(x0 + x, r * 4 + y, 9.0, 8) * 0.18)
				if y == 0: c = _shade(c, 1.08)
				_put(im, posmod(x0 + x, T), r * 4 + y, c)
	return im

func _concrete() -> Image:
	var im := _img()
	_noise_fill(im, Color("#a3a5a8"), Color("#b0b2b5"), Color("#bdbfc1"), 3.0, 0.03)
	_speckle(im, Color("#8a8c8f"), 0.03, 0.7); _speckle(im, Color("#d0d1d2"), 0.02, 0.6)
	for i in T:   # panel seam on two edges
		im.set_pixel(i, 0, _shade(im.get_pixel(i, 0), 0.8)); im.set_pixel(0, i, _shade(im.get_pixel(0, i), 0.8))
		im.set_pixel(i, 1, _shade(im.get_pixel(i, 1), 1.06)); im.set_pixel(1, i, _shade(im.get_pixel(1, i), 1.06))
	return im

func _metal() -> Image:
	var im := _img()
	for y in T: for x in T:
		var brush := _n(x * 0.1, y, 14.0, 4)
		im.set_pixel(x, y, _shade(Color("#7c8794"), 0.9 + brush * 0.2))
	_bevel(im, 1.18, 0.66, 2)
	for p in [Vector2i(5, 5), Vector2i(26, 5), Vector2i(5, 26), Vector2i(26, 26)]:
		for dy in range(-1, 2): for dx in range(-1, 2):
			_put(im, p.x + dx, p.y + dy, Color("#a1abb6") if dx + dy < 0 else Color("#4f5864"))
		_put(im, p.x, p.y, Color("#6b7581"))
	for i in range(4, T - 4): im.set_pixel(i, 16, _shade(im.get_pixel(i, 16), 0.78)); im.set_pixel(i, 17, _shade(im.get_pixel(i, 17), 1.1))
	return im

func _water() -> Image:
	var a: float = _alpha["water"]
	var im := _img()
	_noise_fill(im, Color("#2f64c2"), Color("#3a74d6"), Color("#5a95e8"), 2.5, 0.015)
	for y in T: for x in T:
		var c := im.get_pixel(x, y)
		if _n(x, y * 2.0, 4.0, 9) > 0.66: c = c.lerp(Color("#bfe0ff"), 0.45)   # soft ripple highlights
		c.a = a
		im.set_pixel(x, y, c)
	return im

func _gravel() -> Image:
	var im := _img()
	_noise_fill(im, Color("#74726e"), Color("#8c8a86"), Color("#a3a09b"), 4.0, 0.05)
	for i in 46:   # pebbles: small lit blobs with a dark underside
		var x := _rng.randi_range(0, T - 1); var y := _rng.randi_range(0, T - 1); var r := _rng.randi_range(1, 2)
		var base := Color("#b4b0a8") if _rng.randf() < 0.5 else Color("#6c6a66")
		for dy in range(-r, r + 1): for dx in range(-r, r + 1):
			if dx * dx + dy * dy <= r * r + 1: _put(im, posmod(x + dx, T), posmod(y + dy, T), _shade(base, 1.12 if dy < 0 else 0.78))
	return im

func _charcoal() -> Image:
	var im := _img()
	_noise_fill(im, Color("#1d1b1a"), Color("#2a2826"), Color("#3a3735"), 3.5, 0.03)
	for i in 30:   # cracks and a few glowing-grey flecks
		var x := _rng.randi_range(0, T - 1); var y := _rng.randi_range(0, T - 1)
		for k in _rng.randi_range(2, 5): _put(im, posmod(x + k, T), posmod(y + (k % 2), T), Color("#0f0e0d"))
	_speckle(im, Color("#5b5651"), 0.02, 0.6)
	return im

## Cutout tile: two rails and rungs on a transparent background (drawn on every face of the ladder block).
func _ladder() -> Image:
	var im := _img(Color(0.45, 0.32, 0.18, 0.0))
	var wood := Color("#9a7040")
	for y in T:
		for x in [4, 5, 6, 25, 26, 27]:
			var f := 0.9 + _n(x, y * 0.3, 4.0, 3) * 0.2
			im.set_pixel(x, y, _shade(wood if x != 4 and x != 25 else Color("#b48650"), f))
	for ry in [3, 11, 19, 27]:
		for y in range(ry, ry + 3): for x in range(7, 25): im.set_pixel(x, y, _shade(Color("#a9794a") if y == ry else wood, 0.92 + _n(x, y, 3.0, 5) * 0.14))
	return im

func _glass() -> Image:
	var a: float = _alpha["glass"]
	var im := _img(Color(0.78, 0.9, 0.93, a))
	for i in T:
		for p: Vector2i in [Vector2i(i, 0), Vector2i(0, i), Vector2i(i, T - 1), Vector2i(T - 1, i), Vector2i(i, 1), Vector2i(1, i)]:
			im.set_pixel(p.x, p.y, Color(0.88, 0.96, 0.98, minf(1.0, a * 2.6)))
	for k in 12: for w in 2: _put(im, 6 + k, 18 - k + w, Color(1, 1, 1, 0.55))
	for k in 6: _put(im, 11 + k, 22 - k, Color(1, 1, 1, 0.35))
	return im

func _obsidian() -> Image:
	var im := _img()
	_noise_fill(im, Color("#1c1626"), Color("#2a2038"), Color("#3c2f55"), 2.5, 0.02)
	for i in 4:
		var x := _rng.randf_range(0, T); var y := _rng.randf_range(0, T); var a := _rng.randf() * TAU
		for k in 7: a += _rng.randf_range(-0.3, 0.3); x += cos(a); y += sin(a); _put(im, posmod(int(x), T), posmod(int(y), T), Color("#6a56a0"))
	return im

func _lamp() -> Image:
	var im := _img()
	for y in T: for x in T:
		var d := maxf(absf(x - 15.5), absf(y - 15.5))
		var c := Color("#fff1c4").lerp(Color("#ffd27a"), clampf((d - 4.0) / 11.0, 0.0, 1.0))
		im.set_pixel(x, y, c)
	for i in T:   # frame and cross bars
		for k in 3: im.set_pixel(i, k, Color("#8a6a3a")); im.set_pixel(k, i, Color("#8a6a3a")); im.set_pixel(i, T - 1 - k, Color("#8a6a3a")); im.set_pixel(T - 1 - k, i, Color("#8a6a3a"))
		im.set_pixel(i, 15, Color("#d3a455")); im.set_pixel(i, 16, Color("#d3a455")); im.set_pixel(15, i, Color("#d3a455")); im.set_pixel(16, i, Color("#d3a455"))
	return im

func _neon(base: Color) -> Image:
	var im := _img(_shade(base, 0.55))
	for y in T: for x in T:
		var d := maxf(absf(x - 15.5), absf(y - 15.5))
		var c := base
		if d < 6.0: c = base.lerp(Color.WHITE, 0.85)
		elif d < 10.0: c = base.lerp(Color.WHITE, 0.4)
		elif d < 13.0: c = base
		else: c = _shade(base, 0.55)
		im.set_pixel(x, y, c)
	return im

func _colored(base: Color) -> Image:
	var im := _img()
	_noise_fill(im, _shade(base, 0.93), base, _shade(base, 1.07), 3.0, 0.025)
	_bevel(im, 1.1, 0.82)
	return im

func _tnt_side() -> Image:
	var im := _img()
	for y in T: for x in T:
		var c := Color("#b8352c")
		if x % 8 == 0: c = _shade(c, 0.85)
		im.set_pixel(x, y, _shade(c, 0.95 + _n(x, y, 6.0) * 0.1))
	# hazard band
	for y in range(10, 22):
		for x in T:
			var stripe := int((x + y) / 4) % 2 == 0
			im.set_pixel(x, y, Color("#e4c53a") if stripe else Color("#252525"))
	for x in T:
		im.set_pixel(x, 9, Color("#251c1a")); im.set_pixel(x, 22, Color("#251c1a"))
		im.set_pixel(x, 0, Color("#7a1f19")); im.set_pixel(x, T - 1, Color("#7a1f19"))
	for y in range(12, 20): for x in range(9, 23): im.set_pixel(x, y, Color("#ece4d2"))
	var glyphs := {"T": ["###", ".#.", ".#.", ".#.", ".#."], "N": ["#.#", "###", "###", "#.#", "#.#"]}
	var x0 := 10
	for ch in ["T", "N", "T"]:
		var g: Array = glyphs[ch]
		for gy in 5: for gx in 3:
			if g[gy][gx] == "#": for sy in 1: _put(im, x0 + gx * 1, 13 + gy + sy, Color("#2a2a2a"))
		x0 += 4
	return im

func _tnt_top() -> Image:
	var im := _img(Color("#b8352c"))
	for y in T: for x in T: im.set_pixel(x, y, _shade(Color("#b8352c"), 0.93 + _n(x, y, 5.0) * 0.14))
	for y in range(9, 23): for x in range(9, 23): im.set_pixel(x, y, Color("#d8cfba"))
	for y in range(14, 18): for x in range(14, 18): im.set_pixel(x, y, Color("#2a2a2a"))
	_bevel(im, 1.08, 0.75, 2)
	return im

func _tnt_bottom() -> Image:
	var im := _img()
	_noise_fill(im, Color("#8f2a22"), Color("#9c2f26"), Color("#a8352c"), 3.0, 0.03)
	return im

func _bounce_top() -> Image:
	var im := _img()
	_noise_fill(im, Color("#46b866"), Color("#5bd07c"), Color("#7ae596"), 3.0, 0.02)
	_bevel(im, 1.1, 0.7, 2)
	var arrow := [[15, 5], [16, 5], [14, 6], [15, 6], [16, 6], [17, 6], [13, 7], [14, 7], [15, 7], [16, 7], [17, 7], [18, 7], [12, 8], [13, 8], [14, 8], [15, 8], [16, 8], [17, 8], [18, 8], [19, 8]]
	for p: Array in arrow: _put(im, p[0], p[1] + 3, Color("#1f7a3b"))
	for y in range(12, 24): for x in [14, 15, 16, 17]: _put(im, x, y, Color("#1f7a3b"))
	return im

func _bounce_side() -> Image:
	var im := _img()
	for y in T: for x in T:
		var c := Color("#46b866")
		if y % 10 == 4 or y % 10 == 5: c = Color("#238a47")
		im.set_pixel(x, y, _shade(c, 0.94 + _n(x, y, 5.0) * 0.12))
	_bevel(im, 1.1, 0.7, 2)
	return im

func _bedrock() -> Image:
	var im := _img()
	var sites := _voronoi(16)
	var tone := []
	for i in sites.size(): tone.append(_rng.randf_range(0.6, 1.25))
	for y in T: for x in T:
		var r := _region(sites, x, y)
		im.set_pixel(x, y, _shade(_ramp(Color("#2a2c31"), Color("#383a40"), Color("#4a4c54"), _fbm(x, y, 4.0, 6)), tone[r]))
	return im

func _core(base: Color) -> Image:
	var im := _img(_shade(base, 0.4))
	for y in T: for x in T:
		var d := absf(x - 15.5) + absf(y - 15.5)
		var c := _shade(base, 0.5)
		if d < 22.0: c = _shade(base, 0.75)
		if d < 16.0: c = base
		if d < 10.0: c = base.lerp(Color.WHITE, 0.5)
		if d < 5.0: c = Color.WHITE
		if (x + y) % 4 == 0 and d >= 16.0 and d < 22.0: c = _shade(c, 0.88)
		im.set_pixel(x, y, c)
	_bevel(im, 1.1, 0.6, 2)
	return im
