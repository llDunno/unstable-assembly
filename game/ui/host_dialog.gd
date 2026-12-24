class_name HostDialog
extends Control
## Host screen: map, mode, players, password, port, UPnP.
signal start(map: String, mode: String, max_players: int, password: String, port: int, upnp: bool, persist: bool)
signal back

var _map: OptionButton
var _mode: OptionButton
var _desc: Label
var _max := 8
var _pass: LineEdit
var _port: LineEdit
var _upnp: CheckButton
var _persist: CheckButton
var _chat: CheckButton
var _relay: CheckButton
var _reach: Label
var _scroll: ScrollContainer
var _form: VBoxContainer       ## everything above the buttons: it scrolls when the screen is too small for it
var _opts_box := UIKit.vbox(6)    ## the mode's own options (modes/mode_options.gd)
var _opt_values := {}
var _msg: Label
var _size: OptionButton
var _size_note: Label
var _maps: Array = []
var _modes: Array = []
var _world: OptionButton
var _copies: Array = []
var _cards := SharePopups.new()

func _init() -> void:
	UIKit.full_rect(self)
	visible = false
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(760, 0)
	UIKit.centered(self, p)
	var v := UIKit.vbox(12)
	p.add_child(v)
	v.add_child(UIKit.heading("Host a game"))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	_form = UIKit.vbox(12)
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_form)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 24)
	_form.add_child(g)
	_maps = Registry.MAPS.keys()
	_map = UIKit.option(_maps.map(func(m): return UIKit.map_title(m)))
	_map.item_selected.connect(func(_i): _fill_modes())
	_mode = UIKit.option([])
	_mode.item_selected.connect(func(_i): _describe())
	_row(g, "Map", _map); _row(g, "Mode", _mode)
	_world = UIKit.option(["A new world"])
	_world.item_selected.connect(_pick_world)
	_row(g, "World", _world)
	_desc = UIKit.muted("")
	_desc.custom_minimum_size.x = 520
	g.add_child(UIKit.spacer(false)); g.add_child(_desc)
	_size = UIKit.option(WorldSize.ORDER.map(func(k: String) -> String: return "%s  (%s)" % [k.capitalize(), WorldSize.label(WorldSize.PRESETS[k])]))
	_size.item_selected.connect(func(_i): _fill_size())
	_row(g, "World size", _size)
	_size_note = UIKit.muted("")
	_size_note.custom_minimum_size.x = 520
	g.add_child(UIKit.spacer(false)); g.add_child(_size_note)
	_row(g, "Max players", _slider())
	_pass = UIKit.line_edit("Leave empty for a public game", "", 24)
	_pass.secret = true
	_row(g, "Password", _pass)
	_port = UIKit.line_edit("24565", str(Config.setting("host_port", 24565)), 5)
	_row(g, "Port (UDP)", _port)
	_port.text_changed.connect(func(_t): _explain())
	_upnp = UIKit.toggle("Try to open the port on my router (UPnP)", false)
	_persist = UIKit.toggle("Keep my world (autosave Sandbox)", false)
	_chat = UIKit.toggle("Allow player chat", true)
	_form.add_child(_upnp)
	_form.add_child(_persist)
	_form.add_child(_chat)
	_form.add_child(_opts_box)
	if Services.relay_address() != "":
		_relay = UIKit.toggle("Let friends join with a short code, no port forwarding", true)
		_form.add_child(_relay)
		_relay.toggled.connect(func(_on): _explain())
	_reach = UIKit.muted("")
	_form.add_child(_reach)
	_upnp.toggled.connect(func(_on): _explain())
	_explain()
	_msg = UIKit.label("", 18, BYTheme.RED)
	v.add_child(_msg)
	var b := UIKit.hbox(12)
	b.add_child(UIKit.button("Back", "", func(): back.emit()))
	b.add_child(UIKit.spacer())
	var go := UIKit.button("Start hosting", "Success", _go)
	go.custom_minimum_size = Vector2(240, 60)
	b.add_child(go)
	v.add_child(b)
	add_child(_cards); _cards.setup(null)
	_fill_modes()
	visibility_changed.connect(_fill_worlds)
	resized.connect(_fit)
	visibility_changed.connect(_fit)
	_fit.call_deferred()

## The form scrolls when the window is too small for it, so Back and Start hosting are always on screen.
func _fit() -> void:
	if _scroll == null or not is_inside_tree(): return
	var cap := get_viewport_rect().size.y - 250.0
	_scroll.custom_minimum_size.y = clampf(_form.get_combined_minimum_size().y, 120.0, maxf(120.0, cap))

## Says before hosting what the choice means; the real answer appears on the Tab screen once the router replied.
func _explain() -> void:
	var port := int(_port.text) if _port.text.is_valid_int() else 24565
	var t := Services.reach_text("", "", port, false, _upnp.button_pressed) if not _upnp.button_pressed else \
		"Friends on your network find the game by themselves. For friends elsewhere we will ask your router to open UDP port %d and tell you on the Tab screen whether that worked." % port
	if _relay != null and _relay.button_pressed:
		t = "Friends get a short code to type in Join. The join-code service at %s only introduces your friends' computers to yours; it does not store or log names or chat. If a router blocks a direct link, it carries that player's game packets, unencrypted. " % Services.relay_address() + t
	_reach.text = t

func _slider() -> Control:
	var s := HSlider.new()
	s.min_value = 2; s.max_value = 16; s.step = 1; s.value = 8
	s.custom_minimum_size = Vector2(300, 30); s.focus_mode = Control.FOCUS_NONE
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := UIKit.label("8", 22, BYTheme.YELLOW)
	l.custom_minimum_size.x = 40
	s.value_changed.connect(func(x: float): _max = int(x); l.text = str(int(x)))
	var h := UIKit.hbox(14)
	h.add_child(s); h.add_child(l)
	return h

func _row(g: GridContainer, text: String, c: Control) -> void:
	var l := UIKit.caps(text)
	l.custom_minimum_size.x = 170
	g.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_child(c)

func _fill_modes() -> void:
	var map := Registry.new_map(_maps[_map.selected])
	var was: String = _modes[_mode.selected] if _mode.selected >= 0 and _mode.selected < _modes.size() else ""
	_modes = ModeRules.ordered(Registry.modes_for(map.id))   # the showcase modes first in the list, not in the default
	if _modes.is_empty(): _modes = ["sandbox"]
	_mode.clear()
	for i in _modes.size(): _mode.add_item(UIKit.mode_title(_modes[i]), i)
	# the mode the host had chosen stays when the new map offers it, else Sandbox (what Host a game always meant), else the first
	_mode.selected = maxi(0, _modes.find(was if was in _modes else "sandbox"))
	_describe()
	_size.selected = 0
	if map.large_ok():
		for i in WorldSize.ORDER.size(): if WorldSize.PRESETS[WorldSize.ORDER[i]] == map.default_size(): _size.selected = i
	_fill_size()

## From "Play with others": the map and mode of a showcase mode are picked already (the first map that suits it).
func preselect(mode: String) -> void:
	var ms: Array = Registry.maps_for(mode)
	if ms.is_empty(): return
	var mi := _maps.find(ms[0])
	if mi < 0: return
	_map.selected = mi
	_fill_modes()
	var i := _modes.find(mode)
	if i >= 0: _mode.selected = i; _describe()

## Large sizes are only offered for maps that can generate them; the note is guidance, never a block.
func _fill_size() -> void:
	var map := Registry.new_map(_maps[_map.selected])
	var big := map.large_ok()
	_size.disabled = not big
	if not big: _size.selected = 0
	var key: String = WorldSize.ORDER[_size.selected]
	_size_note.text = WorldSize.advice(key) if big else "This map has a fixed size (128 x 48 x 128)."
	_fit.call_deferred()

func _default_of(mode: String, key: String) -> Variant:
	return ModeOptions.find(mode, key).get("default")

func _describe() -> void:
	var m: String = _modes[_mode.selected]
	_desc.text = UIKit.mode_description(m)
	_persist.visible = m in ["sandbox", "millrace"]
	_opt_values.clear()
	_fit.call_deferred()
	ModeOptionsUI.build(_opts_box, m, func(k: String): return _opt_values.get(k, _default_of(m, k)), func(k: String, v: Variant): _opt_values[k] = v)

## World copies that a guest took home are offered here; a copy decides the map and mode.
func _fill_worlds() -> void:
	if not visible: return
	_copies = WorldHome.copies()
	_world.clear(); _world.add_item("A new world", 0)
	for i in _copies.size(): _world.add_item("%s (%s)" % [_copies[i].name, UIKit.mode_title(_copies[i].mode)], i + 1)
	_world.selected = 0; _pick_world(0)

func _pick_world(i: int) -> void:
	_map.disabled = i > 0; _mode.disabled = i > 0
	if i == 0: return
	var c: Dictionary = _copies[i - 1]
	_map.selected = maxi(0, _maps.find(c.map)); _fill_modes()
	var mi := _modes.find(c.mode)
	_mode.selected = mi if mi >= 0 else 0
	_describe()

func _go() -> void:
	var mode_id: String = _modes[_mode.selected]
	var cart := CartLibrary.of_mode(mode_id)
	if cart != null and not CartLibrary.approved(cart):
		_cards.approve_cart(cart, _go_now); return
	_go_now()

func _go_now() -> void:
	var port := int(_port.text) if _port.text.is_valid_int() else 0
	if port < 1024 or port > 65535 or port == LanBeacon.DEFAULT_PORT:
		_msg.text = "Choose a port between 1024 and 65535 (not %d)." % LanBeacon.DEFAULT_PORT; return
	_msg.text = ""
	Config.set_setting("host_port", port)
	for o: Dictionary in ModeOptions.for_mode(_modes[_mode.selected]):
		ModeOptions.set_value(o, _opt_values.get(o.key, o.default))   # a fresh host starts from the declared defaults, not from an earlier game
	Game.services.want_chat = _chat.button_pressed
	Game.services.queue_load(_copies[_world.selected - 1].slug if _world.selected > 0 else "")
	Game.services.want_relay = _relay != null and _relay.button_pressed
	var pick := Registry.new_map(_maps[_map.selected])
	if pick.large_ok(): Config.args["world_size"] = WorldSize.ORDER[_size.selected]
	else: Config.args.erase("world_size")
	start.emit(_maps[_map.selected], _modes[_mode.selected], _max, _pass.text, port, _upnp.button_pressed, _persist.visible and _persist.button_pressed)
