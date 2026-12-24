class_name AiUi
extends CanvasLayer
## Everything the player sees of AI access: the confirmation prompt (a click no text can supply), the AI badge, the
## marks above AI players' heads, and the settings page and pause-menu button built by static functions. Usable by tap:
## every control is a plain button.
var a: AiAccess
var _root := Control.new()
var _dim := ColorRect.new()
var _title: Label
var _text: Label
var _badge: PanelContainer
var _badge_text: Label
var _aim_tag: Label
var _answer := -1
var _guard := 0.0
var _asking := false
var _flash := 0.0
var _mark_t := 0.0

func setup(access: AiAccess) -> void:
	a = access
	layer = 30
	var theme_root := Control.new()
	theme_root.theme = BYTheme.build()
	UIKit.full_rect(theme_root)
	theme_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(theme_root)
	UIKit.full_rect(_root)
	_root.visible = false
	theme_root.add_child(_root)
	_dim.color = Color(0, 0, 0, 0.6)
	UIKit.full_rect(_dim)
	_root.add_child(_dim)
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(620, 0)
	UIKit.centered(_root, p)
	var v := UIKit.vbox(14)
	p.add_child(v)
	v.add_child(UIKit.caps("AI access asks"))
	_title = UIKit.label("", 34, BYTheme.TEXT)
	_text = UIKit.label("", 22)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_title); v.add_child(_text)
	var row := UIKit.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var no := UIKit.button("Deny", "Danger", func(): if _guard <= 0.0: _answer = 0)
	var yes := UIKit.button("Allow", "Success", func(): if _guard <= 0.0: _answer = 1)
	for b in [no, yes]: b.custom_minimum_size = Vector2(190, 56)
	row.add_theme_constant_override("separation", 120)   # the crosshair sits between them
	row.add_child(no); row.add_child(yes)
	v.add_child(row)
	_badge = UIKit.panel("Hud")
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_text = UIKit.label("AI", 18, Color(0.5, 0.9, 1.0))
	_badge.add_child(_badge_text)
	_badge.visible = false
	theme_root.add_child(_badge)
	_aim_tag = UIKit.label("Made or changed by AI", 18, Color(0.5, 0.9, 1.0), "Outlined")
	_aim_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aim_tag.visible = false
	theme_root.add_child(_aim_tag)
	a.tool_called.connect(func(tool: String, ok: bool) -> void: _flash = 2.5; _badge_text.text = "AI  %s%s" % [tool, "" if ok else " (refused)"])

## Asks the player; false on Deny or timeout.
func ask(title: String, text: String, timeout: float) -> bool:
	while _asking: await get_tree().process_frame   # one question at a time
	_asking = true
	_answer = -1
	_title.text = title; _text.text = text
	_root.visible = true
	Engine.set_meta("ui_modal", true)
	var t := 0.0
	_guard = 0.4   # clicks meant for the game a moment ago must not answer it
	while _answer < 0 and t < timeout and a.in_game():
		await get_tree().process_frame
		t += get_process_delta_time()
	_root.visible = false
	Engine.set_meta("ui_modal", false)
	_asking = false
	return _answer == 1

## Tests and screenshots: answer the prompt as a click would.
func press(yes: bool) -> void: _answer = 1 if yes else 0

func prompt_visible() -> bool: return _root.visible

func _process(dt: float) -> void:
	_guard = maxf(0.0, _guard - dt)
	var active := a.is_on() and a.in_game()
	_badge.visible = active
	_badge.position = Vector2(get_viewport().get_visible_rect().size.x - _badge.size.x - 14.0, 12.0)
	if active:
		_flash = maxf(0.0, _flash - dt)
		if _flash <= 0.0: _badge_text.text = "AI access on" if a.listening() else "AI access on (not listening)"
	_mark_t -= dt
	if _mark_t <= 0.0: _mark_t = 0.4; _update_marks()
	_update_aim_tag()

## The object info line: aiming at something an AI call made or changed says so under the crosshair.
func _update_aim_tag() -> void:
	var w := Game.world
	var on := false
	if active_ui() and w != null and w.players != null and w.players.local != null and not a.ai_objects.is_empty():
		var hit: Dictionary = w.players.local_aim().get("hit", {})
		on = hit.get("kind", "") == "prop" and a.ai_objects.has(int(hit.get("ref", 0))) and float(hit.get("dist", 99.0)) < 30.0
	_aim_tag.visible = on
	if on:
		var size := get_viewport().get_visible_rect().size
		_aim_tag.position = Vector2(size.x * 0.5 - _aim_tag.size.x * 0.5, size.y * 0.5 + 34.0)

func active_ui() -> bool: return a.in_game() and not _root.visible

## A small "AI" label above the head of every other player who has AI access on.
func _update_marks() -> void:
	var w := Game.world
	if w == null or w.players == null: return
	for peer in Game.players:
		if peer == Net.my_id(): continue
		var n := w.players.node_of(peer)
		if n == null: continue
		var tag: Label3D = n.get_node_or_null("AiMark")
		if a.is_marked(peer) and tag == null:
			tag = Label3D.new(); tag.name = "AiMark"; tag.text = "AI"; tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.pixel_size = 0.006; tag.font_size = 48; tag.outline_size = 12; tag.modulate = Color(0.5, 0.9, 1.0)
			tag.position = Vector3(0, 2.55, 0); tag.no_depth_test = false
			n.add_child(tag)
		elif tag != null and not a.is_marked(peer): tag.queue_free()

# --- settings page (called by SettingsPanel) -----------------------------------------------------------------------------
static func build_page(page: VBoxContainer) -> void:
	var a := AiAccess.instance
	if a == null: page.add_child(UIKit.muted("AI access is not available here.", 20)); return
	page.add_child(UIKit.muted("An AI assistant that you choose can help you build, wire and write chip code, acting as you and never with more rights than you have. The game contains no AI and sends nothing anywhere: your assistant connects to this game on this computer only, with a secret token. Everything it does is logged, marked for other players, and can be undone.", 18))
	var on := UIKit.toggle("AI access", a.is_on())
	var area_toggles := {}
	on.toggled.connect(func(x: bool) -> void: a.set_on(x))
	page.add_child(on)
	var status := UIKit.muted("", 18)
	page.add_child(status)
	page.add_child(UIKit.caps("What it may do"))
	var tips := {"chips": "Chips: read and write chip code", "build": "Build and wire: blocks, props, welds, wires, gadgets", "gm": "Game Master actions (asks every time)", "modeler": "Modeler: edit models"}
	for k in AiNet.AREAS:
		var t := UIKit.toggle(tips[k], a.area(k))
		t.toggled.connect(func(x: bool) -> void: a.set_area(k, x))
		area_toggles[k] = t
		page.add_child(t)
	page.add_child(UIKit.muted("Looking at the world, your selection and a picture of your view is always included while AI access is on.", 16))
	var names := UIKit.toggle("Share other players' names with the assistant (otherwise they are Player 2, Player 3...)", a.share_names())
	names.toggled.connect(func(x: bool) -> void: a.set_share_names(x))
	page.add_child(names)
	page.add_child(UIKit.caps("Connection"))
	var row := UIKit.hbox(10)
	row.add_child(UIKit.label("Port", 20))
	var port := UIKit.line_edit("24580", str(a.port()), 5)
	port.custom_minimum_size.x = 120
	port.text_submitted.connect(func(s: String) -> void: if s.is_valid_int(): a.set_port(int(s)))
	port.focus_exited.connect(func() -> void: if port.text.is_valid_int(): a.set_port(int(port.text)))
	row.add_child(port)
	page.add_child(row)
	var tok := UIKit.line_edit("", "", 80)
	tok.editable = false
	tok.placeholder_text = "The token is shown once when you make it"
	var trow := UIKit.hbox(10)
	trow.add_child(tok); tok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trow.add_child(UIKit.button("Make a new token", "Primary", func() -> void: tok.text = a.regenerate_token()))
	trow.add_child(UIKit.button("Copy", "", func() -> void: if tok.text != "": DisplayServer.clipboard_set(tok.text)))
	page.add_child(trow)
	page.add_child(UIKit.muted("Making a new token disconnects the old one. Setup guide for assistants that speak MCP: docs/MCP_SETUP.md.", 16))
	var server_row := UIKit.hbox(10)
	var host_box := UIKit.vbox(6)
	host_box.add_child(UIKit.caps("This server (you are the host)"))
	var modes := ["off", "trusted", "all"]
	var opt := UIKit.option(["Nobody may use AI access", "Trusted players only", "Everybody"], maxi(0, modes.find(str(a.policy.mode))))
	opt.item_selected.connect(func(i: int) -> void:
		Config.set_setting("ai_server_mode", modes[i])
		Game.services.say("/ai %s" % modes[i]))
	server_row.add_child(opt)
	host_box.add_child(server_row)
	page.add_child(host_box)
	var undo := UIKit.button("Undo everything the AI did in this game", "Warn", func() -> void: a.request_undo(0); a.changes.clear())
	page.add_child(undo)
	var clear_notes := UIKit.button("Remove the AI's notes from the screen", "", func() -> void: if a.notes != null: a.notes.clear())
	page.add_child(clear_notes)
	var log_label := UIKit.muted("", 16)
	page.add_child(log_label)
	var refresh := func() -> void:
		if on.button_pressed != a.is_on(): on.set_pressed_no_signal(a.is_on())
		for k in area_toggles: if area_toggles[k].button_pressed != a.area(k): area_toggles[k].set_pressed_no_signal(a.area(k))
		if names.button_pressed != a.share_names(): names.set_pressed_no_signal(a.share_names())
		var me := Game.me()
		host_box.visible = me != null and me.admin
		undo.visible = a.in_game()
		clear_notes.visible = a.in_game() and a.notes != null and not a.notes.notes.is_empty()
		var s := "Off."
		if a.is_on():
			if a.listening(): s = "Listening on 127.0.0.1:%d. " % a.http.port
			elif a.last_error != "": s = a.last_error
			elif not a.in_game(): s = "Will start listening when you are in a game. "
			elif not a.has_token(): s = "Make a token first. "
			if a.in_game() and not a.policy.allowed: s += "The server says no: " + str(a.policy.reason)
		status.text = s
		log_label.text = "Last calls: " + ", ".join(a.audit.last.slice(-4).map(func(l: Dictionary) -> String: return "%s%s" % [l.tool, "" if l.ok else " (refused)"])) if not a.audit.last.is_empty() else "No calls yet this session. Log files: user://ai_log/"
	a.changed.connect(refresh)
	refresh.call()

static func pause_button() -> Button:
	var b := UIKit.button("Undo AI changes", "Warn", func() -> void:
		var a := AiAccess.instance
		if a != null: a.request_undo(0); a.changes.clear())
	var a := AiAccess.instance
	b.visible = a != null and a.is_on()
	if a != null: a.changed.connect(func() -> void: if is_instance_valid(b): b.visible = a.is_on())
	return b
