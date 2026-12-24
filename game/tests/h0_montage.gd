extends Node
## Lays picture files out on one sheet (no window needed).
## ./gd run -- --no-ui --no-save --test=res://tests/h0_montage.gd --glob=rv_pr_pr0_a --out=deliver/x.png --cols=4 --cw=400 [--crop=0.25,0.0,0.75,1.0] [--list=a.png,b.png]
func _ready() -> void:
	var files: Array = []
	if Config.args.has("list"): files = str(Config.args["list"]).split(",")
	else:
		var dir := DirAccess.open("res://..")
		var pre := str(Config.args.get("glob", ""))
		for f in dir.get_files():
			if f.begins_with(pre) and f.ends_with(".png"): files.append(f)
		files.sort()
	var cols := int(Config.args.get("cols", 4)); var cw := int(Config.args.get("cw", 400))
	var crop := PackedFloat64Array()
	for s in str(Config.args.get("crop", "0,0,1,1")).split(","): crop.append(float(s))
	var imgs: Array = []
	for f in files:
		var im := Image.load_from_file(ProjectSettings.globalize_path("res://../" + str(f)))
		if im == null: print("[mont] missing ", f); continue
		var w := im.get_width(); var h := im.get_height()
		var c := im.get_region(Rect2i(int(w * crop[0]), int(h * crop[1]), int(w * (crop[2] - crop[0])), int(h * (crop[3] - crop[1]))))
		c.convert(Image.FORMAT_RGB8)
		var ch := int(cw * float(c.get_height()) / c.get_width())
		c.resize(cw, ch, Image.INTERPOLATE_LANCZOS)
		imgs.append(c)
	if imgs.is_empty(): print("[mont] nothing"); get_tree().quit(1); return
	var chh: int = (imgs[0] as Image).get_height()
	var rows := (imgs.size() + cols - 1) / cols
	var sheet := Image.create(cols * cw, rows * chh, false, Image.FORMAT_RGB8)
	sheet.fill(Color.BLACK)
	for i in imgs.size(): sheet.blit_rect(imgs[i], Rect2i(0, 0, cw, chh), Vector2i((i % cols) * cw, (i / cols) * chh))
	sheet.save_png(ProjectSettings.globalize_path("res://../" + str(Config.args["out"])))
	print("[mont] ", imgs.size(), " -> ", Config.args["out"])
	get_tree().quit()
