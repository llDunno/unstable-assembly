class_name ContainerPanel
extends CanvasLayer
## The grid of a chest, fridge, barrel or cabinet (docs/DEPTH.md item 236). Left: the 24 slots (click takes one, Shift or
## right click takes the whole stack). Right: loose props of yours near it (click puts one in). Footer: room, slots and the
## weight the contents add. The server sends the contents (UseVerbs.CONT_VIEW) and checks every request.
signal closed(pid: int)
const COLUMNS := 6
const SLOT := 82

var world: World
var pid := 0
var _root: Control
var _title: Label
var _grid: GridContainer
var _near: GridContainer
var _room: ProgressBar
var _info: Label
var _lock: Label
var _tip: Label
var _stacks: Array = []
var _max_stacks := 24
var _refresh := 0.0
var _label := ""

func _init() -> void:
	layer = 11
	visible = false

func _ready() -> void:
	_root = Control.new()
	_root.theme = BYTheme.build()
	UIKit.full_rect(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	UIKit.full_rect(dim); dim.color = Color(0, 0, 0, 0.42); dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(e: InputEvent): if e is InputEventMouseButton and e.pressed: close())
	_root.add_child(dim)
	var panel := UIKit.panel()
	panel.custom_minimum_size = Vector2(COLUMNS * (SLOT + 8) + 330, 0)
	UIKit.centered(_root, panel)
	var v := UIKit.vbox(10)
	panel.add_child(v)
	var head := UIKit.hbox(12)
	_title = UIKit.heading("Chest")
	head.add_child(_title)
	_lock = UIKit.label("", 18, BYTheme.AMBER, "Caps")
	head.add_child(_lock)
	head.add_child(UIKit.spacer())
	head.add_child(UIKit.button("Close", "Danger", close))
	v.add_child(head)
	var body := UIKit.hbox(18)
	var left := UIKit.vbox(8)
	left.add_child(UIKit.caps("Inside"))
	_grid = GridContainer.new(); _grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 8); _grid.add_theme_constant_override("v_separation", 8)
	left.add_child(_grid)
	body.add_child(left)
	var right := UIKit.vbox(8)
	right.custom_minimum_size.x = 300
	right.add_child(UIKit.caps("Nearby props, click to put in"))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(300, 4 * (SLOT + 8))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_near = GridContainer.new(); _near.columns = 3
	_near.add_theme_constant_override("h_separation", 8); _near.add_theme_constant_override("v_separation", 8)
	sc.add_child(_near)
	right.add_child(sc)
	body.add_child(right)
	v.add_child(body)
	_room = ProgressBar.new(); _room.custom_minimum_size = Vector2(0, 14); _room.show_percentage = false
	v.add_child(_room)
	var foot := UIKit.hbox(12)
	_info = UIKit.label("", 18, BYTheme.MUTED)
	foot.add_child(_info)
	foot.add_child(UIKit.spacer())
	_tip = UIKit.label("", 19, BYTheme.TEXT)
	foot.add_child(_tip)
	v.add_child(foot)

## Shows or refreshes the contents. `info` = [label, stacks, used volume, capacity, max stacks, stored mass, locked].
func show_contents(p: int, info: Array) -> void:
	var first := not visible or pid != p
	pid = p; _label = info[0]; _stacks = info[1]; _max_stacks = info[4]
	_title.text = _label
	_lock.text = "LOCKED" if info[6] else ""
	_room.max_value = maxf(info[3], 0.001); _room.value = info[2]
	var pct := roundi(100.0 * info[2] / maxf(info[3], 0.001))
	_info.text = "Room %d%% used   Slots %d/%d   Contents weigh %.1f kg" % [pct, _stacks.size(), _max_stacks, info[5]]
	_fill_grid()
	_fill_near()
	if first:
		visible = true
		Engine.set_meta("ui_modal", true)
		Sfx.play("toggle")

func close() -> void:
	if not visible: return
	visible = false
	Engine.set_meta("ui_modal", false)
	var was := pid
	pid = 0
	Net.to_server(UseVerbs.CONT_END, [was])
	closed.emit(was)

## Server closed it (walked away, died, broke).
func force_close() -> void:
	if not visible: return
	visible = false
	Engine.set_meta("ui_modal", false)
	pid = 0

func _exit_tree() -> void:
	if visible: Engine.set_meta("ui_modal", false)

func _input(e: InputEvent) -> void:
	if not visible: return
	if e.is_action_pressed("menu") or e.is_action_pressed("use"):
		close(); get_viewport().set_input_as_handled()

func _process(dt: float) -> void:
	if not visible: return
	_refresh -= dt
	if _refresh <= 0.0:
		_refresh = 0.4
		_fill_near()

func _slot(icon_item: String, count: int, tint: int, tip: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(SLOT, SLOT)
	b.focus_mode = Control.FOCUS_NONE
	b.clip_contents = true
	var t := UIKit.item_texture(icon_item) if icon_item != "" else null
	if t != null:
		var r := TextureRect.new(); r.texture = t; r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE; UIKit.full_rect(r)
		r.offset_left = 6; r.offset_top = 6; r.offset_right = -6; r.offset_bottom = -6
		b.add_child(r)
	if count > 1:
		var l := UIKit.label("x%d" % count, 20, BYTheme.AMBER, "Display")
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 4)
		l.grow_horizontal = Control.GROW_DIRECTION_BEGIN; l.grow_vertical = Control.GROW_DIRECTION_BEGIN
		b.add_child(l)
	if tint > 0:
		var bar := ColorRect.new(); bar.color = Prop.PALETTE[tint - 1]; bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE); bar.offset_top = -5
		b.add_child(bar)
	b.mouse_entered.connect(func(): _tip.text = tip; if icon_item != "": Sfx.play("hover", null, -8.0))
	b.mouse_exited.connect(func(): _tip.text = "")
	return b

func _fill_grid() -> void:
	for c in _grid.get_children(): c.queue_free(); _grid.remove_child(c)
	for i in _max_stacks:
		if i < _stacks.size():
			var s: Array = _stacks[i]
			var name := str(Registry.prop(s[0]).get("name", s[0]))
			var b := _slot("prop:" + str(s[0]), int(s[2]), int(s[1]), "%s x%d    click: take one   Shift or right click: take all" % [name, int(s[2])])
			b.gui_input.connect(_slot_input.bind(i))
			_grid.add_child(b)
		else:
			var e := _slot("", 0, 0, "")
			e.disabled = true
			_grid.add_child(e)

func _slot_input(e: InputEvent, index: int) -> void:
	if not (e is InputEventMouseButton) or not e.pressed: return
	var all: bool = e.button_index == MOUSE_BUTTON_RIGHT or e.shift_pressed
	if e.button_index != MOUSE_BUTTON_LEFT and e.button_index != MOUSE_BUTTON_RIGHT: return
	Sfx.play("click")
	Net.to_server(UseVerbs.CONT_TAKE, [pid, index, 99 if all else 1])

func _fill_near() -> void:
	for c in _near.get_children(): c.queue_free(); _near.remove_child(c)
	var box := world.props.get_prop(pid)
	var me := Game.me()
	if box == null or me == null: return
	var n := 0
	for p: Prop in world.props.props.values():
		if p == box or not UseData.storable(p.def_id) or p.user_frozen or p.held_by != 0 or not world.props.may_modify(me, p): continue
		if p.global_position.distance_to(box.global_position) > 4.5 + box.radius(): continue
		if UseData.volume(p.def_id) > UseData.capacity(box.def_id): continue
		var pid_ := p.pid
		var b := _slot("prop:" + p.def_id, 1, p.tint, "%s    click: put it in" % p.def.get("name", p.def_id))
		b.pressed.connect(func(): Sfx.play("click"); Net.to_server(UseVerbs.CONT_STORE, [pid, pid_]))
		_near.add_child(b)
		n += 1
		if n >= 30: break
	if n == 0:
		var l := UIKit.muted("Nothing of yours is lying near the %s." % _label.to_lower())
		l.custom_minimum_size.x = 290
		_near.add_child(l)
