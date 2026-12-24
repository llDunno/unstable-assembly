class_name HScene
extends Node
## H tests: a canned scene played by a listen host: a pyramid of boxes and barrels, a blast, a bot that watches it.
## Uses the interface's recorder when there is one (ReplayHub), else its own. Emits `finished` at the end.
signal finished
const T_BLAST := 3.0
const T_END := 9.0
var rec: ReplayRecorder
var t := 0.0
var _go := false
var _owns := false
var tower := Vector3.ZERO

func _ready() -> void:
	if Game.me() != null and Game.me().ready: _begin.call_deferred()
	else: Game.session_ready.connect(_begin)

func _begin() -> void:
	await get_tree().create_timer(1.2).timeout
	if ReplayHub.instance != null: rec = ReplayHub.instance.recorder
	else:
		rec = ReplayRecorder.new(); add_child(rec); rec.start(Game.world); _owns = true
	var w := Game.world
	var p := w.players.local.global_position + Vector3(0, 0, -11)
	tower = Vector3(p.x, float(w.voxels.height_at(floori(p.x), floori(p.z))), p.z)
	var ids := ["proto_box_a", "proto_box_a", "proto_barrel_c"]
	var n := 0
	for layer in 5:
		for i in 5 - layer:
			for j in 5 - layer:
				w.props.spawn(ids[(i + j + layer) % 3] if Registry.has_prop(ids[(i + j + layer) % 3]) else "proto_box_a", Transform3D(Basis(Vector3.UP, 0.1 * n), tower + Vector3((i - (4 - layer) * 0.5) * 1.15, 0.6 + layer * 1.05, (j - (4 - layer) * 0.5) * 1.15)))
				n += 1
	var l: LocalController = w.players.local
	l.bot = {"move": Vector2.ZERO, "yaw": 0.0, "pitch": 0.05}
	_go = true

func _physics_process(dt: float) -> void:
	if not _go: return
	t += dt
	var w := Game.world
	if t > T_BLAST and t < T_BLAST + 0.03:
		w.combat.explode(tower + Vector3(0.4, 0.3, 0.4), 7.0, 30.0, 1)
		w.voxels.set_blocks([Vector3i(tower) + Vector3i(2, -1, 1), Vector3i(tower) + Vector3i(1, -1, 2), Vector3i(tower) + Vector3i(2, -1, 2)], 0, 1)
	if t > 1.0 and t < 6.0: w.players.local.bot = {"move": Vector2(0.4 * sin(t), 0.0), "yaw": 0.0, "pitch": 0.1 + 0.05 * sin(t * 0.7)}
	if t > T_END:
		_go = false
		finished.emit()
