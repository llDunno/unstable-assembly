extends Node
## Pictures of the sea, the dead and the places of Deadlands on the Frontier (team G3). Run through ./gd shot, from the work folder:
##   ./gd shot 170 -- --host --port=32980 --no-save --map=frontier --mode=deadlands --world-size=1024x128x1024 --world-dir=<abs dir> --seed=4242 --rule-scale=0.5 --test=res://tests/g3_shots.gd
## Saves shots/g3_<scene>.png next to game/.
var w: World
var mode

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	get_tree().create_timer(200.0).timeout.connect(func() -> void: print("[g3s] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shots/g3_%s.png" % n)
	print("[g3s] saved ", n)

var _was := {}

func _hud(on: bool) -> void:
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if n is UnderwaterView: continue
		var l := n as CanvasLayer
		if not _was.has(l): _was[l] = l.visible
		l.visible = on and _was[l]

func _go(pos: Vector3, yaw: float, pitch: float) -> void:
	w.players.teleport(Game.me(), Transform3D(Basis.from_euler(Vector3(0, yaw, 0)), pos))
	await _wait(0.5)
	w.players.local.yaw = yaw; w.players.local.pitch = pitch
	for i in 40:
		await _wait(0.5)
		if w.voxels.streamer.collision_ready(pos) and i > 6: break
	await _wait(2.5)

func _run() -> void:
	await _wait(5.0)
	w = Game.world; mode = w.mode
	var t0 := Time.get_ticks_msec()
	while not mode.started and Time.get_ticks_msec() - t0 < 60000: await _wait(0.5)
	print("[g3s] round started ", mode.started)
	await _wait(3.0)
	var m := w.map
	var sea := float(w.voxels.sea)
	var c := Vector2(w.voxels.size.x, w.voxels.size.z) * 0.5
	# a beach with deep water in front of it
	var shore := Vector2.ZERO; var dirv := Vector2.RIGHT; var best := 1e9
	for gz in range(64, w.voxels.size.z - 64, 16):
		for gx in range(64, w.voxels.size.x - 64, 16):
			var h: float = m.far_sample(gx, gz).h
			if h < sea + 0.5 or h > sea + 2.5: continue
			for k in 8:
				var d := Vector2.from_angle(TAU * k / 8.0)
				if m.far_sample(gx + d.x * 14, gz + d.y * 14).h < sea - 5.0 and m.far_sample(gx + d.x * 30, gz + d.y * 30).h < sea - 5.0 and Vector2(gx, gz).distance_to(c) < best:
					best = Vector2(gx, gz).distance_to(c); shore = Vector2(gx, gz); dirv = d
	print("[g3s] shore ", shore, " facing ", dirv)
	var yaw := atan2(-dirv.x, -dirv.y)
	var gy: float = m.far_sample(shore.x, shore.y).h
	_hud(false)
	await _go(Vector3(shore.x, gy + 1.0, shore.y), yaw, -0.06)
	await _snap("sea_shore")
	# raft and sinking things on the water in front
	var at := Vector3(shore.x + dirv.x * 12.0, sea + 2.0, shore.y + dirv.y * 12.0)
	var crates: Array[Prop] = []
	for i in 6: crates.append(w.props.spawn("kitchen_crate", Transform3D(Basis(), at + Vector3((i % 3) * 1.05 - 1.0, 0, (i / 3) * 1.05 - 0.5))))
	for i in 5: w.constraints.add("weld", crates[i].pid, crates[i + 1].pid, {}, 0)
	w.props.spawn("proto_barrel_a", MapUtil.prop_xf("proto_barrel_a", at + Vector3(0.0, 3.0, 0.0)))
	for k in 3: w.props.spawn("kitchen_crate", Transform3D(Basis(), at + Vector3(-5.0 + k * 3.0, 1.0 + k, 3.0)))
	await _wait(8.0)
	await _snap("sea_raft")
	# in the water: swimming at the surface, then diving
	await _go(Vector3(shore.x + dirv.x * 8.0, sea + 0.5, shore.y + dirv.y * 8.0), yaw, -0.1)
	await _snap("sea_swim")
	await _go(Vector3(shore.x + dirv.x * 10.0, sea - 4.0, shore.y + dirv.y * 10.0), yaw, 0.15)
	await _snap("sea_under")
	await _go(Vector3(shore.x + dirv.x * 10.0, sea - 2.0, shore.y + dirv.y * 10.0 + 4.0), yaw + 2.6, 0.5)
	await _snap("sea_under_up")
	# the dead on the Frontier, with the Deadlands HUD
	_hud(true)
	var sp: Vector3 = m.spawns(0)[0].origin
	await _go(sp + Vector3(0, 1, 0), 0.6, -0.05)
	for z: Npc in w.npcs.list(): z.idle = false
	await _wait(10.0)
	await _snap("dead_hud")
	_hud(false)
	for z: Npc in w.npcs.list(): print("[g3s] zombie ", z.kind, " ", z.pos.distance_to(sp))
	# the places
	var s0: Dictionary = m.plan().sheds[0]
	await _go(Vector3(s0.x + 0.5, s0.y + 2.0, s0.z + 14.5), 0.0, -0.1)
	await _snap("shed_day")
	var radio: Vector3 = m.points("radio")[0]
	await _go(radio + Vector3(13.0, 3.0, 13.0), PI / 4.0, 0.3)
	await _snap("radio_day")
	mode.clock = mode.DAY_LEN + 20.0
	await _go(Vector3(s0.x + 0.5, s0.y + 2.0, s0.z + 12.5), 0.0, 0.0)
	await _wait(3.0)
	await _snap("shed_night")
	await _go(radio + Vector3(13.0, 3.0, 13.0), PI / 4.0, 0.3)
	await _snap("radio_night")
	await _go(Vector3(s0.x + 0.5, s0.y + 0.1, s0.z + 2.5), 0.9, 0.0)
	await _snap("shed_inside_night")
	print("[g3s] shots PASS")
	get_tree().quit(0)
