extends Node
## Pictures of the release join: the block editor in view Both with comments behind lines (the long ones are left out of the block list, the text beside it has them).
##   SHOT_SIZE=1920x1080 ./gd shot 90 --resolution 1920x1080 -- --no-ui --no-save --test=res://tests/nx_rel_shots.gd --out=<absolute dir> [--scales=100,150]
func _ready() -> void:
	preload("res://tests/b_util.gd").shot_window(get_window())
	var out := str(Config.args.get("out", ProjectSettings.globalize_path("res://../scratch/pictures")))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(80.0).timeout.connect(func() -> void: print("[nx_rel_shots] timeout"); get_tree().quit(1))
	await get_tree().create_timer(0.3).timeout
	ChipDrafts.dir = "user://chip_drafts_shot"
	var ed := CodeEditor.new()
	add_child(ed)
	ed.setup(null)
	ed.pid = 412; ed.can_edit = true; ed.visible = true
	ed._title.text = "Chip #412"
	ed._status.text = "Status: RUNNING\nLast event: 212 ops   Memory: 14 entries"
	var src := "--@inputs Button\n--@outputs Open\nlocal OPEN_TIME = 3 -- seconds the door stays open after both signals ended, and a few more words\nfunction on_input(name, value)\n  if value ~= 0 then\n    outputs.Open = 1 -- open it now please and keep it open for a long while longer than usual\n    timer_stop(\"close\") -- ok\n  end -- done\nend\n"
	for sc in str(Config.args.get("scales", "100,150")).split(","):
		get_tree().root.content_scale_factor = float(sc) / 100.0
		ed.code.text = src; ed._accepted_text = src
		ed._set_view(CodeEditor.VIEW_BOTH, false)
		ed.view.editable = true
		await get_tree().process_frame
		ed.view.select_row(ed._row_of_word("IF"))
		await get_tree().create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/block_editor_both_%s.png" % [out, sc])
		print("[nx_rel_shots] block_editor_both_", sc)
	ed._draft_timer.stop(); ed._accepted_text = ed.code.text
	get_tree().quit()
