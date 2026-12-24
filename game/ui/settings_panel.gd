class_name SettingsPanel
extends Control
## Settings: player, controls (sensitivity, FOV, key rebinding), audio, video. Everything is stored with
## Config.set_setting and applied immediately. Keys: name skin sensitivity fov invert_y vol_master vol_sfx vol_music
## music_on shadows ssao fullscreen vsync max_fps ui_scale flash_level shake_level (reduce_shake before) view_bob reduced_motion palette captions bind_<action>.
signal back
signal check_again   ## the Video page asked for the graphics check again (ui_root runs it and answers with show_graphics)
const BINDS := [["forward", "Move forward"], ["back", "Move back"], ["left", "Move left"], ["right", "Move right"],
	["jump", "Jump"], ["sprint", "Sprint"], ["crouch", "Crouch"], ["use", "Use / enter vehicle"], ["reload", "Reload / rotate"],
	["spawn_menu", "Spawn menu"], ["undo", "Undo"], ["noclip", "Noclip (Sandbox)"], ["camera", "Camera view"],
	["thrust", "Thrusters"], ["chat", "Chat"], ["scoreboard", "Scoreboard"], ["net_overlay", "Net / perf overlay"], ["vote", "Vote"],
	["drop", "Drop item"], ["inventory", "Inventory"], ["clip", "Save a clip"], ["wardrobe", "Wardrobe"], ["outfit_info", "Look at a player's outfit"], ["store", "Item store"]] + ExtraInput.BINDS
const DEFAULT_FOV := 80.0   ## what LocalController and WeaponHandler use when the setting is unset
const FPS_VALUES := [30, 60, 120, 144, 240, 0]

var capturing := false           ## true while waiting for a key, so the root ignores keys
var _action := ""
var _buttons := {}
var _bind_note: Label            ## says why a key was refused
var _pages := {}
var _chips := {}
var _gfx_line: Label
var _quality_opt: OptionButton
var _check_btn: Button

func _init() -> void:
	UIKit.full_rect(self)
	visible = false
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(900, 560)   # fits the 600 logical pixels left at an interface size of 150%
	UIKit.centered(self, p)
	var v := UIKit.vbox(12)
	p.add_child(v)
	var head := UIKit.hbox(12)
	head.add_child(UIKit.heading("Settings"))
	head.add_child(UIKit.spacer())
	head.add_child(UIKit.button("Back", "Primary", func(): back.emit()))
	v.add_child(head)
	var tabs := UIKit.hbox(8)
	v.add_child(tabs)
	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(holder)
	var builders := {"player": _build_player, "controls": _build_controls, "audio": _build_audio, "video": _build_video, "comfort": ComfortPage.build, "ai": _build_ai}
	for t in [["player", "Player"], ["controls", "Controls"], ["audio", "Audio"], ["video", "Video"], ["comfort", "Comfort"], ["ai", "AI access"]]:
		var b := UIKit.button(t[1], "Chip", _page.bind(t[0]))
		b.toggle_mode = true
		_chips[t[0]] = b
		tabs.add_child(b)
		var sc := ScrollContainer.new()
		UIKit.full_rect(sc)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		holder.add_child(sc)
		var page := UIKit.vbox(14)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var m := UIKit.pad(page, 6)
		m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(m)
		_pages[t[0]] = sc
		builders[t[0]].call(page)
	_bind_note = UIKit.label("", 18, BYTheme.AMBER)   # at the foot of the panel, outside the scrolled page: a refused key is told where the player looks, not 1000 px down the list
	_bind_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _bind_note.custom_minimum_size.y = 26   # its line is kept free on the Controls page, so the list does not jump when a key is refused
	v.add_child(_bind_note)
	_page("player")
	visibility_changed.connect(func(): if visible: refresh_graphics())

func _page(id: String) -> void:
	for k in _pages: _pages[k].visible = k == id; _chips[k].set_pressed_no_signal(k == id)
	if _bind_note != null: _bind_note.text = ""; _bind_note.visible = id == "controls"

func _put(key: String, value: Variant) -> void:
	Config.set_setting(key, value)
	apply_video()

func _toggle(page: Control, text: String, key: String, default: bool) -> void:
	var t := UIKit.toggle(text, bool(Config.setting(key, default)))
	t.toggled.connect(func(on: bool): _put(key, on))
	page.add_child(t)

func _slider(page: Control, text: String, key: String, lo: float, hi: float, step: float, default: float, fmt := "%.0f") -> void:
	page.add_child(UIKit.slider_row(text, lo, hi, step, float(Config.setting(key, default)), func(x: float): _put(key, x), fmt))

func _build_player(page: VBoxContainer) -> void:
	var row := UIKit.hbox(30)
	var left := UIKit.vbox(10)
	left.add_child(UIKit.label("Name", 22, BYTheme.MUTED))
	var name_edit := UIKit.line_edit("Your name", str(Config.setting("name", Game.player_name())), 16)
	name_edit.custom_minimum_size.x = 320
	name_edit.text_changed.connect(func(x: String): _put("name", x))
	left.add_child(name_edit)
	left.add_child(UIKit.muted("Your name and character are shown to everyone in the game.", 18))
	row.add_child(left)
	row.add_child(SkinPicker.new())
	page.add_child(row)

func _build_controls(page: VBoxContainer) -> void:
	_slider(page, "Mouse sensitivity", "sensitivity", 0.05, 1.0, 0.01, 0.25, "%.2f")
	_slider(page, "Field of view", "fov", 60, 110, 1, DEFAULT_FOV)
	_toggle(page, "Invert Y axis", "invert_y", false)
	page.add_child(UIKit.caps("Hold or toggle"))
	for t: Array in ExtraInput.TOGGLES: _toggle(page, t[1], t[0], false)
	var bp := UIKit.hbox(14)
	var bl := UIKit.label("Block preview", 20); bl.custom_minimum_size.x = 210
	bp.add_child(bl)
	var bo := UIKit.option(["Ghost and outline", "Outline only", "Off"], clampi(int(Config.setting("block_preview", 0)), 0, 2))
	bo.custom_minimum_size.x = 240
	bo.item_selected.connect(func(i: int): _put("block_preview", i))
	bp.add_child(bo)
	page.add_child(bp)
	page.add_child(UIKit.caps("Key bindings (click, then press a key)"))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 24)
	page.add_child(g)
	for b in BINDS:
		var h := UIKit.hbox(10)
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var l := UIKit.label(b[1], 20)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true; l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; l.custom_minimum_size.x = 110   # a long name is cut, it does not widen the page past the panel
		l.tooltip_text = b[1]
		var btn := UIKit.button(_key_name(b[0]), "")
		btn.custom_minimum_size = Vector2(150, 42)
		btn.add_theme_font_size_override("font_size", 19)
		btn.pressed.connect(_begin_capture.bind(b[0]))
		_buttons[b[0]] = btn
		h.add_child(l); h.add_child(btn)
		g.add_child(h)
	page.add_child(UIKit.button("Reset all keys", "Danger", _reset_keys))

func _build_ai(page: VBoxContainer) -> void: AiUi.build_page(page)   # L4

func _build_audio(page: VBoxContainer) -> void:
	for pair in [["Master volume", "vol_master", 1.0], ["Effects volume", "vol_sfx", 1.0], ["Music volume", "vol_music", 0.4]]:
		page.add_child(UIKit.slider_row(pair[0], 0, 100, 1, float(Config.setting(pair[1], pair[2])) * 100.0, func(x: float): _put(pair[1], x / 100.0), "%.0f%%"))
	_toggle(page, "Play background music", "music_on", false)

func _build_video(page: VBoxContainer) -> void:
	_toggle(page, "Fullscreen", "fullscreen", false)
	_toggle(page, "VSync", "vsync", true)
	var row := UIKit.hbox(14)
	var l := UIKit.label("Max FPS", 20); l.custom_minimum_size.x = 210
	row.add_child(l)
	var o := UIKit.option(FPS_VALUES.map(func(f): return "Unlimited" if f == 0 else str(f)), maxi(0, FPS_VALUES.find(int(Config.setting("max_fps", 0)))))
	o.custom_minimum_size.x = 240
	o.item_selected.connect(func(i: int): _put("max_fps", FPS_VALUES[i]))
	row.add_child(o)
	page.add_child(row)
	var q := UIKit.hbox(14)
	var ql := UIKit.label("Graphics quality", 20); ql.custom_minimum_size.x = 210
	q.add_child(ql)
	_quality_opt = UIKit.option(["Low", "Medium", "High"], clampi(int(Config.setting("quality", 2)), 0, 2))
	_quality_opt.custom_minimum_size.x = 240
	_quality_opt.item_selected.connect(func(i: int): _put("quality", i); GfxCheck.chosen_by_player(); _gfx_line.text = _graphics_line())
	q.add_child(_quality_opt)
	_check_btn = UIKit.button("Check again", "", func(): _gfx_line.text = "Checking for a few seconds..."; _check_btn.disabled = true; check_again.emit())
	_check_btn.tooltip_text = "Measures how fast this computer draws right now and picks Low, Medium or High."
	q.add_child(_check_btn)
	page.add_child(q)
	_gfx_line = UIKit.muted(_graphics_line(), 18)
	page.add_child(_gfx_line)
	_toggle(page, "Shadows", "shadows", true)
	_toggle(page, "Ambient occlusion (SSAO)", "ssao", true)
	page.add_child(UIKit.muted("Shadows and SSAO change right away in a running game.", 18))
	_toggle(page, "Yard crew (staff figures that stand about the Yard)", "yard_crew", true)

# --- key binding ---------------------------------------------------------------------
func _key_name(action: String) -> String:
	return KeyNames.key(int(Config.setting("bind_" + action, ExtraInput.default_key(action))))

func _begin_capture(action: String) -> void:
	if capturing: _buttons[_action].text = _key_name(_action)
	capturing = true; _action = action
	_buttons[action].text = "Press a key..."

func _input(event: InputEvent) -> void:
	if not capturing or not event is InputEventKey or not event.pressed or event.echo: return
	get_viewport().set_input_as_handled()
	var k := (event as InputEventKey).physical_keycode
	_bind_note.text = ""
	var fixed := InputSetup.fixed_use(int(k))
	if fixed != "":   # taken by something that is not in this list: refuse it, the old key stays
		_bind_note.text = "%s is used for %s and cannot be given to another action. Pick another key." % [KeyNames.key(int(k)), fixed]
		_buttons[_action].text = _key_name(_action)
		capturing = false
		return
	if k != KEY_ESCAPE:
		var old := int(Config.setting("bind_" + _action, ExtraInput.default_key(_action)))   # the defaults of the extra binds are not in InputSetup.KEYS
		for b in BINDS:   # a key that is already used swaps places, so no two actions share it
			var other: String = b[0]
			if other != _action and int(Config.setting("bind_" + other, ExtraInput.default_key(other))) == int(k):
				Config.set_setting("bind_" + other, old); InputSetup.bind_key(other, old)
				_buttons[other].text = _key_name(other)
		Config.set_setting("bind_" + _action, int(k))
		InputSetup.bind_key(_action, int(k))
	_buttons[_action].text = _key_name(_action)
	capturing = false

func _reset_keys() -> void:
	for a in InputSetup.KEYS:
		if a == "menu": continue
		Config.set_setting("bind_" + a, InputSetup.KEYS[a]); InputSetup.bind_key(a, InputSetup.KEYS[a])
	for a: String in ExtraInput.KEYS:
		Config.set_setting("bind_" + a, ExtraInput.KEYS[a]); InputSetup.bind_key(a, ExtraInput.KEYS[a])
	for a in _buttons: _buttons[a].text = _key_name(a)

## Applies window and render settings. Also called once at start-up by the root.
static func apply_video() -> void:
	Comfort.apply_display()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if bool(Config.setting("fullscreen", false)) else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(Config.setting("vsync", true)) and not Config.args.has("no-vsync") else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(Config.setting("max_fps", 0))
	if Game.world == null: return
	for l in Game.world.find_children("*", "DirectionalLight3D", true, false):
		if l.name != "Moon": (l as DirectionalLight3D).shadow_enabled = Quality.shadows()   # the moon of the night sky has no shadows on purpose (YDayNight)
	for e in Game.world.find_children("*", "WorldEnvironment", true, false): (e as WorldEnvironment).environment.ssao_enabled = Quality.ssao()

## The quiet line under the quality choice: who picked the level.
func _graphics_line() -> String:
	if Quality.compat: return "This computer runs the compatibility graphics mode: the lightest settings are always on."
	if Quality.safe: return "Safe graphics are on for this run (lightest settings). Check again brings the normal ones back."
	if GfxCheck.is_auto(): return "%s was picked for this computer. Pick another level yourself, or check again." % GfxCheck.level_name(Quality.level())
	if not Config.settings.has_section_key("user", Quality.KEY): return "%s is the level every new install starts with. Check again lets the game pick one for this computer." % GfxCheck.level_name(Quality.level())
	return "You picked this level. Check again lets the game pick one for this computer."

## The answer of Check again (from ui_root).
func show_graphics(_level: int, _text: String) -> void:
	_check_btn.disabled = false
	refresh_graphics()

## The level and the line under it as they are now: the panel is built before the first-run check has picked a level, and
## the check or Safe graphics can change both while the panel is closed. A running Check again says so until it answers.
func refresh_graphics() -> void:
	if _check_btn.disabled: return
	_quality_opt.select(clampi(Quality.level(), 0, 2))
	_gfx_line.text = _graphics_line()
