class_name Hitscan
## Server-side hitscan: lag-compensated ray against player capsules, occluded by world and props.
const RANGE := 60.0

## Distance along the ray to the capsule a-b (radius r), or -1.
static func ray_capsule(o: Vector3, d: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var ba := b - a; var oa := o - a
	var baba := ba.dot(ba); var bard := ba.dot(d); var baoa := ba.dot(oa)
	var rdoa := d.dot(oa); var oaoa := oa.dot(oa)
	var qa := baba - bard * bard
	var qb := baba * rdoa - baoa * bard
	var qc := baba * oaoa - baoa * baoa - r * r * baba
	var h := qb * qb - qa * qc
	if qa > 1e-8:
		if h < 0.0: return -1.0
		var t := (-qb - sqrt(h)) / qa
		var y := baoa + t * bard
		if y > 0.0 and y < baba: return t if t >= 0.0 else -1.0
	var best := -1.0
	for c in [a, b]:
		var oc: Vector3 = o - c
		var bb := d.dot(oc); var cc := oc.dot(oc) - r * r
		var disc := bb * bb - cc
		if disc < 0.0: continue
		var t := -bb - sqrt(disc)
		if t >= 0.0 and (best < 0.0 or t < best): best = t
	return best

## {kind: none|world|prop|drone|player|npc, pos, normal, victim, prop, npc, head}; `reach` is the weapon's range.
static func trace(world: World, shooter: PlayerInfo, origin: Vector3, dir: Vector3, back: float, reach := RANGE) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * reach, Layers.WORLD | Layers.PROPS)
	var wh := world.get_world_3d().direct_space_state.intersect_ray(q)
	var res := {"kind": "none", "pos": origin + dir * reach, "normal": Vector3.ZERO, "head": false}
	var best := reach
	if not wh.is_empty():
		var c: Node = wh.collider
		best = origin.distance_to(wh.position)
		res = {"kind": "prop" if c.get_meta("kind", "decor") == "prop" else "world", "pos": wh.position, "normal": wh.normal,
			"prop": world.props.get_prop(int(c.get_meta("ref", 0))) if c.get_meta("kind", "") == "prop" else null, "block": c.get_meta("kind", "") == "block", "head": false}
	for d in world.get_tree().get_nodes_in_group("drones"):
		var c: Vector3 = (d as Node3D).global_position
		var t := ray_capsule(origin, dir, c - Vector3.UP * 0.05, c + Vector3.UP * 0.05, 0.7)
		if t >= 0.0 and t < best:
			best = t
			res = {"kind": "drone", "pos": origin + dir * t, "normal": -dir, "node": d, "head": false}
	for peer: int in Game.players:
		var sp := world.players.server_player(peer)
		var v: PlayerInfo = Game.players[peer]
		if sp == null or v == shooter or not v.alive or not world.mode.can_damage(shooter, v): continue
		var s := sp.at(back, v.position)
		var pos: Vector3 = s[0]; var h: float = s[1]; var r: float = s[2]
		var t := ray_capsule(origin, dir, pos + Vector3.UP * r, pos + Vector3.UP * maxf(h - r, r), r)
		if t >= 0.0 and t < best:
			best = t
			res = {"kind": "player", "pos": origin + dir * t, "normal": -dir, "victim": v, "head": origin.y + dir.y * t - pos.y > h - 0.32}
	var nh := world.npcs.ray(origin, dir, best, back)   # undead are judged where the shooter saw them, as players are
	if not nh.is_empty():
		res = {"kind": "npc", "pos": origin + dir * nh.t, "normal": -dir, "npc": nh.npc, "head": nh.head}
	return res
