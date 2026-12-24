extends Node
## Visual check: floor, a pile of mixed props, a welded contraption, a rope, a thruster, a physgun beam, a ghost.
## ./gd shot 60 --host --port=25220 --no-ui --no-save --test=res://tests/b_shot.gd   (writes shot_b*.png next to game/)
const T := preload("res://tests/b_util.gd")
var w: World
var cam: Camera3D

func _ready() -> void:
	await get_tree().process_frame
	w = Game.world
	_floor()
	var me := T.player(1, Vector3.ZERO)
	me.admin = true
	cam = Camera3D.new(); cam.fov = 70.0; cam.current = true
	w.add_child(cam)
	await _scene()
	get_tree().quit(0)

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _floor() -> void:
	T.add_floor(w)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(120, 120)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.36, 0.55, 0.3); m.roughness = 0.95
	pm.material = m; mi.mesh = pm
	w.add_child(mi)

func sp(id: String, pos: Vector3, yaw := 0.0, frozen := false) -> Prop:
	return w.props.spawn(id, Transform3D(Basis(Vector3.UP, yaw), pos), 1, frozen)

func look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)

func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://../shot_%s.png" % name_)
	print("[b] saved ", name_, " ", img.get_size())

func _scene() -> void:
	# pile
	var ids := ["proto_box_c", "proto_barrel_a", "proto_can_a", "proto_pallet_small", "kitchen_crate", "city_box_a", "furniture_chair_a",
		"proto_table_medium", "dungeon_barrel_small", "city_firehydrant", "halloween_gravestone", "kitchen_bowl", "furniture_cabinet_small",
		"proto_box_a", "dungeon_bottle_a_green", "halloween_bench"]
	for i in ids.size():
		sp(ids[i], Vector3(-3.5 + (i % 4) * 1.7, 0.6 + (i / 4) * 0.9, -9.0 + sin(i) * 0.5), i * 0.9)
	# tinted props
	for i in 8:
		var p := sp("proto_box_c", Vector3(4.0 + (i % 4) * 0.8, 0.4 + (i / 4) * 0.4, -5), 0.0)
		w.props.set_tint(p, 1 + i * 2)
	# welded contraption: a plank with three crates on top, hinge on one end
	var base := sp("proto_pallet_small", Vector3(-6, 0.3, -4))
	var top: Array[Prop] = []
	for i in 3:
		var c := sp("kitchen_crate", Vector3(-6.4 + i * 0.6, 1.2 + i * 0.05, -4.0), 0.0)
		top.append(c)
	var thr := sp("proto_box_c", Vector3(-6, 2.6, -4))
	await wait(1.5)
	for c in top: w.constraints.add("weld", base.pid, c.pid, {"pos": (base.global_position + c.global_position) * 0.5}, 1)
	w.constraints.add("weld", top[1].pid, thr.pid, {"pos": thr.global_position}, 1)
	w.constraints.add("thruster", thr.pid, 0, {"pos": Vector3(0, -0.15, 0), "dir": Vector3.UP, "power": 0.3}, 1)
	# rope hanging a barrel from a world point
	var hang := sp("proto_barrel_a", Vector3(6.0, 2.5, -9.0))
	w.constraints.add("rope", hang.pid, 0, {"la": Vector3(0, 0.37, 0), "lb": Vector3(6.0, 5.5, -9.0), "len": 2.0}, 1)
	var h2 := sp("proto_box_c", Vector3(8.0, 0.4, -9.0))
	w.constraints.add("rope", hang.pid, h2.pid, {"la": Vector3(0, 0, 0), "lb": Vector3(0, 0, 0), "len": 1.8}, 1)
	# a hinged door
	var door := sp("proto_door_a", Vector3(-9.0, 1.1, -8.0), PI / 2.0)
	w.constraints.add("axis", door.pid, 0, {"pos": door.global_position + Vector3(0, 0, -0.6), "axis": Vector3.UP}, 1)
	# a prop to hold
	var held := sp("proto_barrel_c", Vector3(0, 1.0, -5.5))
	await wait(3.5)
	# physgun hold (server path) and thruster flames
	Net.to_server(PropNet.TOOL_REQ, ["physgun", "primary", held.pid, held.global_position + Vector3(0.2, 0.1, 0.25), Vector3.UP, 1.0])
	var ph := w.handler_for("tool:physgun") as ToolHandler
	var pg := w.handler_for("prop:proto_box_a") as PropHandler
	var view := ToolView.new(); view.build("physgun"); cam.add_child(view)
	ph.view = view
	w.constraints.set_thrusting(1, true)
	for i in 30:
		Net.to_server(PropNet.TOOL_AIM, [Vector3(0.12, 0.1, -1).normalized(), 5.0], Proto.CH_INPUT)
		await wait(0.033)
	look(Vector3(0, 1.7, 0.4), Vector3(0.5, 1.4, -7))
	pg.select("prop:furniture_chair_a")
	pg.aim_override = {"from": cam.global_position, "dir": (Vector3(2.5, 0.2, -9) - cam.global_position).normalized()}
	pg.tick(0.016, {})
	await wait(0.3)
	await snap("b1_fps")
	# overview
	look(Vector3(7, 5.5, 5), Vector3(-1, 0.8, -6))
	view.visible = false
	await wait(0.5)
	await snap("b2_overview")
	# close-up on the contraption, flames and tint
	look(Vector3(-3.2, 2.4, -0.8), Vector3(-6, 1.4, -4))
	await wait(0.3)
	await snap("b3_contraption")
	look(Vector3(8, 3.0, -3.5), Vector3(5.5, 1.6, -8))
	await wait(0.3)
	await snap("b4_rope_tint")
	# break burst
	var vic := sp("proto_box_c", Vector3(0, 1.0, -3))
	await wait(0.2)
	w.props.damage(vic, 999.0, 1)
	look(Vector3(2, 2, 1.0), Vector3(0, 1, -3))
	await wait(0.12)
	await snap("b5_break")
