extends Node
## Turncoat on the Bunker (idea 125) with fake players on a dedicated server. With --turncoat_variant=1 ("The Base Turns On You"): the base is a circuit with
## a generator, a Breaker and 16 lamps; a hidden console works only for a saboteur and only while its cable is whole; it switches the lights off, locks the
## doors and arms four turrets that shoot the crew; the crew resets the Breaker, cuts the console cable and mends it. Without the variant the Bunker is only a map.
## ./gd run -- --server --port=33696 --no-save --rule-scale=0.12 --map=bunker --mode=traitor --turncoat_variant=1 --test=res://tests/v4_base.gd
var world: World
var mode: Node
var el: SimElectric
var ps: Array[PlayerInfo] = []
var failures := 0
var variant := true

func _check(ok: bool, msg: String) -> void:
	print("[v4_base] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _finish() -> void:
	print("[v4_base] ", "PASS" if failures == 0 else "FAIL", " variant=", variant)
	get_tree().quit(0 if failures == 0 else 1)

func _until(cond: Callable, seconds := 20.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	variant = int(Config.args.get("turncoat_variant", 0)) == 1
	get_tree().create_timer(58.0).timeout.connect(func(): _check(false, "timeout (phase %s)" % str(mode.phase if mode else "?")); _finish())
	_run.call_deferred()

func _join(n: int) -> void:
	for i in n:
		var p := PlayerInfo.new()
		p.id = 3501 + i; p.name = "Crew%d" % i; p.uid = "tc%d" % i
		Game.players[p.id] = p; Game._enter(p); ps.append(p)

func _lit() -> int:
	var n := 0
	for pr: Prop in world.props.props.values(): if pr.def_id == "gadget_lamp" and el.is_live(pr.pid): n += 1
	return n

func _lamp_on_count() -> int:
	var n := 0
	for pr: Prop in world.props.props.values():
		if pr.def_id != "gadget_lamp": continue
		var g: Gadget = world.logic.gadgets.get(pr.pid)
		if g != null and float(g.ins.get("On", 0.0)) != 0.0: n += 1
	return n

func _solid_door(d: Dictionary) -> bool: return world.voxels.get_block(d.lo) != 0

func _run() -> void:
	await _until(func(): return Game.world != null and Game.world.mode != null, 10.0)
	world = Game.world; mode = world.mode; el = world.sim.electric
	await _wait(0.5)
	var b: V4Base = mode.base
	_check(b != null and mode.title() == "Turncoat", "Turncoat runs on the Bunker with a base")
	var lay: Dictionary = b.lay
	var open_doors := 0
	for d: Dictionary in lay.doors: if not _solid_door(d): open_doors += 1
	var open_win := 0
	for w: Dictionary in lay.windows: if world.voxels.get_block(w.cells[0]) == 0: open_win += 1
	_check(open_doors == 6 and open_win == 12, "every door and every window is open for the crew (%d doors, %d windows)" % [open_doors, open_win])
	if not variant:
		_check(b.grid == null and b.console_pid == 0, "without the variant there is no circuit and no console")
		await _wait(1.0)
		_check(_lamp_on_count() == 16, "the lamps are simply on (%d)" % _lamp_on_count())
		_finish(); return
	_check(b.grid != null and b.console_pid != 0 and b.turrets.size() == 4, "the variant has a circuit, a console and 4 turrets")
	_join(5)
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY and mode.role_of(ps[0]) != "", 20.0), "the round starts and roles are dealt")
	world.sim.advance(1.5)
	await _wait(0.6)
	_check(_lit() == 16 and b.grid.generator_on(), "the generator runs and all 16 lamps are live (%d)" % _lit())
	_check(el.live.is_empty(), "no block is live: nobody is shocked by the walls")
	var sab: PlayerInfo = null
	var crew: Array[PlayerInfo] = []
	for p: PlayerInfo in ps:
		if mode.role_of(p) == "saboteur": sab = p
		else: crew.append(p)
	_check(sab != null and crew.size() == 4, "one saboteur among five")
	for p: PlayerInfo in ps: p.health = 100
	# the console answers only a saboteur
	sab.position = b.console_at + Vector3(-1.0, 0, -1.0)
	_check(b.on_use(sab, {"kind": "prop", "ref": b.console_pid}) and b.on_use(crew[0], {"kind": "prop", "ref": b.console_pid}), "E at the console is handled for both (the crew only gets a dead screen)")
	_check(b.grid.console_live(), "the console has current")
	# lights
	b._sv_act(crew[0].id, ["lights"])
	world.sim.advance(1.0); await _wait(0.3)
	_check(_lit() == 16, "a crew member cannot use the console")
	b._sv_act(sab.id, ["lights"])
	world.sim.advance(1.5); await _wait(0.5)
	_check(_lit() == 0 and not b.grid.breaker_closed(), "Lights out: the Breaker is open, no lamp is live (%d)" % _lit())
	b._sv_act(sab.id, ["doors"])
	_check(not b.until.has("doors"), "the console is busy for a few seconds after an action")
	var breaker_pid: int = b.grid.slots[b.grid.breaker_slot].pid
	b.on_use(crew[0], {"kind": "prop", "ref": breaker_pid})
	world.sim.advance(1.5); await _wait(0.5)
	_check(_lit() == 16 and b.grid.breaker_closed(), "the crew resets the Breaker: the lights come back")
	# cooldown
	b.last_act = -99.0
	b._sv_act(sab.id, ["lights"])
	_check(b.grid.breaker_closed(), "lights recharge: the same action is refused again at once")
	# doors
	crew[0].position = Vector3(50, 10, 64)
	b._sv_act(sab.id, ["doors"])
	var locked := 0
	for d: Dictionary in lay.doors: if _solid_door(d): locked += 1
	_check(b.until.has("doors") and locked == 6, "Lock the doors: all six doors are walls (%d)" % locked)
	b.clock = float(b.until.doors) + 0.1
	b.tick(0.01)
	locked = 0
	for d: Dictionary in lay.doors: if _solid_door(d): locked += 1
	_check(locked == 0, "after the time the doors open again")
	crew[0].position = (Vector3(lay.doors[0].lo) + Vector3(lay.doors[0].hi) + Vector3.ONE) * 0.5 - Vector3(0, 1.0, 0)
	b.last_act = -99.0; b.ready_at.erase("doors")
	b._sv_act(sab.id, ["doors"])
	locked = 0
	for d: Dictionary in lay.doors: if _solid_door(d): locked += 1
	_check(locked == 5 and not _solid_door(lay.doors[0]), "a door with a player in it stays open (%d locked)" % locked)
	b.clock = float(b.until.doors) + 0.1; b.tick(0.01)
	# turrets
	var victim: PlayerInfo = crew[1]
	var hall_turret: Dictionary = b.turrets[0]
	victim.position = (hall_turret.pos as Vector3) + Vector3(4.0, -1.2, 0.0)
	sab.position = b.console_at + Vector3(-1.0, 0, -1.0)
	b.last_act = -99.0
	var hp0 := victim.health; var sab_hp := sab.health
	b._sv_act(sab.id, ["turrets"])
	_check(b.armed(), "Arm the turrets: they are armed")
	for i in 40: b.tick(0.1)
	_check(victim.health < hp0, "an armed turret shoots a crew member in its sight (%d -> %d)" % [hp0, victim.health])
	_check(sab.health == sab_hp, "and never the saboteur")
	var far: PlayerInfo = crew[2]
	far.position = Vector3(110, 10, 110); far.health = 100
	for i in 20: b.tick(0.1)
	_check(far.health == 100, "a player out of range is safe")
	# the console cable
	for i in 40: b.tick(0.1)
	_check(not b.armed(), "the turrets stand down after 20 seconds")
	var cut_slot: int = b.grid.console_slots[1]
	var cuts: int = b.grid.cuts
	world.props.damage(world.props.get_prop(b.grid.slots[cut_slot].pid), 9999.0, crew[0].id)
	world.sim.advance(1.5); await _wait(0.5)
	_check(b.grid.cuts == cuts + 1 and not b.grid.console_live(), "a shot cuts the console cable: the console is dead")
	b.last_act = -99.0; b.ready_at.erase("lights")
	b._sv_act(sab.id, ["lights"])
	_check(b.grid.breaker_closed(), "a dead console does nothing")
	crew[3].position = (b.grid.slots[cut_slot].pos as Vector3) - Vector3(0, 2.4, 0)
	var taps := 0
	var scale: float = Config.rule_scale
	Config.rule_scale = 1.0   # a real round: three presses
	while not b.grid._alive(cut_slot) and taps < 6: mode.on_use(crew[3], {}); taps += 1
	Config.rule_scale = scale
	_check(b.grid._alive(cut_slot) and taps == 3, "three presses of E mend it (%d)" % taps)
	world.sim.advance(1.5); await _wait(0.5)
	_check(b.grid.console_live(), "the console has current again")
	b._sv_act(sab.id, ["lights"])
	_check(not b.grid.breaker_closed(), "and works")
	b.on_use(crew[0], {"kind": "prop", "ref": breaker_pid})
	# the state clients get
	var st: Dictionary = mode.state()
	_check(st.has("tc") and st.tc.grid.turrets.size() == 4 and st.tc.grid.lamps_total == 16, "the mode state carries the circuit for the clients")
	_finish()
