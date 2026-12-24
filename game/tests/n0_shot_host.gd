extends Node
## The host screen on the Frontier map: world size choice with the performance note, next to main's options.
##   ./gd shot 40 -- --no-save --test=res://tests/n0_shot_host.gd
func _ready() -> void:
	get_tree().create_timer(35.0).timeout.connect(func(): print("[n0] FAIL timeout"); get_tree().quit(1))
	await get_tree().create_timer(2.5).timeout
	var ui: Node = null
	for n in get_tree().root.get_children():
		for k in n.get_children():
			if k.get("host") is HostDialog: ui = k
	if ui == null: print("[n0] FAIL no ui"); get_tree().quit(1); return
	ui._show_menu(ui.host)
	await get_tree().create_timer(0.5).timeout
	var h: HostDialog = ui.host
	h._map.selected = h._maps.find("frontier"); h._fill_modes()
	h._size.selected = WorldSize.ORDER.size() - 1; h._fill_size()
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	get_viewport().get_texture().get_image().save_png("res://../shots/n0_host_frontier.png")
	print("[n0] PASS")
	get_tree().quit(0)
