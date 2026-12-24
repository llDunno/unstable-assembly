class_name ScriptUiWindow
extends Control
## Script UI, client side: the one window a script may open (a panel with buttons). It frees the mouse and has Close in the same corner every
## time; Esc closes it at once, without asking the server. It is not dimmed and not centred, so it cannot pass for one of the game's own dialogs,
## and it closes ("busy") when a real dialog, the pause menu or another panel takes the screen. UIRoot owns it (ui/ui_root.gd).
## `ui_modal` is set to 2 while it is open: every reader only asks yes or no, and a panel that writes `true` over it shows us that somebody else
## took the screen. Then this window closes without touching the flag.
signal closed(panel: ScriptUiPanel, reason: String)   ## reason: "player" or "busy"
const FLAG := 2
const WIDTH := 340.0

var panel: ScriptUiPanel
var blocked_fn := Callable()     ## returns true while something else owns the screen (set by the view)
var _ours := false               ## this window set ui_modal

func _init() -> void:
	name = "ScriptWindow"
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)

func is_open() -> bool: return panel != null

## Opens `p` (a panel of kind "window"). A window already open is replaced without a word: only the same chip gets here.
func open(p: ScriptUiPanel) -> void:
	if panel != null and panel != p: _release(false)
	panel = p
	if p.get_parent() != self:
		if p.get_parent() != null: p.get_parent().remove_child(p)
		add_child(p)
	p.custom_minimum_size.x = WIDTH
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 36)
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.visible = true
	p.guard(SuiMsg.STRAY_CLICK)
	Motion.open(p, false)
	Engine.set_meta("ui_modal", FLAG); _ours = true
	if not p.close_pressed.is_connected(_on_close): p.close_pressed.connect(_on_close)
	set_process(true)
	p.focus_first.call_deferred()

func _on_close(_p: ScriptUiPanel) -> void: close("player")

## Closes the window: it goes at once, then the answer is told to whoever listens (the view sends it to the server).
func close(reason: String) -> void:
	if panel == null: return
	var p := panel
	_release(true)
	closed.emit(p, reason)

## The panel was taken away by the server (hidden, dropped, the chip stopped): no answer goes back.
func release(p: ScriptUiPanel) -> void:
	if panel == p: _release(true)

func _release(clear_flag: bool) -> void:
	var p := panel
	panel = null
	set_process(false)
	if p != null:
		if p.close_pressed.is_connected(_on_close): p.close_pressed.disconnect(_on_close)
		if p.get_parent() == self: remove_child(p)
	if clear_flag and _ours:
		if _flag_is_ours(): Engine.set_meta("ui_modal", false)
	_ours = false

func _flag_is_ours() -> bool:
	var m: Variant = Engine.get_meta("ui_modal", false)
	return typeof(m) == TYPE_INT and int(m) == FLAG

func _process(_dt: float) -> void:
	if panel == null: return
	if not _flag_is_ours():            # another panel wrote over the flag: it owns the mouse now
		_ours = false
		close("busy"); return
	if blocked_fn.is_valid() and blocked_fn.call():
		close("busy"); return
	if panel.size.y > panel.get_combined_minimum_size().y + 1.0: panel.reset_size()   # a window that got shorter (a list lost rows) shrinks back
	panel.keep_focus()

## Esc is handled here and not in _input: UIRoot._input sees the same key first and stands aside while ui_modal is set, so one Esc closes this
## window and the next one opens the pause menu, never both.
func _unhandled_input(e: InputEvent) -> void:
	if panel == null: return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		close("player")
		get_viewport().set_input_as_handled()

func _exit_tree() -> void:     # the world can go (kick, disconnect, a new session) while this is open: never leave the game modal
	if _ours and _flag_is_ours(): Engine.set_meta("ui_modal", false)
	_ours = false
