extends SceneTree
## Dev tool: bakes the factory prop models into assets/factory/models/*.tscn (crate and heap per item, one model per machine). Run again
## after adding an item or a machine.  ./gd run --script res://tools_dev/gen_factory.gd     (then ./gd import)
const OUT := "res://assets/factory/models/"

func _init() -> void:
	_run.call_deferred()

func _own(n: Node, owner_: Node) -> void:
	for c in n.get_children():
		c.owner = owner_
		_own(c, owner_)

func _save(node: Node3D, file: String) -> int:
	_own(node, node)
	var ps := PackedScene.new()
	var err := ps.pack(node)
	if err != OK: return err
	err = ResourceSaver.save(ps, OUT + file + ".tscn")
	node.free()
	return err

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	FactoryItems.ensure(); Recipes.ensure()
	var n := 0
	var bad := 0
	var only := ""   # --only=press bakes just that machine (the rest of the models stay as they are)
	for a in OS.get_cmdline_user_args(): if a.begins_with("--only="): only = a.trim_prefix("--only=")
	if only != "":
		for kind in only.split(","):
			if _save(FactoryModels.machine_model(kind), "machine_" + kind) != OK: bad += 1
			n += 1
		print("[gen_factory] %d models, %d failed" % [n, bad])
		quit(0 if bad == 0 else 1)
		return
	for id in FactoryItems.ids():
		for e: Array in [["crate_" + id, FactoryModels.crate_model(id)], ["heap_" + id, FactoryModels.heap_model(id)]]:
			if _save(e[1], e[0]) != OK: bad += 1
			n += 1
	if _save(FactoryModels.crate_model("coal"), "crate") != OK: bad += 1
	if _save(FactoryModels.heap_model("coal"), "heap") != OK: bad += 1
	for kind in Recipes.machines:
		if _save(FactoryModels.machine_model(kind), "machine_" + kind) != OK: bad += 1
		n += 1
	if _save(FactoryModels.machine_model("bin"), "machine") != OK: bad += 1
	print("[gen_factory] %d models, %d failed" % [n, bad])
	quit(0 if bad == 0 else 1)
