extends Node
## Props dropped over a streamed world while the player leaves must land (w_large contr flake): drops many crates with and without a teleport.
## ./gd run -- --host --map=frontier --world-size=1024x128x1024 --world-dir=<abs dir> --seed=4242 --port=32966 --no-ui --no-save --test=res://tests/g3_drop.gd [--leave]
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld

func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "g3_drop"))
	for i in 10: await get_tree().process_frame
	w = Game.world; v = w.voxels
	var me: PlayerInfo = Game.players.get(1)
	var leave := Config.args.has("leave")
	for round in int(Config.args.get('rounds', 6)):
		var spawn: Transform3D = w.map.spawns(0)[(round + int(Config.args.get('first', 0))) * 2 % 12]
		me.position = spawn.origin
		var t0 := Time.get_ticks_msec()
		while not v.streamer.collision_ready(me.position) and Time.get_ticks_msec() - t0 < 30000: await get_tree().process_frame
		await get_tree().create_timer(1.0).timeout
		var pids: Array[int] = []
		for i in 3:
			var pos := me.position + Vector3(-6 + i * 2, 14, 0)
			var pr := w.props.spawn("kitchen_crate", Transform3D(Basis(), pos))
			pids.append(pr.pid)
		if leave:
			me.position = me.position + Vector3(300, 0, 0)
			me.position.y = w.map.surface_y(me.position.x, me.position.z) + 2.0
		var lastp := {}
		for k in 360:
			await get_tree().physics_frame
			for pid in pids:
				var pr := w.props.get_prop(pid)
				if pr != null: lastp[pid] = [pr.global_position, pr.linear_velocity, pr.sleeping]
		var lost := 0
		for pid in pids:
			if w.props.get_prop(pid) == null:
				lost += 1
				var lp: Array = lastp[pid]
				var c := Vector3i((lp[0] as Vector3).floor()); c.y = 60
				var col := ""
				for yy in range(c.y, -1, -1): col += str(v.get_block(Vector3i(c.x, yy, c.z))) + (" " if yy % 10 != 0 else "|")
				var rs := ""
				for dz in range(-1, 2):
					for dx in range(-1, 2):
						var o := Vector3(lp[0].x + dx * 0.5, 60.0, lp[0].z + dz * 0.5)
						var h := w.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + Vector3.DOWN * 80.0, Layers.WORLD))
						rs += "%s " % (str(snappedf(h.position.y, 0.01)) if not h.is_empty() else "none")
				print("[b] rays around: ", rs, " ready ", v.streamer.collision_ready(lp[0]))
				print("[b] lost crate last ", lp, " blocks ", col, " surf ", w.map.surface_y(c.x, c.z))
		T.ok(lost == 0, "round %d: %d of 3 crates lost (leave=%s)" % [round, lost, leave])
	T.finish(get_tree(), "g3_drop")
