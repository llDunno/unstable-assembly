class_name MachinePanel
extends CanvasLayer
## The window of one machine (E): status, what it holds, fuel, the recipe or filter, a switch, and buttons that put a crate of its
## products on the ground. It asks the server for a fresh picture once a second while it is open.
var fm: FactoryManager
var pid := 0
var _root: Control
var _body: VBoxContainer
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _t := 0.0
var _busy := false
var _pc: PanelContainer
var _scroll: ScrollContainer
var _last_sig := 0
var last_info := {}            ## the newest info the server sent (tests and the monitor read it)

func _init() -> void:
	layer = 65; visible = false

func setup(m: FactoryManager) -> void:
	fm = m
	_root = Control.new(); _root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _root.theme = BYTheme.build(); add_child(_root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.35); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _root.add_child(dim)
	var pc := PanelContainer.new()
	_pc = pc
	pc.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pc.custom_minimum_size = Vector2(340, 0)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH; pc.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new(); sb.bg_color = BYTheme.PANEL; sb.set_corner_radius_all(BYTheme.R); sb.set_content_margin_all(14)
	sb.border_color = BYTheme.EDGE; sb.set_border_width_all(1)
	pc.add_theme_stylebox_override("panel", sb)
	_root.add_child(pc)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 7); pc.add_child(col)
	# the body scrolls when it is taller than the screen; Close stays under it
	_scroll = ScrollContainer.new(); _scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; col.add_child(_scroll)
	_body = VBoxContainer.new(); _body.add_theme_constant_override("separation", 7); _body.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _scroll.add_child(_body)
	col.add_child(UIKit.button("Close", "", close))
	_body.minimum_size_changed.connect(_fit)

## The scroll area is as tall as its content, but never more than 80% of the screen.
func _fit() -> void:
	if _scroll == null or not is_instance_valid(_scroll): return
	var cap := get_viewport().get_visible_rect().size.y * 0.8 - 90.0
	_scroll.custom_minimum_size.y = minf(_body.get_combined_minimum_size().y, maxf(120.0, cap))

func close() -> void:
	if not visible: return
	visible = false
	Engine.set_meta("ui_modal", false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _prev_mouse == Input.MOUSE_MODE_CAPTURED else Input.mouse_mode

func _unhandled_input(event: InputEvent) -> void:
	if not visible: return
	if event.is_action_pressed("use") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		close()
	get_viewport().set_input_as_handled()

func _process(dt: float) -> void:
	if not visible: return
	_t += dt
	if _t >= 1.0:
		_t = 0.0
		Net.to_server(FMsg.PANEL_ACT, [pid, "refresh", ""])

func show_info(p: int, info: Dictionary) -> void:
	if info.is_empty(): return
	last_info = info
	if not visible:
		_prev_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Engine.set_meta("ui_modal", true)
	if p != pid or not visible: _t = 0.0
	var sig := hash(var_to_str(_stable(info)))
	if p == pid and visible and sig == _last_sig: return   # nothing changed: leave open drop-downs alone
	if p == pid and visible and _popup_open(_body): return   # a list is open: the next refresh redraws (the signature is not stored)
	_last_sig = sig
	var keep := _scroll.scroll_vertical if p == pid and visible else 0
	pid = p
	visible = true
	for c in _body.get_children(): c.queue_free()
	var wide: bool = info.logic in ["board", "monitor"]
	_pc.custom_minimum_size = Vector2(560 if wide else 340, 0)
	_body.add_child(UIKit.heading(str(info.name)))
	var is_anchor: bool = info.has("anchor")
	if not is_anchor:
		var st := UIKit.label(str(info.status).substr(0, 1).to_upper() + str(info.status).substr(1), 17, Color(0.5, 0.95, 0.6) if info.status == "working" else Color(1.0, 0.8, 0.35))
		_body.add_child(st)
		FactoryUI.problem_line(_body, info)
		FactoryUI.power_lines(_body, info)
	if info.logic == "monitor":
		FactoryUI.monitor(_body, info)
		_keep_scroll(keep)
		return
	if info.logic == "board":
		FactoryUI.board(self, _body, info)
		_keep_scroll(keep)
		return
	if info.burner and info.logic != "generator":
		var heat: float = info.heat
		var coal := 0
		for k: String in info.fuel: coal += int(info.fuel[k])
		_body.add_child(UIKit.muted("Fuel: %d item(s), flame %.0f s left" % [coal, heat] if info.power < 0.0 else "On power (%d%%)" % int(float(info.power) * 100.0)))
	_section("Inside", info["in"])
	if info.logic == "sorter": _body.add_child(UIKit.muted("Carrying: %s" % (FactoryItems.name_of(str(info.hold)) if info.hold != "" else "nothing")))
	_section("Output" if info.logic != "store" else "Stock", info.out, true)
	_section("Fuel", info.fuel, true)
	var verb := "Moves" if info.logic in ["loader", "unloader", "splitter", "merger", "tunnel_in", "tunnel_out", "sorter", "hopper", "store"] else "Makes"
	if info.logic not in ["board", "pylon", "monitor", "anchor"]: _body.add_child(UIKit.muted("%s %.1f items a minute" % [verb, float(info.rate_out)]))
	if info.logic == "drill": _body.add_child(UIKit.muted("Head %d block(s) down" % int(info.depth)))
	if info.has("anchor"):
		var first := true
		for line: String in info.anchor.get("lines", []):
			var l := UIKit.label(line, 17 if first else 15, (Color(0.5, 0.95, 0.6) if int(info.anchor.get("state", 0)) in [1, 2] else Color(1.0, 0.8, 0.35)) if first else Color(0.8, 0.85, 0.9))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = 330
			_body.add_child(l); first = false
	if info.logic == "splitter": FactoryUI.ratio_row(self, _body, info)
	if info.logic == "tunnel_in": _body.add_child(UIKit.muted("Exit found, %d item(s) on their way" % int(info.queue) if info.linked else "No Tunnel out in front (same direction, up to 8 cells)"))
	if info.logic == "loader" or info.logic == "unloader": FactoryUI.vehicle_lines(self, _body, info)
	if info.logic == "recipe" and not (info.recipes as Array).is_empty():
		var items: Array = ["Anything it is given"]
		for r: String in info.recipes: items.append(r.capitalize().replace("_", " "))
		var o := UIKit.option(items, 0)
		var at := 0
		for i in info.recipes.size(): if info.recipes[i] == info.recipe: at = i + 1
		o.select(at)
		o.item_selected.connect(func(i: int) -> void: _act("recipe", "" if i == 0 else str(info.recipes[i - 1])))
		_body.add_child(_row("Recipe", o))
	if info.logic == "sorter" or info.logic == "store" or info.logic == "loader" or info.logic == "unloader":
		var names: Array = ["Everything"]
		for i: String in info["items"]: names.append(FactoryItems.name_of(i))
		var o2 := UIKit.option(names, 0)
		var at2 := 0
		for i in info["items"].size(): if info["items"][i] == info.filter: at2 = i + 1
		o2.select(at2)
		o2.item_selected.connect(func(i: int) -> void: _act("filter", "" if i == 0 else str(info["items"][i - 1])))
		_body.add_child(_row("Filter", o2))
	var sw := UIKit.toggle("Running", info.enabled)
	sw.toggled.connect(func(on: bool) -> void: _act("enable", "1" if on else "0"))
	_body.add_child(sw)
	_keep_scroll(keep)

func _keep_scroll(v: int) -> void:
	_fit.call_deferred()
	(func() -> void: _scroll.scroll_vertical = v).call_deferred()

## The info without what ticks by itself: order countdowns count in 30 s steps, so a board is not redrawn every few seconds.
static func _stable(info: Dictionary) -> Dictionary:
	var d := info.duplicate(true)
	if d.has("orders"):
		for o: Dictionary in d.orders: o["secs"] = int(o.get("secs", 0)) / 30
	return d

static func _popup_open(n: Node) -> bool:
	if n is OptionButton and (n as OptionButton).get_popup().visible: return true
	for c in n.get_children(): if _popup_open(c): return true
	return false

func _row(text: String, c: Control) -> Control:
	var r := UIKit.hbox(8)
	var l := UIKit.label(text, 17); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(l); c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r.add_child(c)
	return r

func _section(title: String, buf: Dictionary, takeable := false) -> void:
	if buf.is_empty(): return
	_body.add_child(UIKit.caps(title))
	for item: String in buf:
		var r := UIKit.hbox(8)
		var sw := ColorRect.new(); sw.color = FactoryItems.color_of(item); sw.custom_minimum_size = Vector2(14, 14); r.add_child(sw)
		var l := UIKit.label("%s  x %d" % [FactoryItems.name_of(item), int(buf[item])], 17); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(l)
		if takeable: r.add_child(UIKit.button("Take crate", "Chip", func() -> void: _act("take", item)))
		_body.add_child(r)

func _act(action: String, arg: String) -> void:
	Net.to_server(FMsg.PANEL_ACT, [pid, action, arg])
