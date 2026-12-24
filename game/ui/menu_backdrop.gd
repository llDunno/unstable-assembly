class_name MenuBackdrop
extends Control
## Sky gradient with slowly drifting coloured cubes, drawn behind the menus.
const COLORS := [BYTheme.BLUE, BYTheme.GREEN, BYTheme.ORANGE, BYTheme.RED, BYTheme.PURPLE, BYTheme.YELLOW]
var _cubes: Array[Dictionary] = []
var _t := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r := RandomNumberGenerator.new(); r.seed = 11
	for i in 22:
		_cubes.append({"x": r.randf(), "y": r.randf(), "s": r.randf_range(26, 78), "c": COLORS[i % COLORS.size()],
			"v": r.randf_range(0.004, 0.012), "ph": r.randf() * TAU, "rot": r.randf_range(-0.2, 0.2)})

func _process(dt: float) -> void:
	if not is_visible_in_tree(): return
	if not Comfort.reduced_motion(): _t += dt   # reduced motion: the cubes stand still
	queue_redraw()

func _draw() -> void:
	var sz := size
	var top := Color("3da5ff"); var bot := Color("bfe6ff")
	var steps := 24
	for i in steps:
		var f := float(i) / steps
		draw_rect(Rect2(0, sz.y * f, sz.x, sz.y / steps + 1.0), top.lerp(bot, f))
	# distant hills
	var hills := PackedVector2Array([Vector2(0, sz.y)])
	for i in 41:
		var x := sz.x * i / 40.0
		hills.append(Vector2(x, sz.y * (0.80 + 0.04 * sin(i * 0.5 + 1.0) + 0.025 * sin(i * 1.3))))
	hills.append(Vector2(sz.x, sz.y))
	draw_colored_polygon(hills, Color("5ccf6e"))
	draw_rect(Rect2(0, sz.y * 0.93, sz.x, sz.y * 0.07), Color("8a5a3a"))
	draw_rect(Rect2(0, sz.y * 0.93, sz.x, 8), Color("3fb35a"))
	for c in _cubes:
		var x: float = fposmod(c.x - _t * c.v * 0.5, 1.0) * (sz.x + 200) - 100
		var y: float = c.y * sz.y * 0.85 + sin(_t * 0.6 + c.ph) * 14.0
		_cube(Vector2(x, y), c.s, c.c)

func _cube(p: Vector2, s: float, col: Color) -> void:
	var w := s * 0.866; var h := s * 0.5
	var top := PackedVector2Array([p + Vector2(0, -s), p + Vector2(w, -h), p, p + Vector2(-w, -h)])
	var left := PackedVector2Array([p + Vector2(-w, -h), p, p + Vector2(0, s), p + Vector2(-w, h)])
	var right := PackedVector2Array([p + Vector2(w, -h), p, p + Vector2(0, s), p + Vector2(w, h)])
	draw_colored_polygon(left, col.darkened(0.12)); draw_colored_polygon(right, col.darkened(0.3)); draw_colored_polygon(top, col.lightened(0.18))
	var edge := Color(1, 1, 1, 0.35)
	draw_polyline(PackedVector2Array([top[0], top[1], top[2], top[3], top[0]]), edge, 2.0)
