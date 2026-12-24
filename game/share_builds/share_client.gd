class_name BuildShareClient
extends Node
## OWNER L2. Client side of sharing: the selection and the held blueprint, the library on this computer, uploads and downloads,
## the Blueprint tool, the workshop panel, offers and approvals and the signal x-ray. One per world.
signal selection_changed
signal clip_changed
signal result(token: int, ok: bool, text: String)
signal library_changed

var mgr: ShareManager
var world: World
var lib := BlueprintLibrary.new()
var panel: SharePanel
var popups: SharePopups
var xray: XRayView
var handler: BlueprintHandler
var selected := {}                 ## pid -> true
var box_min := Vector3i.ZERO
var box_max := Vector3i(-1, -1, -1)
var clip := {}                     ## the blueprint in hand
var clip_bytes := PackedByteArray()
var clip_ready := false            ## the server holds it (clip_token)
var clip_token := 0
var paste_frozen := false
var xray_on := false
var world_wanted := false          ## a copy of the world was asked for: only then may one arrive
var _token := 1
var _pending := {}                 ## token -> Callable(bp, bytes) waiting for a copy
var _asm := {}                     ## "kind:id" -> {count, parts}
var _toasts: Toasts
var _waiters := {}                 ## token -> Callable(ok) waiting for the server to accept an upload

func setup(m: ShareManager) -> void:
	mgr = m; world = m.world
	Net.on_client(ShareManager.SEL_RES, _on_sel)
	Net.on_client(ShareManager.DATA, _on_data)
	Net.on_client(ShareManager.RESULT, _on_result)
	Net.on_client(ShareManager.OFFER, _on_offer)
	Net.on_client(ShareManager.WH_ASK, _on_wh_ask)
	Net.on_client(ShareManager.WH_INFO, _on_wh_info)
	Net.on_client(ShareManager.XRAY, _on_xray)
	if not InputMap.has_action("xray"):
		InputSetup.bind_key("xray", int(Config.setting("bind_xray", KEY_BACKSLASH)))
	handler = BlueprintHandler.new(); handler.setup(self)
	world.add_handler(handler)
	world.handlers.erase(handler); world.handlers.push_front(handler)   # before the generic "tool:" handler
	panel = SharePanel.new(); panel.name = "Panel"; add_child(panel); panel.setup(self)
	popups = SharePopups.new(); popups.name = "Popups"; add_child(popups); popups.setup(self)
	xray = XRayView.new(); xray.name = "XRay"; world.add_child(xray); xray.setup(self)
	get_window().files_dropped.connect(_files_dropped)

func _on_offer(d: Array) -> void: popups.offer(d)
func _on_wh_ask(d: Array) -> void: popups.world_request(d[0], d[1])
func _on_wh_info(d: Array) -> void: toast(d[1], not d[0])
func _on_xray(d: Array) -> void: xray.on_data(d[0])


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("xray") and not e.is_echo() and not Engine.get_meta("ui_modal", false) and get_viewport().gui_get_focus_owner() == null:
		set_xray(not xray_on)

## A message in the toast slot (top of the left rail).
func toast(text: String, error := false) -> void:
	var slot := Toasts.in_slot()   # the toast slot of the screen: it cannot overlap anything
	if slot != null:
		slot.toast(text, 6.0 if error else 3.5, BYTheme.RED if error else BYTheme.TEXT)
		Sfx.play("error" if error else "click")
		return
	if _toasts == null:   # no screen, or a menu is open over it: a layer of its own
		var layer := CanvasLayer.new(); layer.layer = 62; add_child(layer)
		var root := Control.new(); UIKit.full_rect(root); root.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.theme = BYTheme.build(); layer.add_child(root)
		_toasts = Toasts.new()
		_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 24)
		_toasts.position.y += 130
		root.add_child(_toasts)
	_toasts.toast(text, 6.0 if error else 3.5, BYTheme.RED if error else BYTheme.TEXT)
	Sfx.play("error" if error else "click")

func set_xray(on: bool) -> void:
	xray_on = on
	Net.to_server(ShareManager.XRAY_SUB, [on])
	xray.set_active(on)
	toast("Signal x-ray %s." % ("on: wires pulse and show their values" if on else "off"))

# --- selection ----------------------------------------------------------------------------------------------------------
func select_contraption(pid: int) -> void: Net.to_server(ShareManager.SEL_REQ, [pid])

func _on_sel(d: Array) -> void:
	for pid in ShareManager.unpack_pids(d[0]):
		selected[pid] = true
	_apply_highlight()
	selection_changed.emit()

func clear_selection() -> void:
	for pid: int in selected.keys():
		var p := world.props.get_prop(pid)
		if p != null and p.highlight() == 2: p.set_highlight(0)
	selected.clear(); box_min = Vector3i.ZERO; box_max = Vector3i(-1, -1, -1)
	selection_changed.emit()

func has_box() -> bool: return Blueprint.has_box(box_min, box_max)

func set_box(a: Vector3i, b: Vector3i) -> void:
	box_min = a.min(b); box_max = a.max(b)
	var cap := Vector3i.ONE * (Blueprint.MAX_BOX - 1)
	box_max = box_max.min(box_min + cap)
	selection_changed.emit()

func _apply_highlight() -> void:
	for pid: int in selected.keys():
		var p := world.props.get_prop(pid)
		if p == null: selected.erase(pid)
		elif p.highlight() == 0 or p.highlight() == 3: p.set_highlight(2)

func selection_text() -> String:
	var parts: Array[String] = []
	if not selected.is_empty(): parts.append("%d prop%s" % [selected.size(), "" if selected.size() == 1 else "s"])
	if has_box():
		var s := box_max - box_min + Vector3i.ONE
		parts.append("blocks %dx%dx%d" % [s.x, s.y, s.z])
	return ", ".join(parts) if not parts.is_empty() else "nothing selected"

# --- copy ---------------------------------------------------------------------------------------------------------------
## Asks the server for a copy of the selection. done(bp, bytes) runs when it arrives.
func request_copy(done: Callable, absolute := false) -> void:
	if selected.is_empty() and not has_box(): toast("Select something first: click a contraption, or switch to blocks with R and click two corners.", true); return
	var t := _next_token()
	_pending[t] = done
	var pids := PackedByteArray()
	for pid: int in selected.keys():
		pids.append(pid & 0xff); pids.append((pid >> 8) & 0xff)
	var bmin := box_min if has_box() else Blueprint.NO_BOX[0]
	var bmax := box_max if has_box() else Blueprint.NO_BOX[1]
	Net.to_server(ShareManager.CAP_REQ, [t, pids, bmin, bmax, absolute])

## The token the next upload will get.
func peek_token() -> int: return _token + 1

func _next_token() -> int:
	_token += 1
	return _token

func hold(bp: Dictionary, bytes: PackedByteArray) -> void:
	clip = bp; clip_bytes = bytes; clip_ready = false; clip_token = 0
	clip_changed.emit()

func has_clip() -> bool: return not clip.is_empty()

# --- files in chunks ----------------------------------------------------------------------------------------------------------
## Sends a file to the server; returns its token. done(ok) is called when the server has accepted it (it is registered first: on a
## listen host the answer comes back before this function returns).
func upload(kind: String, bytes: PackedByteArray, done := Callable()) -> int:
	var t := _next_token()
	if done.is_valid(): _waiters[t] = done
	var count := maxi(1, ceili(bytes.size() / float(ShareManager.CHUNK)))
	for i in count: Net.to_server(ShareManager.UP, [kind, t, i, count, bytes.slice(i * ShareManager.CHUNK, (i + 1) * ShareManager.CHUNK)])
	return t

## Puts the held blueprint on the server (once) and calls done(true) when it can be pasted.
func ensure_uploaded(done: Callable) -> void:
	if clip_ready: done.call(true); return
	clip_token = peek_token()
	upload("bp", clip_bytes, done)

## The held blueprint becomes a Ghost Plan at this place (plans/plan_manager.gd).
func plan_at(pos: Vector3, yaw: float) -> void:
	if not clip_ready: return
	Net.to_server(PlanManager.NEW, [clip_token, pos, yaw, str(clip.get("name", ""))])

func paste_at(pos: Vector3, yaw: float) -> void:
	if not clip_ready: return
	Net.to_server(ShareManager.PASTE, [clip_token, pos, yaw, paste_frozen])

func _on_data(d: Array) -> void:
	var key := "%s:%d" % [d[0], d[1]]
	var a: Dictionary = _asm.get_or_add(key, {"count": d[3], "parts": {}})
	a.parts[d[2]] = d[4]
	if a.parts.size() < a.count: return
	_asm.erase(key)
	var bytes := PackedByteArray()
	for i in a.count: bytes.append_array(a.parts[i])
	match d[0]:
		"capture":
			var cb: Variant = _pending.get(d[1])
			_pending.erase(d[1])
			var r := Blueprint.parse(bytes)
			if not r.ok: toast(r.error, true); return
			if cb is Callable: (cb as Callable).call(r.bp, bytes)
		"offer": if popups.expects(d[1]): popups.received(d[1], bytes)
		"world":
			if not world_wanted: return
			world_wanted = false
			popups.world_arrived(bytes)

func _on_result(d: Array) -> void:
	var token: int = d[0]
	match token:
		-1: panel.open_tab(str(d[2])); return
		-2:
			var arg := str(d[2])
			set_xray(not xray_on if arg == "" else arg == "on")
			return
		0: toast(d[2], not d[1]); return
	var chips: Array = d[3]
	var quiet: bool = d[1] and (d[2] as String).begins_with("Ready:") and _waiters.has(token)
	if not quiet and d[2] != "": toast(d[2], not d[1])
	if d[1] and not chips.is_empty(): popups.chips(chips)
	if not d[1] and token == clip_token: clip_ready = false
	if _waiters.has(token):
		var w: Callable = _waiters[token]
		_waiters.erase(token)
		if d[1] and token == clip_token: clip_ready = true
		w.call(d[1])
	result.emit(token, d[1], d[2])

# --- files and the clipboard -------------------------------------------------------------------------------------------------------
## Reads a "BYB1:" text (or a path) into bytes; returns {ok, bp, bytes, error}.
func read_code(text: String) -> Dictionary:
	var bytes := Blueprint.from_code(text)
	if bytes.is_empty(): return {"ok": false, "error": "There is no blueprint code in the text."}
	var r := Blueprint.parse(bytes)
	r["bytes"] = bytes
	return r

func read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {"ok": false, "error": "That file is not there."}
	var bytes := FileAccess.get_file_as_bytes(path)
	var r := Blueprint.parse(bytes)
	r["bytes"] = bytes
	return r

func _files_dropped(files: PackedStringArray) -> void:
	for f in files:
		if f.get_extension().to_lower() == "byb":
			var r := read_file(f)
			if not r.ok: toast(r.error, true); continue
			var name: String = str(r.bp.name) if str(r.bp.name) != "" else f.get_file().get_basename()
			if lib.save_bytes(r.bytes, name) != "": toast("Added the blueprint '%s' to your library." % name); library_changed.emit()
		elif f.get_extension().to_lower() == "byc":
			var r := CartLibrary.save_received(FileAccess.get_file_as_bytes(f), f.get_file().get_basename())
			toast("Added the cartridge '%s'. It needs the host's approval before it runs." % (r.cart as Cartridge).title if r.ok else str(r.error), not r.ok)
			library_changed.emit()
