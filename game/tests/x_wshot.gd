extends Node
## T_weapons probe. ./gd shot 150 -- --host --port=28350 --no-save --map=yard --mode=sandbox --test=res://tests/w_shot.gd
var ui: CanvasLayer
var w: World
var c: LocalController
var vm: Viewmodel
const OUT := "res://../shots/x_"

func _snap(name: String, frames := 6) -> void:
	for _i in frames: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	get_tree().create_timer(145.0).timeout.connect(func(): print("[w] TIMEOUT"); get_tree().quit(1))
	for ch in get_parent().get_children(): if ch is CanvasLayer: ui = ch
	_run.call_deferred()

func _screen_box(root: Node3D) -> Rect2:
	var cam := c.cam
	var lo := Vector2(1e9, 1e9); var hi := Vector2(-1e9, -1e9)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree(): continue
		var bb := m.mesh.get_aabb()
		for i in 8:
			var p := m.global_transform * bb.get_endpoint(i)
			if cam.is_position_behind(p): continue
			var s := cam.unproject_position(p)
			lo = lo.min(s); hi = hi.max(s)
	return Rect2(lo, hi - lo)

func _run() -> void:
	while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
	await _wait(2.5)
	w = Game.world; c = w.players.local
	var me := Game.me()
	w.players.teleport(me, Transform3D(Basis(), Vector3(64, 16, 86)))
	c.bot = {"yaw": 0.0, "pitch": 0.0}
	await _wait(1.0)
	var vp := get_viewport().get_visible_rect().size
	print("[w] viewport ", vp, " fov ", c.cam.fov, " setting fov ", Config.setting("fov", "unset"))
	var ids: Array = Registry.weapons.keys()
	for k: String in ids:
		Game.hotbar[0] = "weapon:" + k; Game.select(0)
		c.bot = {"yaw": 0.0, "pitch": 0.0}
		await _wait(1.0)
		var h: WeaponHandler = w.handler_for("weapon:" + k)
		vm = h._vm
		var gv: GunView = vm._gun
		var box := _screen_box(gv)
		var mz := c.cam.unproject_position(gv.muzzle.global_position)
		print("[w] HIP %-9s box=%s muzzle=%s kind_known=%s glb=%s zoom=%s" % [k, box, mz, GunView.KINDS.has(k), ResourceLoader.exists("res://assets/weapons/view/%s.glb" % k), Registry.weapons[k].get("zoom", 0)])
		await _snap("hip_" + k)
		# ADS
		c.bot = {"yaw": 0.0, "pitch": 0.0, "secondary": true}
		await _wait(0.8)
		box = _screen_box(gv)
		mz = c.cam.unproject_position(gv.muzzle.global_position)
		print("[w] ADS %-9s ads_k=%.2f fov=%.1f box=%s muzzle=%s centre=%s" % [k, vm.ads, c.cam.fov, box, mz, vp / 2.0])
		await _snap("ads_" + k)
		c.bot = {"yaw": 0.0, "pitch": 0.0}
		await _wait(0.6)
	print("[w] DONE")
	get_tree().quit(0)
