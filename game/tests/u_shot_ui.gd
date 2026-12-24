extends Node
## Visual check of the use layer through the real UI: the crosshair prompt, the container panel, carrying, a door mid-swing,
## a seated third person view, swimming above and under water.
## ./gd shot 100 -- --host --map=void --port=27308 --no-save --test=res://tests/u_shot_ui.gd   (writes shot_u_ui_*.png)
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var me: PlayerInfo
var lc: LocalController

func _ready() -> void:
	await get_tree().create_timer(2.0).timeout
	w = Game.world
	T.add_floor(w)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(120, 120)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.45, 0.52, 0.4); m.roughness = 0.95
	pm.material = m; mi.mesh = pm
	w.add_child(mi)
	me = Game.me()
	me.admin = true
	lc = w.players.local
	await _prompts()
	await _panel()
	await _carry()
	await _door()
	await _seated()
	get_tree().quit(0)

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_u_ui_%s.png" % name_)

func stand(pos: Vector3, yaw: float, pitch := 0.0) -> void:
	me.position = pos; me.yaw = yaw; me.pitch = pitch
	w.players.server_player(1).reset_motion(pos)
	lc.place(pos, yaw, lc.corr_echo)
	lc.bot = {"yaw": yaw, "pitch": pitch}
	lc.pitch = pitch
	lc.third = false

func look_at_prop(pos: Vector3, target: Vector3) -> void:
	U.aim_at(w, me, pos, target)
	lc.third = false

func _prompts() -> void:
	stand(Vector3(0, 0.05, 6), 0.0, -0.12)
	var chair := U.prop(w, "furniture_armchair", Vector3(0, 0.46, 3.6), PI, true)
	var door := U.prop(w, "proto_door_a", Vector3(-3, 1.05, 3.5), 0.0, true)
	var burger := U.prop(w, "kitchen_food_burger", Vector3(2.5, 0.27, 3.6), 0.0, false)
	var candle := U.prop(w, "dungeon_candle", Vector3(-1.4, 0.35, 3.8), 0.0, false)
	await wait(1.0)
	look_at_prop(Vector3(0, 0.05, 5.6), chair.global_position + Vector3(0, 0.1, 0))
	await wait(0.4)
	await snap("prompt_sit")
	look_at_prop(Vector3(-2.2, 0.05, 6), door.global_position)
	await wait(0.4)
	await snap("prompt_door")
	look_at_prop(Vector3(2.4, 0.05, 5.5), burger.global_position)
	await wait(0.4)
	await snap("prompt_eat")
	look_at_prop(Vector3(-1.4, 0.05, 5.6), candle.global_position)
	await wait(0.4)
	await snap("prompt_light")
	for p: Prop in [chair, door, burger, candle]: w.props.remove(p.pid)

func _panel() -> void:
	var chest := U.prop(w, "dungeon_chest", Vector3(0, 0.49, 2.4), 0.0, false)
	await wait(0.4)
	look_at_prop(Vector3(0, 0.05, 5.0), chest.global_position + Vector3(0, 0.1, 0))
	await wait(0.3)
	await snap("prompt_open")
	var ids := ["kitchen_food_burger", "kitchen_food_burger", "kitchen_food_burger", "dungeon_key", "dungeon_bottle_a_green", "dungeon_bottle_a_brown", "dungeon_candle", "dungeon_coin", "dungeon_coin", "kitchen_plate", "furniture_book_single", "dungeon_keyring"]
	for i in ids.size():
		var it := w.props.spawn(ids[i], Transform3D(Basis(), Vector3(-1.2 + (i % 6) * 0.45, 0.3, 4.0 - (i / 6) * 0.4)), 1)
		if i == 4: w.props.set_tint(it, 4)
		w.verbs.boxes.put(me, chest, it)
	var near := [w.props.spawn("dungeon_candle_thin", Transform3D(Basis(), Vector3(-0.8, 0.3, 3.4)), 1), w.props.spawn("kitchen_ketchup", Transform3D(Basis(), Vector3(0.8, 0.3, 3.4)), 1), w.props.spawn("proto_can_a", Transform3D(Basis(), Vector3(0.0, 0.3, 3.1)), 1)]
	await wait(0.4)
	U.aim_at(w, me, Vector3(0, 0.05, 5.4), chest.global_position)
	w.verbs.boxes.open(me, chest)
	await wait(0.6)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await wait(0.3)
	await snap("panel")
	w.verbs.panel.close()
	for p: Prop in near: w.props.remove(p.pid)
	w.props.remove(chest.pid)

func _carry() -> void:
	var box := U.prop(w, "kitchen_food_burger", Vector3(0.0, 0.3, 4.0), 0.0, false)
	w.props.set_user_frozen(box, false)
	await wait(0.4)
	stand(Vector3(0, 0.05, 6), 0.0, -0.1)
	await wait(0.3)
	w.verbs.carry.start(me, box)
	await wait(0.8)
	await snap("carry")
	lc.third = true
	await wait(0.5)
	await snap("carry_third")
	w.verbs.carry.release(1)
	w.props.remove(box.pid)

func _door() -> void:
	var door := U.prop(w, "proto_door_a", Vector3(0, 1.05, 2.5), 0.0, true)
	var wall1 := U.prop(w, "dungeon_wall_half", Vector3(-3.0, 1.1, 2.5), 0.0, true)
	var wall2 := U.prop(w, "dungeon_wall_half", Vector3(3.0, 1.1, 2.5), 0.0, true)
	await wait(0.4)
	stand(Vector3(0.6, 0.05, 5.5), 0.0, 0.0)
	U.aim_at(w, me, Vector3(0.6, 0.05, 5.5), door.global_position)
	var cam := Camera3D.new(); cam.fov = 60.0; w.add_child(cam)
	cam.global_position = Vector3(4.2, 2.6, 6.0)
	cam.look_at(Vector3(-0.5, 0.9, 2.2), Vector3.UP)
	cam.current = true
	await wait(0.3)
	U.press_e(w, me)
	await wait(0.28)
	await snap("door_swing")
	await wait(1.0)
	await snap("door_open")
	cam.queue_free()
	for p: Prop in [door, wall1, wall2]: w.props.remove(p.pid)

func _seated() -> void:
	var couch := U.prop(w, "furniture_couch", Vector3(0, 0.46, 3.0), PI, true)
	var chair := U.prop(w, "furniture_chair_b_wood", Vector3(2.5, 0.47, 3.2), PI + 0.5, true)
	await wait(0.4)
	stand(Vector3(0, 0.05, 6), 0.0, -0.2)
	U.aim_at(w, me, Vector3(0.4, 0.05, 6), couch.global_position + Vector3(0.7, 0.1, 0))
	await wait(0.2)
	U.press_e(w, me)
	await wait(1.0)
	await snap("seated_third")
	lc.third = false
	await wait(0.5)
	await snap("seated_prompt")
	U.press_e(w, me)
	await wait(0.6)
	w.props.remove(couch.pid); w.props.remove(chair.pid)
