extends Node
## Pictures of team V1's work: the Machine Zoo, a sofa on wheels, the exhibit stand's panel, an AI note on a part, the Forge's part tag tool and a modelled wheel in use.
## ./gd shot 150 --host --map=machine_zoo --port=33605 --no-save --no-ui --test=res://tests/v1_shot.gd     (writes shot_v1_*.png next to game/)
var w: World
var cam: Camera3D
var me: PlayerInfo

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://../shot_v1_%s.png" % n)
	print("[v1s] saved ", n, " ", img.get_size())

func look(from: Vector3, at: Vector3) -> void:
	cam.current = true
	cam.global_position = from
	cam.look_at(at, Vector3.UP)

func _pid(plot: String, def: String) -> int:
	for pid: int in (w.get_meta("zoo") as ZooWorld).plots[plot].pids:
		var p := w.props.get_prop(pid)
		if p != null and p.def_id == def: return pid
	return 0

func _ready() -> void:
	get_tree().create_timer(230.0).timeout.connect(func(): print("[v1s] timeout"); get_tree().quit(1))
	await wait(3.0)
	w = Game.world
	me = Game.me()
	me.admin = true
	cam = Camera3D.new(); cam.fov = 62.0; w.add_child(cam)
	w.players.process_mode = Node.PROCESS_MODE_DISABLED
	var zoo: ZooWorld = w.get_meta("zoo")
	# the whole zoo from the entrance, then plots close up
	look(Vector3(64, 60, 136), Vector3(64, 12, 62))
	cam.fov = 70.0
	await wait(1.0)
	await snap("zoo_overview")
	cam.fov = 62.0
	var o0 := ZooWorld.origin_of(0, 12.0)
	look(ZooWorld.view_spot(0, 12.0) + Vector3(2.0, 1.7, 1.0), o0 + Vector3(0, 1.0, 0))
	await snap("zoo_plot_switch")
	var o10 := ZooWorld.origin_of(15, 12.0)
	look(ZooWorld.view_spot(15, 12.0) + Vector3(2.0, 1.7, 1.0), o10 + Vector3(0, 1.0, 0.5))
	await snap("zoo_plot_vending")
	# the sofa car, driven a little
	var seat := w.props.get_prop(_pid("sofa_car", "gadget_controlseat"))
	var couch := w.props.get_prop(_pid("sofa_car", "furniture_couch"))
	var gs: Gadget = w.logic.gadgets[seat.pid]
	w.logic.set_out(gs, "Y", 1.0)
	await wait(1.1)
	look(couch.global_position + Vector3(-3.6, 1.7, 3.2), couch.global_position + Vector3(0, 0.5, 0))
	await snap("sofa_car_driving")
	w.logic.set_out(gs, "Y", 0.0)
	w.logic.set_out(gs, "Brake", 1.0)
	var lev := w.props.get_prop(_pid("lever_gate", "gadget_lever"))
	me.position = lev.global_position + Vector3(0, -0.5, 1.5)
	w.logic.on_use(me, {"kind": "prop", "ref": lev.pid})
	var og := ZooWorld.origin_of(19, 12.0)
	look(ZooWorld.view_spot(19, 12.0) + Vector3(-1.0, 1.7, 0.0), og + Vector3(0, 1.2, -1.2))
	await wait(1.8)
	await snap("lever_gate")
	# the exhibit stand with its panel open
	var stand := w.props.get_prop(_pid("exhibit_lift", "gadget_exhibit"))
	me.position = stand.global_position + Vector3(0, -0.45, 1.8)
	look(stand.global_position + Vector3(3.2, 1.8, 3.4), stand.global_position + Vector3(0, 0.0, -0.5))
	await wait(0.4)
	await snap("exhibit_stand")
	w.logic.on_use(me, {"kind": "prop", "ref": stand.pid})
	await wait(0.6)
	w.logic.exhibit.send_set(stand.pid, "Height", "0.6", false)
	await wait(1.0)
	await snap("exhibit_panel")
	w.logic.exhibit.panel.close_panel()
	# an AI note on a part of the vending machine
	var a := AiAccess.instance
	if a != null and a.notes != null:
		var chip_pid := _pid("vending", "gadget_chip")
		a.notes.pin(chip_pid, "Coin and Select both reach this chip. It keeps the credit and pushes the crate for 1.6 s.")
		a.notes.pin(_pid("vending", "gadget_piston"), "The piston is hinged to nothing: it just slides, and pushes the crate.")
		look(o10 + Vector3(3.5, 2.6, 6.0), o10 + Vector3(0.3, 0.9, 0.8))
		await wait(0.5)
		await snap("ai_notes")
		a.notes.clear()
	# the Forge: tag the top face of a disc as an axle
	var fg := w.forge
	var bench := w.props.spawn("forge_bench", Transform3D(Basis(Vector3.UP, 0.4), Vector3(60, 12.45, 8)), 1, true)
	await wait(0.5)
	me.position = Vector3(58, 12.0, 10)
	fg.sv_open(1, bench.pid)
	await wait(0.5)
	var ed := fg.ui.editor
	ed.visible = true
	ed.act_add_primitive("cylinder", Vector3(0, 0.3, 0), Vector3(0.6, 0.2, 0.6))
	await wait(1.0)
	var patch := -1
	var pt: Dictionary = ed.view.patch_data
	for i in pt.get("count", 0):
		if pt.normals[i].dot(Vector3.UP) > 0.99 and pt.planar[i] == 1: patch = i
	ed.act_set_tool("tag")
	ed.tag_kind = "axle"
	ed.act_tag(patch, "axle")
	await wait(1.2)
	await snap("forge_part_tag")
	print("[v1s] tags: ", ed.recipe().features.filter(func(f: Dictionary) -> bool: return f.type == "tag").size())
	get_tree().quit(0)
