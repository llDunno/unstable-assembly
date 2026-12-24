class_name SimToolHandler
extends ItemHandler
## Client side of the bucket and the fire starter: sends where the camera looks, shows the model in hand, keeps pouring
## while LMB is held. The server decides what happens (SimTools).
const REPEAT := 0.18
var sim: CellSim
var tool := ""
var _held := [false, false]
var _t := 0.0
var _view: SimToolView

func handles(item: String) -> bool: return item == "tool:bucket" or item == "tool:flint"

func select(item: String) -> void:
	tool = item.get_slice(":", 1)
	_drop()

func deselect() -> void:
	_held = [false, false]
	_drop()

func _drop() -> void:
	if is_instance_valid(_view): _view.queue_free()
	_view = null

func hint(item: String) -> String:
	if item == "tool:bucket": return "LMB pour water (hold to keep pouring)   RMB scoop water up"
	return "LMB set the aimed block, prop or player on fire   RMB snuff flames"

func primary(pressed: bool) -> void:
	_held[0] = pressed
	if pressed: _send("primary"); _t = 0.0

func secondary(pressed: bool) -> void:
	_held[1] = pressed
	if pressed: _send("secondary"); _t = 0.0

func tick(dt: float, _aim: Dictionary) -> void:
	_ensure_view()
	if is_instance_valid(_view): _view.pouring = _held[0] and tool == "bucket"
	if not (_held[0] or _held[1]): return
	_t += dt
	if _t >= REPEAT:
		_t = 0.0
		_send("primary" if _held[0] else "secondary")

func _send(action: String) -> void:
	var cam := sim.world.players.camera()
	if cam == null: return
	Net.to_server(CellSim.TOOL_REQ, [tool, action, cam.global_position, -cam.global_transform.basis.z], Proto.CH_CTRL)
	if is_instance_valid(_view): _view.use()

func _ensure_view() -> void:
	if is_instance_valid(_view) and _view.is_inside_tree(): return
	var cam := sim.world.players.camera()
	if cam == null or tool == "": return
	_view = SimToolView.new()
	_view.build(tool)
	cam.add_child(_view)
