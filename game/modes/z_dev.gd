class_name ZDev
extends RefCounted
## OWNER Z. Barricade devices that run on the server: spike pistons, shock plates, turrets, alarms, gates, tar patches
## and the Builder's instant walls. Each is made of ordinary props (frozen) plus a small record here; the zombies they hurt
## are credited to the owner, so the owner is paid 1 coin per 10 damage like any shooter.
const SPIKE := "dungeon_floor_tile_big_spikes"
const PLATE := "gadget_plate"
const SPEAKER := "gadget_speaker"
const GATE := "halloween_fence_gate"
const TURRET_BASE := "proto_barrel_b"
const TURRET_HEAD := "gadget_ranger"
const WALL := "proto_primitive_wall_short"
var mode: Node           ## the Barricade mode (world, tune, role_of, overclocked, note)
var devs: Array[Dictionary] = []   ## {kind, pids, owner, pos, ...}
var zones: Array[Dictionary] = []  ## tar patches {pos, r, until}
var _t := 0.0

func _init(m: Node) -> void: mode = m

func clear() -> void:
	devs.clear(); zones.clear()

func _spawn(id: String, base: Vector3, yaw: float, owner: int, hp := 0.0) -> Prop:
	var xf := MapUtil.prop_xf(id, base, yaw)
	mode.own_spawn = true
	var p: Prop = mode.world.props.spawn(id, xf, owner, true)
	mode.own_spawn = false
	if p == null: return null
	p.breakable = true
	if hp > 0.0: p.max_health = hp; p.health = hp
	mode.props_info[p.pid] = {"owner": owner, "points": 0, "price": 0, "hp": p.max_health, "last": p.health, "device": true}
	return p

func add(kind: String, owner: int, base: Vector3, yaw: float) -> bool:
	var t: ZTune = mode.tune
	var d := {"kind": kind, "owner": owner, "pos": base, "pids": [], "cool": 0.0}
	match kind:
		"spike": d.pids = _pids([_spawn(SPIKE, base, yaw, owner, 600.0)])
		"shock":
			d.pids = _pids([_spawn(PLATE, base, yaw, owner, 300.0)]); d["charge"] = t.f("shock_on_s"); d["recharge"] = 0.0
		"alarm": d.pids = _pids([_spawn(SPEAKER, base, yaw, owner, 150.0)])
		"gate": d.pids = _pids([_spawn(GATE, base, yaw, owner, t.f("gate_hp"))])
		"turret":
			var b := _spawn(TURRET_BASE, base, yaw, owner, t.f("turret_hp") * (1.5 if mode.role_of(owner) == "engineer" else 1.0))
			if b != null:
				var top := _spawn(TURRET_HEAD, base + Vector3(0, Registry.prop_size(TURRET_BASE).y + 0.02, 0), yaw, owner, 100.0)
				d.pids = _pids([b, top])
		_: return false
	if d.pids.is_empty(): return false
	devs.append(d)
	return true

func _pids(list: Array) -> Array:
	var out := []
	for p in list: if p != null: out.append(p.pid)
	return out

func add_tar(base: Vector3) -> void:
	zones.append({"pos": base, "r": mode.tune.f("tar_radius"), "until": _t + mode.sc(mode.tune.f("tar_s"))})

func add_wall(base: Vector3, yaw: float, life: float) -> void:
	var p := _spawn(WALL, base, yaw, 0, mode.tune.v.prop_classes.medium.hp)
	if p != null: devs.append({"kind": "wall", "owner": 0, "pos": base, "pids": [p.pid], "until": _t + mode.sc(life), "cool": 0.0})

## A prop disappeared: take its device with it.
func prop_gone(pid: int) -> void:
	for d in devs.duplicate():
		if pid in d.pids:
			devs.erase(d)
			for other: int in d.pids: if other != pid and mode.world.props.get_prop(other) != null: mode.world.props.remove(other, true)

func gate_pid(pid: int) -> bool:
	for d in devs: if d.kind == "gate" and pid in d.pids: return true
	return false

func zombies_near(pos: Vector3, r: float) -> Array:
	var out := []
	var r2 := r * r
	for n: Npc in mode.world.npcs.list():
		if Vector2(n.pos.x - pos.x, n.pos.z - pos.z).length_squared() < r2 and absf(n.pos.y - pos.y) < 2.5: out.append(n)
	return out

func tick(dt: float) -> void:
	_t += dt
	var t: ZTune = mode.tune
	for d in devs.duplicate():
		var mult: float = mode.overclock_mult(d.owner)
		d.cool -= dt
		match d.kind:
			"wall": if _t >= d.until: for pid: int in d.pids: mode.world.props.remove(pid, true); devs.erase(d)
			"spike":
				if d.cool <= 0.0:
					var hit := zombies_near(d.pos, t.f("spike_radius"))
					if not hit.is_empty():
						d.cool = t.f("spike_cycle_s") / (1.0 + (mult - 1.0) * 0.5)
						for n: Npc in hit: n.take_damage(t.f("spike_damage") * (mult if mult > 1.0 else 1.0), d.owner)
						mode.world.combat.fx("spark", d.pos + Vector3.UP * 0.5, Vector3.UP)
			"shock":
				if d.charge <= 0.0:
					d.recharge += dt
					if d.recharge >= mode.sc(t.f("shock_off_s")): d.charge = t.f("shock_on_s"); d.recharge = 0.0
				elif d.cool <= 0.0:
					d.cool = 0.25
					var hit := zombies_near(d.pos, t.f("shock_radius"))
					if not hit.is_empty():
						d.charge -= 0.25
						for n: Npc in hit: n.take_damage(t.f("shock_dps") * 0.25 * mult, d.owner)
						mode.world.combat.fx("spark", d.pos + Vector3.UP * 0.2, Vector3.UP)
			"turret": _turret(d, mult)
			"alarm":
				if d.cool <= 0.0 and not zombies_near(d.pos, t.f("alarm_radius")).is_empty():
					d.cool = 12.0
					mode.note_all("Alarm: zombies near %s" % _where(d.pos), 2)
					mode._sfx("hit", 0, d.pos)
	for z in zones.duplicate(): if _t >= z.until: zones.erase(z)
	_tar()

func _where(pos: Vector3) -> String:
	var b: Vector3 = mode.beacon
	var off := pos - b
	var ang := roundi(rad_to_deg(atan2(off.x, -off.z)) / 45.0) % 8
	return ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"][posmod(ang, 8)] + " of the Beacon"

func _turret(d: Dictionary, mult: float) -> void:
	if d.cool > 0.0: return
	var t: ZTune = mode.tune
	d.cool = 0.1
	var range_m := t.f("turret_range") * (1.25 if mode.role_of(d.owner) == "engineer" else 1.0)
	var from: Vector3 = d.pos + Vector3.UP * (Registry.prop_size(TURRET_BASE).y + 0.3)
	var best: Npc
	var bd := range_m * range_m
	var ss: PhysicsDirectSpaceState3D = mode.world.get_world_3d().direct_space_state
	for n: Npc in mode.world.npcs.list():
		var dd := n.pos.distance_squared_to(d.pos)
		if dd >= bd: continue
		var q := PhysicsRayQueryParameters3D.create(from, n.pos + Vector3.UP * 0.9, Layers.WORLD)
		if not ss.intersect_ray(q).is_empty(): continue
		best = n; bd = dd
	if best == null: return
	var dmg := t.f("turret_dps") * 0.1 * mult
	best.take_damage(dmg, d.owner)
	if randf() < 0.25: mode.world.combat.fx("tracer", from, best.pos + Vector3.UP * 0.9)

func _tar() -> void:
	var slow: float = mode.tune.f("tar_slow")
	for n: Npc in mode.world.npcs.list():
		var inside := false
		for z in zones:
			if Vector2(n.pos.x - z.pos.x, n.pos.z - z.pos.z).length() < z.r and absf(n.pos.y - z.pos.y) < 2.0: inside = true; break
		var base: float = n.meta.get("base_speed", n.speed)
		if inside and not n.meta.get("tarred", false): n.meta["tarred"] = true; n.speed = base * slow
		elif not inside and n.meta.get("tarred", false): n.meta["tarred"] = false; n.speed = base
		elif inside: n.speed = base * slow

func zone_list() -> Array:
	return zones.map(func(z: Dictionary) -> Array: return [z.pos, z.r])
