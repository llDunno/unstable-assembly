class_name Marks
extends RefCounted
## ONE visual language for the five things a player must tell apart at a glance. Each has its own SHAPE and its own colour, so
## nothing is told by colour alone (item 97):
##   USABLE       open ring            warm white     "you can use this" (doors, buttons, seats, the E prompt)
##   DANGER       triangle, pointing up red           "this hurts" (hazards, the power-off warning, the zone edge)
##   GOAL         diamond              amber          "go here / do this" (objectives, checklist rows, the hill)
##   UNBREAKABLE  square with a bar    steel blue     "cannot be broken" (protected blocks, the refusal notice)
##   TEAMMATE     chevron pointing down green         "on your side" (name tags, partner lists)
## Use `Marks.icon(kind, size)` for a Control in a panel, `Marks.draw(canvas_item, kind, center, r)` inside a _draw(), and
## `Marks.texture(kind, px)` for a Sprite3D or Label3D billboard in the world. Team scores use `Marks.team_shape(team)` as well.
enum Kind {USABLE, DANGER, GOAL, UNBREAKABLE, TEAMMATE}
enum Shape {RING, TRIANGLE, DIAMOND, SQUARE, CHEVRON, DISC}
const NAMES := ["Usable", "Danger", "Goal", "Unbreakable", "Teammate"]
const COLORS := [Color("f0ece2"), Color("e8534b"), Color("f2a33a"), Color("7fa6c9"), Color("8fd070")]
const SHAPES := [Shape.RING, Shape.TRIANGLE, Shape.DIAMOND, Shape.SQUARE, Shape.CHEVRON]
const BACK := Color(0.05, 0.06, 0.08, 0.9)

static func color(kind: int) -> Color: return COLORS[clampi(kind, 0, COLORS.size() - 1)]
static func shape(kind: int) -> int: return SHAPES[clampi(kind, 0, SHAPES.size() - 1)]
static func kind_name(kind: int) -> String: return NAMES[clampi(kind, 0, NAMES.size() - 1)]

## Team scores: one shape per team as well as its colour (team 1 disc, team 2 square, team 3 diamond).
static func team_shape(team: int) -> int: return [Shape.DISC, Shape.DISC, Shape.SQUARE, Shape.DIAMOND][clampi(team, 0, 3)]

## The corners of the outline of a shape around the origin, radius r (a ring and a disc are 24-gons).
static func outline(shp: int, r: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	match shp:
		Shape.TRIANGLE: p = PackedVector2Array([Vector2(0, -r), Vector2(r * 0.95, r * 0.75), Vector2(-r * 0.95, r * 0.75)])
		Shape.DIAMOND: p = PackedVector2Array([Vector2(0, -r * 1.1), Vector2(r * 0.95, 0), Vector2(0, r * 1.1), Vector2(-r * 0.95, 0)])
		Shape.SQUARE: p = PackedVector2Array([Vector2(-r * 0.85, -r * 0.85), Vector2(r * 0.85, -r * 0.85), Vector2(r * 0.85, r * 0.85), Vector2(-r * 0.85, r * 0.85)])
		Shape.CHEVRON: p = PackedVector2Array([Vector2(-r, -r * 0.55), Vector2(0, r * 0.45), Vector2(r, -r * 0.55), Vector2(r, -r * 0.05), Vector2(0, r * 0.95), Vector2(-r, -r * 0.05)])
		_:
			for i in 24: p.append(Vector2.from_angle(TAU * i / 24.0) * r)
	return p

## Draws the mark of `kind` centred at `c` with radius r: a dark backing, the coloured shape, and the inner sign.
static func draw(ci: CanvasItem, kind: int, c: Vector2, r: float, filled := true) -> void:
	draw_shape(ci, shape(kind), color(kind), c, r, filled, kind)

static func draw_shape(ci: CanvasItem, shp: int, col: Color, c: Vector2, r: float, filled := true, kind := -1) -> void:
	var pts := outline(shp, r)
	for i in pts.size(): pts[i] += c
	var back := outline(shp, r + 2.0)
	for i in back.size(): back[i] += c
	ci.draw_colored_polygon(back, BACK)
	var line := pts.duplicate(); line.append(pts[0])
	if shp == Shape.RING:
		ci.draw_polyline(line, col, maxf(2.0, r * 0.28), true)
		return
	if filled: ci.draw_colored_polygon(pts, col)
	else: ci.draw_polyline(line, col, maxf(2.0, r * 0.24), true)
	var ink := BACK if filled else col
	match kind:
		Kind.DANGER: ci.draw_line(c + Vector2(0, -r * 0.2), c + Vector2(0, r * 0.25), ink, maxf(2.0, r * 0.2)); ci.draw_circle(c + Vector2(0, r * 0.52), maxf(1.2, r * 0.12), ink)
		Kind.GOAL: ci.draw_circle(c, r * 0.25, ink)
		Kind.UNBREAKABLE: ci.draw_line(c + Vector2(-r * 0.5, 0), c + Vector2(r * 0.5, 0), ink, maxf(2.0, r * 0.24))

## A small Control that shows the mark of `kind`; give it the size of the text beside it.
## `top`: the mark of a list line that may wrap, it stays beside the first line (a centred one sat beside the wrong line at 150 percent).
static func icon(kind: int, px := 22, filled := true, top := false) -> Control:
	var m := MarkIcon.new()
	m.kind = kind; m.filled = filled; m.custom_minimum_size = Vector2(px, px)
	m.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if top else Control.SIZE_SHRINK_CENTER
	if top: m.custom_minimum_size.y = px + 4.0   # the height of a line of 20 px text, so the mark is level with it
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m

## The same for a team chip: its own shape in its own colour.
static func team_icon(team: int, col: Color, px := 20) -> Control:
	var m := MarkIcon.new()
	m.shp = team_shape(team); m.col = col; m.kind = -1; m.custom_minimum_size = Vector2(px, px)
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m

static var _tex := {}
## A texture for a billboard in the world (cached).
static func texture(kind: int, px := 64) -> Texture2D:
	var key := kind * 1000 + px
	if _tex.has(key): return _tex[key]
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var r := px * 0.36
	var c := Vector2(px, px) / 2.0
	var shp := shape(kind)
	var col := color(kind)
	var pts := outline(shp, r)
	var back := outline(shp, r + px * 0.05)
	for y in px: for x in px:
		var q := Vector2(x + 0.5, y + 0.5) - c
		var px_col := Color(0, 0, 0, 0)
		if Geometry2D.is_point_in_polygon(q, back): px_col = BACK
		if shp == Shape.RING:
			var d := q.length()
			if d <= r and d >= r * 0.62: px_col = col
		elif Geometry2D.is_point_in_polygon(q, pts): px_col = col
		img.set_pixel(x, y, px_col)
	_tex[key] = ImageTexture.create_from_image(img)
	return _tex[key]

class MarkIcon extends Control:
	var kind := 0
	var shp := -1
	var col := Color.WHITE
	var filled := true
	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.38
		if kind >= 0: Marks.draw(self, kind, size / 2.0, r, filled)
		else: Marks.draw_shape(self, shp, col, size / 2.0, r, true)
