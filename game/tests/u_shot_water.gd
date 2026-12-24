extends Node
## Visual check of swimming: from behind, from the eyes, under water and from the side (swimming and treading avatars).
## ./gd shot 60 -- --host --map=flatgrass --port=27309 --no-save --test=res://tests/u_shot_water.gd   (writes shot_u_water_*.png)
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var me: PlayerInfo
var lc: LocalController

func _ready() -> void:
	await get_tree().create_timer(2.0).timeout
	w = Game.world
	me = Game.me()
	lc = w.players.local
	await _water()
	get_tree().quit(0)

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_u_water_%s.png" % name_)

func stand(pos: Vector3, yaw: float, pitch := 0.0) -> void:
	me.position = pos; me.yaw = yaw; me.pitch = pitch
	w.players.server_player(1).reset_motion(pos)
	lc.place(pos, yaw, lc.corr_echo)
	lc.bot = {"yaw": yaw, "pitch": pitch}
	lc.pitch = pitch
	lc.third = false

func _water() -> void:
	# a pool sunk into the ground, flush with the grass
	var water := Registry.block_id("water")
	var x0 := 24; var z0 := 24
	var g := w.voxels.height_at(x0, z0)
	for x in range(x0, x0 + 16): for z in range(z0, z0 + 12):
		for y in range(g - 4, g): w.voxels.set_block(Vector3i(x, y, z), water)
	for i in 400:
		if w.voxels.is_idle(): break
		await get_tree().process_frame
	await wait(1.0)
	stand(Vector3(x0 + 7.5, g - 2.5, z0 + 3.0), PI, -0.1)
	lc.velocity = Vector3.ZERO
	lc.bot = {"yaw": PI, "pitch": -0.1, "move": Vector2(0, -1)}
	lc.third = true
	await wait(1.4)
	await snap("swim_third")
	lc.third = false
	await wait(0.2)
	await snap("swim_first")
	stand(Vector3(x0 + 7.5, g - 3.0, z0 + 9.0), PI, 0.3)
	lc.velocity = Vector3.ZERO
	lc.bot = {"yaw": PI, "pitch": 0.3, "crouch": true}
	await wait(0.8)
	await snap("under")
	lc.bot = {"yaw": PI, "pitch": 0.0}
	# a side view of swimming and treading avatars
	var cam := Camera3D.new(); cam.fov = 55.0; w.add_child(cam)
	var swimmer := Avatar.new(); swimmer.show_tag = false; w.add_child(swimmer); swimmer.set_skin(2)
	var treader := Avatar.new(); treader.show_tag = false; w.add_child(treader); treader.set_skin(3)
	var base := Vector3(x0 + 3.0, g - 1.15, z0 + 6.0)
	swimmer.global_position = base
	treader.global_position = base + Vector3(2.2, 0, 0)
	for i in 80:
		swimmer.update_motion(0.016, Vector3(0, 0, -3.0), 0.0, 0.0, PMsg.F_ALIVE | PMsg.F_SWIM)
		treader.update_motion(0.016, Vector3.ZERO, 0.0, 0.0, PMsg.F_ALIVE | PMsg.F_SWIM)
		await get_tree().process_frame
	cam.global_position = base + Vector3(-1.5, 0.5, -3.8)
	cam.look_at(base + Vector3(1.0, 0.3, 0.0), Vector3.UP)
	cam.current = true
	await wait(0.2)
	await snap("swim_side")
