extends Node
## Pictures of what the review fixes changed: the value fields of RETURN and CALL (also empty), a hint for an input that is not
## declared, the start page with Upload off and an offered draft, the unsent mark at 150 percent.
##   ./gd shot 90 -- --no-ui --no-save --test=res://tests/f_blocks_shot3.gd --out=<folder> [--scales=100,150]
var out := ""

func _ready() -> void:
	out = str(Config.args.get("out", "res://../shots"))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("limit", 80.0))).timeout.connect(func(): print("[f_blocks_shot3] timeout"); get_tree().quit(1))
	await get_tree().create_timer(0.3).timeout
	ChipDrafts.dir = "user://chip_drafts_shot3"
	var ed := CodeEditor.new()
	add_child(ed)
	ed.setup(null)
	ed.pid = 412
	ed.can_edit = true
	ed._status.text = "Status: RUNNING\nLast event: 12 ops   Memory: 4 entries"
	ed._ports.text = "Inputs: Button:number\nOutputs: Open:number"
	ed.visible = true
	var prog := "--@inputs Button\n--@outputs Open\nfunction check(n)\n  if n > 1 then\n    return\n  end\n  return n * 2\nend\nfunction on_input(name, value)\n  if inputs.Buton ~= 0 then\n    game.chat(\"open\", 1)\n  end\n  check()\nend\n"
	for sc in str(Config.args.get("scales", "100,150")).split(","):
		get_tree().root.content_scale_factor = float(sc) / 100.0
		for k in ["values", "edit", "start"]:
			ed._ask.visible = false; ed.palette.visible = false; ed._start.visible = false
			ed.code.text = prog
			ed._accepted_text = ed.code.text
			ed._offer_btn.visible = false
			ed._set_view(CodeEditor.VIEW_BLOCKS, false, false)
			ed.view.editable = true
			ed._update_dirty()
			await get_tree().process_frame
			match k:
				"values":
					ed.view.select_row(ed._row_of_word("RETURN"))
				"edit":
					var r := ed._row_of_word("RETURN")
					ed.view.select_row(r)
					ed.view.begin_edit(r, 1)
					ed.view._ed.text = "n + 1"
					ed._update_dirty()
				"start":
					ed._offer_btn.visible = true
					ed.show_start()
			await get_tree().create_timer(0.35).timeout
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var path := "%s/fix_%s_%s.png" % [out, sc, k]
			get_viewport().get_texture().get_image().save_png(path)
			print("[f_blocks_shot3] ", path)
			ed.view._cancel_edit()
	ed._draft_timer.stop()
	ed._accepted_text = ed.code.text
	get_tree().quit()
