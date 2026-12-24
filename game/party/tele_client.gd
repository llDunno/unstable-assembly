class_name TeleClient
extends Node
## Team V5, interface by m2. Build Telephone, client: the step card under the banner with your task (a panel in the card slot of ui/screen.gd), the box where you
## write the name (or the ready-made names to tap), and the captions of the reveal, which use the same card. The key `tele_done` (rebindable) means "I am finished" while building and "next" in the reveal; the banner's button does the same.
## The name box is a modal (it frees the mouse) at the bottom of the screen, so the build in front of you stays in view.
var mode: TelephoneMode
var _card: Control
var _c_head: Label
var _c_main: Label
var _c_sub: Label
var _c_btn: Button
var _sig := ""
var _layer: CanvasLayer
var _bar: PanelContainer
var _edit: LineEdit
var _choices: GridContainer
var _hint: Label
var _title: Label
var _open := false
var _stage_key := ""   ## stage and step last seen: a change puts the view and the block in hand right

static func attach(m: TelephoneMode) -> void:
	var c := TeleClient.new(); c.mode = m; c.name = "TeleClient"
	m.world.add_child(c)

func _ready() -> void:
	Net.on_client(PartyMsg.BT_NOTE, _on_note)
	if PUtil.no_visuals(): return
	var v := ModeUi.box(self, "card", 4)
	_card = ModeUi.panel_of(v); _card.visible = false
	_c_head = ModeUi.label(v, "", 22, BYTheme.AMBER, "Caps"); _c_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_c_main = ModeUi.label(v, "", 40, BYTheme.TEXT, "Display"); _c_main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_c_sub = ModeUi.label(v, "", 20, BYTheme.MUTED); _c_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_c_btn = UIKit.button("", "Primary", func() -> void: mode.client_done())
	_c_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; v.add_child(_c_btn)
	_build_bar()

func _build_bar() -> void:
	_layer = CanvasLayer.new(); _layer.layer = 11; _layer.visible = false; add_child(_layer)
	var root := Control.new(); root.theme = BYTheme.build(); UIKit.full_rect(root); root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)
	_bar = UIKit.panel()
	_bar.custom_minimum_size = Vector2(720, 0)
	root.add_child(_bar)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 110)
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH; _bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v := UIKit.vbox(10)
	_bar.add_child(v)
	_title = UIKit.heading("What is this?")
	v.add_child(_title)
	_hint = UIKit.muted("Name what you see in a few words. The next player builds it from your words alone.", 18)
	v.add_child(_hint)
	var row := UIKit.hbox(10)
	_edit = UIKit.line_edit("a few words", "", TelephoneMode.MAX_NAME)
	_edit.custom_minimum_size = Vector2(520, 44)
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.text_submitted.connect(func(_t: String): _send_typed())
	row.add_child(_edit)
	row.add_child(UIKit.button("Send", "Primary", _send_typed))
	v.add_child(row)
	_choices = GridContainer.new(); _choices.columns = 3
	_choices.add_theme_constant_override("h_separation", 8); _choices.add_theme_constant_override("v_separation", 8)
	v.add_child(_choices)

func _on_note(d: Array) -> void:
	if mode.world == null or d[0] != mode.world.session: return
	mode.note = {"step": int(d[1]), "kind": str(d[2]), "text": str(d[3]), "choices": d[4], "done": bool(d[5])}
	if _layer == null: return
	var want := str(d[2]) == "name" and not bool(d[5])
	if want: _open_bar(d[4])
	else: _close_bar()

func _open_bar(choices: Array) -> void:
	_layer.visible = true; _open = true
	Engine.set_meta("ui_modal", true)
	var typing := choices.is_empty()
	_edit.get_parent().visible = typing
	_choices.visible = not typing
	_hint.text = "Name what you see in a few words. The next player builds it from your words alone." if typing else "Typing is off on this server: pick the name that fits best."
	for c in _choices.get_children(): c.queue_free()
	for i in choices.size():
		var b := UIKit.button(str(choices[i]), "", func(): mode.client_submit("", i))
		b.custom_minimum_size = Vector2(228, 44)
		_choices.add_child(b)
	_edit.text = ""
	if typing: _edit.grab_focus()

func _close_bar() -> void:
	if not _open: return
	_open = false; _layer.visible = false
	Engine.set_meta("ui_modal", false)

func _send_typed() -> void:
	if _edit.text.strip_edges().length() < 2: return
	mode.client_submit(_edit.text, -1)

func _exit_tree() -> void:
	if _open: Engine.set_meta("ui_modal", false)

func _input(e: InputEvent) -> void:
	if _open and e.is_action_pressed("menu"):   # Esc puts the box away; the key of this mode (or the banner) brings it back
		_close_bar(); get_viewport().set_input_as_handled()

func _unhandled_input(e: InputEvent) -> void:
	if not e.is_action_pressed("tele_done") or (Engine.has_meta("ui_modal") and bool(Engine.get_meta("ui_modal"))): return
	if str(mode.note.get("kind", "")) == "name" and not bool(mode.note.get("done", false)) and str(mode.cs.get("stage", "")) == "name": _open_bar(mode.note.get("choices", []))
	else: mode.client_done()

## The server moves a player to the next place (their plot, the plot to name, the audience) and turns them, but not their head: after a build
## they looked down at their plot and would see the floor of the stage. The look is level with what there is to see, and a builder has a block in
## hand (the first slot), not the physgun that was in hand at the end of the last step.
func _arrive() -> void:
	var l: LocalController = mode.world.players.local if mode.world != null and mode.world.players != null else null
	if l == null: return
	var stage := str(mode.cs.get("stage", ""))
	l.pitch = deg_to_rad(-14.0 if stage == "build" else 4.0)
	if stage == "build": Game.select(0)

func _process(_dt: float) -> void:
	if _card == null: return
	var phase := int(Game.mode_state.get("phase", 0))
	var key := "%s%d" % [str(mode.cs.get("stage", "")), int(mode.cs.get("step", -1))]
	if phase == GameMode.Phase.PLAY and key != _stage_key and not mode.cs.is_empty(): _stage_key = key; _arrive()
	elif phase != GameMode.Phase.PLAY: _stage_key = ""
	var on := Game.me() != null and not mode.cs.is_empty() and phase == GameMode.Phase.PLAY
	_card.visible = on
	if on: ModeUi.card_clear("rule"); _refresh()   # the step card is the one card under the banner; the rule card (joined late) would stack on it
	if _open and (phase != GameMode.Phase.PLAY or str(mode.cs.get("stage", "")) != "name"): _close_bar()

func _key() -> String: return KeyNames.action("tele_done")

## The card: what to do now in big type, who has finished, and the key. In the reveal it carries the caption of the item being shown.
func _refresh() -> void:
	var s := mode.cs
	var stage := str(s.get("stage", ""))
	var head := ""
	var main := ""
	var sub := ""
	var btn := ""
	if stage == "reveal":
		var r: Dictionary = s.get("reveal", {})
		if r.is_empty(): _card.visible = false; return
		var by := str(r.by)
		var muted: bool = Game.services != null and Game.services.social.is_muted(str(r.alias))
		if by != "" and muted: by = "a muted player"
		match str(r.kind):
			"prompt": head = "Chain %d of %d: the prompt was" % [int(r.chain) + 1, int(r.chains)]; main = "\"%s\"" % r.text
			"build": head = "Chain %d of %d: built by %s" % [int(r.chain) + 1, int(r.chains), by]; main = "What did it look like?"
			_:
				head = "Chain %d of %d: %s named it" % [int(r.chain) + 1, int(r.chains), by]
				main = "(muted)" if muted else "\"%s\"" % r.text
		sub = "%d of %d    next: %d of %d agree" % [int(r.i) + 1, int(r.n), int(r.skip), int(r.need)]
		btn = "%s   Next" % _key()
	else:
		var note: Dictionary = mode.note
		var done := bool(note.get("done", false))
		head = "Step %d of %d: %s" % [int(s.get("step", 0)) + 1, int(s.steps), "build" if stage == "build" else "name what you see"]
		if stage == "build": main = "\"%s\"" % note.get("text", "")
		elif done: main = "Sent. Waiting for the others"
		elif _open: main = "Write the name below"
		else: main = "Press %s to write the name" % _key()
		sub = "%d of %d finished" % [int(s.done), int(s.players)]
		if stage == "build" and not done: btn = "%s   I am done" % _key()
	var sig := head + "|" + main + "|" + sub + "|" + btn
	if sig == _sig: return
	_sig = sig
	_c_head.text = head; _c_main.text = main; _c_sub.text = sub
	_c_btn.text = btn; _c_btn.visible = btn != ""
	var scr := GameScreen.current
	if scr != null: scr.fit(_c_main, 40.0)
