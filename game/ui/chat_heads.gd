class_name ChatHeads
extends Control
## Client: the last chat line of a player floats over their head for 4 seconds, for speakers within 20 m (docs/DEPTH.md
## item 266). Drawn in 2D from the head's screen position so it stays crisp and the same size on every screen; hidden when
## the speaker is behind cover (TagCover) or behind you.
const MAX_W := 320.0
const FONT := 21
var world: World
var tags: TagCover
var _lines := {}   ## peer -> {text, born, color}
var _bg := BYTheme.box(Color(BYTheme.INK, 0.84), 6, 1, Color(1, 1, 1, 0.14), Vector4(11, 6, 11, 7))
var _font: Font

func _init() -> void:
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = BYTheme.font(BYTheme.FONT_BODY_BOLD)

func _ready() -> void:
	Game.services.chat_received.connect(_on_chat)

func _on_chat(from_name: String, text: String, color: Color) -> void:
	if from_name == "" or text.begins_with("/"): return
	for p: PlayerInfo in Game.players.values():
		if p.name == from_name and p.disguise == "":   # a bubble over a prop would name the hider
			_lines[p.id] = {"text": text.strip_edges().substr(0, 140), "born": _now(), "color": color}
			return

func _now() -> float: return Time.get_ticks_msec() / 1000.0

## The speakers with a live line: peer -> text (tests read this).
func live() -> Dictionary:
	var out := {}
	for peer: int in _lines: if _now() - float(_lines[peer].born) < IMsg.CHAT_LIFE: out[peer] = _lines[peer].text
	return out

func _process(_dt: float) -> void:
	for peer: int in _lines.keys(): if _now() - float(_lines[peer].born) >= IMsg.CHAT_LIFE + 0.2: _lines.erase(peer)
	visible = not _lines.is_empty()
	if visible: queue_redraw()

func _draw() -> void:
	var cam := world.players.camera()
	if cam == null: return
	for peer: int in _lines:
		var l: Dictionary = _lines[peer]
		var age := _now() - float(l.born)
		var body := world.players.node_of(peer) as Node3D
		if body == null: continue
		var who: PlayerInfo = Game.players.get(peer)
		if who == null or who.disguise != "": continue
		var mine := peer == Net.my_id()
		if mine and not (body as LocalController).is_third(): continue
		if not mine and not tags.visible_to_me(peer): continue
		var head := body.global_position + Vector3.UP * 2.45
		if cam.is_position_behind(head): continue
		var dist := cam.global_position.distance_to(head)
		if not mine and dist > IMsg.CHAT_RANGE: continue
		var fade := minf(age / 0.18, 1.0) * clampf((IMsg.CHAT_LIFE - age) / 0.5, 0.0, 1.0)
		var k := clampf(1.15 - dist / 40.0, 0.78, 1.0)
		_bubble(cam.unproject_position(head) + Vector2(0, -8.0 * (1.0 - minf(age / 0.18, 1.0))), str(l.text), l.color, fade, k)

func _bubble(at: Vector2, text: String, accent: Color, alpha: float, k: float) -> void:
	if not get_viewport_rect().grow(300.0).has_point(at): return   # off the screen (or projected to nothing): no polygon can be made from that
	var fs := roundi(FONT * k)
	var wrap := MAX_W * k
	var sz := _font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, wrap, fs)
	var box := Rect2(at + Vector2(-sz.x * 0.5 - 11.0, -sz.y - 25.0), sz + Vector2(22.0, 13.0))
	_bg.bg_color = Color(BYTheme.INK, 0.84 * alpha); _bg.border_color = Color(1, 1, 1, 0.14 * alpha)
	draw_style_box(_bg, box)
	draw_rect(Rect2(box.position + Vector2(3, 6), Vector2(3, box.size.y - 12)), Color(accent, alpha))
	var tip := Vector2(at.x, box.end.y)
	draw_colored_polygon(PackedVector2Array([tip + Vector2(-6, -1), tip + Vector2(6, -1), tip + Vector2(0, 7)]), Color(BYTheme.INK, 0.84 * alpha))
	draw_multiline_string(_font, box.position + Vector2(11.0, fs + 5.0), text, HORIZONTAL_ALIGNMENT_LEFT, wrap, fs, -1, Color(BYTheme.TEXT, alpha))
