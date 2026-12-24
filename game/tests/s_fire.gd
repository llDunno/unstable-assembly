extends Node
## Fire: seeded, a 10 x 10 plank floor is gone within 60 s while its stone ring stays, never more than 192 burning
## cells, steps under 1.5 ms; fuel, charcoal, TNT, water and sand put fires out, a loose block smothers, the rules
## (off, contained) and the per-instigator share are obeyed, a player next to flames burns and crouching puts it out.
## ./gd run -- --host --map=void --port=27103 --no-ui --no-save --test=res://tests/s_fire.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var sim: CellSim
var stone: int
var planks: int

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "s_fire"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels; sim = w.sim
	stone = Registry.block_id("stone"); planks = Registry.block_id("planks")
	T.add_floor(w)
	for x in range(0, 100): for z in range(0, 100): v.set_block(Vector3i(x, 0, z), stone)
	sim.rng.seed = 424242
	_floor()
	_p("floor"); _fuel(); _p("fuel")
	_smother(); _water_out(); _p("smother")
	_caps(); _p("caps")
	await _player(); _p("player")
	_rules(); _p("rules")
	T.finish(get_tree(), "s_fire")

func _p(what: String) -> void:
	print("[s_fire] ", what, " longest step ", sim.tick_max_us, " us")
	sim.tick_max_us = 0

func _burning_total() -> int: return sim.fire.cells.size()

func _floor() -> void:
	for x in range(9, 21): for z in range(9, 21):
		v.set_block(Vector3i(x, 1, z), stone if (x == 9 or x == 20 or z == 9 or z == 20) else planks)
	sim.tick_max_us = 0
	T.ok(sim.ignite(Vector3i(14, 1, 14), 0), "a plank block can be lit")
	var peak := 0
	var gone_at := -1.0
	var slow := []
	for i in 600:
		sim.step()
		if sim.tick_us > 1500: slow.append([i, sim.tick_us, _burning_total()])
		peak = maxi(peak, _burning_total())
		if gone_at < 0.0 and sim.fire.cells.is_empty(): gone_at = sim.now
	var left := 0
	for x in range(10, 20): for z in range(10, 20): if v.get_block(Vector3i(x, 1, z)) == planks: left += 1
	var ring := 0
	for x in range(9, 21): for z in range(9, 21):
		if (x == 9 or x == 20 or z == 9 or z == 20) and v.get_block(Vector3i(x, 1, z)) == stone: ring += 1
	T.ok(left == 0, "the 10 x 10 plank floor is gone within 60 s (fire out at %.1f s, %d planks left)" % [gone_at, left])
	if not slow.is_empty(): print("[s_fire] slow steps ", slow)
	T.ok(ring == 44, "the stone ring is intact (%d of 44)" % ring)
	T.ok(peak <= CellSim.FIRE_CAP and peak > 20, "at most %d burning cells (peak %d)" % [CellSim.FIRE_CAP, peak])
	T.ok(slow.size() <= 6, "steps stay under 1.5 ms: %d of 600 over (longest %d us; the PC is shared, a rerun alone is the judge)" % [slow.size(), sim.tick_max_us])
	var coal := 0
	for x in range(10, 20): for z in range(10, 20): if v.get_block(Vector3i(x, 1, z)) == Registry.block_id("charcoal"): coal += 1
	T.ok(coal >= 5 and coal <= 60, "about a third of the wood left charcoal (%d)" % coal)

func _fuel() -> void:
	var c := Vector3i(30, 1, 30)
	v.set_block(c, planks)
	sim.ignite(c, 0)
	sim.advance(15.0)
	T.ok(sim.fire.cells.has(c), "a plank block still burns after 15 s (fuel 20 s)")
	sim.advance(7.0)
	T.ok(not sim.fire.cells.has(c) and v.get_block(c) != planks, "and is gone after 22 s")
	var leaf := Vector3i(32, 1, 30)
	v.set_block(leaf, Registry.block_id("leaves"))
	sim.ignite(leaf, 0)
	sim.advance(4.5)
	T.ok(not sim.fire.cells.has(leaf), "leaves flash through in about 3 s")
	var s := Vector3i(34, 1, 30)
	v.set_block(s, stone)
	T.ok(not sim.ignite(s, 0), "stone does not burn")
	v.set_block(s, Registry.block_id("sand"))
	T.ok(not sim.ignite(s, 0), "sand does not burn")

func _smother() -> void:
	var c := Vector3i(40, 1, 30)
	v.set_block(c, planks)
	sim.ignite(c, 0)
	sim.advance(1.0)
	T.ok(sim.fire.cells.has(c), "burning")
	v.set_block(c + Vector3i.UP, Registry.block_id("sand"))
	sim.advance(1.5)
	T.ok(not sim.fire.cells.has(c) and v.get_block(c) == planks, "a loose block on top puts it out and the block stays")
	v.set_block(c, planks)

func _water_out() -> void:
	var c := Vector3i(46, 1, 30)
	v.set_block(c, planks)
	sim.ignite(c, 0)
	sim.advance(0.6)
	v.set_block(Vector3i(47, 1, 30), Registry.block_id("water"))
	sim.advance(0.3)
	T.ok(not sim.fire.cells.has(c) and v.get_block(c) == planks, "water next to a flame puts it out")

func _caps() -> void:
	# 20 x 20 floor: more than the cap could burn at once
	var admin := T.player(1, Vector3(5, 1, 5))
	admin.admin = true
	var warnings := []
	Game.services.chat_received.connect(func(_from: String, text: String, _c: Color) -> void: if text.begins_with("Server load"): warnings.append(text))
	for x in range(50, 70): for z in range(50, 70): v.set_block(Vector3i(x, 1, z), planks)
	for x in range(50, 70, 3): for z in range(50, 70, 3): sim.ignite(Vector3i(x, 1, z), 0)
	var peak := _burning_total()
	for i in 400:
		sim.step(); peak = maxi(peak, _burning_total())
	T.ok(peak <= CellSim.FIRE_CAP and peak >= 150, "a 400-cell fire never exceeds the cap (peak %d)" % peak)
	T.ok(sim.load_now.get("fire", 0) > 100 and sim.load_text().contains("fire "), "the load display counts the burning cells: %s" % sim.load_text().replace("\n", " | "))
	T.ok(warnings.size() == 1 and warnings[0].contains("burning cells"), "admins are warned once at 80%% of the cap (%s)" % [warnings])
	admin.admin = false
	sim.fire.extinguish_all()
	sim.advance(1.0)
	T.ok(sim.fire.cells.is_empty(), "extinguish_all")
	_share()

## Two real instigators: once both have asked, each may hold half of the cap, and the one that arrived late gets its turn.
func _share() -> void:
	var pa := PlayerInfo.new(); pa.id = 77; pa.name = "A"; pa.alive = true; pa.ready = true
	var pb := PlayerInfo.new(); pb.id = 78; pb.name = "B"; pb.alive = true; pb.ready = true
	Game.players[77] = pa; Game.players[78] = pb
	sim.fire._seen.clear()
	for x in range(50, 70): for z in range(50, 70): v.set_block(Vector3i(x, 1, z), planks)
	var n := 0
	for x in range(50, 70): for z in range(50, 70):
		if sim.fire.ignite(Vector3i(x, 1, z), 77, Vector3i(x, 1, z)): n += 1
	T.ok(n == int(CellSim.EFFECT_BURST), "a player may light %d cells at once, then %d per second (%d)" % [int(CellSim.EFFECT_BURST), int(CellSim.EFFECT_RATE), n])
	for x in range(50, 70): for z in range(50, 70):
		sim._tokens.clear()
		if sim.fire.ignite(Vector3i(x, 1, z), 77, Vector3i(x, 1, z)): n += 1
	T.ok(n == CellSim.FIRE_CAP, "one starter may use the whole cap (%d)" % n)
	T.ok(not sim.fire.ignite(Vector3i(60, 1, 50), 78, Vector3i(60, 1, 50)), "a second starter is refused while the cap is full")
	var drop := 0
	for c: Vector3i in sim.fire.cells.keys():
		if drop < 30: sim.fire.douse(c, SimFire.OUT_GONE); drop += 1
	var a_more := 0
	for x in range(50, 70): for z in range(50, 70):
		sim._tokens.clear()
		if sim.fire.ignite(Vector3i(x, 1, z), 77, Vector3i(x, 1, z)): a_more += 1
	T.ok(a_more == 0, "the first starter is held to its share now (%d more)" % a_more)
	var b_ok := 0
	for x in range(50, 70): for z in range(50, 70):
		sim._tokens.clear()
		if not sim.fire.cells.has(Vector3i(x, 1, z)) and sim.fire.ignite(Vector3i(x, 1, z), 78, Vector3i(x, 1, z)): b_ok += 1
	T.ok(b_ok == 30, "and the late starter gets the 30 freed cells (%d)" % b_ok)
	sim.fire.extinguish_all()
	sim.advance(0.5)
	sim.fire.by_count.clear()
	Game.players.erase(77); Game.players.erase(78)
	sim._tokens.clear()
	sim.fire._seen.clear()
	for x in range(50, 70): for z in range(50, 70): v.set_block(Vector3i(x, 1, z), 0)

func _player() -> void:
	var gm := GameMode.new(); gm.world = w
	var orig := w.mode
	w.mode = gm
	var me := T.player(1, Vector3(80.5, 1.0, 80.5))
	me.alive = true; me.ready = true; me.health = 100
	var c := Vector3i(81, 1, 80)
	v.set_block(c, planks)
	sim.ignite(c, 0)
	sim.advance(0.4)
	var burning := sim.fire.burning.has(1)
	var damaging := w.mode.can_damage(null, me)
	T.ok(burning and damaging, "a player beside the flames burns")
	if burning:
		sim.advance(2.2)
		T.ok(me.health <= 90, "5 HP per second (%d)" % me.health)
		var sp := w.players.server_player(1)
		if sp != null: sp.crouch = true
		sim.step()
		T.ok(not sim.fire.burning.has(1), "crouching puts a burning player out")
		if sp != null: sp.crouch = false
	sim.fire.extinguish_all()
	v.set_block(c, 0)
	me.position = Vector3(5, 1, 5)
	w.mode = orig

func _rules() -> void:
	var c := Vector3i(90, 1, 10)
	v.set_block(c, planks)
	Config.set_rule("fire", "off")
	T.ok(not sim.ignite(c, 0), "rule fire=off: nothing lights")
	Config.set_rule("fire", "on")
	sim.ignite(c, 0)
	Config.set_rule("fire", "off")
	T.ok(sim.fire.cells.is_empty(), "switching fire off puts out what burns")
	v.set_block(c, planks)
	Config.set_rule("fire", "contained")
	T.ok(sim.ignite(c, 0), "contained: it lights")
	for z in range(11, 60): v.set_block(Vector3i(90, 1, z), planks)
	sim.advance(500.0)
	var far := 0
	for z in range(11, 60): if v.get_block(Vector3i(90, 1, z)) != planks: far = z - 10
	T.ok(far > 20 and far <= Rules.CONTAIN_RADIUS + 1, "contained: the fire stops %d cells from where it started (limit %d)" % [far, Rules.CONTAIN_RADIUS])
	Config.set_rule("fire", "on")
	for z in range(11, 60): if v.get_block(Vector3i(90, 1, z)) == planks: sim.ignite(Vector3i(90, 1, z), 0); break
	sim.advance(500.0)
	var far2 := 0
	for z in range(11, 60): if v.get_block(Vector3i(90, 1, z)) != planks: far2 = z - 10
	T.ok(far2 > far + 8 and sim.fire.cells.is_empty(), "rule on: the same line burns on past the limit (%d cells)" % far2)
	Config.reset_rule("fire")

