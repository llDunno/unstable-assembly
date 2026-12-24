extends Node
## Depth wave 2, world items: blasts respect hardness (212), digging takes time in modes that ask for it (214), water refreezes
## on cold maps only (224).
## ./gd run -- --host --map=void --port=32900 --no-ui --no-save --test=res://tests/g1_world.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var stone: int
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "g1_world"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels
	stone = Registry.block_id("stone")
	T.add_floor(w)
	me = T.player(1, Vector3(60, 1, 60)); me.ready = true
	var ids := [Dig.START, Headlights.SET, Headlights.STATE, PropText.VIEW, PropText.SET, PropText.STATE]
	var seen := {}
	for id: int in ids: seen[id] = true
	T.ok(seen.size() == ids.size() and ids.all(func(i: int) -> bool: return i >= 530 and i <= 539), "the message ids of this team are distinct and inside 530-539 %s" % [ids])
	_blast()
	await _dig()
	await _freeze()
	T.finish(get_tree(), "g1_world")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _cube(at: Vector3i, id: int) -> void:
	for x in range(-7, 8): for y in range(-7, 8): for z in range(-7, 8): v.set_block(at + Vector3i(x, y, z), id)

func _left(at: Vector3i, id: int) -> int:
	var n := 0
	for x in range(-7, 8): for y in range(-7, 8): for z in range(-7, 8): if v.get_block(at + Vector3i(x, y, z)) == id: n += 1
	return n

func _blast() -> void:
	var ids := ["dirt", "stone", "concrete", "obsidian"]
	var gone := {}
	for i in ids.size():
		var at := Vector3i(15 + i * 20, 20, 30)
		_cube(at, Registry.block_id(ids[i]))
		w.combat.explode(Vector3(at) + Vector3.ONE * 0.5, 7.0, 80.0, 0)
		gone[ids[i]] = 15 * 15 * 15 - _left(at, Registry.block_id(ids[i]))
	print("[g1] blast removed ", gone)
	T.ok(gone.dirt > gone.stone and gone.stone > gone.concrete and gone.concrete > gone.obsidian, "softer blocks go first: dirt %d, stone %d, concrete %d, obsidian %d" % [gone.dirt, gone.stone, gone.concrete, gone.obsidian])
	T.ok(gone.obsidian < gone.dirt / 3, "obsidian mostly stays (%d against %d dirt)" % [gone.obsidian, gone.dirt])
	var at := Vector3i(55, 20, 30)
	var kept := 0; var lost := 0
	for x in range(-6, 7): for y in range(-6, 7): for z in range(-6, 7):
		if Vector3(x, y, z).length() > 6.0: continue
		if v.get_block(at + Vector3i(x, y, z)) == Registry.block_id("concrete"): kept += 1
		else: lost += 1
	T.ok(kept > 20 and lost > 20, "the crater is ragged: inside the blast %d concrete blocks stay and %d go" % [kept, lost])
	T.ok(is_equal_approx(Combat.blast_chance(1.0, 20.0), 0.3) and Combat.blast_chance(0.5, 2.0) == 1.0 and Combat.blast_chance(0.0, 5.0) == 0.0, "chance = falloff x 6 / hardness")

func _dig() -> void:
	var real_mode := w.mode
	var fw: GameMode = load("res://tests/g1_dig_mode.gd").new()
	fw.world = w
	w.mode = fw
	T.ok(Dig.seconds(w, stone) > 0.35 and Dig.seconds(w, stone) < 0.45 and Dig.seconds(w, Registry.block_id("obsidian")) > 1.5 and Dig.seconds(w, Registry.block_id("dirt")) < 0.2, "dig time = hardness x 0.08: stone %.2f s, obsidian %.2f s" % [Dig.seconds(w, stone), Dig.seconds(w, Registry.block_id("obsidian"))])
	fw.scale = 0.0
	T.ok(Dig.seconds(w, stone) == 0.0 and real_mode.dig_scale() == 0.0, "scale 0 and the Sandbox stay instant")
	fw.scale = 1.0
	var fort := Registry.new_mode("fortwars")
	T.ok(fort.dig_scale() == 0.0, "Fort Wars digs instantly while building")
	fort.phase = GameMode.Phase.PLAY
	T.ok(fort.dig_scale() == 1.0, "and by the clock while fighting")
	fort.free()
	var cell := Vector3i(60, 5, 62)
	v.set_block(cell, stone)
	w.players.teleport(me, Transform3D(Basis(), Vector3(60.5, 4.0, 60.5)))
	await wait(0.2)
	T.ok(not w.verbs.dig.allows(1, cell, stone), "the server refuses a break nobody began")
	w.verbs.dig._sv_start(1, [cell])
	T.ok(not w.verbs.dig.allows(1, cell, stone), "and one that comes at once")
	T.ok(Refusals.block(w, me, cell, 0, stone) == "Hold the click to dig it", "the refusal says a hold is needed (%s)" % Refusals.block(w, me, cell, 0, stone))
	await wait(0.45)
	T.ok(w.verbs.dig.allows(1, cell, stone), "but accepts it after the time")
	# the real client path: hold the button on the block
	var h := w.handler_for("block:stone") as BlockHandler
	if w.players.local != null: w.players.local.set_physics_process(false)   # the host's own controller would feed the handler its real aim
	h.select("block:stone")
	var hit := {"kind": "block", "cell": cell, "place": cell + Vector3i.UP, "dist": 2.0, "pos": Vector3(cell) + Vector3(0.5, 0.0, 0.5), "normal": Vector3.DOWN}
	h.primary(true)
	var t0 := Time.get_ticks_msec()
	var last := t0
	var broke := -1.0
	for i in 100:
		var now := Time.get_ticks_msec()
		h.tick((now - last) / 1000.0, hit); last = now
		await wait(0.03)   # real time: the server counts the seconds since the click began
		if v.get_block(cell) == 0: broke = (Time.get_ticks_msec() - t0) / 1000.0; break
	h.primary(false); h.deselect()
	T.ok(broke > 0.3 and broke < 1.2, "holding the button breaks stone after its time, not at once (%.2f s)" % broke)
	w.mode = real_mode
	h.deselect()
	# a plain request in the Sandbox is instant
	v.set_block(cell, stone)
	v.request_block(cell, 0)
	await wait(0.2)
	T.ok(v.get_block(cell) == 0, "the Sandbox breaks in one click")

func _freeze() -> void:
	var ice := Registry.block_id("ice"); var water := Registry.block_id("water")
	var base := Vector3i(30, 30, 90)
	for x in range(0, 6): for z in range(0, 6): v.set_block(base + Vector3i(x, -1, z), stone)
	v.set_block(base + Vector3i(0, 0, 0), ice)
	var src := base + Vector3i(1, 0, 0)
	T.ok(w.sim.pour(src, 0), "a water source next to ice")
	w.sim.advance(1.0)
	T.ok(not w.map.cold(), "the void map is not cold")
	w.sim.advance(40.0)
	T.ok(v.get_block(src) == water, "on a map that is not cold the water stays water")
	w.map = Registry.new_map("frostline")
	T.ok(w.map.cold(), "Frostline is cold")
	var planks := Registry.block_id("planks")
	for y in 3: v.set_block(base + Vector3i(4, y, 0), planks)
	T.ok(w.sim.ignite(base + Vector3i(4, 2, 0), 0), "a fire three blocks away")
	w.sim.advance(8.0)
	T.ok(v.get_block(src) == water, "a fire within three blocks keeps it liquid")
	w.sim.fire.extinguish_all()
	w.sim.advance(20.0)
	T.ok(v.get_block(src) == ice, "without heat the source beside ice freezes on a cold map")
	var far := base + Vector3i(5, 0, 5)
	T.ok(w.sim.pour(far, 0), "a second source with nothing frozen near it")
	w.sim.advance(40.0)
	T.ok(v.get_block(far) == water, "stays water: it touches neither ice nor snow")
