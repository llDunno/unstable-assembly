extends Node
## Pictures of the block view in the code editor at 75, 100 and 150 percent interface size.
##   ./gd shot 90 -- --no-ui --no-save --test=res://tests/f_blocks_shot.gd --out=<folder> [--scales=75,100,150] [--only=door]
var out := ""

func _ready() -> void:
	out = str(Config.args.get("out", "res://../shots"))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("limit", 80.0))).timeout.connect(func(): print("[f_blocks_shot] timeout"); get_tree().quit(1))
	await get_tree().create_timer(0.3).timeout
	var ed := CodeEditor.new()
	add_child(ed)
	ed.setup(null)
	ed.can_edit = true
	ed._title.text = "Chip #412"
	ed._status.text = "Status: RUNNING\nLast event: 212 ops   Memory: 14 entries"
	ed._ports.text = "Inputs: Button:number, Keypad:number\nOutputs: Open:number"
	ed.visible = true
	var broken := "--@inputs A B\n--@outputs Out\nfunction on_input(name, value)\n  outputs.Out = (inputs.A ~= 0 and inputs.B ~= 0 and 1 or 0\n  print(name, value)\nend\n"
	var cases := {
		"door": [LogicExamples.EXAMPLES["Door controller"], 0],
		"doorboth": [LogicExamples.EXAMPLES["Door controller"], 2],
		"traffic": [LogicExamples.EXAMPLES["Traffic light"], 0],
		"king": [LogicExamples.EXAMPLES["King of the hill (trusted)"], 0],
		"broken": [broken, 0],
		"pong": [LogicExamples.EXAMPLES["Arcade: Pong"], 0],
	}
	var only := str(Config.args.get("only", ""))
	for sc in str(Config.args.get("scales", "75,100,150")).split(","):
		get_tree().root.content_scale_factor = float(sc) / 100.0
		for k in cases:
			if only != "" and k != only: continue
			ed.code.text = cases[k][0]
			ed._set_view(cases[k][1], false)
			# select the first container so the amber edge shows
			var pick := -1
			if ed.model != null:
				for i in ed.model.rows.size():
					if ed.model.rows[i].type == "block" and ed.model.rows[i].get("container", false) and ed.model.rows[i].depth > 0: pick = i; break
			if pick >= 0: ed.view._select(pick)
			await get_tree().create_timer(0.35).timeout
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var path := "%s/blocks_%s_%s.png" % [out, sc, k]
			get_viewport().get_texture().get_image().save_png(path)
			print("[f_blocks_shot] ", path, " logical ", get_viewport().get_visible_rect().size)
	get_tree().quit()
