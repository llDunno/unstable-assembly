class_name PingView
extends Control
## Client: draws the markers of `world.ping` over the 3D view (docs/DEPTH.md item 265). A marker is a diamond with the name of
## the thing, who pointed and how far; it shows through walls, pulses when it appears, fades in its last second, and when it
## is off screen it sits on the edge of the screen with an arrow towards it.
const PALETTE: Array[Color] = [Color("f2a33a"), Color("5ec8e0"), Color("9bd36b"), Color("e87aa6"), Color("b79cf0"), Color("f0d95c")]
const EDGE_PAD := 54.0
const POP := 0.45
var world: World
var voices: Voices
var _born := {}   ## marker id -> local time it was first drawn
var _box := BYTheme.box(Color(BYTheme.INK, 0.82), 4, 1, Color(1, 1, 1, 0.12), Vector4(9, 4, 10, 5))
var _font: Font
var _bold: Font

func _init() -> void:
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = BYTheme.font(BYTheme.FONT_BODY)
	_bold = BYTheme.font(BYTheme.FONT_BODY_BOLD)

func _ready() -> void:
	world.ping.ping_added.connect(_on_added)

func _on_added(peer: int, pos: Vector3, _label: String) -> void:
	if voices == null: return
	var cam := world.players.camera()
	var near := cam != null and cam.global_position.distance_to(pos) < 12.0
	if peer == Net.my_id() or near: voices.play_flat(Synth.ping(), -9.0, 1.0)
	else: voices.play(Synth.ping(), pos, -6.0, 1.0, 20.0, 120.0)

## The colour of the markers of `peer`: the team's in team modes, yours is amber, others get a colour of their own.
func colour_of(peer: int, team: int) -> Color:
	if team != 0 and world.mode.uses_teams(): return Palette.team(clampi(team, 0, 2))
	if peer == Net.my_id(): return PALETTE[0]
	return PALETTE[1 + peer % (PALETTE.size() - 1)]

func _process(_dt: float) -> void:
	visible = not world.ping.visible_marks().is_empty()
	if visible: queue_redraw()

func _draw() -> void:
	var cam := world.players.camera()
	if cam == null: return
	var now := Time.get_ticks_msec() / 1000.0
	var ids := {}
	for m: Dictionary in world.ping.visible_marks():
		ids[int(m.id)] = true
		if not _born.has(int(m.id)): _born[int(m.id)] = now
		var age := now - float(_born[int(m.id)])
		var left := float(m.end) - now
		var alpha := clampf(left / 0.6, 0.0, 1.0)
		var col := colour_of(int(m.peer), int(m.team))
		_marker(cam, m, col, age, alpha)
	for id: int in _born.keys(): if not ids.has(id): _born.erase(id)

func _marker(cam: Camera3D, m: Dictionary, col: Color, age: float, alpha: float) -> void:
	var pos: Vector3 = m.pos
	var dist := cam.global_position.distance_to(pos)
	var size := get_viewport_rect().size
	var behind := cam.is_position_behind(pos)
	var sp := cam.unproject_position(pos)
	var rect := Rect2(Vector2.ONE * EDGE_PAD, size - Vector2.ONE * EDGE_PAD * 2.0)
	var on_screen := not behind and rect.has_point(sp)
	var who: PlayerInfo = Game.players.get(int(m.peer))
	var sub := "%s  %d m" % [who.name if who != null else "?", roundi(dist)]
	var pop := clampf(age / POP, 0.0, 1.0)
	var k := 1.0 + 0.9 * pow(1.0 - pop, 3.0)
	var c := Color(col, alpha)
	if not on_screen:
		var local := cam.global_transform.basis.inverse() * (pos - cam.global_position)
		var dir := Vector2(local.x, -local.y)
		if dir.length() < 0.001: dir = Vector2.UP
		dir = dir.normalized()
		var centre := size * 0.5
		var tmax := minf((size.x * 0.5 - EDGE_PAD) / maxf(absf(dir.x), 0.001), (size.y * 0.5 - EDGE_PAD) / maxf(absf(dir.y), 0.001))
		sp = centre + dir * tmax
		var tip := sp + dir * 22.0
		var side := dir.orthogonal()
		draw_colored_polygon(PackedVector2Array([tip, sp + side * 9.0, sp - side * 9.0]), c)
		_diamond(sp - dir * 6.0, 9.0, c)
		var text := "%d m" % roundi(dist)
		var w := _bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var at := sp - dir * 34.0 - Vector2(w * 0.5, -6.0)
		draw_string_outline(_bold, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 5, Color(0, 0, 0, alpha * 0.8))
		draw_string(_bold, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, c)
		return
	if pop < 1.0:   # the ring that says "here"
		draw_arc(sp, 14.0 + 54.0 * pop, 0.0, TAU, 40, Color(col, alpha * (1.0 - pop)), 3.0, true)
	_diamond(sp, 11.0 * k, c)
	draw_line(sp + Vector2(0, 14.0 * k), sp + Vector2(0, 30.0), Color(col, alpha * 0.8), 2.0, true)
	var lw := _bold.get_string_size(str(m.label), HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var sw := _font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var box := Rect2(sp + Vector2(-maxf(lw, sw) * 0.5 - 9.0, 34.0), Vector2(maxf(lw, sw) + 19.0, 50.0))
	_box.bg_color = Color(BYTheme.INK, 0.82 * alpha); _box.border_color = Color(col, 0.55 * alpha); _box.border_width_top = 2
	draw_style_box(_box, box)
	draw_string(_bold, box.position + Vector2(9.0 + (maxf(lw, sw) - lw) * 0.5, 24.0), str(m.label), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(BYTheme.TEXT, alpha))
	draw_string(_font, box.position + Vector2(9.0 + (maxf(lw, sw) - sw) * 0.5, 42.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(BYTheme.MUTED, alpha))

func _diamond(at: Vector2, r: float, c: Color) -> void:
	var pts := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * 0.8, 0), at + Vector2(0, r), at + Vector2(-r * 0.8, 0)])
	draw_colored_polygon(pts, c)
	pts.append(pts[0])
	draw_polyline(pts, Color(0.04, 0.05, 0.07, c.a * 0.9), 2.0, true)
