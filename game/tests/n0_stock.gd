extends Node
## Integration (N0): the stock blueprints (the three house robots) are valid, paste into a world as real contraptions, and are seeded into a
## library folder exactly once.
## ./gd run -- --host --map=void --port=32883 --no-ui --no-save --test=res://tests/n0_stock.gd
const T := preload("res://tests/b_util.gd")
var w: World

func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "n0_stock"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	await _run()
	T.finish(get_tree(), "n0_stock")

func _run() -> void:
	var all := StockBlueprints.all()
	T.ok(all.size() == 3 + ZooMachines.IDS.size(), "three robots and the zoo's machines (%d)" % all.size())
	var at := Vector3(20, 0.3, 20)
	T.player(1, Vector3(20, 0.05, 30))
	for e: Dictionary in all.slice(0, 3):
		var bytes := Blueprint.encode(e.bp)
		var r := Blueprint.parse(bytes)
		T.ok(r.ok, "%s parses after encoding (%d bytes)" % [e.slug, bytes.size()])
		var before := w.props.props.size()
		var p := Blueprint.paste(w, r.bp, 1, at, 0.0)
		T.ok(p.ok and p.pids.size() == (r.bp.props as Array).size(), "%s pastes: %s" % [e.slug, str(p.get("text", ""))])
		await get_tree().create_timer(0.3).timeout
		var chips := 0
		for pid: int in p.pids: if w.logic.gadgets.has(pid) and (w.logic.gadgets[pid] as Gadget).kind == "chip": chips += 1
		T.ok(chips == 1, "%s carries its chip" % e.slug)
		for pid: int in p.pids: w.props.remove(pid)
		await get_tree().create_timer(0.2).timeout
		T.ok(w.props.props.size() <= before, "%s is removed again" % e.slug)
	# seeding: once
	var dir := "user://n0_stock_test"
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir): DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(f)))
	var lib := BlueprintLibrary.new()
	T.ok(lib.seed_stock(dir) == all.size(), "the first seed writes every file")
	T.ok(lib.seed_stock(dir) == 0, "the second writes nothing")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join("robot_hunter.byb")))
	T.ok(lib.seed_stock(dir) == 0 and not FileAccess.file_exists(dir.path_join("robot_hunter.byb")), "a deleted one does not come back")
	T.ok(Blueprint.parse(FileAccess.get_file_as_bytes(dir.path_join("robot_dodger.byb"))).ok, "a seeded file is a valid blueprint")
	var rows: Array = [{"slug": "zoo_lift", "stamp": 900}, {"slug": "my_old_house", "stamp": 100}, {"slug": "robot_hunter", "stamp": 950}, {"slug": "my_new_tower", "stamp": 500}]
	BlueprintLibrary.order(rows)
	T.ok(rows.map(func(r: Dictionary) -> String: return r.slug) == ["my_new_tower", "my_old_house", "robot_hunter", "zoo_lift"], "the library lists the player's own first (newest first), the stock ones after them: %s" % str(rows.map(func(r: Dictionary) -> String: return r.slug)))
	T.ok(StockBlueprints.is_stock_slug("zoo_lift") and StockBlueprints.is_stock_slug("robot_dodger") and not StockBlueprints.is_stock_slug("zoo_mine") and not StockBlueprints.is_stock_slug("lift"), "stock slugs are told from the player's own")
	for f in DirAccess.get_files_at(dir): DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(f)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
