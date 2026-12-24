extends Node
## Pictures of editing in the code editor at 75, 100 and 150 percent interface size: a field being typed, the block list,
## the start page of a new chip, the close question, hints, the PORTS row, a block being dragged.
##   ./gd shot 120 -- --no-ui --no-save --test=res://tests/f_blocks_shot2.gd --out=<folder> [--scales=75,100,150] [--only=palette]
var out := ""

func _ready() -> void:
	out = str(Config.args.get("out", "res://../shots"))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("limit", 110.0))).timeout.connect(func(): print("[f_blocks_shot2] timeout"); get_tree().quit(1))
	await get_tree().create_timer(0.3).timeout
	ChipDrafts.dir = "user://chip_drafts_shot"
	var ed := CodeEditor.new()
	add_child(ed)
	ed.setup(null)
	ed.pid = 412
	ed.can_edit = true
	ed._title.text = "Chip #412"
	ed._status.text = "Status: RUNNING\nLast event: 212 ops   Memory: 14 entries"
	ed._ports.text = "Inputs: Button:number, Keypad:number\nOutputs: Open:number"
	ed.visible = true
	var door: String = String(LogicExamples.EXAMPLES["Door controller"]).replace("\r", "")
	var hinted := "--@inputs Button\n--@outputs Open Spare\nfunction on_input(name, value)\n  if inputs.Button then\n    outputs.Open = 1\n  end\n  outputs.Lamp = 1\n  print(typo_name)\nend\nfunction on_input(name, value)\n  outputs.Open = value\nend\n"
	var only := str(Config.args.get("only", ""))
	for sc in str(Config.args.get("scales", "75,100,150")).split(","):
		get_tree().root.content_scale_factor = float(sc) / 100.0
		for k in ["edit", "palette", "start", "ask", "hints", "ports", "drag", "both"]:
			if only != "" and k != only: continue
			ed._ask.visible = false; ed.palette.visible = false; ed._start.visible = false
			ed.code.text = door if k != "hints" else hinted
			ed._accepted_text = ed.code.text
			ed._set_view(CodeEditor.VIEW_BOTH if k == "both" else CodeEditor.VIEW_BLOCKS, false)
			ed.view.editable = true
			await get_tree().process_frame
			match k:
				"edit":
					ed.view.select_row(ed._row_of_word("SET OUTPUT"))
					ed.view.begin_edit(ed._row_of_word("SET OUTPUT"), 3)
					ed.view._ed.text = "inputs.Button ~= 0 and 1 or 0"
				"palette":
					ed.view.select_row(ed._row_of_word("STOP TIMER"))
					ed.open_palette("ti")
				"start":
					ed.show_start()
				"ask":
					ed.code.text = door.replace("OPEN_TIME = 3", "OPEN_TIME = 5")
					ed._reread()
					ed._update_dirty()
					ed.close()
				"hints":
					ed.view.select_row(ed._row_of_word("IF"))
				"ports":
					ed.view.select_row(ed._row_of_word("PORTS IN"))
				"drag":
					var a := ed._row_of_word("STOP TIMER")
					ed.view.select_row(a)
					ed.view._drag_on = true; ed.view._press_row = a
					ed.view._drop_row = ed._row_of_word("START TIMER"); ed.view._drop_half = 1
				"both":
					ed.view.select_row(ed._row_of_word("IF"))
			await get_tree().create_timer(0.35).timeout
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var path := "%s/edit_%s_%s.png" % [out, sc, k]
			get_viewport().get_texture().get_image().save_png(path)
			print("[f_blocks_shot2] ", path)
			ed.view._drag_on = false
			ed.view._cancel_edit()
	ed._draft_timer.stop()
	ed._accepted_text = ed.code.text
	get_tree().quit()
