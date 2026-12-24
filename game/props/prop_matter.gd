class_name PropMatter
extends Node
## World member `world.matter`. What happens to props because of what they are made of (Materials) and what they
## meet: wet, burning, floating, lit, cooking, changing state (data/states.json through PropState), breaking into
## wreckage. Server side rules, client side look and sound (MatterView). Message ids 321-339 (DepthMsg.THINGS_*);
## 320 is the foundation's PROP_SWAP.
##
## Server clock: every physics step the floaters (MatterFloat) are pushed; every SLOW seconds MatterFire burns, spreads,
## cooks and lights. State rows with a delay count the seconds a condition is reported: events must arrive at least
## every COND_GAP seconds, otherwise the progress drains again.

const FLAGS := 321         ## S->C [[pid, flags], ...]: LIT and BURN bits of props whose definition does not say it
const FX := 322            ## S->C [kind, pos, amount, mat, color]: use, break, splash, ignite, douse, burnout, cooked, fizz
const LIT := 1             ## a toggle fixture (lamp, candle, stove) is switched on
const WET := 4             ## the prop is wet (drips; cloth weighs double): mirrors `_wet` so clients know
const BURN := 2            ## the prop is on fire
const SLOW := 0.5          ## seconds between fire, heat and cooking steps
const COND_GAP := 0.8
const WET_SECONDS := 30.0
const SPLASH_RATE := 8.0   ## splash messages per second, all props together
const WORK_US := 400       ## microseconds of fire work per physics step (MatterFire.work)
const USE_RATE := 6.0      ## uses per second one player may make (switches, candles, windows)
const THROWN_MIN := 6.0    ## m/s a prop has to lose in one step against a player before it hurts (the host rule thrown_damage)
const THROWN_CAP := 80     ## most hit points one prop takes off in one hit
const THROWN_GAP := 0.6    ## seconds before the same player can be hurt by a prop again

var world: World
var view: MatterView       ## clients and the listen host
var fire: MatterFire       ## server
var water: MatterFloat     ## server
var taps: MatterTaps       ## server: sinks and hydrants
var hurt: MatterHurt       ## server: cactus pricks and crashes
var soft: SoftProps        ## both sides: bushes let players through (props/soft_props.gd)
var flags := {}            ## pid -> LIT | BURN, server and clients

var _clock := 0.0
var _slow := 0.0
var _wet := {}             ## pid -> clock until which the prop is wet
var _cond := {}            ## pid -> {event: [seconds held, clock of the last report]}
var _buckets := {}         ## fx rate limits
var _fx_sent := {}
var _hurt_at := {}         ## peer -> clock of the last thrown-prop hit
var _heavy := {}           ## pid -> dry mass of a cloth prop that is wet and weighs double

## Called once per World after every manager exists. Connects the prop signals on the server.
func setup(w: World) -> void:
	world = w
	Net.on_client(FLAGS, _cl_flags)
	Net.on_client(FX, _cl_fx)
	soft = SoftProps.new(); soft.matter = self; soft.name = "Soft"; add_child(soft)
	w.props.prop_added.connect(soft.note)
	w.props.prop_removed.connect(func(p: Prop): soft.forget(p.pid))
	if Net.is_server():
		fire = MatterFire.new(self)
		water = MatterFloat.new(self)
		taps = MatterTaps.new(self)
		hurt = MatterHurt.new(self)
		w.props.prop_impact.connect(_on_impact)
		w.props.prop_swapped.connect(_on_swapped)
		w.props.prop_added.connect(fire.note)
		w.props.prop_added.connect(hurt.note)
		w.props.prop_removed.connect(_on_removed)
		Config.rule_changed.connect(_on_rule)
	elif not Net.is_dedicated():
		w.props.prop_removed.connect(_on_removed)
	if not Net.is_dedicated():
		view = MatterView.new(); view.matter = self; view.name = "View"
		add_child(view)

# --- queries ------------------------------------------------------------------------------------------------

## True while `p` is a prop of this world that is still standing: not freed, not removed this frame, in the tree.
func live(p: Prop) -> bool:
	return p != null and is_instance_valid(p) and p.is_inside_tree() and world.props.props.get(p.pid) == p

## True while the prop burns (server and clients).
func is_burning(p: Prop) -> bool:
	return p != null and flags.get(p.pid, 0) & BURN != 0

## True while the prop gives light or heat: a lit sibling (candle lit), or a toggle fixture that was switched on.
func is_lit(p: Prop) -> bool:
	if p == null: return false
	var f: Dictionary = PropState.fixture(p.def_id)
	if f.is_empty(): return false
	return flags.get(p.pid, 0) & LIT != 0 if f.toggle else true

## True while the prop is wet: cannot ignite, cloth weighs double (server).
func is_wet(p: Prop) -> bool:
	return p != null and (_wet.get(p.pid, 0.0) > _clock or flags.get(p.pid, 0) & WET != 0)

## True when `use` does something to this definition: a state row or a switch (the crosshair prompt asks this).
static func usable(def_id: String) -> bool:
	return not PropState.next(def_id, "use").is_empty() or PropState.toggles(def_id)

## True when something that burns, glows or cooks is within `r` metres of `pos` (server): a lit fixture, a burning
## prop or a burning block. Used by whoever needs "is it hot here".
func heat_at(pos: Vector3, r := 0.4) -> bool:
	return fire != null and fire.heat_at(pos, r)

# --- events ---------------------------------------------------------------------------------------------------

## Server: something happened to `p` that a state row may react to: "use", "heat", "hit", "cut", "wash", "break"
## (PropState.EVENTS). Finds the row for the prop's definition and swaps it, at once or after the row's `after`
## seconds while the condition holds. `use` also switches a toggle fixture (lamp, stove, candle without a lit
## sibling). `wash` makes the prop wet and puts out what burns on it. `by` is the instigator. True when it did
## something.
func event(p: Prop, on: String, by := 0) -> bool:
	if not Net.is_server() or not live(p) or on not in PropState.EVENTS: return false
	if on == "wash": _soak(p, WET_SECONDS)
	var row := PropState.next(p.def_id, on)
	if row.is_empty():
		if on == "use": return _toggle(p, by)
		return false
	return _advance(p, row, by)

## Server: set `p` on fire for the instigator `by` (rule "fire"). False when refused: not flammable, wet, rule off,
## no rights, too many fires.
func ignite(p: Prop, by := 0) -> bool:
	return fire != null and live(p) and fire.ignite(p, by, Vector3i((p.global_position).floor()))

## Server: the player pressed E on `hit` (the server's own aim, so reach is settled): light a candle, switch a lamp or a
## stove, open a window, whatever a `use` row or a toggle fixture says. Needs the right to change the prop (owner,
## ownerless, admin, or a mode with shared props) and obeys the fire rule for flames; at most USE_RATE a second.
## True when it did something, so the E order stops there. This is the `things` step of PlayerManager._sv_use.
func on_use(pl: PlayerInfo, hit: Dictionary) -> bool:
	if not Net.is_server() or pl == null or not pl.alive or hit.get("kind", "") != "prop": return false
	var p: Prop = world.props.get_prop(int(hit.get("ref", 0)))
	if not live(p) or not usable(p.def_id) or not world.props.may_modify(pl, p): return false
	if not PropNet.take(_buckets, pl.id, USE_RATE, USE_RATE): return true
	var f: Dictionary = PropState.fixture(p.def_id)
	var row := PropState.next(p.def_id, "use")
	var lights: bool = (not f.is_empty() and f.kind != "lamp" and f.toggle and not is_lit(p)) or (not row.is_empty() and PropState.fixture(row.to).get("kind", "lamp") != "lamp")
	if lights and world.sim.level("fire") == "off": return false
	return event(p, "use", pl.id)

## Server: a prop loaded from a save was switched on when it was saved.
func restore_lit(p: Prop) -> void:
	if live(p) and PropState.toggles(p.def_id): _set_flag(p.pid, LIT, true)

## Server: put the fire out and make the prop wet for `seconds`. Lit flames go out and a lit sibling steps back
## through its `wash` row.
func douse(p: Prop, seconds := WET_SECONDS) -> void:
	if not Net.is_server() or not live(p): return
	_soak(p, seconds)
	var row := PropState.next(p.def_id, "wash")
	if not row.is_empty(): _advance(p, row, 0)

## Server: switch a toggle fixture on or off. False when the prop is not one. A wet flame refuses with a fizzle.
func set_lit(p: Prop, on: bool, by := 0) -> bool:
	if not Net.is_server() or not live(p) or not PropState.toggles(p.def_id): return false
	if is_lit(p) == on: return true
	var f: Dictionary = PropState.fixture(p.def_id)
	if on and f.kind == "flame" and (is_wet(p) or _submerged(p)):
		_fx("fizz", p.global_position, 0.0, p.mat)
		return true
	_set_flag(p.pid, LIT, on)
	if by != 0: p.last_toucher = by
	_fx("use", p.global_position, 1.0 if on else 0.0, p.mat)
	return true

## Server: `p` is about to take `amount` damage of `kind` ("" or "blast") from `by`: hit rows, and blasts light
## what burns 30% of the time.
func on_damage(p: Prop, amount: float, by: int, kind: String) -> void:
	if kind == "blast" and Materials.flam[p.mat] > 0 and fire.rng.randf() < 0.3: ignite(p, by)
	if amount >= 1.0 and not PropState.next(p.def_id, "hit").is_empty(): event(p, "hit", by)
	taps.hit(p, amount)

## Server: a prop was removed with the `broke` flag (PropManager.remove): smash effect for everybody.
func broke(pos: Vector3, mat: int, size_len: float, color: Color) -> void:
	_fx("break", pos, size_len, mat, color)

## Server: state a late joiner needs (burning and switched-on props). Called after the props were sent to `peer`.
func sync_to(peer: int) -> void:
	var list := []
	for pid: int in flags:
		list.append([pid, flags[pid]])
		if list.size() == 100:
			Net.send(peer, FLAGS, [list]); list = []
	if not list.is_empty(): Net.send(peer, FLAGS, [list])

## Server: a player left; drop their rate budgets. Their props stay (PropManager.player_left decides).
func player_left(peer: int) -> void:
	_buckets.erase(peer); _hurt_at.erase(peer)
	if hurt != null: hurt.player_left(peer)
	if fire != null: fire.player_left(peer)

# --- server internals -----------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not Net.is_server() or world == null or world.sim.frozen: return
	_clock += dt
	water.step(dt)
	taps.work(dt, _clock)
	if fire.busy(): fire.work(WORK_US)
	_slow += dt
	if _slow < SLOW: return
	var s := _slow
	_slow = 0.0
	fire.begin(s)
	_decay(s)
	hurt.step(s)

func _decay(dt: float) -> void:
	for pid: int in _cond.keys():
		var c: Dictionary = _cond[pid]
		for on: String in c.keys():
			var e: Array = c[on]
			if _clock - float(e[1]) <= COND_GAP: continue
			e[0] = float(e[0]) - dt
			if float(e[0]) <= 0.0: c.erase(on)
		if c.is_empty(): _cond.erase(pid)
	for pid: int in _wet.keys():
		if float(_wet[pid]) <= _clock: _wet.erase(pid)
	_sync_wet()

func _advance(p: Prop, row: Dictionary, by: int) -> bool:
	if row.on == "use" and not PropState.fixture(row.to).is_empty() and (is_wet(p) or _submerged(p)):
		_fx("fizz", p.global_position, 0.0, p.mat)   # a wet wick does not catch
		return true
	var after: float = row.after
	if after > 0.0:
		var c: Dictionary = _cond.get_or_add(p.pid, {})
		var e: Array = c.get_or_add(row.on, [0.0, _clock - SLOW])
		e[0] = float(e[0]) + clampf(_clock - float(e[1]), 0.0, COND_GAP)
		e[1] = _clock
		if float(e[0]) < after: return true
		_cond.erase(p.pid)
	return _swap(p, row, by)

func _swap(p: Prop, row: Dictionary, by: int) -> bool:
	var pos := p.global_position
	var mat := p.mat
	var size_len := p.size.length()
	var wet_until: float = _wet.get(p.pid, 0.0)
	var np := world.props.swap(p.pid, row.to)
	if np == null: return false
	if row.on == "wash": _wet[p.pid] = maxf(wet_until, _clock + WET_SECONDS)   # swapping drops wetness; this swap is the wetness
	if by != 0: np.last_toucher = by
	match str(row.on):
		"use": _fx("use", pos, 1.0 if PropState.fixture(row.to).get("toggle", true) == false else 0.0, mat)
		"break": _fx("break", pos, size_len, mat, np.tint_color() if np.tint > 0 else Color(0, 0, 0, 0))
		"heat":
			if Materials.sound[mat] == "soft" and Materials.of_prop(row.to) == mat: _fx("cooked", pos, 1.0, mat)
			elif not PropState.fixture(row.to).is_empty(): _fx("ignite", pos, 0.3, mat)
			else: _fx("cooked", pos, 1.0, mat)
		"wash": _fx("douse", pos, 0.4, mat)
		"cut": _fx("cut", pos, size_len, mat)
	return true

func _toggle(p: Prop, by: int) -> bool:
	if not PropState.toggles(p.def_id): return false
	return set_lit(p, not is_lit(p), by)

## Wet, and out: burning stops, flames of toggle fixtures go out.
func _soak(p: Prop, seconds: float) -> void:
	var pid := p.pid
	var was_wet: bool = _wet.get(pid, 0.0) > _clock
	_wet[pid] = maxf(float(_wet.get(pid, 0.0)), _clock + seconds)
	var out := fire.extinguish(p)
	var f: Dictionary = PropState.fixture(p.def_id)
	if not f.is_empty() and f.toggle and f.kind == "flame" and flags.get(pid, 0) & LIT != 0:
		_set_flag(pid, LIT, false); out = true
	if out: _fx("douse", p.global_position, 1.0, p.mat)
	elif not was_wet and not f.is_empty() and not f.toggle: _fx("douse", p.global_position, 0.4, p.mat)

func _submerged(p: Prop) -> bool:
	return world.voxels.is_fluid(Vector3i(p.global_position.floor()))

func _set_flag(pid: int, bit: int, on: bool) -> void:
	var old: int = flags.get(pid, 0)
	var f := (old | bit) if on else (old & ~bit)
	if f == old: return
	if f == 0: flags.erase(pid)
	else: flags[pid] = f
	Net.broadcast(FLAGS, [[[pid, f]]])

## Server: send an effect to everybody. Cheap effects share a rate budget so a pile of props cannot flood the wire.
func _fx(kind: String, pos: Vector3, amount: float, mat: int, color := Color(0, 0, 0, 0)) -> void:
	if kind == "splash" and not PropNet.take(_fx_sent, 0, SPLASH_RATE, SPLASH_RATE): return
	Net.broadcast(FX, [kind, pos, amount, mat, color])

func _on_impact(p: Prop, dv: float, other: Node) -> void:
	if dv > THROWN_MIN: _hit_players(p, dv)
	hurt.crash(p, dv)
	if other == null or other.get_meta("kind", "") != "block": return
	var lo := Vector3i((p.global_position - Vector3.ONE * (p.radius() + 0.25)).floor())
	var hi := Vector3i((p.global_position + Vector3.ONE * (p.radius() + 0.25)).floor())
	if (hi - lo).x * (hi - lo).y * (hi - lo).z > 125: return
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var c := Vector3i(x, y, z)
				var id := world.voxels.get_block(c)
				if id != 0 and Materials.brittle[BlockTable.mat[id]] >= 2: world.sim.hit_block(c, dv, p.last_toucher, "impact")

## A prop that lost more than THROWN_MIN m/s against a player hurts them by (speed - 6) x sqrt(mass) x 1.5, at most THROWN_CAP, when the
## host rule thrown_damage is on and the mode lets the thrower hurt them (DEPTH.md item 210). Vehicles have their own rules, and nobody is hurt
## by the prop they hold or sit on or by their own throw.
func _hit_players(p: Prop, dv: float) -> void:
	if not Config.rule("thrown_damage") or p.def.get("vehicle", false): return
	for b: Node in p.get_colliding_bodies():   # the floor may be the first body in the list: look at all of them
		if b.get_meta("kind", "") == "player": _hit_player(p, dv, int(b.get_meta("ref", 0)))

func _hit_player(p: Prop, dv: float, peer: int) -> void:
	var vic: PlayerInfo = Game.players.get(peer)
	if vic == null or not vic.alive or p.held_by == peer or p.pid == vic.vehicle: return
	var by := p.held_by if p.held_by != 0 else p.last_toucher
	if by == peer or _clock < float(_hurt_at.get(peer, -9.0)) + THROWN_GAP: return
	var amount := mini(THROWN_CAP, roundi((dv - THROWN_MIN) * sqrt(p.mass) * 1.5))
	if amount <= 0: return
	_hurt_at[peer] = _clock
	var dir := p.linear_velocity.normalized() if p.linear_velocity.length() > 0.1 else Vector3.ZERO
	world.combat.damage(vic, amount, Game.players.get(by), "thrown", dir)

func _on_swapped(p: Prop, _old_def_id: String) -> void:
	fire.note(p)
	hurt.note(p)
	_heavy.erase(p.pid)
	_cond.erase(p.pid)
	_wet.erase(p.pid)
	var f: int = flags.get(p.pid, 0)
	if f & LIT != 0 and not PropState.toggles(p.def_id): _set_flag(p.pid, LIT, false)
	if f & BURN != 0:
		if Materials.flam[p.mat] == 0 or not world.props.props.has(p.pid): fire.extinguish(p)
		else: fire.refuel(p)

func _on_removed(p: Prop) -> void:
	_cond.erase(p.pid); _wet.erase(p.pid); _heavy.erase(p.pid)
	if hurt != null: hurt.forget(p.pid)
	if fire != null: fire.forget(p.pid)
	if water != null: water.forget(p.pid)
	flags.erase(p.pid)

func _on_rule(key: String) -> void:
	if key == "fire" and world.sim.level("fire") == "off": fire.extinguish_all()

# --- client -----------------------------------------------------------------------------------------------------

func _cl_flags(d: Array) -> void:
	for e: Array in d[0]:
		if not Net.is_server():
			if int(e[1]) == 0: flags.erase(int(e[0]))
			else: flags[int(e[0])] = int(e[1])
		if view != null: view.flags_changed(int(e[0]))

func _cl_fx(d: Array) -> void:
	if view != null: view.fx(str(d[0]), d[1], float(d[2]), int(d[3]), d[4])

## Server: a blade swung by `by` hit `p`. A knife steps a food prop that lies on a cutting board to its next `cut` sibling (carrot, then
## chopped carrot, then pieces). True when it did.
func on_melee(p: Prop, weapon: String, by := 0) -> bool:
	if not Net.is_server() or weapon != "knife" or not live(p) or PropState.next(p.def_id, "cut").is_empty() or not _on_board(p): return false
	var pl: PlayerInfo = Game.players.get(by)
	if pl != null and not world.props.may_modify(pl, p): return false
	return event(p, "cut", by)

func _on_board(p: Prop) -> bool:
	for q: Prop in world.props.props.values():
		if q.def_id != "kitchen_cuttingboard" or not live(q): continue
		var l := q.to_local(p.global_position)
		if absf(l.x) <= q.size.x * 0.5 + 0.1 and absf(l.z) <= q.size.z * 0.5 + 0.1 and l.y > -0.05 and l.y < 0.6: return true
	return false

## Server: the sound and sparks of something cut, snapped or crushed at `pos` (a rope, a crash).
func cut_effect(pos: Vector3, crash := false) -> void:
	_fx("break" if crash else "cut", pos, 0.6, Materials.metal)

## Wet props carry the WET flag (so clients draw drips) and cloth weighs double while it is wet.
func _sync_wet() -> void:
	for pid: int in _wet:
		if flags.get(pid, 0) & WET == 0: _set_flag(pid, WET, true)
		var p: Prop = world.props.get_prop(pid)
		if p != null and not _heavy.has(pid) and Materials.name_of(p.mat) == "cloth":
			_heavy[pid] = p.mass; p.mass = p.mass * 2.0
	for pid: int in flags.keys():
		if flags[pid] & WET == 0 or _wet.has(pid): continue
		_set_flag(pid, WET, false)
	for pid: int in _heavy.keys():
		if _wet.has(pid): continue
		var p2: Prop = world.props.get_prop(pid)
		if p2 != null: p2.mass = float(_heavy[pid])
		_heavy.erase(pid)
