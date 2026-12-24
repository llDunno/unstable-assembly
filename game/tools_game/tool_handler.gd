class_name ToolHandler
extends ItemHandler
## OWNER B. Client side of every "tool:*" item: turns input into TOOL_REQ / TOOL_AIM messages and shows a viewmodel.
const AIM_HZ := 30.0
var world: World
var tool := ""
var holding := false     ## physgun: LMB is down on a prop
var dist := 5.0
var paint_index := 1     ## 1..16
var view: ToolView
var aim_override := {}   ## {from, dir}: tests and scripted cameras use this instead of the camera
var _from := Vector3.ZERO
var _dir := Vector3.FORWARD
var _aim_t := 0.0
var _grace := 0.0
var _btn := false        ## the main button is down
var _last_hit := {}
var _instant := {}       ## action -> process frame of the answer given straight from the input event
var input_frame := -1    ## process frame of the latest answer given from an input event (tests)

func handles(item: String) -> bool: return item.begins_with("tool:")

func select(item: String) -> void:
	tool = item.get_slice(":", 1)
	holding = false
	_drop_view()

func deselect() -> void:
	_btn = false
	if world.tools.feedback: world.tools.feedback.deselect()
	if holding or (tool == "gravgun" and world.tools.local_hold != 0): _send("release", {})
	holding = false
	_drop_view()

func _drop_view() -> void:
	if is_instance_valid(view): view.queue_free()
	view = null

## The answer to a click comes from here, in the frame of the key press, not from the physics tick that sends it.
func _input(ev: InputEvent) -> void:
	if tool == "" or world == null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or ev.is_echo() or not ev.is_pressed(): return
	var action := "primary" if ev.is_action_pressed("primary") else ("secondary" if ev.is_action_pressed("secondary") else ("reload" if ev.is_action_pressed("reload") else ""))
	if action == "" or Game.item() != "tool:" + tool: return
	var l := world.players.local
	if l == null or not l.alive or l.seat != null or l.frozen: return
	_react(action, _last_hit, true)

func _react(action: String, hit: Dictionary, instant := false) -> void:
	var fb := world.tools.feedback
	if fb == null: return
	var frame := Engine.get_process_frames()
	if not instant and frame - int(_instant.get(action, -1000)) <= 3:
		_instant.erase(action); return   # the input event has answered this press already
	if instant: _instant[action] = frame; input_frame = frame
	_update_vectors()
	fb.react(tool, action, hit, view if is_instance_valid(view) else null, _from, _dir)

## The hint line under the item name: short, one or two lines, written with LMB / RMB / {action}; ToolKeys.words turns that into plain words
## from the controls the player really has ("Left click", or "F" when the main button is rebound to F).
func hint(item: String) -> String:
	return ToolKeys.words(_hint(item.get_slice(":", 1)))

func _hint(t: String) -> String:
	match t:
		"physgun": return "LMB grab   Wheel distance   RMB freeze\nHold {reload} + mouse: turn (Shift snaps)   {reload}: thaw connected"
		"gravgun": return "LMB punt   RMB pick up / drop"
		"weld": return "LMB on two props to weld   {reload} cancel"
		"rope": return "LMB on two points to tie a rope   {reload} cancel"
		"axis": return "LMB on two props to add a hinge   {reload} cancel"
		"thruster": return "LMB place thruster   Hold {thrust} to fire"
		"remover": return "LMB remove prop   RMB remove its welds and ropes"
		"paint": return "LMB paint   RMB clear paint   {reload} next colour"
	return ""

func muzzle_pos() -> Vector3:
	if is_instance_valid(view) and view.is_inside_tree(): return view.muzzle.global_position
	_update_vectors()
	return _from + _dir * 0.4 + Vector3(0.2, -0.2, 0)

func _update_vectors() -> void:
	if not aim_override.is_empty():
		_from = aim_override.from; _dir = (aim_override.dir as Vector3).normalized(); return
	var cam := world.players.camera()
	if cam != null:
		_from = cam.global_position; _dir = -cam.global_transform.basis.z
		return
	var la := world.players.local_aim()
	if not la.is_empty(): _from = la.from; _dir = la.dir

## The prop or block under the crosshair, up to tool range.
func ray() -> Dictionary:
	_update_vectors()
	return world.aim(_from, _dir, PropNet.TOOL_RANGE, Layers.WORLD | Layers.PROPS)

func _send(action: String, hit: Dictionary) -> void:
	var pid: int = hit.get("ref", 0) if hit.get("kind", "") == "prop" else 0
	var f := float(paint_index) if tool == "paint" else 1.0
	Net.to_server(PropNet.TOOL_REQ, [tool, action, pid, hit.get("pos", Vector3.ZERO), hit.get("normal", Vector3.UP), f])

func primary(pressed: bool) -> void:
	_btn = pressed
	if tool == "physgun":
		if pressed:
			var h := ray()
			_react("primary", h)
			if h.get("kind", "") == "prop":
				holding = true; _grace = 0.6; dist = clampf(h.dist, 1.2, PropNet.TOOL_RANGE)
				_send("primary", h)
		elif holding:
			holding = false; _send("release", {})
		return
	if pressed:
		var h := ray()
		_react("primary", h)
		_send("primary", h)

func secondary(pressed: bool) -> void:
	if not pressed: return
	if tool == "physgun" and holding: holding = false
	var h := ray()
	_react("secondary", h)
	_send("secondary", h)

func reload(pressed: bool) -> void:
	if not pressed or holding: return   # while a prop is held, R turns it (player/carry.gd)
	var h := ray()
	_react("reload", h)
	if tool == "paint":
		paint_index = paint_index % Prop.PALETTE.size() + 1
		if is_instance_valid(view): view.set_accent(Prop.PALETTE[paint_index - 1])
		return
	_send("reload", h)

func wheel(dir: int) -> bool:
	if tool == "physgun" and holding:
		var old := dist
		dist = clampf(dist * pow(1.12, dir), 1.2, PropNet.TOOL_RANGE)
		if world.tools.feedback: world.tools.feedback.wheel_cue(view if is_instance_valid(view) else null, dir, dist, dist != old)   # the tool answers the wheel at once
		return true
	return false

## The gravity gun's punt has a window the server enforces (ToolServer.PUNT_CD_MS); a click just before it ends is kept by the controller.
func ready_in(b: int) -> float:
	var f: ToolFeedback = world.tools.feedback if world.tools != null else null
	return maxf(float(f._punt_until - Time.get_ticks_msec()) * 0.001, 0.0) if tool == "gravgun" and b == 0 and f != null else 0.0
func tick(dt: float, _aim: Dictionary) -> void:
	_ensure_view()
	_last_hit = ray()
	if world.tools.feedback: world.tools.feedback.tick(tool, _last_hit, view if is_instance_valid(view) else null, _from, _dir, _btn, dt)
	if holding:
		_grace -= dt
		if _grace <= 0.0 and world.tools.local_hold == 0: holding = false
	if holding or (tool == "gravgun" and world.tools.local_hold != 0):
		_aim_t += dt
		if _aim_t >= 1.0 / AIM_HZ or Net.is_server():
			_aim_t = 0.0
			_update_vectors()
			Net.to_server(PropNet.TOOL_AIM, [_dir, dist], Proto.CH_INPUT)

func _ensure_view() -> void:
	if is_instance_valid(view) and view.is_inside_tree(): return
	var cam := world.players.camera()
	if cam == null or tool == "": return
	view = ToolView.new()
	view.build(tool)
	cam.add_child(view)
	if tool == "paint": view.set_accent(Prop.PALETTE[paint_index - 1])
