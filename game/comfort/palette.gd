class_name Palette
extends RefCounted
## Colour is never the only signal (docs/DEPTH.md item 271). Three palettes (setting "palette": 0 standard, 1 red-green safe,
## 2 blue-yellow safe) for team colours, prop highlights and the state colours, and a set of drawn icons (bolt, flame, drop, a
## triangle, a square and a circle for the teams) that sit next to every colour that means something. Icons are white shapes
## with alpha; tint them with `modulate`. Nothing here needs a font, so they look the same on every platform.
const NAMES := ["Standard", "Red-green safe", "Blue-yellow safe"]
const TEAMS := [
	[Color(0.95, 0.95, 0.95), Color(0.95, 0.3, 0.28), Color(0.3, 0.55, 1.0)],
	[Color(0.95, 0.95, 0.95), Color(0.98, 0.62, 0.1), Color(0.25, 0.5, 1.0)],
	[Color(0.95, 0.95, 0.95), Color(0.95, 0.28, 0.5), Color(0.1, 0.78, 0.72)]]
const HIGHLIGHTS := [
	[Color(0, 0, 0, 0), Color(0.2, 0.9, 1.0, 0.55), Color(1.0, 0.85, 0.2, 0.55), Color(1, 1, 1, 0.3)],
	[Color(0, 0, 0, 0), Color(0.2, 0.55, 1.0, 0.55), Color(1.0, 0.65, 0.1, 0.55), Color(1, 1, 1, 0.3)],
	[Color(0, 0, 0, 0), Color(0.1, 0.8, 0.7, 0.55), Color(1.0, 0.3, 0.55, 0.55), Color(1, 1, 1, 0.3)]]
## What a thing is doing: live (electric), hot (burning), wet.
const STATES := {
	"live": [Color(0.55, 0.85, 1.0), Color(0.45, 0.75, 1.0), Color(0.55, 0.85, 1.0)],
	"hot": [Color(1.0, 0.55, 0.2), Color(1.0, 0.75, 0.15), Color(1.0, 0.45, 0.2)],
	"wet": [Color(0.35, 0.65, 1.0), Color(0.3, 0.55, 0.95), Color(0.3, 0.85, 0.8)]}
const TEAM_ICONS := ["", "triangle", "square"]
const SIZE := 48

static var _tex := {}

static func index() -> int:
	return clampi(int(Config.setting("palette", 0)), 0, NAMES.size() - 1)

## The colour of `team` (0 none, 1 red side, 2 blue side) in the chosen palette.
static func team(t: int) -> Color:
	return TEAMS[index()][clampi(t, 0, 2)]

## Prop highlight 0..3 (none, selected, linked, picked) in the chosen palette.
static func highlight(i: int) -> Color:
	return HIGHLIGHTS[index()][clampi(i, 0, 3)]

## Colour of a state: "live", "hot" or "wet".
static func state(kind: String) -> Color:
	return (STATES[kind] as Array)[index()]

## Icon name of a team, "" for none.
static func team_icon(t: int) -> String:
	return TEAM_ICONS[clampi(t, 0, 2)]

## A white icon on a transparent square: bolt, flame, drop, triangle, square, circle, eye, arrow. Cached.
static func texture(kind: String) -> Texture2D:
	if _tex.has(kind): return _tex[kind]
	var poly := polygon(kind)
	if poly.is_empty(): return null
	var im := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var hit := 0
			for s in [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.25, 0.75), Vector2(0.75, 0.75)]:
				if Geometry2D.is_point_in_polygon((Vector2(x, y) + s) / float(SIZE), poly): hit += 1
			im.set_pixel(x, y, Color(1, 1, 1, float(hit) / 4.0))
	_tex[kind] = ImageTexture.create_from_image(im)
	return _tex[kind]

## A small control: the icon of `kind` tinted `color`, `px` pixels wide.
static func icon(kind: String, color: Color, px := 22) -> TextureRect:
	var t := TextureRect.new()
	t.texture = texture(kind); t.modulate = color
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

## Outline of an icon in the unit square (y down).
static func polygon(kind: String) -> PackedVector2Array:
	match kind:
		"bolt": return PackedVector2Array([Vector2(0.6, 0.02), Vector2(0.18, 0.56), Vector2(0.44, 0.56), Vector2(0.34, 0.98), Vector2(0.82, 0.4), Vector2(0.55, 0.4), Vector2(0.72, 0.02)])
		"flame": return PackedVector2Array([Vector2(0.5, 0.0), Vector2(0.62, 0.2), Vector2(0.78, 0.38), Vector2(0.88, 0.62), Vector2(0.8, 0.86), Vector2(0.5, 1.0), Vector2(0.2, 0.86), Vector2(0.12, 0.62), Vector2(0.24, 0.42), Vector2(0.36, 0.5), Vector2(0.42, 0.24)])
		"drop": return _drop()
		"triangle": return PackedVector2Array([Vector2(0.5, 0.06), Vector2(0.95, 0.92), Vector2(0.05, 0.92)])
		"square": return PackedVector2Array([Vector2(0.12, 0.12), Vector2(0.88, 0.12), Vector2(0.88, 0.88), Vector2(0.12, 0.88)])
		"circle": return _circle(Vector2(0.5, 0.5), 0.42, 20)
		"eye": return _circle(Vector2(0.5, 0.5), 0.3, 14)
		"arrow": return PackedVector2Array([Vector2(0.5, 0.0), Vector2(0.92, 0.55), Vector2(0.62, 0.55), Vector2(0.62, 1.0), Vector2(0.38, 1.0), Vector2(0.38, 0.55), Vector2(0.08, 0.55)])
	return PackedVector2Array()

static func _circle(c: Vector2, r: float, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n: out.append(c + Vector2(cos(TAU * i / n), sin(TAU * i / n)) * r)
	return out

static func _drop() -> PackedVector2Array:
	var out := PackedVector2Array([Vector2(0.5, 0.0)])
	for i in 15:
		var a := deg_to_rad(-40.0 + 260.0 * float(i) / 14.0)   # from the right shoulder round the bottom to the left (y points down)
		out.append(Vector2(0.5 + cos(a) * 0.32, 0.66 + sin(a) * 0.32))
	return out
