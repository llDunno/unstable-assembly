class_name SpawnMenu
extends Control
## Q menu: Blocks / Props / Tools / Weapons / Vehicles / Logic / Saves. Left click puts the item into the selected
## hotbar slot, right click on a prop or vehicle spawns it in front of you.
signal close_requested
signal assigned(item: String)
const TABS := [["blocks", "Blocks"], ["props", "Props"], ["tools", "Tools"], ["weapons", "Weapons"], ["vehicles", "Vehicles"], ["machines", "Machines"], ["logic", "Logic"], ["saves", "Saves"]]
const BATCH := 28

var search: LineEdit
var _tab := "blocks"
var _cat := "All"
var _chips := {}
var _cats: HBoxContainer
var _grid: GridContainer
var _scroll: ScrollContainer
var _saves: VBoxContainer
var _count: Label
var _pending: Array = []
var _items: Array = []
var _save_name: LineEdit
var _save_list: VBoxContainer
var _save_note: Label

func _init() -> void:
	UIKit.full_rect(self)
	visible = false
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(1180, 640)
	UIKit.centered(self, p)
	resized.connect(func() -> void: p.custom_minimum_size = Vector2(minf(1180.0, maxf(560.0, size.x - 40.0)), minf(640.0, maxf(360.0, size.y - 40.0))))   # small window or big interface size: the panel shrinks to fit
	var v := UIKit.vbox(10)
	p.add_child(v)
	var head := UIKit.hbox(12)
	head.add_child(UIKit.heading("Spawn menu"))
	search = UIKit.line_edit("Search...")
	search.custom_minimum_size.x = 320
	search.text_changed.connect(func(_t): _fill())
	search.gui_input.connect(func(e: InputEvent): if e is InputEventKey and e.is_action_pressed("menu"): search.release_focus(); close_requested.emit())
	head.add_child(UIKit.spacer()); head.add_child(search)
	head.add_child(UIKit.button("Close", "Danger", func(): close_requested.emit()))
	v.add_child(head)
	var tabs := UIKit.hbox(8)
	for t in TABS:
		var b := UIKit.button(t[1], "Chip", _select.bind(t[0]))
		b.toggle_mode = true
		_chips[t[0]] = b
		tabs.add_child(b)
	v.add_child(tabs)
	_cats = UIKit.hbox(6)
	var csc := ScrollContainer.new()
	csc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	csc.custom_minimum_size.y = 50
	csc.add_child(_cats)
	v.add_child(csc)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_grid = GridContainer.new()
	_grid.columns = 10
	_grid.add_theme_constant_override("h_separation", 8); _grid.add_theme_constant_override("v_separation", 8)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gp := UIKit.pad(_grid, 4)
	gp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(gp)
	_scroll.resized.connect(_fit_columns)
	v.add_child(_scroll)
	_build_saves()
	v.add_child(_saves)
	_count = UIKit.muted("")
	v.add_child(_count)
	visibility_changed.connect(func(): if visible: _select(_tab))
	set_process(false)

func _select(tab: String) -> void:
	_tab = tab; _cat = "All"
	_fit_columns()
	for k in _chips: _chips[k].set_pressed_no_signal(k == tab)
	_scroll.visible = tab != "saves"; _saves.visible = tab == "saves"
	_cats.get_parent().visible = tab == "props"
	if tab == "saves": _refresh_saves(); _count.text = ""; return
	_items = _collect(tab)
	if tab == "props": _build_cats()
	_fill()

func _collect(tab: String) -> Array:
	var out := []
	match tab:
		"blocks":
			for b in Registry.blocks: if not b.hidden and not b.has("alt"): out.append({"item": "block:" + b.key, "name": b.name, "cat": ""})
		"machines": return MachinesTab.items()
		"tools": for k in Registry.TOOLS: out.append({"item": "tool:" + k, "name": Registry.TOOLS[k], "cat": ""})
		"weapons": for k in Registry.WEAPONS: out.append({"item": "weapon:" + k, "name": Registry.WEAPONS[k], "cat": ""})
		"props", "vehicles", "logic":
			var ids := Registry.prop_ids
			for id in ids:
				var d: Dictionary = Registry.props[id]
				if d.get("hidden", false): continue
				var veh: bool = d.get("vehicle", false)
				var gad: bool = d.has("gadget")
				if (tab == "vehicles" and veh) or (tab == "logic" and gad) or (tab == "props" and not veh and not gad):
					out.append({"item": ("vehicle:" if veh else "prop:") + id, "name": str(d.get("name", id)), "cat": str(d.get("cat", ""))})
	return out

func _build_cats() -> void:
	for c in _cats.get_children(): c.queue_free()
	var names := ["All"]
	for it in _items: if it.cat != "" and it.cat not in names: names.append(it.cat)
	for n in names:
		var b := UIKit.button(n, "Chip", func(): _cat = n; _sync_cats(); _fill())
		b.toggle_mode = true; b.set_pressed_no_signal(n == _cat); b.name = n
		_cats.add_child(b)

func _sync_cats() -> void:
	for b in _cats.get_children(): (b as Button).set_pressed_no_signal(b.name == _cat)

## As many columns as fit; the tiles stretch so the grid uses the whole panel width.
func _fit_columns() -> void:
	_grid.columns = MachinesTab.columns(_scroll.size.x) if _tab == "machines" else maxi(4, int((_scroll.size.x - 24.0 + 8.0) / 108.0))

func _fill() -> void:
	for c in _grid.get_children(): c.queue_free()
	var q := search.text.strip_edges().to_lower()
	_pending = _items.filter(func(it): return (_cat == "All" or it.cat == _cat) and (q == "" or it.name.to_lower().contains(q)))
	var hint := " Right click: spawn in front of you." if _tab in ["props", "vehicles"] else ""
	var what := "Click: put it in front of you, working." if _tab == "machines" else "Click: put in the selected slot."
	_count.text = ("%d item(s). " + what + hint) % _pending.size() if not _pending.is_empty() else ("Nothing here yet." if q == "" else "No match for '%s'." % q)
	_scroll.scroll_vertical = 0
	if Game.world != null and Game.world.mode.has_method("depot_line"): _count.text += "   " + str(Game.world.mode.call("depot_line"))
	set_process(true)

func _process(_dt: float) -> void:
	for i in mini(BATCH, _pending.size()):
		_grid.add_child(_tile(_pending.pop_front()))
	if _pending.is_empty(): set_process(false)

func _tile(it: Dictionary) -> Button:
	if _tab == "machines":
		return MachinesTab.tile(it, func() -> void:
			spawn_in_front(it.item)
			close_requested.emit())   # you want to see it
	var b := UIKit.button(it.name, "Tile")
	b.custom_minimum_size = Vector2(100, 108)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.icon = UIKit.item_texture(it.item)
	b.expand_icon = true; b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER; b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.clip_text = true; b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.tooltip_text = tip(it)
	b.pressed.connect(func(): Game.set_slot(Game.selected, it.item); assigned.emit(it.item))
	b.gui_input.connect(func(e: InputEvent): if e is InputEventMouseButton and e.is_action_pressed("secondary"): spawn_in_front(it.item))
	return b

## The tooltip of a tile: what it is, a few facts, and what a click does. Built from the item data, so every tile has one.
func tip(it: Dictionary) -> String:
	var item: String = it.item
	var kind := item.get_slice(":", 0)
	var id := item.get_slice(":", 1)
	var lines: Array[String] = [str(it.name)]
	match kind:
		"block":
			var b := Registry.block(Registry.block_id(id))
			lines.append("Block  -  hardness %d%s" % [int(b.get("hardness", 1)), "  -  gives light" if b.get("light", false) else ""])
		"tool":
			var th := ToolHandler.new()
			var h := th.hint(item)
			th.free()
			lines.append("Tool" + ("\n" + YardPrompts.keys(h) if h != "" else ""))
		"weapon":
			var w: Dictionary = Registry.weapons.get(id, {})
			lines.append("Weapon  -  %s, %d damage, magazine of %d" % [str(w.get("type", "gun")), int(w.get("dmg", 0)), int(w.get("mag", 0))] if w.has("dmg") else "Weapon")
		"prop", "vehicle":
			var d: Dictionary = Registry.props.get(id, {})
			var sz: Array = d.get("size", [])
			var dims := "  -  %.1f x %.1f x %.1f m" % [sz[0], sz[1], sz[2]] if sz.size() == 3 else ""
			lines.append("%s%s  -  %d kg%s" % ["Vehicle" if kind == "vehicle" else ("Machine part" if d.has("gadget") else "Prop"), (", " + str(it.cat)) if it.cat != "" else "", int(d.get("mass", 0)), dims])
	var price := _price_line(item)
	if price != "": lines.append(price)
	lines.append("Click: put it in slot %d" % (Game.selected + 1) + ("   -   Right click: spawn it in front of you" if kind in ["prop", "vehicle"] else ""))
	return "\n".join(lines)

## Millrace: what an item costs in depot items and the tier it needs ("" in the other modes).
func _price_line(item: String) -> String:
	if Game.world == null or not Game.world.mode.has_method("depot_line"): return ""
	var ml: Dictionary = Game.mode_state.get("ml", {})
	return MlData.price_line(item, int(ml.get("tier", 1)), ml.get("stock", {}))

## Spawns the prop in front of the local player through the prop manager.
func spawn_in_front(item: String) -> void:
	if item.begins_with("machine:"):
		MachineSpawn.request(item.get_slice(":", 1))   # the sound comes with the server's answer (its "spawn" effect, or "error" for a refusal), not before
		return
	if not (item.begins_with("prop:") or item.begins_with("vehicle:")) or Game.world == null: return
	var id := item.get_slice(":", 1)
	var aim: Dictionary = Game.world.players.local_aim()
	if aim.is_empty(): return
	var dir: Vector3 = aim.dir
	var pos: Vector3 = aim.from + dir * 6.0
	var hit: Dictionary = aim.get("hit", {})
	if not hit.is_empty() and hit.dist < 12.0: pos = hit.pos
	pos += Vector3.UP * (Registry.prop_size(id).y * 0.5 + 0.1)
	Game.world.props.request_spawn(id, pos, atan2(dir.x, dir.z) + PI)
	Sfx.play("spawn")

# --- saves tab ----------------------------------------------------------------------
func _build_saves() -> void:
	_saves = UIKit.vbox(10)
	_saves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := UIKit.hbox(10)
	_save_name = UIKit.line_edit("Name for this world", "", 24)
	_save_name.custom_minimum_size.x = 360
	row.add_child(_save_name)
	row.add_child(UIKit.button("Save world", "Success", func():
		if _save_name.text.strip_edges() != "": Game.services.say("/save " + _save_name.text.strip_edges()); get_tree().create_timer(0.4).timeout.connect(_refresh_saves)))
	_saves.add_child(row)
	_save_note = UIKit.muted("")
	_saves.add_child(_save_note)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_save_list = UIKit.vbox(8)
	_save_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_save_list)
	_saves.add_child(sc)
	_saves.visible = false

func _refresh_saves() -> void:
	for c in _save_list.get_children(): c.queue_free()
	var me := Game.me()
	var can := Net.is_server() and me != null and me.admin
	_save_note.text = "Worlds are stored on the host's computer. Loading restarts the map with the saved blocks and props." if can else "Only the host or an admin can save and load worlds."
	if not Net.is_server(): return
	for n in Game.services.list_saves():
		var r := UIKit.panel("Row")
		var h := UIKit.hbox(12)
		var l := UIKit.label(n, 22); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var b := UIKit.button("Load", "Primary", func(): Game.services.say("/load " + n); close_requested.emit())
		b.disabled = not can
		h.add_child(b)
		r.add_child(h)
		_save_list.add_child(r)
