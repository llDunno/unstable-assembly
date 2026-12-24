class_name CellSim
extends Node
## World member `world.sim`. The server-side simulation of blocks that change by themselves: loose blocks falling,
## fire, water (docs/DEPTH.md sections 1, 2 and 6). Event driven: it wakes on VoxelWorld.block_changed and an idle
## world costs nothing. Message ids 300-319 (DepthMsg).
##
## Every effect has an instigator (peer id, 0 = the map), may only do what that player could do by hand (`may_act`),
## obeys the host rule of its element (`level`) and stays inside its contained radius. Block writes go through
## VoxelWorld.set_block(cell, id, by); water writes never rebuild collision (BlockTable.solid). The rules live in
## SimLoose, SimFire and SimWater; the client side (flames, falling cubes, water look, tools) in SimView.

signal frozen_changed(on: bool)   ## /freeze paused or resumed the simulation (server and clients)

const FALL := 300        ## S->C [from cell, to cell, block id, seconds]: a loose block starts to fall
const FIRE := 301        ## S->C [on cells, off cells] as x, y, z, kind 32 bit ints
const BURN := 302        ## S->C [peer, on]: a player starts or stops burning
const SHARDS := 303      ## S->C [cells]: brittle blocks broke, packed as x, y, z, block id 32 bit ints (at most SHARD_BATCH per message)
const WATER_FX := 304    ## S->C [cell, kind]: WFX_* effect at a cell
const FREEZE := 305      ## S->C [on, who]: the simulation was frozen or resumed
const LOAD := 306        ## S->C [fire, water moves, falls, awake props, props, water cells, tick microseconds]
const TOOL_REQ := 307    ## C->S [tool, action, origin, direction]: bucket and fire starter use

const WFX_POUR := 0
const WFX_SCOOP := 1
const WFX_STEAM := 2
const WFX_SPARK := 3
const WFX_SPLASH := 4
const WFX_DENY := 5       ## the tool did nothing: a short error sound for the user

const TICK := 0.1                   ## simulation step in seconds (10 Hz)
const BUDGET_US := 1500             ## microseconds of work per tick: loose blocks may use 60%, water up to 80%, fire the rest
const FIRE_CAP := 192               ## burning cells in the whole world
const WATER_CAP := 48               ## water cells moved or drained per tick
const FALL_CAP := 64                ## falls started per tick
const EFFECT_RATE := VoxelWorld.EDIT_RATE   ## cells per second one instigator may change
const EFFECT_BURST := 36.0
const WARN_AT := 0.8                ## share of a cap at which admins are warned
const TOOL_REACH := 8.0
const SHARD_BATCH := 512            ## broken blocks per SHARDS message

var world: World
var throttle := 1.0               ## server: share of the step budget the rules may use (the tick watchdog lowers it)
var frozen := false               ## server: the simulation is paused (props are slept by whoever freezes)
var now := 0.0                    ## server: simulation clock in seconds, advances by TICK per step
var rng := RandomNumberGenerator.new()
var loose: SimLoose
var fire: SimFire
var water: SimWater
var tools: SimTools
var ice: SimIce
var in_step := false                ## server: a rule of the simulation is writing blocks (the edit log tells them from hands)
var electric: SimElectric         ## conduction, supply and demand, shocks (sim/sim_electric.gd, messages 480-489)
var view: SimView
var tick_us := 0                  ## server: duration of the last step in microseconds
var tick_peak_us := 0             ## server: longest step in the last second (the load display)
var tick_max_us := 0              ## server: longest step ever; tests reset it
var steps := 0
var load_now := {}                ## last load figures of the server, on clients as received

var _acc := 0.0
var _tokens := {}                 ## instigator -> [tokens, time]
var _ghosts := {}                 ## peer -> PlayerInfo of a player who left while their effects were still running
var _deadline := 0
var _levels := {}                 ## element -> host rule level, cached until Config.rule_changed
var _shards := PackedInt32Array()  ## brittle blocks broken since the last flush, as x, y, z, id (32 bit: large worlds, any block id)
var _blast := []                  ## cells of flammable blocks a blast just hit
var _frozen_props := {}           ## pid -> true for props /freeze made static
var _load_t := 0.0
var _warned := {}                 ## cap name -> time of the last warning
var _peak := {"fire": 0, "water": 0, "falls": 0}
var _by_name := ""

## Called once per World after every manager exists. Registers handlers; on the server connects the block events.
func setup(w: World) -> void:
	world = w
	loose = SimLoose.new(self); fire = SimFire.new(self); water = SimWater.new(self); tools = SimTools.new(self); ice = SimIce.new(self); electric = SimElectric.new(self)
	rng.seed = 0x51ed
	Net.on_server(TOOL_REQ, tools.sv_request, [Proto.S, Proto.S, Proto.V3, Proto.V3], 8.0)
	Net.on_client(FALL, _cl_fall)
	Net.on_client(FIRE, _cl_fire)
	Net.on_client(BURN, _cl_burn)
	Net.on_client(SHARDS, _cl_shards)
	Net.on_client(WATER_FX, _cl_water_fx)
	Net.on_client(FREEZE, _cl_freeze)
	Net.on_client(LOAD, _cl_load)
	electric.setup()
	if Net.is_server():
		w.voxels.block_changed.connect(_on_block)
		w.voxels.region_unloading.connect(_on_region_unloading)
		w.props.prop_added.connect(_on_prop_added)
		Config.rule_changed.connect(_on_rule)
	if not Net.is_dedicated():
		view = SimView.new(); view.name = "View"; view.sim = self
		add_child(view)
		tools.install_client()

func _exit_tree() -> void:
	if world != null and world.voxels != null and world.voxels.block_changed.is_connected(_on_block):
		world.voxels.block_changed.disconnect(_on_block)

# --- contract -----------------------------------------------------------------------------------

## Server: a bullet (`kind` "shot"), a blast ("blast") or a prop crash ("impact", dmg = speed lost in m/s) hit the block
## `cell` for `dmg` damage, instigated by peer `by` (0 = the map). Brittle blocks (glass, ice) break from shots of 10 and
## more damage and from impacts above their break speed; blasts only add shards there (combat clears the cells itself)
## and may light what burns next to the crater. Cheap: it is called per cell of an explosion.
func hit_block(cell: Vector3i, dmg: float, by: int, kind := "shot") -> void:
	if not Net.is_server() or world == null or frozen: return
	var id := world.voxels.get_block(cell)
	if id == 0 or BlockTable.protected_[id] == 1: return
	var m: int = BlockTable.mat[id]
	var brittle: int = Materials.brittle[m]
	match kind:
		"shot":
			if brittle >= 2 and dmg >= 10.0: _shatter(cell, id, by, true)
		"impact":
			if brittle >= 2 and dmg >= Materials.break_dv(brittle): _shatter(cell, id, by, true)
		"blast":
			if brittle >= 2 and can_break(by, cell): _shatter(cell, id, by, false)
			elif Materials.flam[m] > 0 and dmg > 4.0 and _blast.size() < 96: _blast.append([cell, by])

## Server: wake the simulation around `cell` as if the block there just changed (a fire started, a source placed).
## `by` is the instigator.
func wake(cell: Vector3i, by := 0) -> void:
	if not Net.is_server() or world == null: return
	var id := world.voxels.get_block(cell)
	_on_block(cell, id, id, by)

## Server: set the flammable block at `cell` on fire for `by`. False when refused (not flammable, wet, rule off, no
## rights, over a cap).
func ignite(cell: Vector3i, by := 0) -> bool:
	return Net.is_server() and world != null and fire.ignite(cell, by, cell)

## Server: pour a water source into the empty cell `cell` for `by`.
func pour(cell: Vector3i, by := 0) -> bool:
	return Net.is_server() and world != null and water.place_source(cell, by)

## True while the block at `cell` burns (server, and clients that received the flames).
func is_burning(cell: Vector3i) -> bool:
	if Net.is_server(): return fire.cells.has(cell)
	return view != null and view.fire.has(cell)

## The host rule level of an element ("fire", "water", "loose", "electric"): "off", "contained" or "on".
func level(element: String) -> String:
	var l: String = _levels.get(element, "")
	if l == "":
		l = str(Config.rule(element)); _levels[element] = l
	return l

## Server: may an effect started by peer `by` act on `cell`? False when the element rule is off, the cell is farther
## than Rules.CONTAIN_RADIUS from `origin` under "contained", or the instigator may not edit that block in this mode
## (GameMode.can_edit_block). by == 0 (the map) may always act unless the rule is off. The per-instigator rate budget
## (VoxelWorld.EDIT_RATE cells per second) is kept by the simulation itself (`spend`).
func may_act(element: String, by: int, cell: Vector3i, origin: Vector3i) -> bool:
	var lv := level(element)
	if lv == "off": return false
	if lv == "contained" and Vector3(cell).distance_to(Vector3(origin)) > Rules.CONTAIN_RADIUS: return false
	if by == 0: return true
	var p := player_of(by)
	return p != null and world.mode.can_edit_block(p, cell, 0)

## Server: bring the world to a state that can be saved: falling blocks land, draining water is gone. Services.save_world
## calls it first.
func settle() -> void:
	if not Net.is_server() or world == null: return
	world.debris.settle()
	loose.settle()
	water.settle()

## Server: pause or resume the whole simulation (/freeze). Pending falls and flows keep their state. Props are slept
## (made static) while frozen and released again afterwards.
func set_frozen(on: bool, who := "") -> void:
	if frozen == on: return
	frozen = on
	_by_name = who
	if Net.is_server() and world != null:
		_freeze_props(on)
		Net.broadcast(FREEZE, [on, who], Proto.CH_CTRL)
	frozen_changed.emit(on)

## Server: state a late joiner needs (burning cells, burning players, the freeze). Called after the chunks and props
## were sent; the peer's world exists. Water and sand are in the chunks already.
func sync_to(peer: int) -> void:
	if not Net.is_server() or world == null: return
	fire.sync_to(peer)
	electric.sync_to(peer)
	if frozen: Net.send(peer, FREEZE, [true, _by_name], Proto.CH_CTRL)
	Net.send(peer, LOAD, _load_row(), Proto.CH_CTRL)

## Server: a player left; drop what belongs to them (burning, tool cooldown). Effects they started go on under the
## rights they had (team, mode rules) until the simulation is idle again, so a Fort Wars fire stays on its side.
func player_left(peer: int) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p != null and not is_idle(): _ghosts[peer] = p
	else: _tokens.erase(peer)
	fire.player_gone(peer)
	electric.player_left(peer)
	tools.player_left(peer)

# --- rights and budgets -----------------------------------------------------------------------------

## Server: the instigator as the simulation sees it: 0 (the map) unless a player in the game or one who left while their
## effects still run.
func instigator(by: int) -> int:
	return by if by != 0 and (Game.players.has(by) or _ghosts.has(by)) else 0

## True while the simulation keeps the rights of a player who left (their effects still run).
func keeps(peer: int) -> bool: return _ghosts.has(peer)

## The player `by` for rights checks, also after they left.
func player_of(by: int) -> PlayerInfo:
	var p: PlayerInfo = Game.players.get(by)
	return p if p != null else _ghosts.get(by)

## Server: `may_act` for an effect whose starter may have left the game.
func may(element: String, by: int, cell: Vector3i, origin: Vector3i) -> bool:
	return may_act(element, instigator(by), cell, origin)

## Server: may `by` remove the block at `cell` by hand?
func can_break(by: int, cell: Vector3i) -> bool:
	by = instigator(by)
	if by == 0: return true
	var p := player_of(by)
	return p != null and world.mode.can_edit_block(p, cell, 0)

## Server: take `n` cells from the instigator's budget of EFFECT_RATE per second. The map has none.
func spend(by: int, n := 1.0) -> bool:
	by = instigator(by)
	if by == 0: return true
	var t: Array = _tokens.get(by, [EFFECT_BURST, now])
	t[0] = minf(EFFECT_BURST, t[0] + (now - t[1]) * EFFECT_RATE); t[1] = now
	_tokens[by] = t
	if t[0] < n: return false
	t[0] -= n
	return true

## True once this tick used up its microseconds.
func over_budget() -> bool: return Time.get_ticks_usec() > _deadline

# --- stepping --------------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	flush_shards()
	if not Net.is_server() or world == null or frozen: return
	_acc += dt
	var n := 0
	while _acc >= TICK and n < 3:
		_acc -= TICK; n += 1
		step()
	if _acc >= TICK: _acc = 0.0

## Server: run one 0.1 s step of every rule. Tests call this (or `advance`) to run the simulation faster than real time.
func step() -> void:
	var t0 := Time.get_ticks_usec()
	now += TICK; steps += 1
	in_step = true
	var budget := maxi(150, int(BUDGET_US * throttle))   # the tick watchdog lowers it for a while; work is deferred, never dropped
	_deadline = t0 + budget * 6 / 10
	loose.tick()
	_deadline = t0 + budget * 8 / 10
	if steps % 2 == 0: water.tick()
	_deadline = t0 + budget
	fire.tick()
	ice.tick()
	in_step = false
	_after_blast()
	_deadline = t0 + budget
	tick_us = Time.get_ticks_usec() - t0
	tick_peak_us = maxi(tick_peak_us, tick_us)
	tick_max_us = maxi(tick_max_us, tick_us)
	electric.tick()   # its own clock and cost (SimElectric.solve_us), outside the 1.5 ms budget of the block rules
	_peak.fire = maxi(_peak.fire, fire.cells.size())
	_peak.water = maxi(_peak.water, water.moves)
	_peak.falls = maxi(_peak.falls, loose.started)
	_load_t += TICK
	if _load_t >= 1.0:
		_load_t = 0.0
		if not _ghosts.is_empty() and is_idle():
			for g: int in _ghosts: _tokens.erase(g)
			_ghosts.clear()
		_publish_load()

## Server: run `seconds` of simulation at once (tests, fast forward).
func advance(seconds: float) -> void:
	for i in roundi(seconds / TICK): step()

## Server: nothing is waiting: no falls, no fire, no flowing or draining water.
func is_idle() -> bool:
	return loose.is_idle() and fire.cells.is_empty() and water.is_idle()

func _on_block(cell: Vector3i, old: int, id: int, by: int) -> void:
	loose.on_changed(cell, old, id, by)
	water.on_changed(cell, old, id, by)
	fire.on_changed(cell, old, id, by)
	electric.on_block(old, id)

## Server, streamed worlds: a column is about to leave memory. Nothing burns, flows or falls in a column that is not
## loaded: blocks in the air land first, fire there goes out, water keeps its blocks but forgets its source (it stays
## where it is, like water in a loaded save, and wakes up again when a block next to it changes).
func _on_region_unloading(key: int, _data: Dictionary) -> void:
	loose.region_gone(key)
	fire.region_gone(key)
	water.region_gone(key)

func _on_rule(key: String) -> void:
	_levels.erase(key)
	if key == "fire" and level("fire") == "off": fire.extinguish_all()
	if key == "electric": electric.on_rule()

func _on_prop_added(p: Prop) -> void:
	if frozen and not p.freeze:
		p.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC; p.freeze = true
		_frozen_props[p.pid] = true

func _freeze_props(on: bool) -> void:
	if on:
		for p: Prop in world.props.props.values():
			if is_instance_valid(p) and not p.freeze and not p.user_frozen:
				p.linear_velocity = Vector3.ZERO; p.angular_velocity = Vector3.ZERO
				p.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC; p.freeze = true
				_frozen_props[p.pid] = true
	else:
		for pid: int in _frozen_props:
			var p: Prop = world.props.props.get(pid)
			if p != null and is_instance_valid(p) and not p.user_frozen:
				p.freeze = false; p.sleeping = false
		_frozen_props.clear()

## Breaks the brittle block at `cell` if `by` may, with shards for everyone.
func _shatter(cell: Vector3i, id: int, by: int, write: bool) -> void:
	if not can_break(by, cell): return
	if write:
		if not spend(by): return
		if not world.voxels.set_block(cell, 0, by): return
	_shards.append(cell.x); _shards.append(cell.y); _shards.append(cell.z); _shards.append(id)

## Server: send the blocks that broke since the last call, one message per SHARD_BATCH blocks (every physics frame).
func flush_shards() -> void:
	if _shards.is_empty(): return
	var all := _shards
	_shards = PackedInt32Array()
	for i in range(0, all.size(), SHARD_BATCH * 4):
		Net.broadcast(SHARDS, [all.slice(i, i + SHARD_BATCH * 4)], Proto.CH_CTRL)

## After a blast: some of the flammable blocks it hit set their surviving neighbours alight (30%).
func _after_blast() -> void:
	if _blast.is_empty(): return
	var list := _blast
	_blast = []
	for e: Array in list:
		if rng.randf() > 0.3: continue
		var c: Vector3i = e[0]
		var dirs := SimFire.DIRS.duplicate()
		dirs.shuffle()
		for d: Vector3i in dirs:
			if fire.ignite(c + d, e[1], c): break

# --- load display -------------------------------------------------------------------------------------

func _load_row() -> Array:
	return [fire.cells.size(), _peak.water, _peak.falls, world.props.awake_count(), world.props.props.size(), water.cell_count(), tick_peak_us]

func _publish_load() -> void:
	var row := _load_row()
	var changed: bool = row != load_now.get("row", [])
	load_now = {"row": row, "fire": row[0], "moves": row[1], "falls": row[2], "awake": row[3], "props": row[4], "water": row[5], "us": row[6]}
	if changed or int(row[0]) > 0: Net.broadcast(LOAD, row, Proto.CH_CTRL)
	_warn_admins(row)
	_peak.fire = fire.cells.size(); _peak.water = 0; _peak.falls = 0
	tick_peak_us = 0

func _warn_admins(row: Array) -> void:
	var checks := {"fire": [row[0], FIRE_CAP, "burning cells"], "water": [row[1], WATER_CAP, "water moves per step"], "falls": [row[2], FALL_CAP, "falling blocks per step"]}
	for k: String in checks:
		var c: Array = checks[k]
		if float(c[0]) < float(c[1]) * WARN_AT or Time.get_ticks_msec() / 1000.0 - float(_warned.get(k, -99.0)) < 30.0: continue
		_warned[k] = Time.get_ticks_msec() / 1000.0
		for p: PlayerInfo in Game.players.values():
			if p.admin: Net.send(p.id, Services.CHAT_MSG, ["", "Server load: %d of %d %s." % [c[0], c[1], c[2]], Services.ERROR])

## Text for the F3 overlay: what the simulation does against its caps.
func load_text() -> String:
	if load_now.is_empty(): return "simulation idle"
	return "sim: fire %d/%d  water %d/%d (%d cells)  falls %d/%d\nawake props %d/%d  step %.2f ms%s%s" % [
		load_now.fire, FIRE_CAP, load_now.moves, WATER_CAP, load_now.water, load_now.falls, FALL_CAP, load_now.awake, load_now.props,
		float(load_now.us) / 1000.0, "  FROZEN" if frozen else "", ("\n" + electric.load_text()) if not electric.live.is_empty() else ""]

# --- client ----------------------------------------------------------------------------------------------
# Messages are queued and drawn from SimView._process, so the cost of effects never lands inside a simulation step.

func _cl_fall(d: Array) -> void:
	if view != null: view.queue.append(["fall", d])

func _cl_fire(d: Array) -> void:
	if view != null: view.queue.append(["fire", d])

func _cl_burn(d: Array) -> void:
	if view != null: view.queue.append(["burn", d])

func _cl_shards(d: Array) -> void:
	if view != null: view.queue.append(["shards", d])

func _cl_water_fx(d: Array) -> void:
	if view != null: view.queue.append(["water", d])

func _cl_freeze(d: Array) -> void:
	if Net.is_server():
		return
	frozen = d[0]; _by_name = d[1]
	frozen_changed.emit(frozen)

func _cl_load(d: Array) -> void:
	if Net.is_server(): return
	load_now = {"row": d, "fire": d[0], "moves": d[1], "falls": d[2], "awake": d[3], "props": d[4], "water": d[5], "us": d[6]}
