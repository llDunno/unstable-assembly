extends Node
## The researcher's measurement (docs/finish/guns_combat.md, "Not finished" 1), host with no network delay: a walker and a runner come at the player; for 150 frames a ray is
## aimed from the side at the middle of the DRAWN chest and the server's judgement is asked. Before the change the ray is judged where the npc is now, after it where it was 0.1 s ago.
##   ./gd run -- --host --map=flatgrass --port=P --no-ui --no-save --test=res://tests/rf_hits_probe.gd
func _w(s: float) -> void: await get_tree().create_timer(s).timeout
func _ready() -> void:
	process_priority = 1000
	await _w(4.0)
	var w: World = Game.world
	w.players.local.bot = {"yaw": 0.0, "pitch": 0.0}
	var lp: Vector3 = w.players.local.global_position
	for kind in ["walker", "runner"]:
		var n: Npc = w.npcs.spawn(kind, lp + Vector3(14, 0, -14), {})
		if n == null: print("[rf] no spawn"); continue
		await _w(2.5)
		var mx := 0.0; var sum := 0.0; var c := 0; var miss := 0; var tracer := 0; var spd := 0.0; var last := n.pos
		var lt := Time.get_ticks_usec()
		for i in 150:
			await get_tree().process_frame
			if not is_instance_valid(n): break
			var v = w.npcs._views.get(n.nid)
			if v == null: continue
			var d := Vector2(v.position.x - n.pos.x, v.position.z - n.pos.z).length()
			var dist := Vector2(n.pos.x - last.x, n.pos.z - last.z).length(); last = n.pos
			spd += dist
			sum += d; c += 1; mx = maxf(mx, d)
			# a shot from the side (across its path) at the middle of the drawn body, chest height
			var q: Vector3 = (v.position as Vector3) + Vector3.UP * 1.0
			var walk := (lp - n.pos); walk.y = 0; walk = walk.normalized()
			var side := walk.cross(Vector3.UP).normalized()
			var hit: Dictionary = w.npcs.callv("ray", [q + side * 10.0, -side, 20.0, 0.1]) if w.npcs.has_method("_rewind") else w.npcs.ray(q + side * 10.0, -side, 20.0)   # after the change: judged where it was 0.1 s ago, what a shot at round trip 0 looks back
			if hit.is_empty(): miss += 1
			if w.npcs.has_method("view_ray"):   # the shooter's own tracer: it must end on the drawn body (within 0.2 m of its surface)
				var vr: Dictionary = w.npcs.call("view_ray", q + side * 10.0, -side, 20.0)
				if not vr.is_empty() and (q + side * 10.0 + (-side) * float(vr.t)).distance_to(q) <= float(NpcKinds.data(kind).radius) * 1.1 + 0.2: tracer += 1
		var secs := (Time.get_ticks_usec() - lt) / 1e6
		print("[rf] ", kind, " frames ", c, " speed ", spd / maxf(secs, 0.01), " drawn behind: mean ", sum / maxi(c, 1), " max ", mx, " misses aimed at the drawn chest from the side ", miss, " of ", c, "; the tracer ends on the drawn body in ", tracer, " of ", c)
		w.npcs.explosion(n.pos, 5.0, 9999.0, 0)
	get_tree().quit()
