class_name SharePopups
extends CanvasLayer
## OWNER L2. Question cards for sharing: a player offers you a blueprint or cartridge, a guest asks for a copy of the world, chips that
## came with a paste want to start, a cartridge needs the host's approval. One card at a time; the rest wait in a queue.
var sc: BuildShareClient
var _root: Control
var _title: Label
var _text: Label
var _code: TextEdit
var _frame: Control
var _yes: Button
var _no: Button
var _queue: Array = []
var _open := false
var _current := {}
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _offer_names := {}   ## offer id -> [kind, name] while its file is on the way

func _init() -> void:
	layer = 66; visible = false

func setup(c: BuildShareClient) -> void:
	sc = c
	_root = Control.new(); UIKit.full_rect(_root); _root.theme = BYTheme.build(); add_child(_root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.55); UIKit.full_rect(dim); _root.add_child(dim)
	var p := UIKit.panel()
	_frame = p
	p.custom_minimum_size = Vector2(700, 0)
	UIKit.centered(_root, p)
	var v := UIKit.vbox(12)
	p.add_child(v)
	_title = UIKit.label("", 34); _title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text = UIKit.label("", 21); _text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_code = TextEdit.new(); _code.editable = false; _code.custom_minimum_size = Vector2(0, 220)
	var row := UIKit.hbox(12); row.alignment = BoxContainer.ALIGNMENT_CENTER
	_no = UIKit.button("No", "", func(): _answer(false))
	_yes = UIKit.button("Yes", "Primary", func(): _answer(true))
	_yes.custom_minimum_size.x = 200; _no.custom_minimum_size.x = 160
	row.add_child(_no); row.add_child(_yes)
	for n in [_title, _text, _code, row]: v.add_child(n)

## card = {title, text, code, yes, no, on_yes: Callable, on_no: Callable}
func ask(card: Dictionary) -> void:
	_queue.append(card)
	if not _open: _next()

func _next() -> void:
	if _queue.is_empty():
		_open = false; visible = false
		Engine.set_meta("ui_modal", false)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _prev_mouse == Input.MOUSE_MODE_CAPTURED else Input.mouse_mode
		return
	if not _open:
		_prev_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Engine.set_meta("ui_modal", true)
	_open = true; visible = true
	var vp := get_viewport().get_visible_rect().size   # fit small screens, give the code the free height
	_frame.custom_minimum_size.x = minf(700.0, vp.x - 24.0)
	_code.custom_minimum_size.y = clampf(vp.y * 0.34, 90.0, 360.0)
	_current = _queue.pop_front()
	_title.text = _current.title; _text.text = _current.text
	_code.visible = str(_current.get("code", "")) != ""
	_code.text = str(_current.get("code", ""))
	_yes.text = _current.get("yes", "Yes"); _no.text = _current.get("no", "No")
	Sfx.play("pickup")

func _answer(yes: bool) -> void:
	var cb: Variant = _current.get("on_yes") if yes else _current.get("on_no")
	_current = {}
	if cb is Callable: (cb as Callable).call()
	_next()

# --- cards ---------------------------------------------------------------------------------------------------------------------------
func offer(d: Array) -> void:
	var id: int = d[0]
	var what := "blueprint" if d[2] == "bp" else "cartridge"
	ask({"title": "%s offers you a %s" % [d[1], what], "text": "'%s'\n%s\n%d KB.%s" % [d[3], d[5], maxi(1, int(d[4]) / 1024),
			"" if d[2] == "bp" else "\nA cartridge from another player is kept but never runs until the host approves it."],
		"yes": "Accept", "no": "Decline",
		"on_yes": func() -> void: _offer_names[id] = [d[2], d[3]]; Net.to_server(ShareManager.ANSWER, [id, true]),
		"on_no": func() -> void: Net.to_server(ShareManager.ANSWER, [id, false])})

func expects(id: int) -> bool: return _offer_names.has(id)

func _exit_tree() -> void:
	if _open:
		Engine.set_meta("ui_modal", false)
		if _prev_mouse == Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## The file of an accepted offer arrived.
func received(id: int, bytes: PackedByteArray) -> void:
	var info: Array = _offer_names.get(id, ["bp", "Received"])   # callers check expects() first
	_offer_names.erase(id)
	if info[0] == "bp":
		var r := Blueprint.parse(bytes)
		if not r.ok: sc.toast(r.error, true); return
		var img := await BlueprintThumb.render(self, r.bp)
		sc.lib.save_bytes(bytes, str(info[1]), img)
		sc.hold(r.bp, bytes)
		sc.toast("Got the blueprint '%s'. It is in your library and in your hands." % info[1])
		Sfx.play("coin")
	else:
		var r := CartLibrary.save_received(bytes, str(info[1]))
		if not r.ok: sc.toast(str(r.error), true); return
		sc.toast("Got the cartridge '%s'. The host has to approve it before it runs." % info[1]); Sfx.play("coin")
	sc.library_changed.emit()

func world_request(peer: int, name: String) -> void:
	ask({"title": "%s asks for a copy of this world" % name, "text": "They would get the blocks, props, wires and chips as they are now, saved on their computer. They can host it themselves, for example when you have left. Chips in it never get script powers on their side.",
		"yes": "Send a copy", "no": "No",
		"on_yes": func() -> void: Net.to_server(ShareManager.WH_ANSWER, [peer, true]),
		"on_no": func() -> void: Net.to_server(ShareManager.WH_ANSWER, [peer, false])})

func world_arrived(bytes: PackedByteArray) -> void:
	var r := WorldHome.store(bytes, Game.server_name)
	if not r.ok: sc.toast(str(r.error), true); return
	sc.toast("Saved a copy of the world as '%s'. Host it from the Host screen." % str(r.meta.name)); Sfx.play("coin")
	sc.library_changed.emit()

## chips = [[pid, kind, lines]] that came with a paste and wait to start.
func chips(list: Array) -> void:
	var lines := 0
	for e: Array in list: lines += int(e[2])
	var code := ""
	for c: Dictionary in Blueprint.chip_lines(sc.clip):
		code += "-- chip (%d lines) --\n%s\n\n" % [c.lines, c.code]
	var pids := PackedByteArray()
	for e: Array in list: pids.append(int(e[0]) & 0xff); pids.append((int(e[0]) >> 8) & 0xff)
	ask({"title": "%d chip%s came with this blueprint" % [list.size(), "" if list.size() == 1 else "s"],
		"text": "%d lines of script, stopped. Read them below. If you start them they run like any chip of yours: limited, and without the game API, which only the host can give.\nOn this server only you (and admins) can start them." % lines,
		"code": code, "yes": "Start the chips", "no": "Keep them stopped",
		"on_yes": func() -> void: Net.to_server(ShareManager.CHIP_OK, [pids, true]),
		"on_no": func() -> void: Net.to_server(ShareManager.CHIP_OK, [pids, false])})

## The host reads what a cartridge does before its chips may run with the game API.
func approve_cart(c: Cartridge, then: Callable) -> void:
	var code := ""
	for e: Dictionary in Blueprint.chip_lines(c.bp): code += "-- chip (%d lines) --\n%s\n\n" % [e.lines, e.code]
	ask({"title": "Run %s?" % c.title, "text": "By %s. %s\n%s\nOnly approve it if you trust where it came from. You can read the chips below." % [c.author if c.author != "" else "an unknown author", c.desc, c.chip_report()],
		"code": code, "yes": "Approve it", "no": "Cancel",
		"on_yes": func() -> void:
			CartLibrary.approve(c)
			if then.is_valid(): then.call()})
