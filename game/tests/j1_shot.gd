extends Node
## Pictures of the Forge's Wear flow on one listen server: the guide while modelling, the Wear window, placement, colour roles,
## simplifying, the character wearing the result. ./gd shot 120 --host --port=32200 --no-save --map=flatgrass --test=res://tests/j1_shot.gd
## (writes shot_j1_*.png next to game/)
var w: World
var fg: ForgeManager
var ed: ForgeEditor
var fails := 0

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[j1] ", "ok   " if ok else "FAIL ", what)

func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://../deliver/j1_extra/shot_%s.png" % n)
	print("[j1] saved ", n, " ", img.get_size())

func settle() -> void:
	var cm := ed.cm()
	await wait(0.4)
	fg.cl_settle(ed.model_id)
	await wait(0.4)

func _ready() -> void:
	get_tree().create_timer(115.0).timeout.connect(func(): print("[j1] timeout"); get_tree().quit(1))
	await get_tree().process_frame
	await wait(2.5)
	w = Game.world; fg = w.forge
	var me: PlayerInfo = Game.me()
	me.admin = true
	var base: Vector3 = me.position
	var bench := w.props.spawn("forge_bench", Transform3D(Basis(Vector3.UP, 0.4), base + Vector3(2.2, 0.45, -0.2)), 1, true)
	await wait(0.5)
	fg.sv_open(1, bench.pid)
	await wait(0.5)
	ed = fg.ui.editor
	ed.visible = true
	# 1. a wearable starts with the guide: your own head and the size box
	ed.act_guide("head_top")
	await wait(1.0)
	await snap("1_guide")
	# 2. the hat: a profile sketch, revolved, rounded, with a painted top
	var sk := ForgeSketch.empty({"k": "xy", "off": 0.0})
	ForgeSketch.add_polygon(sk, [Vector2(0, 0), Vector2(0.28, 0), Vector2(0.28, 0.02), Vector2(0.16, 0.02), Vector2(0.16, 0.18), Vector2(0, 0.18)])
	var sid := ed.act_add_feature("sketch", sk)
	await wait(0.3)
	ed.act_add_feature("revolve", {"sketch": sid, "axis": "y", "angle": 360.0, "seg": 48})
	await wait(0.3)
	ed.act_set_mode("workshop")
	await settle()
	ed.act_round(0.01)
	ed.act_add_feature("paint", {"face": {"n": [0, 1, 0], "c": [0, 0.18, 0], "p": true}, "c": 1})
	await settle()
	check(ed.result() != null and ed.result().ok(), "the hat builds in the Forge (%s)" % ed.result().summary())
	await snap("2_modelled")
	# 3. Wear this
	check(ed.act_wear(), "Wear this opens")
	await wait(1.2)
	await snap("3_wear_window")
	var wp: WWearPanel = ed.wear_dialog.panel
	wp._move("pos", 1, 0.04)
	wp._move("rot", 1, 15.0)
	await wait(1.0)
	await snap("4_placed")
	# a model with too many triangles: simplifying with before and after
	ed.wear_dialog.close()
	var big := ed.act_add_feature("sphere", {"size": [0.3, 0.3, 0.3], "seg": 96, "pos": [0, 0.3, 0]})
	await settle()
	check(ed.act_wear(), "a dense model can be worn")
	await wait(2.0)
	await snap("5_simplified")
	ed.wear_dialog.close()
	ed.act_delete(big)
	await settle()
	# 4. wear it
	ed.act_wear()
	await wait(1.2)
	wp = ed.wear_dialog.panel
	wp._name.text = "Round Hat"; wp._name.text_changed.emit("Round Hat")
	await wait(0.8)
	wp._end("worn")
	await wait(2.0)
	check(WardrobeHub.mine().custom_keys().size() == 1, "the hat is worn (%d)" % WardrobeHub.mine().custom_keys().size())
	ed.close()
	await wait(1.0)
	var s := Game.world.get_viewport().get_camera_3d()
	print("[j1] ", "PASS" if fails == 0 else "FAIL", " j1_shot")
	get_tree().quit(1 if fails else 0)
