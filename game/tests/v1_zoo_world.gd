extends Node
## V1 idea 80: the Machine Zoo world has all thirty machines standing on their plots; the red button puts a machine back; the world fits the prop limit. Listen host.
## ./gd run -- --host --map=machine_zoo --port=33614 --no-ui --no-save --test=res://tests/v1_zoo_world.gd
const T := preload("res://tests/b_util.gd")
var w: World
var zoo: ZooWorld

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "v1_zoo_world"))
	await get_tree().create_timer(2.0).timeout
	w = Game.world
	zoo = w.get_meta("zoo", null)
	T.ok(zoo != null and zoo.plots.size() == 30, "thirty plots (%d)" % (zoo.plots.size() if zoo else -1))
	var total := 0
	var missing := 0
	for id: String in zoo.plots:
		for pid: int in zoo.plots[id].pids:
			total += 1
			if w.props.get_prop(pid) == null: missing += 1
	T.ok(missing == 0 and total > 120, "%d machine props stand (%d missing)" % [total, missing])
	T.ok(w.props.props.size() <= int(Config.sv("max_props_total", 400)) - 40, "the zoo leaves room to build (%d of %d props)" % [w.props.props.size(), int(Config.sv("max_props_total", 400))])
	var want := 0
	for id: String in ZooMachines.IDS: want += (ZooMachines.blueprint(id).wires as Array).size()
	want += ZooBlocks.WIRES
	T.ok(w.logic.wires.size() == want, "every wire of every machine exists (%d of %d)" % [w.logic.wires.size(), want])
	var chips := w.logic.gadgets.values().filter(func(g: Gadget) -> bool: return g.kind == "chip")
	var bad := chips.filter(func(g: Gadget) -> bool: return g.state != Gadget.S_RUN).map(func(g: Gadget) -> String: return "%d: %s %s" % [g.pid, g.state_name(), g.err])
	T.ok(bad.is_empty(), "all %d chips run %s" % [chips.size(), bad])
	# a visitor wrecks the lift; the reset button puts it back
	var plot: Dictionary = zoo.plots["lift"]
	var old_pids: Array = plot.pids.duplicate()
	var pallet: Prop = null
	for pid: int in old_pids:
		var p := w.props.get_prop(pid)
		if p != null and p.def_id == "proto_pallet_small": pallet = p
	var home := pallet.global_position
	var old_pallet := pallet.pid
	pallet.global_position = home + Vector3(8, 3, 0)
	await get_tree().create_timer(0.3).timeout
	var btn: Gadget = w.logic.gadgets[plot.reset]
	T.ok(float(w.logic.gadgets[plot.reset].outs.get("Out", 0.0)) == 0.0, "the reset button is idle")
	w.logic.press(btn, 0.3)
	await get_tree().create_timer(1.0).timeout
	var back: Prop = null
	for pid: int in plot.pids:
		var p2 := w.props.get_prop(pid)
		if p2 != null and p2.def_id == "proto_pallet_small": back = p2
	T.ok(zoo.resets == 1 and back != null and back.pid != old_pallet and back.global_position.distance_to(home) < 0.5, "the button put the lift back (%s)" % [back.global_position if back else "gone"])
	T.ok(old_pids.all(func(pid: int) -> bool: return w.props.get_prop(pid) == null), "the wrecked copy is gone")
	# a vehicle that has left its plot is put back after a while, unless somebody holds it
	await _stray_checks()
	# the blueprint library carries the machines
	var lib := BlueprintLibrary.new()
	var dir := "user://v1_zoo_lib"
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir): DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(f)))
	var n := lib.seed_stock(dir)
	T.ok(n >= 30 and FileAccess.file_exists(dir.path_join("zoo_vending.byb")), "the machines are in the blueprint library (%d files)" % n)
	# an older library (only the robots seeded) gets the zoo once, and a deleted file stays deleted
	for f in DirAccess.get_files_at(dir): if f.begins_with("zoo_"): DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(f)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join("robot_hunter.byb")))   # deleted by the player before the zoo existed
	var m := FileAccess.open(dir.path_join(".stock_v1"), FileAccess.WRITE); m.store_string("stock blueprints were added once\n"); m.close()
	T.ok(lib.seed_stock(dir) >= 30 and lib.seed_stock(dir) == 0, "an older library is topped up once")
	T.ok(not FileAccess.file_exists(dir.path_join("robot_hunter.byb")), "a robot deleted before the upgrade stays deleted")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join("zoo_lift.byb")))
	T.ok(lib.seed_stock(dir) == 0 and not FileAccess.file_exists(dir.path_join("zoo_lift.byb")), "a deleted machine does not come back")
	for f in DirAccess.get_files_at(dir): DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(f)))
	T.finish(get_tree(), "v1_zoo_world")

func _loose(id: String) -> Array[Prop]:
	var out: Array[Prop] = []
	for pid: int in zoo.plots[id].pids:
		var p := w.props.get_prop(pid)
		if p != null and not p.freeze: out.append(p)
	return out

func _stray_checks() -> void:
	var id := "sofa_car"
	var plot: Dictionary = zoo.plots[id]
	var home := Vector3.ZERO
	var parts := _loose(id)
	T.ok(parts.size() >= 3 and not zoo.is_stray(plot), "the sofa car stands on its plot with %d loose parts" % parts.size())
	for p in parts: home += p.global_position
	home /= float(parts.size())
	var old: Array = plot.pids.duplicate()
	zoo.return_after = 1.5
	var r0 := int(zoo.returned.get(id, 0))
	# held: it drives (or is carried) off, but somebody holds a part: it stays where it is
	for p in parts: p.global_position += Vector3(40, 0, 0)
	parts[0].held_by = 77
	await get_tree().create_timer(3.0).timeout
	T.ok(int(zoo.returned.get(id, 0)) == r0 and zoo.plots[id].pids == old and not zoo.is_stray(plot), "a machine somebody holds is left alone (returned %d)" % (int(zoo.returned.get(id, 0)) - r0))
	# let go: after the waiting time it is back, as a fresh copy on the plot
	parts[0].held_by = 0
	await get_tree().create_timer(4.0).timeout
	var back := _loose(id)
	var mid := Vector3.ZERO
	for p in back: mid += p.global_position
	mid /= float(maxi(1, back.size()))
	T.ok(int(zoo.returned.get(id, 0)) == r0 + 1 and old.all(func(pid: int) -> bool: return w.props.get_prop(pid) == null), "the stray sofa car was put back (returned %d)" % (int(zoo.returned.get(id, 0)) - r0))
	T.ok(back.size() == parts.size() and mid.distance_to(home) < 1.0, "and stands on its plot again (%.2f m from home)" % mid.distance_to(home))
	# a machine that stays on its plot is never touched
	await get_tree().create_timer(3.0).timeout
	T.ok(int(zoo.returned.get(id, 0)) == r0 + 1, "a machine on its plot is left alone")
	zoo.return_after = ZooWorld.RETURN_AFTER
