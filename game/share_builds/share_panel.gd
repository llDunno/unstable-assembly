class_name SharePanel
extends CanvasLayer
## OWNER L2. The workshop window: Blueprints (copy, save, paste, text code, file, hand to a player), Cartridges (play, approve,
## make one from the selection) and World (take it home). Opened by RMB with the Blueprint tool or /share. Everything is a
## button, so it works with a finger as well as a mouse.
const TABS := [["blueprints", "Blueprints"], ["plans", "Plans"], ["cartridges", "Cartridges"], ["world", "World"]]
var sc: BuildShareClient
var _root: Control
var _frame: Control
var _body: VBoxContainer
var _chips := {}
var _tab := "blueprints"
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _status: Label
var _send_menu: PopupMenu
var _send_slug := ""
var _name_edit: LineEdit
var _form := {}

func _init() -> void:
	layer = 65; visible = false

func setup(c: BuildShareClient) -> void:
	sc = c
	_root = Control.new(); UIKit.full_rect(_root); _root.theme = BYTheme.build(); add_child(_root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.5); UIKit.full_rect(dim); _root.add_child(dim)
	var p := UIKit.panel()
	_frame = p
	p.custom_minimum_size = Vector2(1120, 660)
	UIKit.centered(_root, p)
	var v := UIKit.vbox(10)
	p.add_child(v)
	var head := UIKit.hbox(12)
	head.add_child(UIKit.heading("Workshop"))
	for t in TABS:
		var b := UIKit.button(t[1], "Chip", open_tab.bind(t[0]))
		b.toggle_mode = true; _chips[t[0]] = b
		head.add_child(b)
	head.add_child(UIKit.spacer())
	head.add_child(UIKit.button("Close", "Danger", close))
	v.add_child(head)
	_status = UIKit.muted("")
	v.add_child(_status)
	var sc_ := ScrollContainer.new()
	sc_.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc_.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body = UIKit.vbox(10); _body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc_.add_child(_body)
	v.add_child(sc_)
	_send_menu = PopupMenu.new(); _send_menu.add_theme_constant_override("v_separation", 12)
	_send_menu.id_pressed.connect(_send_to)
	_root.add_child(_send_menu)
	sc.selection_changed.connect(func(): if visible and _tab == "blueprints": _build())
	sc.clip_changed.connect(func(): if visible and _tab == "blueprints": _build())
	sc.library_changed.connect(func(): if visible: _build())
	if sc.world.plans != null and sc.world.plans.view != null: sc.world.plans.view.changed.connect(func(): if visible and _tab == "plans": _build())

func open_tab(tab: String) -> void:
	_tab = tab if tab in ["blueprints", "plans", "cartridges", "world"] else "blueprints"
	if not visible:
		_prev_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Engine.set_meta("ui_modal", true)
		visible = true
		var vp := get_viewport().get_visible_rect().size   # fit small screens
		_frame.custom_minimum_size = Vector2(minf(1120.0, vp.x - 24.0), minf(660.0, vp.y - 24.0))
	for k in _chips: _chips[k].set_pressed_no_signal(k == _tab)
	say("")
	_build()

func close() -> void:
	if not visible: return
	visible = false
	Engine.set_meta("ui_modal", false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _prev_mouse == Input.MOUSE_MODE_CAPTURED else Input.mouse_mode

func _unhandled_input(e: InputEvent) -> void:
	if not visible: return
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE and get_viewport().gui_get_focus_owner() == null: close()
	get_viewport().set_input_as_handled()

func say(text: String, error := false) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", BYTheme.RED if error else BYTheme.MUTED)

func _clear() -> void:
	for c in _body.get_children(): c.queue_free()

func _build() -> void:
	_clear()
	match _tab:
		"blueprints": _build_blueprints()
		"plans": PlanTab.build(self, _body, sc)
		"cartridges": _build_carts()
		"world": _build_world()

func _row(title: String, sub: String, thumb: Texture2D = null) -> Array:
	var r := UIKit.panel("Row")
	var h := UIKit.hbox(14)
	r.add_child(h)
	if thumb != null:
		var tr := TextureRect.new(); tr.texture = thumb; tr.custom_minimum_size = Vector2(96, 72)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.add_child(tr)
	var col := UIKit.vbox(2); col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(UIKit.label(title, 22))
	var m := UIKit.muted(sub); col.add_child(m)
	h.add_child(col)
	return [r, h]

# --- blueprints ---------------------------------------------------------------------------------------------------------------------
func _build_blueprints() -> void:
	var top := UIKit.hbox(10)
	top.add_child(UIKit.caps("Selected"))
	top.add_child(UIKit.label(sc.selection_text(), 22, BYTheme.AMBER))
	top.add_child(UIKit.spacer())
	top.add_child(UIKit.button("Clear selection", "", func(): sc.clear_selection()))
	top.add_child(UIKit.button("Copy selection", "Primary", _copy))
	_body.add_child(top)
	_body.add_child(UIKit.muted("Pick things with the Blueprint tool: LMB a contraption (everything welded, roped or wired to it comes along), R for a box of blocks. Chips that come with a blueprint start stopped until you approve them."))
	if sc.has_clip():
		var hr := _row("In your hands", Blueprint.summary(sc.clip))
		var h: HBoxContainer = hr[1]
		_name_edit = UIKit.line_edit("Name", str(sc.clip.name) if str(sc.clip.name) != "" else "My blueprint", 32)
		_name_edit.custom_minimum_size.x = 240
		h.add_child(_name_edit)
		h.add_child(UIKit.button("Save", "Success", _save_clip))
		h.add_child(UIKit.button("Paste", "Primary", _paste_clip))
		h.add_child(UIKit.button("Make a plan", "", plan_clip))
		h.add_child(UIKit.button("Code", "", func(): _copy_code(sc.clip_bytes)))
		_body.add_child(hr[0])
	_body.add_child(UIKit.caps("Your library"))
	var entries := sc.lib.list()
	if entries.is_empty(): _body.add_child(UIKit.muted("Nothing saved yet. Copy a contraption, give it a name and press Save, or paste a code from a friend."))
	for e: Dictionary in entries:
		var r := _row(str(e.name), "%s   %d KB%s" % [e.summary, maxi(1, int(e.size) / 1024), ("   by " + str(e.author)) if str(e.author) != "" else ""], e.thumb)
		var h: HBoxContainer = r[1]
		var slug: String = e.slug
		h.add_child(UIKit.button("Paste", "Primary", func(): _paste_slug(slug)))
		h.add_child(UIKit.button("Plan", "", func(): _paste_slug(slug, true)))
		h.add_child(UIKit.button("Code", "", func(): _copy_code(sc.lib.load_bytes(slug))))
		h.add_child(UIKit.button("Send", "", func(): _open_send(slug)))
		h.add_child(UIKit.button("File", "", func(): _export_file(slug)))
		h.add_child(UIKit.button("Delete", "Danger", func(): sc.lib.delete(slug); _build()))
		_body.add_child(r[0])
	var foot := UIKit.hbox(10)
	foot.add_child(UIKit.button("Paste a code from the clipboard", "", _import_code))
	foot.add_child(UIKit.button("Import a file", "", _import_file))
	foot.add_child(UIKit.button("Open the folder", "", func(): OS.shell_open(ProjectSettings.globalize_path(BlueprintLibrary.dir()))))
	foot.add_child(UIKit.spacer())
	var xr := UIKit.toggle("Signal x-ray (\\)", sc.xray_on)
	xr.toggled.connect(func(on: bool): if on != sc.xray_on: sc.set_xray(on))
	foot.add_child(xr)
	_body.add_child(foot)

func _copy() -> void:
	say("Copying...")
	sc.request_copy(func(bp: Dictionary, bytes: PackedByteArray) -> void:
		bp["name"] = ""
		sc.hold(bp, bytes)
		say("Copied: %s." % Blueprint.summary(bp)))

func _save_clip() -> void:
	var name := _name_edit.text.strip_edges()
	if name == "": say("Give it a name first.", true); return
	say("Saving...")
	var img := await BlueprintThumb.render(self, sc.clip)
	var slug := sc.lib.save_bytes(sc.clip_bytes, name, img)
	if slug == "": say("Could not save it.", true); return
	say("Saved '%s' to your library." % name)
	_build()

func _paste_clip() -> void:
	_use_tool()
	sc.handler.arm()
	close()

## The held blueprint is laid out as a Ghost Plan instead of being pasted.
func plan_clip() -> void:
	_use_tool()
	sc.handler.arm(true)
	close()

func _paste_slug(slug: String, as_plan := false) -> void:
	var bytes := sc.lib.load_bytes(slug)
	var r := Blueprint.parse(bytes)
	if not r.ok: say(r.error, true); return
	sc.hold(r.bp, bytes)
	if as_plan: plan_clip()
	else: _paste_clip()

## Makes sure the Blueprint tool is in the hand: an existing slot, an empty one, or the selected one.
func _use_tool() -> void:
	for i in 9:
		if Game.hotbar[i] == "tool:blueprint": Game.select(i); return
	for i in 9:
		if Game.hotbar[i] == "": Game.set_slot(i, "tool:blueprint"); Game.select(i); return
	Game.set_slot(Game.selected, "tool:blueprint")

func _copy_code(bytes: PackedByteArray) -> void:
	var code := Blueprint.to_code(bytes)
	DisplayServer.clipboard_set(code)
	say("Copied the blueprint code to the clipboard (%d characters). Paste it in a chat, a message or a file; anyone can import it here." % code.length())

func _import_code() -> void:
	var r := sc.read_code(DisplayServer.clipboard_get())
	if not r.ok: say(r.error, true); return
	var name: String = str(r.bp.name) if str(r.bp.name) != "" else "Pasted blueprint"
	var img := await BlueprintThumb.render(self, r.bp)
	if sc.lib.save_bytes(r.bytes, name, img) == "": say("Could not save it.", true); return
	sc.hold(r.bp, r.bytes)
	say("Imported '%s': %s. It is in your hands and in the library." % [name, Blueprint.summary(r.bp)])
	_build()

func _import_file() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		say("Drop a .byb file onto the window, or copy it into the folder (Open the folder).", true); return
	DisplayServer.file_dialog_show("Import a blueprint", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, ["*.byb ; Blueprints"],
		func(ok: bool, paths: PackedStringArray, _f: int) -> void:
			if not ok or paths.is_empty(): return
			sc._files_dropped(paths); _build.call_deferred())

func _export_file(slug: String) -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		OS.shell_open(ProjectSettings.globalize_path(BlueprintLibrary.dir())); say("Copy the .byb file from this folder."); return
	DisplayServer.file_dialog_show("Save the blueprint file", "", slug + ".byb", false, DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, ["*.byb ; Blueprints"],
		func(ok: bool, paths: PackedStringArray, _f: int) -> void:
			if not ok or paths.is_empty(): return
			var f := FileAccess.open(paths[0], FileAccess.WRITE)
			if f != null: f.store_buffer(sc.lib.load_bytes(slug)); say("Saved %s." % paths[0].get_file())
			else: say("Could not write that file.", true))

func _open_send(slug: String) -> void:
	_send_slug = slug
	_send_menu.clear()
	var n := 0
	for p: PlayerInfo in Game.players.values():
		if p.id != Net.my_id() and p.ready: _send_menu.add_item(p.name, p.id); n += 1
	if n == 0: say("Nobody else is in this game.", true); return
	_send_menu.popup(Rect2i(Vector2i(get_viewport().get_mouse_position()), Vector2i.ZERO))

func _send_to(peer: int) -> void:
	var bytes := sc.lib.load_bytes(_send_slug)
	var r := Blueprint.parse(bytes)
	if not r.ok: say(r.error, true); return
	var name: String = str(r.bp.name)
	var t := sc.peek_token()
	sc.upload("bp", bytes, func(ok: bool) -> void:
		if ok: Net.to_server(ShareManager.SHARE, [t, peer, "bp", name]))
	say("Sending '%s'..." % name)

# --- cartridges ------------------------------------------------------------------------------------------------------------------------
func _build_carts() -> void:
	var host := Net.is_server()
	_body.add_child(UIKit.muted("A cartridge is a game mode in a file: a map, rules, and the blocks, props and chips that make the game. It shows up in the host screen and in the end-of-round vote. Its chips run with the game API, so the host has to approve a cartridge that came from somewhere else." if host else "Cartridges are kept on the host's computer. Admins can start one with /cartridge play <name>. You can send a cartridge of yours to the host."))
	for c in CartLibrary.all(true):
		var state := CartCommands.state_text(c)
		var r := _row("%s   (%s)" % [c.title, state], "%s on %s, %d-%d players%s. %s" % ["Teams" if c.teams else "Free for all", UIKit.map_title(c.map), c.min_players, c.max_players, "" if c.author == "" else ", by " + c.author, c.desc])
		var h: HBoxContainer = r[1]
		var cart: Cartridge = c
		if host:
			if not CartLibrary.approved(cart): h.add_child(UIKit.button("Review", "", func(): sc.popups.approve_cart(cart, func(): _build())))
			h.add_child(UIKit.button("Play", "Primary", func(): _play_cart(cart)))
			if not cart.builtin: h.add_child(UIKit.button("Delete", "Danger", func(): DirAccess.remove_absolute(ProjectSettings.globalize_path(cart.path)); CartLibrary.all(true); _build()))
		elif not cart.builtin:
			h.add_child(UIKit.button("Send to the host", "", func(): _send_cart(cart, 1)))
		_body.add_child(r[0])
	var me := Game.me()
	if Net.is_server() and me != null and me.admin:
		_build_cart_form()

func _play_cart(c: Cartridge) -> void:
	if not CartLibrary.approved(c):
		sc.popups.approve_cart(c, func(): Game.services.say("/cartridge play " + c.slug)); close(); return
	Game.services.say("/cartridge play " + c.slug)
	close()

func _send_cart(c: Cartridge, peer: int) -> void:
	var bytes := FileAccess.get_file_as_bytes(c.path)
	var t := sc.peek_token()
	sc.upload("cart", bytes, func(ok: bool) -> void:
		if ok: Net.to_server(ShareManager.SHARE, [t, peer, "cart", c.title]))
	say("Sending '%s' to the host..." % c.title)

func _build_cart_form() -> void:
	_body.add_child(UIKit.caps("Make a cartridge from your selection"))
	_body.add_child(UIKit.muted("Select the blocks and contraptions that make up the game (Blueprint tool), write the rules in a chip, wire it, then fill this in. The map is the one you are on now (%s). Blocks and props are saved at their present positions." % UIKit.map_title(Game.map_id)))
	_form.clear()
	var g := GridContainer.new(); g.columns = 4; g.add_theme_constant_override("h_separation", 16); g.add_theme_constant_override("v_separation", 8)
	_form["title"] = UIKit.line_edit("Title", "", 32); _form["title"].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form["desc"] = UIKit.line_edit("One line about the game", "", 120); _form["desc"].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form["min"] = _spin(1, 16, 1); _form["max"] = _spin(1, 16, 12); _form["seconds"] = _spin(30, 3600, 300)
	_form["loadout"] = UIKit.option(["Blaster and physgun", "Blocks and building tools", "Empty hands"])
	for k in [["Title", "title"], ["About", "desc"], ["Fewest players", "min"], ["Most players", "max"], ["Round seconds", "seconds"], ["Loadout", "loadout"]]:
		g.add_child(UIKit.caps(k[0])); g.add_child(_form[k[1]])
	_form["teams"] = UIKit.toggle("Two teams"); _form["build"] = UIKit.toggle("Players can build"); _form["pvp"] = UIKit.toggle("Players can hurt each other", true)
	g.add_child(_form.teams); g.add_child(_form.build); g.add_child(_form.pvp); g.add_child(UIKit.spacer(false))
	_body.add_child(g)
	_body.add_child(UIKit.button("Make the cartridge", "Success", _make_cart))

func _spin(lo: int, hi: int, v: int) -> SpinBox:
	var s := SpinBox.new(); s.min_value = lo; s.max_value = hi; s.value = v; s.custom_minimum_size = Vector2(140, 46)
	return s

func _make_cart() -> void:
	var title := (_form.title as LineEdit).text.strip_edges()
	if title == "": say("The cartridge needs a title.", true); return
	say("Copying the selection...")
	var done := func(bp: Dictionary, _bytes: PackedByteArray) -> void:
		var loadouts := [["weapon:blaster", "tool:physgun"], ["block:planks", "block:stone", "block:glass", "tool:physgun", "tool:weld", "tool:remover"], []]
		var meta := {"title": title, "desc": (_form.desc as LineEdit).text, "author": Game.me().name, "map": Game.map_id,
			"min": int((_form.min as SpinBox).value), "max": int((_form.max as SpinBox).value), "seconds": int((_form.seconds as SpinBox).value),
			"teams": (_form.teams as CheckButton).button_pressed, "build": (_form.build as CheckButton).button_pressed, "props": (_form.build as CheckButton).button_pressed,
			"pvp": (_form.pvp as CheckButton).button_pressed, "loadout": loadouts[(_form.loadout as OptionButton).selected]}
		var r := CartLibrary.save_own(Cartridge.document(meta, bp), title)
		say("Saved the cartridge '%s'. Find it on the host screen and in the vote." % title if r.ok else str(r.error), not r.ok)
		_build()
	sc.request_copy(done, true)

# --- world -------------------------------------------------------------------------------------------------------------------------------
func _build_world() -> void:
	if Net.is_server():
		_body.add_child(UIKit.muted("Guests can ask for a copy of this world (blocks, props, wires and chips). You are asked each time and decide. The copy keeps working when you are gone: the guest can host it."))
	else:
		_body.add_child(UIKit.muted("Ask the host for a copy of this world. If they agree, the blocks, props, wires and chips are sent to you and saved on this computer. You can host it yourself from the Host screen. Chips from the host never get script powers on your computer."))
		_body.add_child(UIKit.button("Ask for a copy of this world", "Primary", func(): sc.world_wanted = true; Net.to_server(ShareManager.WH_REQ); say("Asking the host...")))
	_body.add_child(UIKit.caps("Worlds saved on this computer"))
	var any := false
	for s in WorldHome.copies():
		any = true
		var r := _row(str(s.name), "%s on %s   from %s   %d props" % [UIKit.mode_title(s.mode), UIKit.map_title(s.map), s.server, s.props])
		_body.add_child(r[0])
	if not any: _body.add_child(UIKit.muted("None yet."))
	_body.add_child(UIKit.muted("To host a saved world: leave the game, choose Host a game, and pick it under World."))
	_body.add_child(UIKit.button("Open the saves folder", "", func(): OS.shell_open(ProjectSettings.globalize_path(Game.services.save_dir()))))
