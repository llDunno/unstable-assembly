extends Node
## Frontier with the cell simulation: water pouring over a ledge, a burning plank wall and falling sand, with the far terrain behind.
##   ./gd shot 120 -- --host --port=32720 --no-save --map=frontier --world-size=512x128x512 --world-dir=<abs dir> --seed=4242 --test=res://tests/n0_shot_game.gd
func _ready() -> void:
	get_tree().create_timer(110.0).timeout.connect(func(): print("[n0] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shots/n0_%s.png" % n)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	await _wait(6.0)
	var w := Game.world; var v := w.voxels; var sim := w.sim
	var sp: Vector3 = w.map.spawns(0)[0].origin
	w.players.teleport(Game.me(), Transform3D(Basis.from_euler(Vector3(0, 0.0, 0)), sp + Vector3(0, 1, 9)))
	for i in 40:
		await _wait(0.5)
		if v.streamer.collision_ready(sp) and i > 6: break
	await _wait(1.0)
	await _wait(2.0)
	var base := Vector3i(sp.floor()) + Vector3i(0, 0, -6)
	base.y = v.height_at(base.x, base.z)
	var stone := Registry.block_id("stone"); var planks := Registry.block_id("planks"); var sand := Registry.block_id("sand")
	for x in range(-4, 5): for y in 3: for z in range(-1, 2): v.set_block(base + Vector3i(x, y, z), stone, 0)   # a ledge
	for x in range(-4, 5): for y in range(3, 6): v.set_block(base + Vector3i(x, y, -6), planks, 0)             # the wall
	for y in range(3, 12): v.set_block(base + Vector3i(6, y, 1), sand, 0)
	sim.pour(base + Vector3i(0, 3, 0), 0)
	sim.ignite(base + Vector3i(0, 4, -6), 0)
	Game.world.players.local.yaw = 0.0; Game.world.players.local.pitch = -0.12
	await _wait(7.0)
	await _snap("game_sim")
	print("[n0] fire cells ", sim.fire.cells.size(), " water cells ", sim.water.cell_count(), " flying ", sim.loose.flying_count())
	print("[n0] PASS")
	get_tree().quit(0)
