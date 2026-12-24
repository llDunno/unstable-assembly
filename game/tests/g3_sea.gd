extends Node
## The sea of the Frontier (team G3): a sea level, no stored water. Swimming and diving of the local controller, the server's
## swim rules, floating and sinking props, a raft, fire next to the sea, and the VoxelWorld.sea interface a flood mode overrides.
## ./gd run -- --host --map=frontier --world-size=1024x128x1024 --world-dir=<abs dir> --seed=4242 --port=32968 --no-ui --no-save --test=res://tests/g3_sea.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var me: PlayerInfo
var lc: LocalController
var sea := 0
var spot := Vector3.ZERO

func _ready() -> void:
	get_tree().create_timer(160.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "g3_sea"))
	for i in 10: await get_tree().process_frame
	w = Game.world; v = w.voxels; me = Game.players.get(1); lc = w.players.local
	sea = v.sea
	T.ok(sea == roundi(128 * 0.3) and w.map.sea_cells() == sea, "the map has a sea at %d cells and the world uses it" % sea)
	spot = _find_water()
	T.ok(spot.x > 0, "open water found at (%d, %d)" % [spot.x, spot.z])
	me.position = Vector3(spot.x, sea + 3.0, spot.z)
	await _ready_at(me.position)
	await _cells()
	await _swim()
	await _props()
	await _fire()
	await _override()
	T.finish(get_tree(), "g3_sea")

func _wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _ready_at(p: Vector3) -> void:
	var t0 := Time.get_ticks_msec()
	while not v.streamer.collision_ready(p) and Time.get_ticks_msec() - t0 < 40000: await get_tree().process_frame
	await _wait(1.0)

## A place at least 14 cells deep and 12 cells from any shore, as the map function sees it.
func _find_water() -> Vector3:
	for r in range(40, 500, 8):
		for k in 12:
			var a := TAU * k / 12.0 + 0.4
			var x := 512.0 + cos(a) * r; var z := 512.0 + sin(a) * r
			var ok := true
			for o: Vector2 in [Vector2.ZERO, Vector2(12, 0), Vector2(-12, 0), Vector2(0, 12), Vector2(0, -12)]:
				if float(w.map.surface_y(x + o.x, z + o.y)) > sea - 6.0 + 0.001 and float(w.map.far_sample(x + o.x, z + o.y).h) > sea - 6.0: ok = false
			if ok: return Vector3(floorf(x) + 0.5, 0, floorf(z) + 0.5)
	return Vector3(-1, 0, -1)

func put_local(pos: Vector3) -> void:
	me.position = pos
	w.players.server_player(1).reset_motion(pos)
	lc.place(pos, 0.0, lc.corr_echo)
	lc.pitch = 0.0; lc.velocity = Vector3.ZERO
	lc.bot = {"yaw": 0.0, "pitch": 0.0}

func _cells() -> void:
	var x := floori(spot.x); var z := floori(spot.z)
	T.ok(v.is_fluid(Vector3i(x, sea - 1, z)) or v.is_solid(Vector3i(x, sea - 1, z)), "the cell under the level is water or solid (%d)" % v.get_block(Vector3i(x, sea - 1, z)))
	T.ok(v.is_fluid(Vector3i(x, sea - 1, z)), "an open cell just under the level counts as water")
	T.ok(not v.is_fluid(Vector3i(x, sea, z)) and not v.is_fluid(Vector3i(x, sea + 5, z)), "the cells at and above the level are air")
	var bed := float(w.map.far_sample(spot.x, spot.z).h)
	T.ok(bed < sea - 6.0 and not v.is_fluid(Vector3i(x, floori(bed) - 3, z)), "the sea bed (%.1f) is solid, not water" % bed)
	T.ok(Registry.block_id("water") > 0 and v.get_block(Vector3i(x, sea - 1, z)) == 0, "no water block is stored: the open cell is air")
	T.ok(UnderwaterView.depth_at(v, Vector3(spot.x, sea - 3.0, spot.z)) > 2.5 and UnderwaterView.depth_at(v, Vector3(spot.x, sea + 1.0, spot.z)) < 0.0, "the underwater view measures the depth under the level")
	w.npcs._ensure_grid()
	T.ok(w.npcs._grid.flag(x, floori(bed), z) == 1 and w.npcs._grid.flag(x, floori(bed) + 3, z) == 1, "the dead do not walk on the sea bed (path flags blocked)")
	var roof := Vector3i(x, sea + 12, z)
	var stone := Registry.block_id("stone")
	T.ok(v.set_block(roof, stone) and not v.is_fluid(Vector3i(x, sea - 1, z)), "a roof above the cell keeps it dry (caves and tunnels are not sea)")
	v.set_block(roof, 0)
	T.ok(v.is_fluid(Vector3i(x, sea - 1, z)), "and it is water again when the roof goes")
	var edge := Vector3i(x, sea - 1, z)
	T.ok(v.is_fluid(edge) and not v.is_fluid(Vector3i(-1, sea - 1, z)), "outside the world nothing is water")

func _swim() -> void:
	me.health = 100
	put_local(Vector3(spot.x, sea + 6.0, spot.z))
	var seen_in := false
	var worst := 0.0
	for i in 300:
		await get_tree().physics_frame
		if lc.in_water: seen_in = true
		if seen_in and lc.is_on_floor(): break
	T.ok(seen_in, "falling 6 m into the sea puts the controller in water")
	T.ok(me.health == 100, "the fall into the sea does not hurt (health %d)" % me.health)
	await _wait(0.8)
	T.ok(Swim.swimming(w, me.position, false), "the server counts the player as swimming at y %.1f" % me.position.y)
	put_local(Vector3(spot.x, sea - 3.0, spot.z))
	await _wait(0.3)
	T.ok(lc.in_water and lc.underwater, "3 m down the eyes are under the surface (in_water %s, underwater %s)" % [lc.in_water, lc.underwater])
	lc.bot = {"yaw": 0.0, "pitch": 0.0, "jump": true}
	await _wait(2.5)
	lc.bot = {"yaw": 0.0, "pitch": 0.0}
	T.ok(me.position.y > sea - 1.0 and me.position.y < sea + 4.0, "holding jump swims up to the surface (and hops) (y %.2f, level %d)" % [me.position.y, sea])
	lc.bot = {"yaw": 0.0, "pitch": 0.0, "move": Vector2(0, -1)}
	var x0 := me.position
	await _wait(2.0)
	lc.bot = {"yaw": 0.0, "pitch": 0.0}
	var d := Vector2(me.position.x - x0.x, me.position.z - x0.z).length()
	T.ok(d > 3.0 and d < 8.0, "swimming moves about 3 m/s (%.1f m in 2 s)" % d)

func _props() -> void:
	me.position = Vector3(spot.x + 14.0, sea + 14.0, spot.z + 14.0)    # out of the way, on loaded ground
	var crate := w.props.spawn("kitchen_crate", Transform3D(Basis(), Vector3(spot.x + 3.0, sea + 3.0, spot.z)))
	var heavy_id := ""
	for id: String in Registry.prop_ids:
		var d := Registry.prop(id)
		if d.get("vehicle", false) or d.has("gadget") or d.has("forge"): continue
		var s := Registry.prop_size(id)
		if Materials.density[Materials.of_prop(id)] > 2000.0 and s.length() < 1.6 and float(d.mass) > 20.0 and float(d.mass) < 400.0: heavy_id = id; break
	var heavy := w.props.spawn(heavy_id, MapUtil.prop_xf(heavy_id, Vector3(spot.x - 3.0, sea + 3.0, spot.z))) if heavy_id != "" else null
	T.ok(crate != null and heavy != null, "a crate and a prop that does not float (%s) were dropped into the sea" % heavy_id)
	await _wait(9.0)
	var cy := crate.global_position.y
	T.ok(cy > sea - 1.0 and cy < sea + 1.0, "the wooden crate floats at the surface (y %.2f, level %d)" % [cy, sea])
	T.ok(heavy.global_position.y < sea - 3.0, "the %s sinks (y %.1f)" % [heavy_id, heavy.global_position.y])
	# a raft: four crates welded, with a barrel on it
	var base := Vector3(spot.x, sea + 2.0, spot.z + 8.0)
	var raft: Array[Prop] = []
	for i in 4: raft.append(w.props.spawn("kitchen_crate", Transform3D(Basis(), base + Vector3((i % 2) * 1.05, 0, (i / 2) * 1.05))))
	for i in 3: w.constraints.add("weld", raft[i].pid, raft[i + 1].pid, {}, 0)
	await _wait(8.0)
	var ry := 0.0
	for p in raft: ry += p.global_position.y / 4.0
	T.ok(ry > sea - 1.0 and ry < sea + 1.2, "a welded raft of four crates floats (y %.2f)" % ry)
	var drift := Vector2(raft[0].global_position.x - base.x, raft[0].global_position.z - base.z).length()
	T.ok(drift < 4.0, "the raft stays in one place on calm water (drifted %.1f m)" % drift)
	for p in raft: w.props.remove(p.pid)
	w.props.remove(crate.pid); w.props.remove(heavy.pid)

func _fire() -> void:
	var x := floori(spot.x); var z := floori(spot.z)
	var cell := Vector3i(x, sea - 2, z)
	T.ok(w.sim.fire.wet(cell), "fire counts a cell in the sea as wet")
	w.sim.fire.ignite(cell, 0, cell)
	T.ok(not w.sim.fire.cells.has(cell), "nothing burns in the sea")
	var torch := w.props.spawn("kitchen_crate", Transform3D(Basis(), Vector3(spot.x + 5.0, sea + 2.0, spot.z + 5.0)))
	w.matter.ignite(torch, 0)
	T.ok(w.matter.is_burning(torch), "a crate on fire above the water burns")
	await _wait(6.0)
	T.ok(not w.matter.is_burning(torch), "the crate is put out when it falls into the sea")
	w.props.remove(torch.pid)

func _override() -> void:
	v.sea = 0
	var x := floori(spot.x); var z := floori(spot.z)
	T.ok(not v.is_fluid(Vector3i(x, sea - 1, z)), "a mode that sets sea to 0 takes the sea away (the flood interface)")
	v.sea = sea + 10
	T.ok(v.is_fluid(Vector3i(x, sea + 5, z)), "and one that sets it higher raises it")
	v.sea = sea
