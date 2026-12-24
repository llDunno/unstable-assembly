extends Node
## OWNER N. Single-process server tests with fake players (no clients): inventory rules, npc pathing, wall and barricade
## breaking, kinds, hit shapes, performance with 60 walkers.
##   ./gd run -- --server --port=P --no-save --map=void|town|meadow --mode=ntest --test=res://tests/n_srv.gd --scn=<name>
## Scenarios: inv, meadow, town, wall, crates, kinds, perf. Exit code 0 = pass.
var scn := ""
var fails := 0
var checks := 0
var world: World

func _ready() -> void:
	scn = Config.args.get("scn", "inv")
	world = Game.world
	var m := world.mode
	m.set_script(load("res://tests/n_mode.gd"))
	m.world = world; m.id = "ntest"
	get_tree().create_timer(170.0).timeout.connect(func(): _ok(false, "timeout"); _end())
	await get_tree().create_timer(0.5).timeout
	await call("_s_" + scn)
	_end()

func _ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond: fails += 1
	print("[n] ", "ok   " if cond else "FAIL ", msg)

func _end() -> void:
	print("[n] ", scn, " RESULT ", "PASS" if fails == 0 else "FAIL", " (", checks, " checks, ", fails, " failed)")
	get_tree().quit(0 if fails == 0 else 1)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _fake(id: int, pos: Vector3) -> PlayerInfo:
	var p := PlayerInfo.new()
	p.id = id; p.name = "F%d" % id; p.alive = true; p.ready = true; p.position = pos; p.health = 100
	Game.players[id] = p
	return p

## A flat floor of `id` blocks at height y over [lo, hi] (x and z), plus the physics rebuild.
func _floor(lo: int, hi: int, y: int, id := "stone") -> void:
	world.voxels.gen_fill(Vector3i(lo, y, lo), Vector3i(hi, y, hi), Registry.block_id(id))

func _fill(a: Vector3i, b: Vector3i, id: String) -> void:
	world.voxels.gen_fill(a, b, Registry.block_id(id))

func _settle_world() -> void:
	world.voxels._flush_blocking()
	await _wait(0.6)

func _near(n: Npc, p: Vector3, d: float) -> bool: return n.pos.distance_to(p) < d

## Waits until a walker is close to `goal` (or died / timeout). Returns seconds taken, -1 on timeout.
func _reach(n: Npc, goal: PlayerInfo, limit: float) -> float:
	var t := 0.0
	while t < limit:
		await _wait(0.25); t += 0.25
		if not is_instance_valid(n) or not n.alive: return -1.0
		if Vector2(n.pos.x - goal.position.x, n.pos.z - goal.position.z).length() < 2.2 and absf(n.pos.y - goal.position.y) < 1.5: return t
	return -1.0

# ============================================================================ inventory
func _s_inv() -> void:
	var it := world.items
	var a := _fake(2, Vector3(64, 11, 64)); var b := _fake(3, Vector3(64, 11, 66))
	_floor(40, 100, 10)
	await _settle_world()
	var many := ["heal:bandage", "heal:medkit", "armor:plate", "food:can", "drink:bottle", "mat:plank", "mat:scrap", "ammo:light", "ammo:heavy", "ammo:shell", "ammo:boom", "ammo:grenade"]
	for m in many: it.give(a, m, 1)
	_ok(it.inventory(a).size() == 12, "12 stacks fit")
	_ok(it.give(a, "key:red", 1) == 0, "a 13th stack is refused")
	_ok(it.give(a, "ammo:light", 500) == 119 and it.count_of(a, "ammo:light") == 120, "stack capped at 120, %d" % it.count_of(a, "ammo:light"))
	_ok(it.give(a, "weapon:evil", 1) == 0 and it.give(a, "heal:bandage", -3) == 0, "unknown item and negative count refused")
	_ok(not it.take(a, "heal:medkit", 2) and it.count_of(a, "heal:medkit") == 1, "taking more than owned fails and changes nothing")
	it.clear(a)
	# duplication attempts
	it.give(a, "heal:medkit", 3)
	var ground0 := it.loot_count()
	it._sv_drop(2, ["heal:medkit", 99])
	_ok(it.count_of(a, "heal:medkit") == 0 and it.loot_count() == ground0 + 1, "dropping more than owned drops exactly what was owned")
	it._sv_drop(2, ["heal:medkit", 1])
	it._sv_drop(2, ["weapon:blaster", 1])
	_ok(it.loot_count() == ground0 + 1, "dropping what you do not own does nothing")
	var id: int = it.ground().filter(func(l): return l.item == "heal:medkit")[0].id
	b.position = a.position
	it._sv_pickup(2, [id]); it._sv_pickup(3, [id])
	_ok(it.count_of(a, "heal:medkit") + it.count_of(b, "heal:medkit") == 3 and it.loot_count() == ground0, "two pickups of one loot item give 3 in total, %d + %d" % [it.count_of(a, "heal:medkit"), it.count_of(b, "heal:medkit")])
	it.clear(a); it.clear(b)
	it.give(a, "heal:bandage", 2)
	it._sv_drop(2, ["heal:bandage", 2])
	var far: int = it.ground().filter(func(l): return l.item == "heal:bandage")[0].id
	a.position = Vector3(64, 11, 90)
	it._sv_pickup(2, [far])
	_ok(it.count_of(a, "heal:bandage") == 0, "pickup from 25 m refused")
	a.position = Vector3(64, 11, 64)
	it.clear_ground()
	# use, interrupt, full health
	it.clear(a); it.give(a, "heal:bandage", 3)
	a.health = 100
	it._sv_use(2, ["heal:bandage"])
	await _wait(0.3)
	_ok(it.count_of(a, "heal:bandage") == 3, "no healing at full health")
	a.health = 50
	it._sv_use(2, ["heal:bandage"])
	await _wait(1.8)
	_ok(a.health == 75 and it.count_of(a, "heal:bandage") == 2, "bandage heals 25 after its use time (health %d)" % a.health)
	a.health = 50
	it._sv_use(2, ["heal:bandage"])
	await _wait(0.5)
	world.combat.damage(a, 5, null, "test")
	await _wait(1.5)
	_ok(a.health == 45 and it.count_of(a, "heal:bandage") == 2, "damage interrupts using (health %d)" % a.health)
	a.health = 50
	it._sv_use(2, ["heal:bandage"])
	await _wait(0.4)
	a.position += Vector3(3, 0, 0)
	await _wait(1.5)
	_ok(a.health == 50 and it.count_of(a, "heal:bandage") == 2, "moving away interrupts using")
	a.position = Vector3(64, 11, 64)
	# armor
	it.clear(a); it.give(a, "armor:plate", 1)
	it._sv_use(2, ["armor:plate"])
	await _wait(3.3)
	_ok(it.armor_of(a) == 50, "armor plate adds 50 armor (%d)" % it.armor_of(a))
	a.health = 100
	world.combat.damage(a, 40, null, "test")
	_ok(a.health == 100 - 12 and it.armor_of(a) == 22, "armor soaks 70%% of a hit: health %d armor %d" % [a.health, it.armor_of(a)])
	# weapon mags travel with the weapon
	it.clear(a); it.clear(b)
	it.give(a, "weapon:rifle", 1)
	_ok(it.ammo_in_mag(a, "rifle") == 28, "new weapon has a full magazine")
	it.set_mag(a, "rifle", 7)
	it._sv_drop(2, ["weapon:rifle", 1])
	var wid: int = it.ground().filter(func(l): return l.item == "weapon:rifle")[0].id
	b.position = a.position
	it._sv_pickup(3, [wid])
	_ok(it.count_of(b, "weapon:rifle") == 1 and it.ammo_in_mag(b, "rifle") == 7 and it.count_of(a, "weapon:rifle") == 0, "dropped weapon keeps its magazine (7)")
	_ok(it.hotbar_items(b) == ["weapon:rifle"], "hotbar_items lists the weapon")
	# walking over ammo picks it up
	it.clear(a)
	it.drop("ammo:heavy", 10, a.position + Vector3(0.5, 1, 0), -1, Vector3(0.01, 0, 0))
	await _wait(0.6)
	_ok(it.count_of(a, "ammo:heavy") == 10, "ammo is picked up by walking over it")
	# save / load
	it.clear(a); it.give(a, "heal:medkit", 2); it.give(a, "weapon:smg", 1); it.add_armor(a, 30)
	var saved := it.save_player(a)
	it.clear(a)
	it.load_player(a, saved)
	_ok(it.count_of(a, "heal:medkit") == 2 and it.count_of(a, "weapon:smg") == 1 and it.armor_of(a) == 30, "save and load round trip")
	it.load_player(a, {"items": {"weapon:evil": 5, "ammo:light": 99999, "tool:physgun": 1, "heal:medkit": "x"}, "armor": 9999})
	_ok(it.count_of(a, "weapon:evil") == 0 and it.count_of(a, "ammo:light") == 120 and it.armor_of(a) == 100 and it.count_of(a, "tool:physgun") == 1, "load_player sanitises its input")
	# death drop
	it.clear(a); it.give(a, "ammo:light", 40); it.give(a, "weapon:blaster", 1)
	it.clear_ground()
	b.position = Vector3(90, 11, 90)
	world.combat.damage(a, 500, null, "test")
	await _wait(0.3)
	_ok(not a.alive and it.inventory(a).is_empty() and it.loot_count() == 2, "death drops the whole inventory as loot (%d on the ground)" % it.loot_count())
	it.clear_ground()
	_ok(it.loot_count() == 0, "clear_ground empties the ground")

# ============================================================================ pathing
func _s_meadow() -> void:
	var p := _fake(2, Vector3(64.5, float(world.voxels.height_at(64, 64)), 64.5))
	var start := Vector3(40.5, float(world.voxels.height_at(40, 64)), 70.5)
	_ok(world.npcs.path_exists(start, p.position), "path_exists across the meadow")
	var n := world.npcs.spawn("runner", start, {})
	var t := await _reach(n, p, 45.0)
	_ok(t >= 0.0, "runner crosses the meadow in %.1f s" % t)
	await _wait(1.5)
	_ok(p.health < 100, "and attacks (health %d)" % p.health)

func _s_town() -> void:
	# house 0 (x 42..57, z 42..55), door on the east wall: a walker from the west has to walk around
	var gy := 16.0
	var inside := Vector3(50.5, 16.0, 48.5)
	var p := _fake(2, inside)
	var start := Vector3(30.5, gy, 48.5)
	_ok(world.npcs.path_exists(start, inside), "path_exists into the house")
	var n := world.npcs.spawn("runner", start, {})
	var t := await _reach(n, p, 60.0)
	_ok(t >= 0.0, "runner finds the doorway and reaches the player inside in %.1f s" % t)

func _arena() -> void:
	_floor(40, 100, 10)
	_fill(Vector3i(40, 11, 40), Vector3i(100, 30, 40), "stone")   # outer ring is not needed, just a back wall

func _s_wall() -> void:
	_floor(30, 110, 10)
	for z in range(30, 111):
		for y in [11, 12, 13]: world.voxels.gen_set(Vector3i(64, y, z), Registry.block_id("planks"))
	await _settle_world()
	var p := _fake(2, Vector3(72.5, 11, 70.5))
	var s := Vector3(56.5, 11, 70.5)
	_ok(not world.npcs.path_exists(s, p.position), "a closed plank wall means no free path")
	var plain := world.npcs.spawn("walker", s, {})
	var brk := world.npcs.spawn("walker", s + Vector3(0, 0, 3), {"breaks": true})
	await _wait(8.0)
	_ok(is_instance_valid(plain) and plain.alive and plain.pos.x < 64.0, "walker without breaks stays on its side (x %.1f)" % plain.pos.x)
	var t := await _reach(brk, p, 100.0)
	_ok(t >= 0.0, "walker with breaks goes through the plank wall in %.1f s" % t)
	var gaps := 0
	for z in range(30, 111): if world.voxels.get_block(Vector3i(64, 11, z)) == 0: gaps += 1
	_ok(gaps >= 1 and gaps <= 4, "a narrow gap was broken (%d cells)" % gaps)
	# climber over a 5 high wall
	world.npcs.clear()
	for z in range(30, 111):
		for y in range(11, 16): world.voxels.set_block(Vector3i(84, y, z), Registry.block_id("stone"))
	await _settle_world()
	p.position = Vector3(92.5, 11, 70.5)
	var c := world.npcs.spawn("climber", Vector3(76.5, 11, 70.5), {})
	var w := world.npcs.spawn("walker", Vector3(76.5, 11, 73.5), {})
	t = await _reach(c, p, 110.0)
	_ok(t >= 0.0, "climber gets over a 5 block wall in %.1f s" % t)
	_ok(w.alive and w.pos.x < 84.0, "walker does not (alive %s at %s)" % [w.alive, w.pos])

func _s_crates() -> void:
	_floor(30, 110, 10)
	_fill(Vector3i(64, 11, 30), Vector3i(64, 14, 62), "stone")
	_fill(Vector3i(64, 11, 66), Vector3i(64, 14, 110), "stone")     # a 3 wide doorway z 63..65
	await _settle_world()
	var ids := []
	for yi in 3:
		for zi in 3:
			var pr := world.props.spawn("dungeon_box_small_decorated", Transform3D(Basis(), Vector3(64.0, 11.56 + yi * 1.12, 63.55 + zi * 1.12)), 0, false)
			ids.append(pr.pid)
	await _wait(1.0)
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: Prop = world.props.get_prop(ids[i]); var b: Prop = world.props.get_prop(ids[j])
			if a.global_position.distance_to(b.global_position) < 1.3: world.constraints.add("weld", ids[i], ids[j], {})
	_ok(world.constraints.cons.size() >= 9, "crates welded (%d welds)" % world.constraints.cons.size())
	await _wait(1.0)
	var p := _fake(2, Vector3(72.5, 11, 64.5))
	var n := world.npcs.spawn("walker", Vector3(56.5, 11, 64.5), {"breaks": true})
	var n2 := world.npcs.spawn("walker", Vector3(55.5, 11, 66.5), {"breaks": true})
	var start := Time.get_ticks_msec()
	var t := await _reach(n, p, 120.0)
	var left := 0
	for id in ids: if world.props.get_prop(id) != null: left += 1
	_ok(t >= 0.0, "walkers break through the welded crate barricade in %.1f s (%d of 9 crates left)" % [t, left])
	_ok(left < 9, "crates were destroyed")
	if n2 != null: pass
	print("[n] crates elapsed ", (Time.get_ticks_msec() - start) / 1000.0)

# ============================================================================ kinds, hits
func _s_kinds() -> void:
	_floor(30, 110, 10)
	await _settle_world()
	var p := _fake(2, Vector3(64.5, 11, 105.0))
	var kinds := {}
	for k in NpcKinds.IDS:
		var n := world.npcs.spawn(k, Vector3(64.5 + (NpcKinds.IDS.find(k) - 2) * 3.0, 11, 70.5), {"idle": true})
		kinds[k] = n
		_ok(n != null and n.hp == NpcKinds.KINDS[k].hp, "%s spawned with %d hp" % [k, n.hp])
	_ok(world.npcs.count() == 5, "count() is 5")
	# hit shapes
	var w: Npc = kinds.walker
	var from := w.pos + Vector3(0, 1.0, 6)
	var r := world.npcs.ray(from, Vector3(0, 0, -1), 20.0)
	_ok(not r.is_empty() and r.npc == w and not r.head, "ray hits the body")
	r = world.npcs.ray(w.pos + Vector3(0, 1.62, 6), Vector3(0, 0, -1), 20.0)
	_ok(not r.is_empty() and r.npc == w and r.head, "ray at head height is a headshot")
	var before := w.hp
	var by_before: Dictionary = w.damage_by.duplicate()
	w.take_damage(20.0, 7)
	_ok(w.hp == before - 20.0 and w.damage_by.get(7, 0.0) == 20.0 and by_before.is_empty(), "take_damage reports damage_by")
	var killed := []
	world.npcs.died.connect(func(n: Npc, by: int, _c: String): killed.append([n.nid, by]))
	world.combat.explode(w.pos + Vector3(-0.5, 0.5, 0), 2.0, 200.0, 9)
	await _wait(0.2)
	_ok(killed.size() >= 1 and killed[0][1] == 9, "explosion kills and credits the owner")
	_ok(world.npcs.count() < 5, "dead walker is gone from the list")
	world.npcs.noise(kinds.runner.pos, 2.0)
	_ok(not kinds.runner.idle, "noise wakes idle npcs")
	# an idle one stays idle and wanders
	var b: Npc = kinds.brute
	var p0 := b.pos
	await _wait(6.0)
	_ok(b.idle and b.pos.distance_to(p0) < 12.0, "idle brute wanders near its spot (idle %s, moved %.1f, state %d)" % [b.idle, b.pos.distance_to(p0), b.state])
	_ok(p.health == 100, "nobody was attacked")

# ============================================================================ performance
func _s_perf() -> void:
	var gy := 16.0
	var p1 := _fake(2, Vector3(64.5, gy, 64.5))
	var p2 := _fake(3, Vector3(70.5, gy, 90.5))
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var kinds := ["walker", "walker", "walker", "runner", "crawler", "brute", "climber"]
	for i in 60:
		var a := rng.randf() * TAU
		var pos := Vector3(64.5 + cos(a) * rng.randf_range(15, 45), gy, 64.5 + sin(a) * rng.randf_range(15, 45))
		pos.x = clampf(pos.x, 6.0, 120.0); pos.z = clampf(pos.z, 6.0, 120.0)
		var n := world.npcs.spawn(kinds[i % kinds.size()], pos, {"breaks": i % 2 == 0})
		if n == null: _ok(false, "spawn %d failed" % i)
	_ok(world.npcs.count() == 60, "60 npcs alive")
	var t := 0.0
	var snap0: int = world.npcs.snap_bytes
	var moved_check := {}
	for n in world.npcs.list(): moved_check[n.nid] = n.pos
	while t < 25.0:
		await _wait(0.5); t += 0.5
		p1.position = Vector3(64.5 + sin(t * 0.5) * 8.0, gy, 64.5 + cos(t * 0.5) * 8.0)
		for n in world.npcs.list(): n.hp = n.max_hp
	var perf: Array = world.npcs.perf()
	var bytes: int = world.npcs.snap_bytes - snap0
	var moving := 0
	for n in world.npcs.list(): if n.pos.distance_to(moved_check[n.nid]) > 3.0: moving += 1
	print("[n] perf server tick us: p50 %d p95 %d max %d (path fields avg %d); snapshot payload %.1f KB/s per client over %.0f s; %d of 60 moved > 3 m" % [perf[0], perf[1], perf[2], perf[3], bytes / 1024.0 / t, t, moving])
	_ok(moving >= 30, "most of the horde is on the move (%d)" % moving)
	_ok(perf[1] < 6000, "p95 server cost under 6 ms (%d us)" % perf[1])

func _s_dbg() -> void:
	var g := world.npcs._grid if world.npcs._grid != null else NpcGrid.new(world.voxels)
	for pos in [Vector3(64.5, float(world.voxels.height_at(64, 64)), 64.5), Vector3(40.5, float(world.voxels.height_at(40, 64)), 70.5)]:
		var c := g.standing_at(pos)
		print("[n] dbg pos ", pos, " cell ", c, " flags ", [g.flag(int(pos.x), int(pos.y) - 1, int(pos.z)), g.flag(int(pos.x), int(pos.y), int(pos.z)), g.flag(int(pos.x), int(pos.y) + 1, int(pos.z))],
			" blocks ", [world.voxels.get_block(Vector3i(int(pos.x), int(pos.y) - 1, int(pos.z))), world.voxels.get_block(Vector3i(int(pos.x), int(pos.y), int(pos.z)))])

func _s_dbg2() -> void:
	var g := NpcGrid.new(world.voxels)
	for z in range(40, 58):
		var line := ""
		for x in range(38, 62):
			var y := world.voxels.height_at(x, z)
			var f := g.flag(x, y, z)
			line += str(f) if f >= 2 else "#"
		print("[n] row z=%d %s  h(50)=%d" % [z, line, world.voxels.height_at(50, z)])

func _s_bench() -> void:
	var g := NpcGrid.new(world.voxels)
	var f := NpcFlow.new(g, false, 1)
	for round in 2:
		var t0 := Time.get_ticks_usec()
		f.start(PackedInt32Array([NpcGrid.idx(64, 16, 64)]), PackedInt32Array())
		while not f.run(1000000): pass
		var dt := Time.get_ticks_usec() - t0
		print("[n] bench round %d: %d nodes in %d ms = %.1f us/node" % [round, f.nodes_done, dt / 1000, float(dt) / maxf(f.nodes_done, 1)])
