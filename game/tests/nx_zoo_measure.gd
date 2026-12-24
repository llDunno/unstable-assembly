extends Node
## Measures every Machine Zoo machine in an empty world: its bounds at rest and over the whole run of its steps (props sampled every 0.1 s), relative to the plot origin.
## ./gd run -- --host --map=void --port=35361 --no-ui --no-save --test=res://tests/nx_zoo_measure.gd [--zoo_only=lift,tank]
## Prints one line per machine: id rest(min..max x y z) run(min..max x y z) and the controls' reach. Always passes when all were measured.
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo
var _lo := Vector3(INF, INF, INF)
var _hi := Vector3(-INF, -INF, -INF)
var _sampling := false

func _ready() -> void:
	get_tree().create_timer(280.0).timeout.connect(func(): print("[measure] FAIL timeout"); get_tree().quit(1))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	w.players.process_mode = Node.PROCESS_MODE_DISABLED
	if w.players.get("local") is Node: w.players.local.process_mode = Node.PROCESS_MODE_DISABLED
	me = T.player(1, Vector3(0, 0.05, 8))
	me.admin = true
	var ids: Array = ZooMachines.IDS
	var only := str(Config.args.get("zoo_only", ""))
	if only != "": ids = only.split(",")
	for id: String in ids: await _one(id)
	print("[measure] done")
	get_tree().quit(0)

func _box(pids: Array, origin: Vector3) -> Array:
	var lo := Vector3(INF, INF, INF); var hi := Vector3(-INF, -INF, -INF)
	for pid: int in pids:
		var p := w.props.get_prop(pid)
		if p == null: continue
		var s := Registry.prop_size(p.def_id) * 0.5
		var b := p.global_transform.basis
		var ext := (b * Vector3(s.x, 0, 0)).abs() + (b * Vector3(0, s.y, 0)).abs() + (b * Vector3(0, 0, s.z)).abs()
		lo = lo.min(p.global_position - ext - origin); hi = hi.max(p.global_position + ext - origin)
	return [lo, hi]

func _sample(placed: Dictionary, origin: Vector3) -> void:
	while _sampling:
		var b := _box(placed.all, origin)
		_lo = _lo.min(b[0]); _hi = _hi.max(b[1])
		await get_tree().create_timer(0.1).timeout

func _f(v: Vector3) -> String: return "%.1f,%.1f,%.1f" % [v.x, v.y, v.z]

func _one(id: String) -> void:
	var origin := Vector3(0, 0.02, 0)
	me.position = origin + Vector3(60.0, 0.05, 60.0)
	var placed := ZooCheck.place(w, id, origin)
	if not placed.ok: print("[measure] ", id, " PASTE FAIL"); return
	await get_tree().create_timer(0.8).timeout
	var rest := _box(placed.all, origin)
	_lo = rest[0]; _hi = rest[1]
	_sampling = true
	_sample(placed, origin)
	var r: Dictionary = await ZooCheck.run_placed(w, id, origin, me, placed)
	_sampling = false
	await get_tree().process_frame
	print("[measure] %s rest %s .. %s | run %s .. %s | ok=%s" % [id, _f(rest[0]), _f(rest[1]), _f(_lo), _f(_hi), r.ok])
