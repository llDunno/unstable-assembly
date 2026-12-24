class_name EmoteWheel
extends Control
## Client: the emote wheel, the only way to choose an emote (humans/emotes.gd has the list). The key (default period) opens a grid of buttons
## around the middle of the screen, one for every emote of `Emotes.LIST` plus "Stop"; the mouse is free while it is open; a click, the keys 1 to 9
## (the first nine emotes) or the same key again chooses (or closes), Escape closes. Buttons are plain panels, so a touch screen can tap them.
## The choice goes to `LocalController.set_emote`, which puts the id in the state flags.
signal closed
const COLS := 4
var world: World
var buttons := {}                  ## emote id (0 = stop) -> Button
var _closed_frame := -1

func _init() -> void:
	UIKit.full_rect(self)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.35); UIKit.full_rect(dim); dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var centre := Control.new(); centre.set_anchors_and_offsets_preset(Control.PRESET_CENTER); centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	centre.add_child(_label("Emote", Vector2(-50, -190)))
	var n := Emotes.COUNT + 1
	for k in n:
		var id := k   # "Stop" (0) first, then the emotes in rows of four
		var text := "Stop" if id == 0 else ("%d  %s" % [id, Emotes.name_of(id)] if id <= 9 else Emotes.name_of(id))
		var b := UIKit.button(text, "", _choose.bind(id))
		b.custom_minimum_size = Vector2(190, 46)
		b.add_theme_font_size_override("font_size", 20)
		b.position = Vector2((float(k % COLS) - (COLS - 1) * 0.5) * (b.custom_minimum_size.x + 12.0), (float(k / COLS) - (ceil(float(n) / COLS) - 1.0) * 0.5) * (b.custom_minimum_size.y + 12.0)) - b.custom_minimum_size * 0.5
		b.size = b.custom_minimum_size
		centre.add_child(b)
		buttons[id] = b

func _label(text: String, at: Vector2) -> Label:
	var l := UIKit.label(text, 30, BYTheme.TEXT, "Outlined")
	l.position = at; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func open() -> void:
	if visible: return
	visible = true
	Engine.set_meta("ui_modal", true)   # frees the mouse (UIRoot)

func close() -> void:
	if not visible: return
	visible = false
	_closed_frame = Engine.get_process_frames()
	Engine.set_meta("ui_modal", false)
	closed.emit()

## False in the frame the wheel was closed by the key that opens it, so the same press does not open it again.
func can_open() -> bool: return Engine.get_process_frames() - _closed_frame > 2

func choose(id: int) -> void: _choose(id)

func _choose(id: int) -> void:
	var l := world.players.local if world != null and world.players != null else null
	if l != null: l.set_emote(id)
	close()

func _exit_tree() -> void:
	if visible: Engine.set_meta("ui_modal", false)

func _input(e: InputEvent) -> void:
	if not visible or not e is InputEventKey or not e.pressed or e.echo: return
	if e.is_action_pressed("menu") or e.is_action_pressed("emote"): close(); get_viewport().set_input_as_handled(); return
	for i in 9:
		if e.is_action_pressed("slot_%d" % (i + 1)): _choose(i + 1); get_viewport().set_input_as_handled(); return
