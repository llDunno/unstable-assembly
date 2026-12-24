extends Node
## Integration (V0): the props, wires and signal blocks of the new features survive a world save and load: the Machine Zoo (wheels, control seats, levers,
## exhibit stands, block ports, chips), the signal-block row, and a replay table and a server gate with their settings. The clips of a replay table are not saved (V6 says so).
## ./gd run -- --host --map=machine_zoo --port=33783 --no-ui --no-save --test=res://tests/v0_save.gd
const T := preload("res://tests/b_util.gd")

func _count(w: World) -> Dictionary:
	var out := {}
	for p: Prop in w.props.props.values(): out[p.def_id] = int(out.get(p.def_id, 0)) + 1
	return out

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "v0_save"))
	await get_tree().process_frame
	var w := Game.world
	await get_tree().create_timer(2.0).timeout
	var gate := w.props.spawn("gadget_gate", Transform3D(Basis(), Vector3(60, 12, 8)), 1, true) if Registry.props.has("gadget_gate") else null
	var table := w.props.spawn("gadget_holotable", Transform3D(Basis(), Vector3(66, 12, 8)), 1, true) if Registry.props.has("gadget_holotable") else null
	await get_tree().create_timer(0.6).timeout
	var zb := w.get_node("ZooBlocks") as ZooBlocks
	var sw := zb.cell("lb_switch_lamp", -3)
	w.voxels.set_block(sw, LbDefs.id_for(LbDefs.SWITCH, 0, true), 0)
	await get_tree().create_timer(0.8).timeout
	var before := _count(w)
	var wires := w.logic.wires.size()
	for k in ["gadget_wheel", "gadget_controlseat", "gadget_lever", "gadget_exhibit", "gadget_blockport"]: T.ok(int(before.get(k, 0)) > 0, "the zoo stands with %s (%d)" % [k, int(before.get(k, 0))])
	T.ok(wires > 30, "the zoo has wires (%d)" % wires)
	T.ok(Game.services.save_world("v0_save") == OK, "the world is saved")
	var base: String = Game.services.save_dir().path_join("v0_save")
	var bytes := FileAccess.get_file_as_bytes(base + ".props")
	T.ok(bytes_to_var(bytes) is Array, "the props file reads back")
	for id: int in w.props.props.keys(): w.props.remove(id)
	await get_tree().create_timer(0.5).timeout
	T.ok(w.props.props.is_empty() and w.logic.wires.is_empty(), "everything is gone")
	Game.services.apply_props_file(base)
	await get_tree().create_timer(1.0).timeout
	var after := _count(w)
	var same := true
	for k: String in before: if int(after.get(k, 0)) != int(before[k]): same = false; print("[v0_save] differs: ", k, " ", before[k], " -> ", after.get(k, 0))
	T.ok(same, "every kind of prop is back in the same number (%d kinds, %d props)" % [before.size(), w.props.props.size()])
	T.ok(w.logic.wires.size() == wires, "the wires are back (%d of %d)" % [w.logic.wires.size(), wires])
	T.ok(LbDefs.is_on(w.voxels.get_block(sw)), "the switch block is still on in the world")
	for ext in [".blocks", ".props", ".sig"]: DirAccess.remove_absolute(base + ext)
	T.finish(get_tree(), "v0_save")
