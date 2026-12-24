extends SceneTree
## Dev tool: renders an isometric cube icon (96x96, 3x supersampled, outlined) for every block into
## assets/blocks/icons/<key>.png from assets/blocks/atlas.png.
## Run: ./gd run --script res://tools_dev/gen_blocks_icons.gd     (then ./gd import)

const SIZE := 96
const SS := 3
const SHADE := {"top": 1.0, "left": 0.8, "right": 0.62}

var _atlas: Image
var _names: Array[String] = []

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	_atlas = Image.load_from_file(ProjectSettings.globalize_path(BlockAtlas.PATH))
	_atlas.convert(Image.FORMAT_RGBA8)
	_names = BlockAtlas.tile_names()
	DirAccess.make_dir_recursive_absolute("res://assets/blocks/icons")
	var n := 0
	for b: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/blocks.json")):
		if b.key == "air" or b.has("alt"): continue   # the lit and turned variants of a signal block use the icon of their base
		_icon(b).save_png("res://assets/blocks/icons/%s.png" % b.key); n += 1
	print("[gen_blocks_icons] %d icons" % n)
	quit(0)

func _tile(name: String) -> Image:
	var o := BlockAtlas.tile_origin(_names.find(name))
	return _atlas.get_region(Rect2i(o, Vector2i(BlockAtlas.TILE, BlockAtlas.TILE)))

## Solves p = o + a * A + b * B; returns Vector2(a, b).
func _uv(p: Vector2, o: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var d := a.x * b.y - a.y * b.x
	var q := p - o
	return Vector2((q.x * b.y - q.y * b.x) / d, (a.x * q.y - a.y * q.x) / d)

func _icon(b: Dictionary) -> Image:
	var tiles := BlockAtlas.tiles_of(b)
	var top := _tile(tiles[0]); var side := _tile(tiles[1])
	var glow := bool(b.light)
	var big := SIZE * SS
	var img := Image.create(big, big, false, Image.FORMAT_RGBA8)
	var c := big * 0.5
	var s := big * 0.41
	var w := s * 0.8660254
	var faces := [
		{"o": Vector2(c - w, c - s / 2), "a": Vector2(w, s / 2), "b": Vector2(w, -s / 2), "t": top, "k": "top"},
		{"o": Vector2(c - w, c - s / 2), "a": Vector2(w, s / 2), "b": Vector2(0, s), "t": side, "k": "left"},
		{"o": Vector2(c, c), "a": Vector2(w, -s / 2), "b": Vector2(0, s), "t": side, "k": "right"}]
	for y in big:
		for x in big:
			var p := Vector2(x + 0.5, y + 0.5)
			for f: Dictionary in faces:
				var uv := _uv(p, f.o, f.a, f.b)
				if uv.x < 0.0 or uv.x >= 1.0 or uv.y < 0.0 or uv.y >= 1.0: continue
				var t: Image = f.t
				var px := t.get_pixel(int(uv.x * BlockAtlas.TILE), int(uv.y * BlockAtlas.TILE))
				var k: float = 1.0 if glow else SHADE[f.k]
				if glow and f.k != "top": k = 0.92
				img.set_pixel(x, y, Color(px.r * k, px.g * k, px.b * k, px.a))
				break
	return _outline(_downsample(img))

func _downsample(big: Image) -> Image:
	var out := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var r := 0.0; var g := 0.0; var bl := 0.0; var a := 0.0
			for j in SS:
				for i in SS:
					var p := big.get_pixel(x * SS + i, y * SS + j)
					r += p.r * p.a; g += p.g * p.a; bl += p.b * p.a; a += p.a
			if a > 0.0: out.set_pixel(x, y, Color(r / a, g / a, bl / a, a / (SS * SS)))
	return out

func _outline(im: Image) -> Image:
	var out := im.duplicate() as Image
	for y in SIZE:
		for x in SIZE:
			if im.get_pixel(x, y).a > 0.05: continue
			for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q := Vector2i(x, y) + o
				if q.x >= 0 and q.y >= 0 and q.x < SIZE and q.y < SIZE and im.get_pixel(q.x, q.y).a > 0.5:
					out.set_pixel(x, y, Color(0.05, 0.05, 0.07, 0.55)); break
	return out
