extends Node
## The host screen with cartridges and a world copy, the approval card, and the end-of-round vote with a cartridge in it.
##   ./gd shot 40 -- --no-save --test=res://tests/l2_shot_menu.gd --shots=<folder>
var dir := ""
func _ready() -> void:
	dir = Config.args.get("shots", ProjectSettings.globalize_path("res://").path_join("../deliver"))
	DirAccess.make_dir_recursive_absolute(dir)
	get_tree().create_timer(35.0).timeout.connect(func(): print("[l2m] FAIL timeout"); get_tree().quit(1))
	await _wait(2.5)
	var ui: Node = null
	for n in get_tree().root.get_children():
		for k in n.get_children():
			if k.get("host") is HostDialog: ui = k
	if ui == null: print("[l2m] FAIL no ui"); get_tree().quit(1); return
	# a world copy and an outside cartridge, so that both show
	var made: Array[String] = []
	var dirp: String = Game.services.save_dir()
	for ext in [".blocks", ".props"]:
		var f := FileAccess.open(dirp.path_join("home_demo" + ext), FileAccess.WRITE); f.store_buffer(PackedByteArray([1])); f.close(); made.append(dirp.path_join("home_demo" + ext))
	var mf := FileAccess.open(dirp.path_join("home_demo.meta"), FileAccess.WRITE)
	mf.store_string(JSON.stringify({"name": "Alex's world", "map": "town", "mode": "sandbox", "server": "Alex", "time": 1, "props": 42})); mf.close(); made.append(dirp.path_join("home_demo.meta"))
	var koth := CartLibrary.find("koth")
	var doc := Cartridge.document({"title": "Tower Tag", "desc": "Climb the tower, tag the king. From a friend.", "author": "Robin", "map": "flatgrass", "min": 2, "max": 8, "teams": true}, koth.bp)
	var recv := CartLibrary.save_received(Cartridge.encode(doc), "tower_tag")
	made.append(recv.cart.path)
	ui._show_menu(ui.host)
	await _wait(0.5)
	var h: HostDialog = ui.host
	h._map.selected = h._maps.find("flatgrass"); h._fill_modes()
	h._mode.selected = h._modes.find("cart:tower_tag"); h._describe()
	await _wait(0.4)
	await _snap("host_cartridge")
	h._world.selected = 1; h._pick_world(1)
	await _wait(0.4)
	await _snap("host_world_copy")
	h._world.selected = 0; h._pick_world(0)
	h._map.selected = h._maps.find("flatgrass"); h._fill_modes()
	h._mode.selected = h._modes.find("cart:tower_tag"); h._describe()
	h._go()
	await _wait(0.6)
	await _snap("approve_cartridge")
	for f in made: DirAccess.remove_absolute(f)
	print("[l2m] PASS")
	get_tree().quit(0)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("l2_%s.png" % n))
	print("[l2m] shot ", n)
