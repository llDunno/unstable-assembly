extends Node
## V1 idea 80: every machine of the Machine Zoo is pasted into an empty world and run one by one: a visitor does what the label says and the machine must do it.
## ./gd run -- --host --map=void --port=33610 --no-ui --no-save --zoo_part=1 --test=res://tests/v1_zoo.gd     (parts 1, 2, 3 of ten machines; no part = structure checks only)
## `--zoo_only=lift` runs one machine.
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "v1_zoo"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	w.players.process_mode = Node.PROCESS_MODE_DISABLED
	if w.players.get("local") is Node: w.players.local.process_mode = Node.PROCESS_MODE_DISABLED
	me = T.player(1, Vector3(0, 0.05, 8))
	me.admin = true
	var part := int(Config.args.get("zoo_part", 0))
	var only := str(Config.args.get("zoo_only", ""))
	var ids: Array = ZooMachines.IDS
	if part == 0 and only == "":
		_structure()
		ids = []
	if only != "": ids = only.split(",")
	elif part > 0: ids = ZooMachines.IDS.slice((part - 1) * 10, part * 10)
	for id: String in ids:
		var r: Dictionary = await ZooCheck.run(w, id, Vector3(0, 0.02, 0), me)
		T.ok(r.ok, "%s: %s (%d steps)" % [id, "works" if r.ok else "; ".join(r.fails), r.steps])
	T.finish(get_tree(), "v1_zoo")

## Same parts, joints, wires and chip code (positions come back rounded to 0.1 mm).
func _same(a: Dictionary, b: Dictionary) -> bool:
	if a.props.size() != b.props.size() or a.cons.size() != b.cons.size() or a.wires.size() != b.wires.size(): return false
	for i in a.props.size():
		if a.props[i].d != b.props[i].d or str(a.props[i].get("l", {}).get("code", "")) != str(b.props[i].get("l", {}).get("code", "")): return false
		for k in 3: if absf(float(a.props[i].x[k]) - float(b.props[i].x[k])) > 0.001: return false
	return a.wires == b.wires and Blueprint.summary(a) == Blueprint.summary(b)

func _structure() -> void:
	var ids: Array = ZooMachines.IDS
	T.ok(ids.size() == 30, "thirty machines (%d)" % ids.size())
	var seen := {}
	for id: String in ids: seen[id] = true
	T.ok(seen.size() == 30, "no id twice")
	var titles := {}
	for id: String in ids:
		var bp := ZooMachines.blueprint(id)
		T.ok(not bp.is_empty() and (bp.props as Array).size() >= 2 and (bp.wires as Array).size() >= 1, "%s makes a blueprint of %s" % [id, Blueprint.summary(bp) if not bp.is_empty() else "nothing"])
		T.ok(ZooMachines.title(id).length() <= 24 and ZooMachines.note(id).length() <= 90, "%s has a short label" % id)
		titles[ZooMachines.title(id)] = true
		T.ok(not ZooMachines.steps(id).is_empty(), "%s has steps that prove it works" % id)
		var back := Blueprint.parse(Blueprint.encode(bp))
		T.ok(back.ok and _same(back.bp, bp), "%s survives being saved and loaded as a blueprint file" % id)
	T.ok(titles.size() == 30, "every label is different")
	T.ok(ids.any(func(i: String) -> bool: return "gadget_wheel" in str(ZooMachines.blueprint(i))) and ids.any(func(i: String) -> bool: return "gadget_exhibit" in str(ZooMachines.blueprint(i))), "wheels and the exhibit stand are among them")
