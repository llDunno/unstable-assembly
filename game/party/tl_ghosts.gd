class_name TlGhosts
extends Node3D
## Team V5, Time Loop Co-op, client: the recordings of earlier loops drawn as translucent copies of the players who made them. They follow the
## loop clock the server sent (TL_GHOSTS) and stand where their recording ends. Nothing here touches the game state: the server decides what
## a ghost presses.
const TINT := Color(0.95, 0.65, 0.25)
const YOUNG_LOOP := 3.0   ## seconds of a loop in which an echo closer than 1.6 m to the eye is not drawn (it is still on the start pad)

var lt := 0.0
var _rows: Array = []              ## [peer, name, PackedFloat32Array]
var _av: Array[Avatar] = []
var _last: Array[Vector3] = []
var _tint_t := 0.0

func set_ghosts(rows: Array, at: float) -> void:
	lt = at
	_rows = rows.map(func(r: Array): return [r[0], r[1], TimeLoopMode.unpack(r[2])])
	while _av.size() > _rows.size(): _av.pop_back().queue_free(); _last.pop_back()
	while _av.size() < _rows.size():
		var a := Avatar.new(); add_child(a); a.show_tag = true
		_av.append(a); _last.append(Vector3.ZERO)
	for i in _rows.size():
		var r: Array = _rows[i]
		_av[i].set_view(WardrobeHub.view(int(r[0])), 1)
		_av[i].set_label("%s (echo)" % r[1], TINT)
		_last[i] = TimeLoopMode.ghost_pos(r[2], lt)
		_av[i].position = _last[i]
	_tint_t = 0.0

func count() -> int: return _rows.size()

func _process(dt: float) -> void:
	lt += dt / maxf(Config.rule_scale, 0.001)
	_tint_t -= dt
	var cam := get_viewport().get_camera_3d()
	for i in _rows.size():
		var data: PackedFloat32Array = _rows[i][2]
		var pos := TimeLoopMode.ghost_pos(data, lt)
		var vel := (pos - _last[i]) / maxf(dt, 0.0001)
		if vel.length() > 30.0: vel = Vector3.ZERO     # a restart or a fall back to the start
		_last[i] = pos
		var n := data.size() / 4
		var yaw := data[mini(int(lt * TlRooms.SAMPLE_HZ), n - 1) * 4 + 3] if n > 0 else 0.0
		var flags := PMsg.F_ALIVE | (PMsg.F_GROUND if absf(vel.y) < 2.5 else 0)
		_av[i].position = pos
		var off := Vector3(99, 0, 0) if cam == null else cam.global_position - pos
		var inside := Vector2(off.x, off.z).length() < 0.5   # the eye is in the body
		_av[i].visible = not inside and (lt >= YOUNG_LOOP or (off + Vector3.DOWN).length() > 1.6)   # an echo that stands where the eye is would fill the picture (every loop starts on the pad); later one that shares a plate with you stays in view
		_av[i].update_motion(dt, vel, yaw, 0.0, flags)
		if _tint_t <= 0.0: _ghostly(_av[i])
	if _tint_t <= 0.0: _tint_t = 1.0

func _ghostly(n: Node) -> void:
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false): m.transparency = 0.55
