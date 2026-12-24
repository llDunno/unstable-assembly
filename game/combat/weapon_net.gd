class_name WeaponNet
extends Node
## OWNER N. Weapon rules for all weapon types in data/weapons.json: gun (hitscan pellets, lag compensated), projectile
## (server shell), thrown (grenade with fuse and bounce), melee (cone). Server: fire(), reload, ammo and ownership checks
## when mode.uses_ammo(). Client: ammo state for the HUD, projectile visuals, sounds.
## Messages 180-186: RELOAD, AMMO, ADS, PROJ_ADD, PROJ_END, SWING, RELOADING.
const RELOAD := 180      ## C->S [weapon id]
const AMMO := 181        ## S->C [weapon id, magazine, reserve, magazine size]; -1 = infinite
const ADS := 182         ## C->S [aiming down sights]
const PROJ_ADD := 183    ## S->C [id, weapon id, position, velocity]
const PROJ_END := 184    ## S->C [id, position]
const SWING := 185       ## S->C others [peer, weapon id]
const RELOADING := 186   ## S->C owner [weapon id, seconds]
const GRAVITY_GRENADE := 20.0
const MAX_ACTIVE := 6    ## live projectiles per player

signal ammo_state(weapon_id: int, mag: int, reserve: int)   ## client
signal reload_started(weapon_id: int, seconds: float)       ## client

var world: World
var combat: Combat
var state := {}          ## client: weapon id -> [mag, reserve]
var _st := {}            ## server: peer -> {ads, reload_end, reload_w}
var _mk := {}            ## server: peer -> {weapon key: upgrade level 0-2}
var _proj := {}          ## server: id -> {def, pos, vel, age, by, rid}
var _views := {}         ## client: id -> {node, vel, grav, age, bounce}
var _next := 1
var _by_id := {}

func setup(w: World, c: Combat) -> void:
	world = w; combat = c
	Net.on_server(RELOAD, _sv_reload, [Proto.I], 6.0)   # weapon id 0 = stop my reload (a switch sends it)
	Net.on_server(ADS, func(peer: int, d: Array): _state(peer).ads = d[0], [Proto.B], 10.0)
	Net.on_client(AMMO, _cl_ammo)
	Net.on_client(PROJ_ADD, _cl_proj_add)
	Net.on_client(PROJ_END, _cl_proj_end)
	Net.on_client(SWING, _cl_swing)
	Net.on_client(RELOADING, func(d: Array): reload_started.emit(d[0], d[1]))

static func def_of(id: int) -> Dictionary:
	for k: String in Registry.weapons:
		if int(Registry.weapons[k].id) == id: return (Registry.weapons[k] as Dictionary).merged({"title": Registry.weapons[k].name, "name": k}, true)
	return {}

static func def_key(key: String) -> Dictionary:
	if not Registry.weapons.has(key): return {}
	return (Registry.weapons[key] as Dictionary).merged({"title": Registry.weapons[key].name, "name": key}, true)

func _state(peer: int) -> Dictionary:
	return _st.get_or_add(peer, {"ads": false, "reload_end": 0.0, "reload_w": 0})

func forget(peer: int) -> void: _st.erase(peer)

## Upgrade level of one weapon for one player (0 = none). data/weapons.json "mk" lists the multipliers of Mk II and Mk III.
func set_mk(p: PlayerInfo, key: String, level: int) -> void:
	if p == null or not Registry.weapons.has(key): return
	_mk.get_or_add(p.id, {})[key] = clampi(level, 0, (Registry.weapons[key].get("mk", []) as Array).size())
	if Net.is_server() and p.alive: push_ammo(p, key)

func mk_level(p: PlayerInfo, key: String) -> int: return _mk.get(p.id, {}).get(key, 0) if p != null else 0

## The weapon's data with the player's upgrade applied (dmg, mag, reload, radius, cd multipliers). Combat reads weapons through this.
func stats(p: PlayerInfo, key: String) -> Dictionary:
	var def := def_key(key)
	var lvl := mk_level(p, key)
	if def.is_empty() or lvl <= 0: return def
	var m: Dictionary = (def.mk as Array)[lvl - 1]
	for f: String in m:
		if f == "mag": def[f] = int(roundf(def[f] * m[f]))
		else: def[f] = def[f] * m[f]
	return def

# ============================================================================ server: firing
func fire(peer: int, origin: Vector3, dir_in: Vector3, wid: int) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var sp := world.players.server_player(peer)
	var def := def_of(wid)
	if p == null or sp == null or not p.alive or p.vehicle != 0 or def.is_empty(): return
	def = stats(p, def.name)
	var now := Time.get_ticks_msec() / 1000.0
	if now < sp.fire_ready - 0.05 or not world.mode.can_use_weapon(p): return
	if dir_in.length() < 0.5: return
	var dir := dir_in.normalized()
	var key: String = def.name
	var st := _state(peer)
	var ammo := world.mode.uses_ammo()
	if not ammo and not world.mode.weapons_free() and key not in p.meta.get("loadout_w", []): return
	if ammo:
		if world.items.count_of(p, "weapon:" + key) <= 0: return
		if st.reload_end > now and st.reload_w == wid: return
		if st.reload_w != 0 and st.reload_w != wid: cancel_reload(peer)   # a shot with another gun: the first one was put away
		if def.type == "thrown":
			if world.items.count_of(p, "ammo:" + def.ammo) <= 0: push_ammo(p, key); return
		elif def.type != "melee" and world.items.ammo_in_mag(p, key) <= 0:
			push_ammo(p, key); return
	sp.fire_ready = maxf(sp.fire_ready, now - 0.05) + def.cd * 0.85
	if world.mode.has_method("end_spawn_protection"): world.mode.call("end_spawn_protection", p)   # any attack that is accepted (gun, launcher, grenade, bat, knife) ends the respawn protection
	if origin.distance_to(world.players.eye(p)) > 1.5: origin = world.players.eye(p)
	if ammo:
		if def.type == "thrown": world.items.take(p, "ammo:" + def.ammo, 1)
		elif def.type != "melee": world.items.set_mag(p, key, world.items.ammo_in_mag(p, key) - 1)
		push_ammo(p, key)
	world.ping.noise.emit_radius("shoot", origin, float(def.get("noise", 40.0)), peer)
	var back := clampf(Net.ping_of(peer) / 1000.0 + 0.1, 0.1, 0.25)
	match def.type:
		"gun": _fire_gun(p, peer, def, origin, dir, back, st.ads)
		"projectile": _launch(p, peer, def, origin, dir, false)
		"thrown": _launch(p, peer, def, origin, dir, true)
		"melee": _fire_melee(p, peer, def, origin, dir, back)

func _fire_gun(p: PlayerInfo, peer: int, def: Dictionary, origin: Vector3, dir: Vector3, back: float, ads: bool) -> void:
	var n: int = def.pellets
	var spread: float = def.spread * (def.get("ads_spread", 1.0) if ads and def.get("zoom", 0) > 0 else 1.0)
	var victims := {}   ## peer -> [PlayerInfo, damage]
	var npcs := {}      ## nid -> [Npc, damage, head]
	var drone_dmg := 0.0
	var first_res := {}
	for i in n:
		var d := dir if n == 1 else _spread_dir(dir, spread)
		var res := Hitscan.trace(world, p, origin, d, back, def.range)
		if i == 0: first_res = res
		if not world.constraints.cons.is_empty(): RopeCut.cut_path(world.constraints, origin, res.pos, peer)   # a bullet through a rope cuts it
		var normal := Vector3.ZERO
		match res.kind:
			"player":
				var v: PlayerInfo = res.victim
				var e: Array = victims.get_or_add(v.id, [v, 0.0, false])
				e[1] += def.dmg * (def.head if res.head else 1.0); e[2] = e[2] or res.head
				normal = -d
			"npc":
				var e: Array = npcs.get_or_add(res.npc.nid, [res.npc, 0.0, false])
				e[1] += def.dmg * (def.head if res.head else 1.0); e[2] = e[2] or res.head
				normal = -d
			"prop":
				normal = res.normal
				var prop: Prop = res.prop
				if prop != null and is_instance_valid(prop):
					prop.sleeping = false
					prop.apply_impulse(d * def.dmg * 0.6 * sqrt(maxf(prop.mass, 1.0)), res.pos - prop.global_position)
					world.props.damage(prop, def.dmg, peer)
			"drone":
				normal = res.normal
				res.node.take_damage(def.dmg, peer)
				drone_dmg += def.dmg
				if res.node.hp <= 0.0: Net.send(peer, PMsg.HIT_CONFIRM, [true, def.dmg])
				else: Net.send(peer, PMsg.HIT_CONFIRM, [false, def.dmg])
			"world":
				normal = res.normal
				if res.get("block", false): world.sim.hit_block(Vector3i((res.pos - res.normal * 0.01).floor()), def.dmg, peer, "shot")
		Net.broadcast(PMsg.SHOT_FX, [peer, res.pos, def.id, normal, i == 0], Proto.CH_SNAP, peer)
	for e: Array in victims.values():
		var v: PlayerInfo = e[0]
		combat.damage(v, roundi(e[1]), p, def.name, dir)
		Net.send(peer, PMsg.HIT_CONFIRM, [not v.alive, roundi(e[1]), e[2]])
	for e: Array in npcs.values():
		var npc: Npc = e[0]
		if not is_instance_valid(npc): continue
		npc.last_hit_head = e[2]
		npc.take_damage(e[1], peer)
		npc.knock(dir * (1.5 + n * 0.15))
		Net.send(peer, PMsg.HIT_CONFIRM, [npc.hp <= 0.0, roundi(e[1]), e[2]])
	if world.mode.has_method("on_shot"): world.mode.call("on_shot", p, combat._shot_hit(first_res), first_res.get("victim"))

func _spread_dir(dir: Vector3, deg: float) -> Vector3:
	var b := Basis.looking_at(dir)
	var r := deg_to_rad(deg)
	var a := randf() * TAU; var m := absf(randfn(0.0, r * 0.5))
	return (b * Vector3(cos(a) * m, sin(a) * m, -1.0)).normalized()

func _fire_melee(p: PlayerInfo, peer: int, def: Dictionary, origin: Vector3, dir: Vector3, back: float) -> void:
	var cone := cos(deg_to_rad(float(def.get("cone", 60.0))))
	var reach: float = def.range
	var knock: float = def.get("knock", 4.0)
	var hit := false
	var ss := world.get_world_3d().direct_space_state
	for v: PlayerInfo in Game.players.values():
		if v == p or not v.alive or not v.ready or not world.mode.can_damage(p, v): continue
		var sv := world.players.server_player(v.id)
		var pos: Vector3 = sv.at(back, v.position)[0] if sv != null else v.position
		var to := pos + Vector3.UP * 1.0 - origin
		var dist := to.length()
		if dist > reach + 0.4 or dist < 0.01 or dir.dot(to / dist) < cone: continue
		if not ss.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + to, Layers.WORLD)).is_empty(): continue
		combat.damage(v, def.dmg, p, def.name, dir)
		world.players.impulse(v, dir * knock + Vector3.UP * 2.0)
		Net.send(peer, PMsg.HIT_CONFIRM, [not v.alive, def.dmg])
		hit = true
	for npc: Npc in world.npcs.melee_targets(origin, dir, reach, cone, back):
		npc.last_hit_head = false
		npc.take_damage(def.dmg, peer)
		npc.knock(dir * knock * 1.2)
		Net.send(peer, PMsg.HIT_CONFIRM, [npc.hp <= 0.0, def.dmg])
		hit = true
	if not world.constraints.cons.is_empty() and RopeCut.cut_path(world.constraints, origin, origin + dir * reach, peer) > 0: hit = true   # a blade cuts a rope
	var h := world.aim(origin, dir, reach, Layers.WORLD | Layers.PROPS, [world.players.server_player(peer).proxy.get_rid()])
	if not h.is_empty() and h.kind == "prop":
		var prop := world.props.get_prop(int(h.ref))
		if prop != null and is_instance_valid(prop):
			world.matter.on_melee(prop, str(def.name), peer)
			prop.sleeping = false
			prop.apply_impulse(dir * def.dmg * 0.25 * sqrt(maxf(prop.mass, 1.0)), h.pos - prop.global_position)
			world.props.damage(prop, def.dmg * 0.3, peer)
			hit = true
	elif not h.is_empty(): hit = true
	Net.broadcast(SWING, [peer, def.id, hit], Proto.CH_SNAP, peer)
	if hit and not h.is_empty() and h.kind != "prop": Net.broadcast(PMsg.FX, ["spark", h.pos, h.normal], Proto.CH_SNAP)

# ---------------------------------------------------------------------------- server: shells and grenades
func _launch(p: PlayerInfo, peer: int, def: Dictionary, origin: Vector3, dir: Vector3, thrown: bool) -> void:
	var mine := 0
	for pr: Dictionary in _proj.values(): if pr.by == peer: mine += 1
	if mine >= MAX_ACTIVE: return
	var d := _spread_dir(dir, def.spread) if def.spread > 0.0 else dir
	var speed: float = def.get("speed", 20.0)
	var vel := d * speed + (Vector3.UP * 2.5 if thrown else Vector3.ZERO)
	var pos := origin + dir * 0.6
	var id := _next; _next += 1
	_proj[id] = {"def": def, "pos": pos, "vel": vel, "age": 0.0, "by": peer, "thrown": thrown, "rid": world.players.server_player(peer).proxy.get_rid()}
	Net.broadcast(PROJ_ADD, [id, def.id, pos, vel], Proto.CH_CTRL)

func _physics_process(dt: float) -> void:
	if Net.is_server():
		if not _proj.is_empty(): _step_projectiles(dt)
		if not _st.is_empty(): _step_reloads()
	_step_views(dt)

func _step_projectiles(dt: float) -> void:
	var ss := world.get_world_3d().direct_space_state
	for id in _proj.keys():
		var pr: Dictionary = _proj[id]
		var def: Dictionary = pr.def
		pr.age += dt
		var thrown: bool = pr.thrown
		pr.vel.y -= (GRAVITY_GRENADE if thrown else float(def.get("grav", 6.0))) * dt
		var from: Vector3 = pr.pos
		var to: Vector3 = from + pr.vel * dt
		var mask := (Layers.WORLD | Layers.PROPS) if thrown else (Layers.WORLD | Layers.PROPS | Layers.PLAYERS | Layers.SEATED)
		var q := PhysicsRayQueryParameters3D.create(from, to, mask, [pr.rid] if pr.age < 0.25 else [])
		var h := ss.intersect_ray(q)
		var npc_hit := {}
		if not thrown:
			var seg := to - from
			var sl := seg.length()
			npc_hit = world.npcs.ray(from, seg / maxf(sl, 0.0001), sl)
		if not npc_hit.is_empty() and (h.is_empty() or npc_hit.t < from.distance_to(h.position)):
			_detonate(id, from + (to - from).normalized() * npc_hit.t)
			continue
		if not h.is_empty():
			if not thrown:
				_detonate(id, h.position + h.normal * 0.1)
				continue
			var n: Vector3 = h.normal
			pr.vel = bounce_vel(pr.vel, n)
			pr.pos = h.position + n * 0.06
		else:
			pr.pos = to
		if thrown and pr.vel == Vector3.ZERO: pr.vel.y = 0.0
		if thrown and pr.age >= float(def.get("fuse", 2.5)): _detonate(id, pr.pos + Vector3.UP * 0.15)
		elif pr.age > 12.0: _detonate(id, pr.pos)

## One bounce of a thrown grenade, for the server's grenade and for the ball drawn on every screen (they must not drift apart, or the blast
## goes off somewhere else than the ball): 55 percent lost along the surface, 25 percent of the sliding speed, and below 1.2 m/s it rests.
static func bounce_vel(vel: Vector3, n: Vector3) -> Vector3:
	var v := vel.bounce(n) * 0.45
	v -= (v - n * v.dot(n)) * 0.25
	return Vector3.ZERO if v.length() < 1.2 else v

func _detonate(id: int, pos: Vector3) -> void:
	var pr: Dictionary = _proj[id]
	_proj.erase(id)
	Net.broadcast(PROJ_END, [id, pos], Proto.CH_CTRL)
	combat.explode(pos, float(pr.def.get("radius", 4.5)), float(pr.def.dmg), pr.by)

# ---------------------------------------------------------------------------- server: ammo and reload
## Server: the reload of this player ends here; the gun keeps the rounds it had.
func cancel_reload(peer: int) -> void:
	var st: Dictionary = _st.get(peer, {})
	if st.is_empty(): return
	st.reload_w = 0; st.reload_end = 0.0

func _sv_reload(peer: int, d: Array) -> void:
	if int(d[0]) == 0: cancel_reload(peer); return
	var p: PlayerInfo = Game.players.get(peer)
	var def := def_of(d[0])
	if p == null or not p.alive or def.is_empty() or not world.mode.uses_ammo(): return
	def = stats(p, def.name)
	if def.type != "gun" and def.type != "projectile": return
	var key: String = def.name
	var st := _state(peer)
	var now := Time.get_ticks_msec() / 1000.0
	if st.reload_w != 0 and st.reload_w != d[0]: cancel_reload(peer)   # another gun is asked for: the earlier reload is over
	if st.reload_end > now or world.items.count_of(p, "weapon:" + key) <= 0: return
	if world.items.ammo_in_mag(p, key) >= int(def.mag) or world.items.count_of(p, "ammo:" + def.ammo) <= 0: return
	st.reload_end = now + float(def.reload); st.reload_w = d[0]
	Net.send(peer, RELOADING, [d[0], float(def.reload)])

func _step_reloads() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for peer: int in _st.keys():
		var st: Dictionary = _st[peer]
		if st.reload_w == 0: continue
		var p: PlayerInfo = Game.players.get(peer)
		if p == null or not p.alive: st.reload_w = 0; continue
		if now < st.reload_end: continue
		var def := def_of(st.reload_w)
		st.reload_w = 0
		if not def.is_empty(): def = stats(p, def.name)
		if def.is_empty() or world.items.count_of(p, "weapon:" + def.name) <= 0: continue
		var need: int = int(def.mag) - world.items.ammo_in_mag(p, def.name)
		var got := mini(need, world.items.count_of(p, "ammo:" + def.ammo))
		if got <= 0: continue
		world.items.take(p, "ammo:" + def.ammo, got)
		world.items.set_mag(p, def.name, world.items.ammo_in_mag(p, def.name) + got)
		push_ammo(p, def.name)

## Server: tell the owner the magazine and reserve of one weapon.
func push_ammo(p: PlayerInfo, key: String) -> void:
	var def := stats(p, key)
	if def.is_empty(): return
	if not world.mode.uses_ammo(): Net.send(p.id, AMMO, [def.id, -1, -1, 0]); return
	if def.type == "thrown": Net.send(p.id, AMMO, [def.id, world.items.count_of(p, "ammo:" + def.ammo), -1, 0])
	elif def.type == "melee": Net.send(p.id, AMMO, [def.id, -1, -1, 0])
	else: Net.send(p.id, AMMO, [def.id, world.items.ammo_in_mag(p, key), world.items.count_of(p, "ammo:" + def.ammo), int(def.mag)])

func is_reloading(peer: int) -> bool:
	var st: Dictionary = _st.get(peer, {})
	return not st.is_empty() and st.reload_w != 0

# ============================================================================ client
func _cl_ammo(d: Array) -> void:
	state[int(d[0])] = [int(d[1]), int(d[2]), d[3]]   # ids from JSON arrive as floats
	ammo_state.emit(int(d[0]), int(d[1]), int(d[2]))

func play_fire_sound(wid: int, pos: Variant) -> void:
	var def := def_of(wid)
	if def.is_empty(): return
	if def.has("snd"): NSfx.play(def.snd, pos, 0.0, 1.0)
	else: Sfx.play(def.get("sfx", "shoot"), pos)

func _cl_swing(d: Array) -> void:
	if Net.is_dedicated(): return
	var n := world.players.node_of(d[0]) as RemotePlayer
	if n != null:
		n.avatar.shoot()
		NSfx.play(str(def_of(int(d[1])).get("snd", "swing")), n.global_position + Vector3.UP, 0.0, randf_range(0.9, 1.1))
		if d.size() > 2 and d[2]: NSfx.play("melee_hit", n.global_position + Vector3.UP * 1.0 + n.global_basis * Vector3(0, 0, -1.5))

func _cl_proj_add(d: Array) -> void:
	if Net.is_dedicated(): return
	var def := def_of(d[1])
	if def.is_empty(): return
	var node := MeshInstance3D.new()
	var thrown: bool = def.type == "thrown"
	var m := SphereMesh.new(); m.radius = 0.09 if thrown else 0.1; m.height = m.radius * 2.0
	m.material = WeaponModels._mat(Color(0.3, 0.38, 0.22) if thrown else Color(0.95, 0.5, 0.15))
	node.mesh = m; node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(node); node.global_position = d[2]
	_views[d[0]] = {"node": node, "vel": d[3], "grav": GRAVITY_GRENADE if thrown else float(def.get("grav", 6.0)), "thrown": thrown, "trail": 0.0}

func _cl_proj_end(d: Array) -> void:
	var v: Dictionary = _views.get(d[0], {})
	if v.is_empty(): return
	_views.erase(d[0])
	if is_instance_valid(v.node): v.node.queue_free()

func _step_views(dt: float) -> void:
	if _views.is_empty(): return
	var ss := world.get_world_3d().direct_space_state
	for id in _views.keys():
		var v: Dictionary = _views[id]
		var node: Node3D = v.node
		if not is_instance_valid(node): _views.erase(id); continue
		v.vel.y -= v.grav * dt
		var from := node.global_position
		var to: Vector3 = from + v.vel * dt
		var h := ss.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.PROPS))
		if h.is_empty(): node.global_position = to
		elif v.thrown:
			v.vel = bounce_vel(v.vel, h.normal)
			node.global_position = h.position + h.normal * 0.06
		else: node.global_position = h.position
		if v.thrown and v.vel == Vector3.ZERO: v.vel.y = 0.0
		v.trail += dt
		if not v.thrown and v.trail > 0.03:
			v.trail = 0.0
			Fx.tracer(world, from, from - (v.vel as Vector3).normalized() * 0.6, Color(0.9, 0.9, 0.9))
