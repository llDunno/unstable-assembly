class_name BYTheme
extends RefCounted
## The one UI theme: Barlow / Barlow Condensed, near-black neutral panels with 1 px borders, off-white text and a
## single warm amber accent. Red is for destructive actions only. BYTheme.build() returns it.
const INK := Color("0d0f12")
const BG := Color("14161a")
const PANEL := Color("14161a")
const PANEL_LIGHT := Color("1e2126")
const EDGE := Color("2e3239")
const TEXT := Color("e8e6e1")
const MUTED := Color("8d9096")
const AMBER := Color("f2a33a")
const RED := Color("d9544d")
const GOOD := Color("8fb573")
# aliases kept so every screen shares the same few colours
const BLUE := AMBER
const YELLOW := AMBER
const ORANGE := AMBER
const PURPLE := AMBER
const GREEN := GOOD
const R := 3
const FONT_BODY := "res://assets/fonts/Barlow-Medium.ttf"
const FONT_BODY_BOLD := "res://assets/fonts/Barlow-SemiBold.ttf"
const FONT_COND := "res://assets/fonts/BarlowCondensed-SemiBold.ttf"
const FONT_COND_BOLD := "res://assets/fonts/BarlowCondensed-Bold.ttf"

static var _theme: Theme

static func game_name() -> String:
	return str(ProjectSettings.get_setting("application/config/name", "Game"))

static func font(path: String, tracking := 0) -> Font:
	var f := load(path) as Font
	if tracking == 0: return f
	var v := FontVariation.new()
	v.base_font = f; v.spacing_glyph = tracking
	return v

static func build() -> Theme:
	if _theme: return _theme
	var t := Theme.new()
	t.default_font = font(FONT_BODY)
	t.default_font_size = 20
	_labels(t)
	_buttons(t)
	_panels(t)
	_inputs(t)
	_misc(t)
	_theme = t
	return t

static func box(color: Color, radius := R, border := 0, border_color := Color.TRANSPARENT, pad := Vector4(14, 8, 14, 8)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_color
	s.content_margin_left = pad.x; s.content_margin_top = pad.y; s.content_margin_right = pad.z; s.content_margin_bottom = pad.w
	s.anti_aliasing = true
	return s

static func _labels(t: Theme) -> void:
	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font_size("normal_font_size", "RichTextLabel", 20)
	t.set_font("normal_font", "RichTextLabel", t.default_font)
	t.set_font("bold_font", "RichTextLabel", font(FONT_BODY_BOLD))
	t.set_type_variation("Display", "Label")      # titles: Barlow Condensed Bold
	t.set_font("font", "Display", font(FONT_COND_BOLD))
	t.set_type_variation("Caps", "Label")         # small wide-tracked section labels
	t.set_font("font", "Caps", font(FONT_COND, 3))
	t.set_font_size("font_size", "Caps", 17)
	t.set_color("font_color", "Caps", MUTED)
	t.set_type_variation("Muted", "Label")
	t.set_color("font_color", "Muted", MUTED)
	t.set_font_size("font_size", "Muted", 17)
	t.set_type_variation("Outlined", "Display")    # text over the 3D view: one soft 1 px shadow, no outline
	t.set_color("font_shadow_color", "Outlined", Color(0, 0, 0, 0.75))
	t.set_constant("shadow_offset_x", "Outlined", 0); t.set_constant("shadow_offset_y", "Outlined", 1)
	t.set_type_variation("OutlinedBody", "Label")
	t.set_color("font_shadow_color", "OutlinedBody", Color(0, 0, 0, 0.8))
	t.set_constant("shadow_offset_x", "OutlinedBody", 0); t.set_constant("shadow_offset_y", "OutlinedBody", 1)

static func _button_set(t: Theme, type: String, base: Color, border: Color, text: Color, hover: Color, press: Color, text_hover := Color.TRANSPARENT) -> void:
	var pad := Vector4(18, 8, 18, 9)
	t.set_stylebox("normal", type, box(base, R, 1, border, pad))
	t.set_stylebox("hover", type, box(hover, R, 1, border.lightened(0.15), pad))
	t.set_stylebox("pressed", type, box(press, R, 1, border, pad))
	t.set_stylebox("hover_pressed", type, box(press, R, 1, border, pad))
	t.set_stylebox("disabled", type, box(base.darkened(0.2), R, 1, border.darkened(0.3), pad))
	t.set_stylebox("focus", type, StyleBoxEmpty.new())
	var th := text_hover if text_hover != Color.TRANSPARENT else text
	for c in ["font_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]: t.set_color(c, type, text)
	t.set_color("font_hover_color", type, th)
	t.set_color("font_disabled_color", type, Color(text, 0.35))
	t.set_font("font", type, font(FONT_BODY_BOLD))
	t.set_font_size("font_size", type, 20)

static func _buttons(t: Theme) -> void:
	_button_set(t, "Button", PANEL_LIGHT, EDGE, TEXT, Color("272b32"), Color("2f343c"))
	t.set_type_variation("Primary", "Button")
	_button_set(t, "Primary", AMBER, AMBER.darkened(0.2), INK, AMBER.lightened(0.12), AMBER.darkened(0.12))
	t.set_type_variation("Success", "Button")
	_button_set(t, "Success", AMBER, AMBER.darkened(0.2), INK, AMBER.lightened(0.12), AMBER.darkened(0.12))
	t.set_type_variation("Warn", "Button")
	_button_set(t, "Warn", PANEL_LIGHT, AMBER.darkened(0.35), AMBER, Color("2a2a2a"), Color("3a3020"))
	t.set_type_variation("Purple", "Button")
	_button_set(t, "Purple", PANEL_LIGHT, EDGE, TEXT, Color("272b32"), Color("2f343c"))
	t.set_type_variation("Danger", "Button")    # destructive only
	_button_set(t, "Danger", Color("2a1a1a"), Color("6b2e2b"), Color("eba39d"), RED.darkened(0.35), RED.darkened(0.5), Color.WHITE)
	t.set_type_variation("Ghost", "Button")
	_button_set(t, "Ghost", Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.0), MUTED, Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.12), TEXT)
	# main menu entries: plain text, amber bar on the left when hovered
	t.set_type_variation("Menu", "Button")
	var mpad := Vector4(18, 6, 18, 8)
	t.set_stylebox("normal", "Menu", box(Color(0, 0, 0, 0), 0, 0, Color.TRANSPARENT, mpad))
	var mh := box(Color(1, 1, 1, 0.05), 0, 0, Color.TRANSPARENT, mpad); mh.border_width_left = 3; mh.border_color = AMBER
	t.set_stylebox("hover", "Menu", mh); t.set_stylebox("pressed", "Menu", mh); t.set_stylebox("hover_pressed", "Menu", mh)
	t.set_stylebox("focus", "Menu", StyleBoxEmpty.new())
	t.set_color("font_color", "Menu", TEXT); t.set_color("font_hover_color", "Menu", AMBER); t.set_color("font_pressed_color", "Menu", AMBER)
	t.set_color("font_hover_pressed_color", "Menu", AMBER)
	t.set_font("font", "Menu", font(FONT_COND, 1)); t.set_font_size("font_size", "Menu", 34)
	t.set_constant("align", "Menu", 0)
	# tiles of the spawn menu
	t.set_type_variation("Tile", "Button")
	var tp := Vector4(4, 4, 4, 4)
	t.set_stylebox("normal", "Tile", box(PANEL_LIGHT, R, 1, EDGE, tp))
	t.set_stylebox("hover", "Tile", box(Color("272b32"), R, 1, AMBER, tp))
	t.set_stylebox("pressed", "Tile", box(Color("3a3020"), R, 1, AMBER, tp))
	t.set_stylebox("focus", "Tile", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color"]: t.set_color(c, "Tile", TEXT)
	t.set_font_size("font_size", "Tile", 15)
	# tabs: flat text with an amber underline when selected
	t.set_type_variation("Chip", "Button")
	var cp := Vector4(14, 6, 14, 6)
	var cn := box(Color(0, 0, 0, 0), 0, 0, Color.TRANSPARENT, cp)
	var ch := box(Color(1, 1, 1, 0.05), 0, 0, Color.TRANSPARENT, cp)
	var cs := box(Color(1, 1, 1, 0.04), 0, 0, AMBER, cp); cs.border_width_bottom = 2
	t.set_stylebox("normal", "Chip", cn); t.set_stylebox("hover", "Chip", ch); t.set_stylebox("pressed", "Chip", cs)
	t.set_stylebox("hover_pressed", "Chip", cs); t.set_stylebox("focus", "Chip", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color"]: t.set_color(c, "Chip", MUTED)
	for c in ["font_pressed_color", "font_hover_pressed_color"]: t.set_color(c, "Chip", TEXT)
	t.set_font("font", "Chip", font(FONT_COND, 2)); t.set_font_size("font_size", "Chip", 19)
	for type in ["CheckButton", "CheckBox"]:
		t.set_icon("checked", type, _toggle_icon(true)); t.set_icon("unchecked", type, _toggle_icon(false))
		t.set_icon("checked_disabled", type, _toggle_icon(true)); t.set_icon("unchecked_disabled", type, _toggle_icon(false))
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]: t.set_stylebox(s, type, StyleBoxEmpty.new())
		t.set_constant("h_separation", type, 14)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]: t.set_color(c, type, TEXT)

static func _panels(t: Theme) -> void:
	t.set_stylebox("panel", "PanelContainer", box(Color(BG, 0.97), 4, 1, EDGE, Vector4(22, 18, 22, 20)))
	t.set_stylebox("panel", "Panel", box(Color(BG, 0.94), 4, 1, EDGE))
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", box(PANEL_LIGHT, 3, 1, EDGE, Vector4(14, 10, 14, 10)))
	t.set_type_variation("Dark", "PanelContainer")
	t.set_stylebox("panel", "Dark", box(Color(INK, 0.85), 3, 0, Color.TRANSPARENT, Vector4(14, 8, 14, 8)))
	t.set_type_variation("Hud", "PanelContainer")
	t.set_stylebox("panel", "Hud", box(Color(BG, 0.9), 3, 1, Color(1, 1, 1, 0.08), Vector4(12, 5, 12, 6)))
	t.set_type_variation("Plate", "PanelContainer")   # behind the big message: dark enough that any colour of text reads on a bright sky
	t.set_stylebox("panel", "Plate", box(Color(INK, 0.86), 6, 0, Color.TRANSPARENT, Vector4(28, 4, 28, 10)))
	t.set_type_variation("Row", "PanelContainer")
	t.set_stylebox("panel", "Row", box(Color(1, 1, 1, 0.04), 3, 0, Color.TRANSPARENT, Vector4(12, 5, 12, 5)))
	t.set_type_variation("RowMe", "PanelContainer")
	var me := box(Color(AMBER, 0.10), 3, 0, AMBER, Vector4(12, 5, 12, 5)); me.border_width_left = 3
	t.set_stylebox("panel", "RowMe", me)
	t.set_stylebox("panel", "TooltipPanel", box(INK, 3, 1, EDGE, Vector4(10, 5, 10, 6)))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 17)

static func _inputs(t: Theme) -> void:
	t.set_stylebox("normal", "LineEdit", box(INK, R, 1, EDGE, Vector4(12, 8, 12, 8)))
	t.set_stylebox("focus", "LineEdit", box(INK, R, 1, AMBER, Vector4(12, 8, 12, 8)))
	t.set_stylebox("read_only", "LineEdit", box(INK, R, 1, EDGE, Vector4(12, 8, 12, 8)))
	t.set_color("font_color", "LineEdit", TEXT); t.set_color("caret_color", "LineEdit", AMBER)
	t.set_color("font_placeholder_color", "LineEdit", Color(MUTED, 0.7)); t.set_color("selection_color", "LineEdit", Color(AMBER, 0.35))
	t.set_font_size("font_size", "LineEdit", 20)
	t.set_constant("caret_width", "LineEdit", 2)
	var groove := box(INK, 2, 1, EDGE, Vector4(0, 0, 0, 0)); groove.content_margin_top = 3; groove.content_margin_bottom = 3
	var fill := box(AMBER, 2, 0, Color.TRANSPARENT, Vector4(0, 0, 0, 0)); fill.content_margin_top = 3; fill.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", groove)
	t.set_stylebox("grabber_area", "HSlider", fill); t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", _knob(false)); t.set_icon("grabber_highlight", "HSlider", _knob(true)); t.set_icon("grabber_disabled", "HSlider", _knob(false))
	var sb := box(Color(1, 1, 1, 0.03), 2, 0, Color.TRANSPARENT, Vector4(3, 3, 3, 3))
	for type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", type, sb); t.set_stylebox("scroll_focus", type, sb)
		t.set_stylebox("grabber", type, box(EDGE, 2)); t.set_stylebox("grabber_highlight", type, box(MUTED, 2)); t.set_stylebox("grabber_pressed", type, box(AMBER, 2))
	t.set_stylebox("panel", "PopupMenu", box(INK, 3, 1, EDGE, Vector4(4, 4, 4, 4)))
	t.set_stylebox("hover", "PopupMenu", box(Color(AMBER, 0.2), 2, 0, Color.TRANSPARENT, Vector4(8, 4, 8, 4)))
	t.set_stylebox("separator", "PopupMenu", StyleBoxLine.new())
	t.set_color("font_color", "PopupMenu", TEXT); t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_constant("v_separation", "PopupMenu", 8)
	t.set_font_size("font_size", "PopupMenu", 19)
	t.set_icon("arrow", "OptionButton", _arrow())
	t.set_constant("arrow_margin", "OptionButton", 10)

static func _misc(t: Theme) -> void:
	t.set_stylebox("background", "ProgressBar", box(INK, 2, 1, EDGE, Vector4(0, 0, 0, 0)))
	t.set_stylebox("fill", "ProgressBar", box(AMBER, 2, 0, Color.TRANSPARENT, Vector4(0, 0, 0, 0)))
	t.set_color("font_color", "ProgressBar", TEXT)
	t.set_constant("separation", "VBoxContainer", 10)
	t.set_constant("separation", "HBoxContainer", 10)
	t.set_constant("h_separation", "GridContainer", 10); t.set_constant("v_separation", "GridContainer", 10)
	var line := StyleBoxLine.new(); line.color = EDGE; line.thickness = 1
	t.set_stylebox("separator", "HSeparator", line)
	t.set_constant("separation", "HSeparator", 14)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())

# --- generated icons ---------------------------------------------------------------
static func _toggle_icon(on: bool) -> Texture2D:
	var w := 44; var h := 22
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var track := AMBER if on else Color("2a2e35")
	for y in h: for x in w:
		var c := Color(0, 0, 0, 0)
		if _rr(x + 0.5, y + 0.5, 0, 0, w, h, 3.0): c = EDGE if not on else AMBER.darkened(0.2)
		if _rr(x + 0.5, y + 0.5, 1, 1, w - 1, h - 1, 2.5): c = track
		var kx := w - 16.0 if on else 3.0
		if _rr(x + 0.5, y + 0.5, kx, 3, kx + 13, h - 3, 2.0): c = INK if on else MUTED
		img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

static func _rr(x: float, y: float, x0: float, y0: float, x1: float, y1: float, r: float) -> bool:
	if x < x0 or x > x1 or y < y0 or y > y1: return false
	var cx := clampf(x, x0 + r, x1 - r); var cy := clampf(y, y0 + r, y1 - r)
	return Vector2(x - cx, y - cy).length() <= r

static func _knob(hot: bool) -> Texture2D:
	var img := Image.create(10, 22, false, Image.FORMAT_RGBA8)
	for y in 22: for x in 10:
		img.set_pixel(x, y, (Color("ffd08a") if hot else Color(TEXT)) if _rr(x + 0.5, y + 0.5, 0, 0, 10, 22, 2.0) else Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)

static func _arrow() -> Texture2D:
	var img := Image.create(16, 10, false, Image.FORMAT_RGBA8)
	for y in 10: for x in 16:
		var inside := absf(x + 0.5 - 8.0) < (10.0 - y) * 0.8 and y < 9
		img.set_pixel(x, y, Color(MUTED, 1.0 if inside else 0.0))
	return ImageTexture.create_from_image(img)
