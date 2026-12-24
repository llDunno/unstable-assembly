extends Node
## Review (N0): pictures of the host screen for Millrace on Frontier, Flood and the robot league. Writes shots/n0_rev_host_*.png.
##   ./gd shot 40 -- --no-save --test=res://tests/n0_rev_host.gd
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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	get_window().size = Vector2i(1280, 720)
	await get_tree().create_timer(0.5).timeout
	for pair: Array in [["frontier", "millrace"], ["tidewater", "flood"], ["robot_arena", "robots"], ["race_switchback", "racedownhill"]]:
		h._map.selected = h._maps.find(pair[0]); h._fill_modes()
		var mi: int = h._modes.find(pair[1])
		print("[n0] ", pair, " modes ", h._modes, " idx ", mi)
		if mi < 0: continue
		h._mode.selected = mi; h._describe()
		await get_tree().create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://../shots/n0_rev_host_%s.png" % pair[1])
	print("[n0] PASS")
	get_tree().quit(0)
