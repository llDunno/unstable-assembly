class_name Combat
extends Node
## OWNER C. Health, damage, weapons, explosions. Handles "weapon:" items.
signal kill_feed(attacker: String, victim: String, cause: String)  ## clients
signal local_hurt(amount: int, from_dir: Vector3)                  ## clients, for the damage indicator
signal hit_marker(killed: bool)                                    ## clients: the local player's shot hurt someone
signal ammo_changed(mag: int, reserve: int)                        ## clients: the selected weapon's magazine and reserve (-1 = infinite, hide)

var world: World
var weapons: WeaponNet              ## OWNER N: weapon types, ammo, reload, projectiles
var _marker: HitMarker

func setup(w: World) -> void:
	world = w
	Net.on_server(PMsg.FIRE, _sv_fire, [Proto.V3, Proto.V3, Proto.I], 25.0)
	Net.on_client(PMsg.DAMAGE, _cl_damage)
	Net.on_client(PMsg.SHOT_FX, _cl_shot_fx)
	Net.on_client(PMsg.HIT_CONFIRM, _cl_hit_confirm)
	Net.on_client(PMsg.FX, _cl_fx)
	weapons = WeaponNet.new(); weapons.name = "Weapons"; add_child(weapons); weapons.setup(w, self)
	if not Net.is_dedicated():
		var h := WeaponHandler.new(); h.world = w
		w.add_handler(h)
		_marker = HitMarker.new(); add_child(_marker)

# --- server API ----------------------------------------------------------------------
func damage(vic: PlayerInfo, amount: int, att: PlayerInfo, cause: String, dir := Vector3.ZERO) -> void:
	if not Net.is_server() or vic == null or not vic.alive or amount <= 0: return
	if not world.mode.can_damage(att, vic): return
	amount = world.items.absorb(vic, amount, cause)
	if amount <= 0: return
	vic.health = maxi(0, vic.health - amount)
	Net.send(vic.id, PMsg.DAMAGE, [amount, dir])
	if att != null and att != vic and cause == "explosion": Net.send(att.id, PMsg.HIT_CONFIRM, [vic.health <= 0, amount])   # a launcher or grenade hit counts as a hit too
	world.players.announce_hit(vic, dir, amount, cause)
	if vic.health <= 0: world.players.kill(vic, att, cause)
	else: Game.push_info(vic)

func heal(p: PlayerInfo, amount: int) -> void:
	if not Net.is_server() or not p.alive: return
	p.health = clampi(p.health + amount, 0, 100)
	Game.push_info(p)

func explode(pos: Vector3, radius: float, dmg: float, by := 0) -> void:
	if not Net.is_server(): return
	if world.factory != null and not world.factory.runs_at(pos): world.factory.defer_blast(pos, radius, dmg, by); return   # unwatched: it goes off when somebody comes near
	world.ping.noise.emit("explode", pos, by, clampf(radius / 4.0, 0.5, 1.6))
	var att: PlayerInfo = Game.players.get(by)
	var ss := world.get_world_3d().direct_space_state
	for p: PlayerInfo in Game.players.values():
		if not p.alive or not p.ready: continue
		var c := p.position + Vector3.UP * 0.9
		var d := pos.distance_to(c)
		if d > radius: continue
		var fall := 1.0 - d / radius
		if not ss.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.1, c, Layers.WORLD)).is_empty(): fall *= 0.4
		var dir := (c - pos).normalized() if d > 0.05 else Vector3.UP
		damage(p, roundi(dmg * fall), att, "explosion", dir)
		world.players.impulse(p, dir * fall * 16.0 + Vector3.UP * fall * 7.0)
	for prop: Prop in world.props.props.values():
		if not is_instance_valid(prop) or not prop.is_inside_tree(): continue   # a barrel that blew up earlier in this loop is already out of the tree
		var d := pos.distance_to(prop.global_position)
		if d > radius: continue
		var fall := 1.0 - d / radius
		var dir := (prop.global_position - pos).normalized() if d > 0.05 else Vector3.UP
		prop.sleeping = false
		prop.apply_central_impulse(dir * fall * prop.mass * 12.0 + Vector3.UP * fall * prop.mass * 3.0)
		world.props.damage(prop, dmg * fall, by, "blast")
	for d in get_tree().get_nodes_in_group("drones"):
		var dist := pos.distance_to((d as Node3D).global_position)
		if dist < radius: d.take_damage(dmg * (1.0 - dist / radius), by)
	world.npcs.explosion(pos, radius, dmg, by)
	_break_blocks(pos, radius, dmg, att, by)
	world.debris.blast(pos, radius, dmg)
	if world.mode.has_method("on_explosion"): world.mode.call("on_explosion", pos, radius, dmg, by)
	fx("explosion", pos, Vector3(radius, 0, 0))

func _break_blocks(pos: Vector3, radius: float, dmg: float, att: PlayerInfo, by: int) -> void:
	var r := minf(radius, 10.0) * 0.9
	var rng := RandomNumberGenerator.new(); rng.seed = hash(Vector3i(pos.floor()))   # the same blast always digs the same crater
	var cells := []
	var lo := Vector3i((pos - Vector3.ONE * r).floor()); var hi := Vector3i((pos + Vector3.ONE * r).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var cell := Vector3i(x, y, z)
				var dist := pos.distance_to(Vector3(cell) + Vector3.ONE * 0.5)
				if dist > r: continue
				var id := world.voxels.get_block(cell)
				if id == 0 or Registry.block(id).get("hidden", false): continue
				world.sim.hit_block(cell, dmg * (1.0 - dist / maxf(radius, 0.1)), by, "blast")
				if att != null and not world.mode.can_edit_block(att, cell, 0): continue
				if rng.randf() >= blast_chance(1.0 - dist / maxf(r, 0.1), Materials.block_hardness(id)): continue
				cells.append(cell)
	if not cells.is_empty(): world.voxels.set_blocks(cells, 0, by)

## Chance that a block of this hardness goes in a blast (DEPTH 212): falloff (1 at the centre, 0 at the rim) x 6 / hardness,
## so sand and dirt go at once, stone and brick a little out from the rim, concrete never entirely and obsidian rarely.
static func blast_chance(falloff: float, hardness: float) -> float:
	return clampf(falloff * 6.0 / maxf(hardness, 1.0), 0.0, 1.0)

func fx(kind: String, pos: Vector3, extra := Vector3.ZERO) -> void:
	if not Net.is_server(): return
	Net.broadcast(PMsg.FX, [kind, pos, extra], Proto.CH_CTRL if kind == "explosion" else Proto.CH_SNAP)

# --- weapons: see WeaponNet ----------------------------------------------------------------
func _sv_fire(peer: int, d: Array) -> void: weapons.fire(peer, d[0], d[1], d[2])

## What a mode's on_shot() gets: {} for a miss, else kind/ref/pos/normal/cell like World.aim().
func _shot_hit(res: Dictionary) -> Dictionary:
	if res.kind == "none": return {}
	var ref: int = res.prop.pid if res.get("prop") != null else (res.victim.id if res.get("victim") != null else (res.npc.nid if res.get("npc") != null else 0))
	return {"kind": res.kind, "ref": ref, "pos": res.pos, "normal": res.normal, "cell": Vector3i((res.pos - res.normal * 0.01).floor())}

# --- client ----------------------------------------------------------------------------------
func _cl_damage(d: Array) -> void:
	if Net.is_dedicated(): return
	local_hurt.emit(d[0], -d[1])   # UI wants the direction toward the source
	Sfx.play("hurt")
	var local := world.players.local
	if local != null: local.kick += 0.03 * Comfort.shake(); local.shake = maxf(local.shake, 0.5)

func _cl_shot_fx(d: Array) -> void:
	if Net.is_dedicated(): return
	var shooter := world.players.node_of(d[0]) as RemotePlayer
	var start: Vector3 = d[1]
	var first: bool = d[4] if d.size() > 4 else true
	if shooter != null:
		if first: shooter.avatar.shoot()
		start = shooter.avatar.muzzle_global()
		if first: weapons.play_fire_sound(d[2], start)
	Fx.tracer(world, start, d[1])
	if d[3] != Vector3.ZERO: Fx.impact(world, d[1], d[3])

func _cl_hit_confirm(d: Array) -> void:
	if Net.is_dedicated(): return
	var head: bool = d.size() > 2 and bool(d[2])   # [killed, damage, head]: the server says when the head was hit
	Sfx.play("kill" if d[0] else "hit", null, 0.0, 1.0 if d[0] or not head else 1.22)   # a kill has its own small chime, a headshot a higher tap
	_marker.flash(d[0], int(d[1]) if d.size() > 1 else 0, head)
	hit_marker.emit(d[0])

func _cl_fx(d: Array) -> void:
	if Net.is_dedicated(): return
	match d[0]:
		"explosion": Fx.explosion(world, d[1], d[2].x)
		"drone_death": Fx.explosion(world, d[1], 1.5)
		"impact", "spark": Fx.impact(world, d[1], d[2])
		"tracer": Fx.tracer(world, d[1], d[2])
