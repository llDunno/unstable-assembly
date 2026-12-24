extends Node
## Y unit tests (no network): hunger math, loot tables, day and night curve, stage timeline, and the wasteland's points
## (every loot kind has places, doors are openings in walls, loot stands on ground with headroom, the exit road is open).
## ./gd run -- --no-ui --no-save --test=res://tests/y_unit.gd
const LZ := preload("res://modes/last_zone.gd")
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[y_unit] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): print("[y_unit] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	_survival(); _loot(); _daylight(); _stages(); _compass(); await _map()
	print("[y_unit] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(fails)

## Polish wave 9: the names on the compass stay inside the frame and do not sit on each other (the finding: "Supply 59m" hung out at the right).
func _compass() -> void:
	var w := 847.0
	var txs := YHud.Compass.place_names([700.0, 760.0, 840.0], [70.0, 78.0, 80.0], w)
	var inside := true; var apart := true
	for i in txs.size():
		if txs[i] >= 0.0 and txs[i] + [70.0, 78.0, 80.0][i] > w: inside = false
		if i > 0 and txs[i] >= 0.0 and txs[i - 1] >= 0.0 and txs[i - 1] + [70.0, 78.0, 80.0][i - 1] > txs[i]: apart = false
	_check(inside and apart, "compass names near the right edge stay inside the frame and apart (%s)" % str(txs))
	txs = YHud.Compass.place_names([30.0, 60.0], [90.0, 90.0], 400.0)
	_check(txs[0] >= 0.0 and txs[1] > txs[0] + 90.0, "two names at the left are set side by side (%s)" % str(txs))
	txs = YHud.Compass.place_names([5.0, 10.0, 15.0, 20.0, 25.0], [90.0, 90.0, 90.0, 90.0, 90.0], 300.0)
	var ok := true
	for i in txs.size(): if txs[i] >= 0.0 and (txs[i] + 90.0 > 300.0 or (i + 1 < txs.size() and txs[i + 1] >= 0.0 and txs[i] + 90.0 > txs[i + 1])): ok = false
	_check(ok, "a crowd of names drops the ones that do not fit instead of overlapping (%s)" % str(txs))
	var ps: Array[PlayerInfo] = []
	for e: Array in [[3001, "Cleo"], [3002, "Bolt"]]:
		var p := PlayerInfo.new(); p.id = e[0]; p.name = e[1]; Game.players[p.id] = p; ps.append(p)
	var rp := RoundPanel.new()
	var res := {"title": "Cleo and Bolt win!", "text": "", "winners": [3001, 3002]}
	rp.update_state({"phase": GameMode.Phase.END, "result": res})
	_check(not rp._winners.visible, "a title that names the winners has no second winners line")
	res.title = "Time is up"; rp.update_state({"phase": GameMode.Phase.END, "result": res})
	_check(rp._winners.visible and rp._winners.text == "Winners: Cleo, Bolt", "...a title that does not keeps the list (%s)" % rp._winners.text)
	rp.free()
	for p in ps: Game.players.erase(p.id)

func _survival() -> void:
	var s := YSurvival.fresh()
	var hp := 100
	for i in 420: hp += YSurvival.step(s, 1.0, false, hp)      # seven minutes standing around, nothing to drink
	_check(s.water == 0.0 and s.food >= 15.0, "after 7 minutes the water is gone, food is not (%.0f)" % s.food)
	_check(hp < 100 and hp > 60, "thirst costs health but not at once (hp %d)" % hp)
	s = YSurvival.fresh(); s.food = 100.0; s.water = 100.0
	var d := 0.0
	for i in 360: YSurvival.step(s, 1.0, false, 100)
	d = s.water
	_check(d < 11.0 and d > 4.0, "a full water supply lasts about six and a half minutes (360 s leaves some) (%.1f left)" % d)
	var a := YSurvival.fresh(); var b := YSurvival.fresh()
	for i in 60: YSurvival.step(a, 1.0, false, 100); YSurvival.step(b, 1.0, true, 100)
	_check(b.water < a.water - 10.0, "sprinting is thirsty (%.1f vs %.1f)" % [b.water, a.water])
	s = YSurvival.fresh(); hp = 60
	var healed := 0
	for i in 30: healed += YSurvival.step(s, 1.0, false, hp)
	_check(healed >= 10 and healed <= 14, "well fed players heal about 1 hp per 2.4 s (%d in 30 s)" % healed)
	s = YSurvival.fresh()
	_check(YSurvival.wound(s, 0.1) and s.bleed > 0.0 and not YSurvival.wound(s, 0.1), "a wound opens once")
	var lost := 0
	for i in 20: lost += YSurvival.step(s, 1.0, false, 100)
	_check(lost <= -12 and lost >= -16, "bleeding costs ~1 hp per 1.4 s (%d in 20 s)" % lost)
	YSurvival.bandage(s)
	_check(s.bleed == 0.0, "a bandage stops it")
	s.food = 10.0; YSurvival.eat(s); s.water = 10.0; YSurvival.drink(s)
	_check(is_equal_approx(s.food, 45.0) and is_equal_approx(s.water, 55.0), "a can and a bottle restock")

func _loot() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var bad := 0
	for t: String in YLoot.TABLES: for r: Array in YLoot.TABLES[t]: if not ItemDefs.valid(r[0]): bad += 1; print("   unknown item ", r[0])
	_check(bad == 0, "every loot item exists in ItemDefs / weapons.json")
	var counts := {}
	for i in 6000:
		var r := YLoot.roll("house", rng)
		counts[YLoot.kind_of(r[0])] = int(counts.get(YLoot.kind_of(r[0]), 0)) + 1
	_check(counts.get("food", 0) + counts.get("drink", 0) > 1500, "houses mostly hold food and drink (%s)" % [counts])
	_check(counts.get("weapon", 0) < 1100, "guns are rare in houses (%d of 6000)" % counts.get("weapon", 0))
	var heavy := {"tier1": 0, "tier3": 0}
	for t: String in heavy:
		for i in 3000:
			var item: String = YLoot.roll(t, rng)[0]
			if item in ["weapon:marksman", "weapon:rifle", "weapon:launcher"]: heavy[t] += 1
	_check(heavy.tier3 > heavy.tier1 * 5, "tier 3 crates carry the heavy guns (%s)" % [heavy])
	var ia := YLoot.roll("garage", rng)
	_check(ia[1] >= 1, "rolls give a positive count")

func _daylight() -> void:
	_check(YDayNight.daylight(300.0) == 1.0 and YDayNight.daylight(800.0) == 0.0 and YDayNight.daylight(850.0) == 0.0, "day is light, deep night is dark")
	_check(YDayNight.daylight(650.0) > 0.0 and YDayNight.daylight(650.0) < 1.0, "dusk is a ramp")
	_check(YDayNight.daylight(960.0 - 40.0) > 0.0 and YDayNight.daylight(960.0 - 40.0) < 1.0, "dawn of the next day is a ramp")
	_check(not YDayNight.is_night(719.0) and YDayNight.is_night(721.0) and not YDayNight.is_night(961.0), "night is the last four minutes of every 16")

func _stages() -> void:
	var t := LZ.DROP_SECONDS
	var prev := LZ.START_RADIUS
	var ok := true
	for s: Dictionary in LZ.STAGES: t += float(s.wait) + float(s.shrink); ok = ok and float(s.r) < prev; prev = float(s.r)
	_check(ok and t < 400.0, "zone stages shrink every time and the last one ends at %d s (< 400)" % int(t))
	_check(LZ.STAGES[LZ.STAGES.size() - 1].r < 5.0 and LZ.STAGES[0].dmg < LZ.STAGES[4].dmg, "the last circle is tiny and hurts most")

func _map() -> void:
	var m := Registry.new_map("wasteland")
	var v := VoxelWorld.new(); add_child(v); v.setup(null)
	m.generate(v, 99); v.finish_generation()
	for kind: String in YLoot.KINDS:
		var pts := m.points("loot:" + kind)
		_check(pts.size() >= 3, "loot kind %s has %d places" % [kind, pts.size()])
		var bad := 0
		for p: Vector3 in pts:
			var c := Vector3i(p.floor())
			if v.get_block(c) != 0 or v.get_block(c + Vector3i.UP) != 0 or not v.is_solid(c + Vector3i.DOWN):
				bad += 1
				if bad == 1: print("   first bad ", p, " block ", v.get_block(c), " above ", v.get_block(c + Vector3i.UP), " below ", v.get_block(c + Vector3i.DOWN))
		_check(bad == 0, "%s loot stands on ground with headroom (%d bad of %d)" % [kind, bad, pts.size()])
	var doors := m.points("doors")
	var open := 0
	for p: Vector3 in doors:
		var c := Vector3i(p)
		if v.get_block(c) == 0 and v.get_block(c + Vector3i.UP) == 0 and v.is_solid(c + Vector3i.DOWN) and v.get_block(c + Vector3i(0, 2, 0)) != 0: open += 1
	_check(doors.size() >= 14 and open == doors.size(), "%d doors, every one a 2-high opening under a lintel (%d ok)" % [doors.size(), open])
	var z := m.points("zombies")
	var zb := 0
	for p: Vector3 in z: if v.get_block(Vector3i(p.floor())) != 0 or not v.is_solid(Vector3i(p.floor()) + Vector3i.DOWN): zb += 1
	_check(z.size() >= 30 and zb == 0, "%d zombie spawn points on open ground (%d bad)" % [z.size(), zb])
	for tag: String in ["glide", "vehicles", "crates", "radio", "truck", "exit", "poi"]:
		_check(m.points(tag).size() >= 1, "tag %s exists (%d)" % [tag, m.points(tag).size()])
	var ex: Vector3 = m.points("exit")[0]
	_check(v.is_solid(Vector3i(ex.floor()) + Vector3i.DOWN) and v.get_block(Vector3i(ex.floor())) == 0, "the exit road end is open ground")
	var rd: Vector3 = m.points("radio")[0]
	_check(v.get_block(Vector3i(rd.floor())) == 0 and v.is_solid(Vector3i(rd.floor()) + Vector3i.DOWN), "the radio console spot is inside the shack, open ground")
	var tp: Vector3 = m.points("truck")[0]
	var clear := true
	for dz in range(-2, 3): for dx in range(-3, 4): for dy in range(0, 3): if v.get_block(Vector3i(tp.floor()) + Vector3i(dx, dy, dz)) != 0: clear = false
	_check(clear, "the truck's parking spot in the garage is clear of blocks")
	var props := m.initial_props()
	_check(props.size() >= 60 and props.size() <= 200, "%d loose props" % props.size())
	v.free()
