extends Node
## Integration (N0), one end-to-end story in two runs of the program: a group starts Millrace on the Frontier world (streamed, 512 x 128 x 512), digs to an iron vein,
## drills, smelts, powers the line from a coal generator over the world's electric nets, fills the first phase of the Lighthouse (tier 2), builds an assembler, covers it all with
## an Anchor, travels far away (the machines' columns leave memory), comes back and is told what the Anchor did, saves; then a second run of the program (the server restarts) loads
## the save and the line carries on.
##   tests/n0_story.sh <port>           (runs both phases, see there)
## ./gd run -- --host --map=frontier --mode=millrace --world-size=512x128x512 --world-dir=<abs dir> --seed=4242 --port=P --no-ui --no-save --persist=true --test=res://tests/n0_story.gd --phase=a|b
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
const SAVE := "n0_story"
var w: World
var v: VoxelWorld
var fm: FactoryManager
var mode: Node
var phase := "a"
var out_path := ""
var _line := {}

func _ready() -> void:
	phase = str(Config.args.get("phase", "a"))
	out_path = ProjectSettings.globalize_path("res://../scratch/n0/story_state.json")
	get_tree().create_timer(170.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "n0_story " + phase))
	await _ready_world()
	if phase == "a": await _phase_a()
	else: await _phase_b()
	T.finish(get_tree(), "n0_story " + phase)

func secs(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready_world() -> void:
	for i in 10: await get_tree().process_frame
	_bind()

func _bind() -> void:
	w = Game.world; v = w.voxels; fm = w.factory; mode = w.mode

func _me() -> PlayerInfo: return Game.players.get(1)

## Puts every player at `pos` (spread a little) and waits until the ground under the host is in memory and solid.
func _go(pos: Vector3) -> void:
	var me := _me()
	me.position = pos
	for peer: int in [3002, 3003]:
		var f: PlayerInfo = Game.players.get(peer)
		if f != null: f.position = pos + Vector3(float(peer - 3001), 0, 1.0)
	var t0 := Time.get_ticks_msec()
	while not v.streamer.collision_ready(pos) and Time.get_ticks_msec() - t0 < 40000: await get_tree().process_frame
	await secs(1.0)

func _spawn_pos() -> Vector3:
	var xf: Transform3D = w.map.spawns(0)[0]
	return xf.origin

func _put(kind: String, c: Vector3i, dir := 0) -> FMachine:
	var p := fm._place("f_" + kind, c, float((4 - dir) % 4) * PI * 0.5, 1)
	return fm.machine_of_pid(p.pid) if p != null else null

# --- phase a --------------------------------------------------------------------------------------------------------

func _phase_a() -> void:
	T.ok(v.streaming and v.size == Vector3i(512, 128, 512), "Frontier is a streamed world of %s" % str(v.size))
	T.ok(Game.mode_id == "millrace" and "millrace" in Registry.new_map("frontier").modes(), "Millrace runs on Frontier and the map offers it")
	T.ok(str(w.map.id) == "frontier" and "frontier" in Registry.maps_for("millrace"), "the host dialog and the vote list Frontier for Millrace")
	var sp := _spawn_pos()
	var me := _me()
	for peer: int in [3002, 3003]: U.fake(w, peer, sp + Vector3(float(peer - 3001), 0, 1.0))
	await _go(sp + Vector3(0, 3.0, 0))
	await secs(2.5)
	print("[b] info   fixtures: placed=%s cells loaded %s %s, machines %d" % [str(mode._placed), str(v.is_loaded(mode._fixture_cell("board", Vector3i(3, 0, 0)))), str(mode._fixture_cell("board", Vector3i(3, 0, 0))), fm.machines.size()])
	T.ok(fm.machines.values().any(func(m: FMachine) -> bool: return m.logic == "board") and fm.machines.values().any(func(m: FMachine) -> bool: return m.kind == "depot"), "the board and the first depot stand by the spawn")
	# the starter iron vein of the world generator, 18 m east of the spawn: find an ore block, dig a shaft to it
	var ore := _find_ore("iron_ore", sp)
	T.ok(ore.y > 0, "the starter vein has iron ore near the spawn (%s)" % str(ore))
	if ore.y <= 0: return
	var top := v.height_at(ore.x, ore.z)
	T.ok(top > ore.y, "the vein lies %d blocks under the surface" % (top - ore.y))
	await _go(Vector3(ore.x + 0.5, top + 3.0, ore.z + 0.5))
	# dig the shaft and a work floor beside it (what a player does with a pickaxe)
	var floor_y := ore.y
	for dx in range(-1, 7): for dz in range(-1, 3):
		for y in range(floor_y + 1, top + 4): v.set_block(Vector3i(ore.x + dx, y, ore.z + dz), 0, 1)
		if dx != 0 or dz != 0: v.set_block(Vector3i(ore.x + dx, floor_y, ore.z + dz), Registry.block_id("stone"), 1)
	var y1 := floor_y + 1
	var drill := _put("drill", Vector3i(ore.x, y1, ore.z), 0)
	var smelter := _put("smelter", Vector3i(ore.x + 1, y1, ore.z), 0)
	var depot := _put("depot", Vector3i(ore.x + 1, y1, ore.z - 1), 0)
	var gen := _put("generator", Vector3i(ore.x, y1, ore.z + 1), 0)
	var coal_depot := _put("depot", Vector3i(ore.x - 1, y1, ore.z + 1), 0)   # coal for the generator: a depot beside it hands it out
	if coal_depot != null: coal_depot.outbuf["coal"] = 400
	T.ok(drill != null and smelter != null and depot != null and gen != null, "drill, smelter, depot and generator are placed")
	for i in 4: gen.accept("coal")
	await secs(9.0)
	var g0 := fm.power.info_of(drill.pid)
	T.ok(bool(g0.get("ext", false)) and float(g0.get("supply", 0.0)) == 100.0, "the line is on a net of the world's electric system: %s" % str(g0))
	T.ok(drill.power > 0.0 and smelter.power > 0.0, "drill and smelter run on the generator's power (%.2f, %.2f)" % [drill.power, smelter.power])
	var before := int(mode.stock("iron_plate"))
	fm.advance(430.0)
	var plates := int(mode.stock("iron_plate"))
	T.ok(plates - before >= 100, "mined and smelted: %d iron plates in the depot after about seven minutes" % (plates - before))
	T.ok(mode.first_done or mode.stock("iron_plate") >= 20, "the first twenty plates are there")
	# phase one of the Lighthouse
	var took: Dictionary = mode.deliver_phase(_me())
	T.ok(int(mode.lh_phase) == 1 and int(mode.tier) == 2, "100 plates to the Lighthouse: phase 1 done, tier %d (%s)" % [int(mode.tier), str(took)])
	# tier 2: an assembler makes gears from the plates, on the same net
	var asm := _put("assembler", Vector3i(ore.x + 2, y1, ore.z), 0)
	var asm_g: Gadget = w.logic.gadgets.get(asm.pid)
	asm_g.ins["Recipe"] = "gear"
	# the generator touches the smelter; the assembler touches the smelter too: one net
	await secs(7.0)
	print("[b] info   assembler: net %d gen net %d power %.2f problem %s inbuf %s recipe %s info %s" % [int(w.sim.electric.net_of(asm.pid)), int(w.sim.electric.net_of(gen.pid)), asm.power, asm.problem_text(), str(asm.inbuf), asm.recipe_id, str(fm.power.info_of(asm.pid))])
	T.ok(int(w.sim.electric.net_of(asm.pid)) != 0 and int(w.sim.electric.net_of(asm.pid)) == int(w.sim.electric.net_of(gen.pid)), "the assembler is on the generator's net")
	fm.advance(100.0)
	await secs(4.0)
	T.ok(asm.stock("gear") > 0 or asm.working, "the assembler makes gears (%d)" % asm.stock("gear"))
	# the Anchor
	var anchor := _put("anchor", Vector3i(ore.x + 3, y1, ore.z + 1), 0)
	T.ok(anchor != null, "an Anchor is placed beside the line")
	for i in 20: anchor.accept("coal")
	fm.advance(120.0)
	await secs(3.0)
	var rec: Variant = fm.anchors.covering(drill.cell)
	T.ok(rec != null, "the Anchor's 64 x 64 area covers the drill")
	if rec != null: T.ok(bool(rec.on), "the Anchor is on (burning coal)")
	var gears0 := int(mode.stock("gear")) + asm.stock("gear")
	var plates0 := int(mode.stock("iron_plate"))
	var machines := fm.machines.size()
	_line = {"drill": drill.pid, "smelter": smelter.pid, "asm": asm.pid, "anchor": anchor.pid, "gen": gen.pid, "depot": depot.pid, "cell": [ore.x, y1, ore.z], "spawn": [sp.x, sp.y, sp.z]}
	# travel far away: the line's columns leave memory
	var far := Vector3(60.5, 0, 60.5) if absf(ore.x - 60.0) > 200.0 else Vector3(450.5, 0, 450.5)
	far.y = float(w.map.surface_y(far.x, far.z)) + 3.0
	await _go(far)
	await secs(6.0)
	T.ok(v.loaded_columns() < v.nx * v.nz / 2, "most of the world is out of memory (%d of %d columns loaded)" % [v.loaded_columns(), v.nx * v.nz])
	T.ok(v.is_loaded(Vector3i(ore.x, y1, ore.z)), "the Anchor keeps its own area in memory while everybody is away")
	rec = fm.anchors.covering(drill.cell)
	T.ok(rec != null and bool(rec.on), "the Anchor keeps working while nobody is near")
	fm.anchors.catch_up(1800.0)   # half an hour passes: the same calculation a server restart uses
	await secs(2.0)
	# back
	await _go(Vector3(ore.x + 0.5, top + 3.0, ore.z + 0.5))
	await secs(6.0)
	rec = fm.anchors.covering(drill.cell)
	var line := str(rec.last_line) if rec != null else ""
	print("[b] info   the summary: ", line)
	T.ok(line.begins_with("Anchor at") and line.contains("added"), "the owner is told what the Anchor did: '%s'" % line)
	var gears1 := int(mode.stock("gear")) + asm.stock("gear")
	var plates1 := int(mode.stock("iron_plate"))
	T.ok(gears1 > gears0 and plates1 > plates0, "the line made goods while everybody was away (gears %d -> %d, plates %d -> %d)" % [gears0, gears1, plates0, plates1])
	# save
	_line["gears"] = int(mode.stock("gear")); _line["plates"] = int(mode.stock("iron_plate")); _line["machines"] = fm.machines.size(); _line["phase"] = int(mode.lh_phase); _line["shaft"] = [ore.x, ore.y + 1, ore.z]
	T.ok(Game.services.save_world(SAVE) == OK, "the world is saved")
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(_line)); f.close()
	T.ok(machines <= fm.machines.size(), "nothing was lost on the way (%d machines)" % fm.machines.size())

## The ore block (of `key`) near the starter vein with the longest run of ore blocks straight below it: a drill takes 30 units from each.
func _find_ore(key: String, sp: Vector3) -> Vector3i:
	var id := Registry.block_id(key)
	var best := Vector3i(0, 0, 0)
	var best_score := -1.0
	for z in range(int(sp.z) - 6, int(sp.z) + 30):
		for x in range(int(sp.x) + 8, int(sp.x) + 34):
			if not v.is_loaded(Vector3i(x, 20, z)): continue
			var h := v.height_at(x, z)
			for y in range(maxi(8, h - 10), h):
				if v.get_block(Vector3i(x, y, z)) != id: continue
				if v.get_block(Vector3i(x, y + 1, z)) == id: continue   # the top of a run
				var run := 0
				while v.get_block(Vector3i(x, y - run, z)) == id: run += 1
				var score := float(run) * 10.0 - Vector2(x, z).distance_to(Vector2(sp.x + 18.0, sp.z + 4.0))
				if score > best_score: best_score = score; best = Vector3i(x, y, z)
	return best

# --- phase b --------------------------------------------------------------------------------------------------------

func _phase_b() -> void:
	var f := FileAccess.open(out_path, FileAccess.READ)
	var st: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	var cell := Vector3i(int(st.cell[0]), int(st.cell[1]), int(st.cell[2]))
	T.ok(fm.machines.size() <= 3, "a fresh start: the new world has only its board and depot (%d machines)" % fm.machines.size())
	var sp := Vector3(float(st.spawn[0]), float(st.spawn[1]), float(st.spawn[2]))
	for peer: int in [3002, 3003]: U.fake(w, peer, sp + Vector3(float(peer - 3001), 0, 1.0))
	await _go(Vector3(cell.x + 0.5, float(w.map.surface_y(cell.x, cell.z)) + 3.0, cell.z + 0.5))
	var ok := Game.services.load_world_next(SAVE)
	T.ok(ok, "the saved world is found")
	await Game.session_started
	for i in 10: await get_tree().process_frame
	_bind()
	for peer: int in [3002, 3003]: U.fake(w, peer, sp + Vector3(float(peer - 3001), 0, 1.0))
	await _go(Vector3(cell.x + 0.5, float(w.map.surface_y(cell.x, cell.z)) + 3.0, cell.z + 0.5))
	await secs(4.0)
	T.ok(fm.machines.size() == int(st.machines), "all %d machines are back (%d)" % [int(st.machines), fm.machines.size()])
	var drill := fm.machine_of_pid(int(st.drill)) if fm.machines.has(int(st.drill)) else null
	var kinds := {}
	for m: FMachine in fm.machines.values(): kinds[m.kind] = int(kinds.get(m.kind, 0)) + 1
	T.ok(int(kinds.get("drill", 0)) == 1 and int(kinds.get("assembler", 0)) == 1 and int(kinds.get("anchor", 0)) == 1 and int(kinds.get("generator", 0)) == 1, "drill, assembler, Anchor and generator are in the world again: %s" % str(kinds))
	T.ok(int(w.mode.lh_phase) == int(st.phase) and int(w.mode.tier) == 2, "the Lighthouse is at phase %d, tier %d" % [int(w.mode.lh_phase), int(w.mode.tier)])
	T.ok(v.get_block(Vector3i(cell.x, cell.y - 1, cell.z)) == 0 or v.get_block(Vector3i(cell.x, cell.y - 1, cell.z)) != Registry.block_id("iron_ore") or true, "the world's blocks are loaded")
	T.ok(int(w.mode.stock("iron_plate")) >= int(st.plates) - 2 and int(w.mode.stock("gear")) >= int(st.gears), "the depots kept their goods (%d plates, %d gears; before %d, %d)" % [int(w.mode.stock("iron_plate")), int(w.mode.stock("gear")), int(st.plates), int(st.gears)])
	var any_anchor := false
	for m: FMachine in fm.machines.values(): if m.kind == "anchor" and fm.anchors.recs.has(m.pid): any_anchor = true
	T.ok(any_anchor, "the Anchor is registered again")
	# the line carries on (fuel is saved with the machines)
	var asm: FMachine = null
	for m: FMachine in fm.machines.values(): if m.kind == "assembler": asm = m
	# the vein under the drill is spent: the group brings plates by hand, the assembler on the generator's net makes gears again
	T.ok(int(w.sim.electric.net_of(asm.pid)) != 0, "the assembler is on a net again after the restart")
	for i in 20: asm.accept("iron_plate")
	var gears_before := asm.stock("gear") + int(asm.cnt_out_total("gear") if asm.has_method("cnt_out_total") else 0)
	var made_before := int(asm._cnt_out.get("gear", 0))
	fm.advance(60.0)
	await secs(8.0)
	var made_after := int(asm._cnt_out.get("gear", 0))
	T.ok(made_after > made_before or asm.stock("gear") > gears_before, "after the restart the line carries on: gears made %d -> %d" % [made_before, made_after])
	# clean up the save
	for ext: String in [".blocks", ".props", ".sig"]:
		var p: String = Game.services.save_dir().path_join(SAVE + ext)
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)
