extends Node
## T_weapons probe 3: muzzle flash per gun, melee swing frames.
## ./gd shot 150 -- --host --port=28352 --no-save --map=yard --mode=sandbox --test=res://tests/w_shot3.gd
var ui: CanvasLayer
var w: World
var c: LocalController
const OUT := "res://../shots/x3_"
func _snap(name: String, frames := 2) -> void:
	for _i in frames: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	get_tree().create_timer(145.0).timeout.connect(func(): print("[w] TIMEOUT"); get_tree().quit(1))
	for ch in get_parent().get_children(): if ch is CanvasLayer: ui = ch
	_run.call_deferred()
func _run() -> void:
	while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
	await _wait(2.5)
	w = Game.world; c = w.players.local
	w.players.teleport(Game.me(), Transform3D(Basis(), Vector3(64, 16, 86)))
	c.bot = {"yaw": 0.0, "pitch": 0.0}
	var vp := get_viewport().get_visible_rect().size
	for k: String in ["blaster", "repeater", "shotgun", "smg", "rifle", "marksman", "launcher"]:
		Game.hotbar[0] = "weapon:" + k; Game.select(0)
		await _wait(0.9)
		var h: WeaponHandler = w.handler_for("weapon:" + k)
		var gv: GunView = h._vm._gun
		gv.fire()
		var fp := c.cam.unproject_position(gv.muzzle.global_position)
		print("[w] FLASH %s muzzle_px=%s flash_visible=%s" % [k, fp, gv._flash.visible])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OUT + "flash_" + k + ".png")
	for k: String in ["knife", "bat", "axe"]:
		Game.hotbar[0] = "weapon:" + k; Game.select(0)
		await _wait(0.9)
		var h: WeaponHandler = w.handler_for("weapon:" + k)
		var gv: GunView = h._vm._gun
		for v in [1.0, 0.8, 0.6, 0.5, 0.4, 0.2]:
			h._swing = v
			await get_tree().process_frame
			h._swing = v
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(OUT + "swing_%s_%d.png" % [k, int(v * 10)])
			print("[w] SWING %s v=%.1f gun_screen=%s behind=%s" % [k, v, c.cam.unproject_position(gv.global_position), c.cam.is_position_behind(gv.global_position)])
	for k: String in ["rifle", "smg"]:
		Game.hotbar[0] = "weapon:" + k; Game.select(0)
		await _wait(0.9)
		var h: WeaponHandler = w.handler_for("weapon:" + k)
		h._reload_total = 1.0; h._reload_end = Time.get_ticks_msec() / 1000.0 + 0.5
		for _i in 3: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OUT + "reload_" + k + ".png")
		await _wait(0.8)
	print("[w] DONE")
	get_tree().quit(0)
