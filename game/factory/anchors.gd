class_name AnchorManager
extends RefCounted
## The Anchor, a chunk loader block (docs/FACTORY.md addendum): keeps its 64 x 64 area (full height) working while nobody is near and while the
## server is empty. A machine is "watched" when a player is within FactoryManager.watch_radius; unwatched machines stand still unless an
## active Anchor covers them, then AnchorFlow runs them as a rate calculation (and crops grow on the same clock). An Anchor burns fuel (1 coal
## in 4 minutes) or runs on power; without either its area sleeps, nothing is lost. Limits per player and per server, an 8 hour limit on an
## empty server, a shared time budget, a return summary line, the /anchors command. Server side; clients only draw the outline (AnchorView).
## server.cfg: anchor_per_player (2), anchor_max (8, 0 = off), anchor_size (64), anchor_empty_hours (8), anchor_budget_us (2000), anchor_catch_up (true).
const STATE_NAMES := ["dry", "running", "slowed", "sleeping"]

class Rec extends RefCounted:
	var pid := 0
	var uid := ""             ## who placed it (stable identity; "peer:N" when the player has none)
	var peer := 0
	var owner_name := ""
	var cell := Vector3i.ZERO
	var born := 0.0           ## unix time
	var on := false           ## keeping its area awake right now
	var state := 0            ## index into STATE_NAMES
	var why := ""             ## why it is not on
	var paused := false       ## an admin paused it
	var owed := 0.0           ## seconds of flow still to calculate
	var flow_s := 0.0         ## seconds run unwatched since the owner last looked
	var empty_s := 0.0        ## seconds run with the server empty
	var made := {}
	var used := {}
	var stall_s := 0.0
	var load_us := 0.0        ## average microseconds per calculated second (the flow itself)
	var cost_us := 0.0        ## the same including finding its machines: what the budget is charged
	var slowed := false
	var last_line := ""
	func add_made(item: String, n: int) -> void: made[item] = int(made.get(item, 0)) + n
	func add_used(item: String, n: int) -> void: used[item] = int(used.get(item, 0)) + n

var fm: FactoryManager
var recs := {}                 ## pid -> Rec
var carry := {}                ## flow remainders (key -> float)
var reports := {}              ## uid -> summary line waiting for its owner
var pending_clear := {}        ## vein cell key -> true: spent in the flow while the column was not loaded
var online_override := -1      ## tests: the number of players online
var now_fn := Callable()       ## tests: unix time
var load_us_tick := 0.0
var load_us_avg := 0.0
var _acc := 0.0
var _cursor := 0
var _ore := {}                 ## pid -> Array of {cell, units, deep, item}
var _chip_at := {}

func setup(f: FactoryManager) -> void:
	fm = f
	fm.region_event.connect(_on_region)

# --- settings --------------------------------------------------------------------------------------------------------

func per_player() -> int: return int(Config.sv("anchor_per_player", 2))
func server_max() -> int: return int(Config.sv("anchor_max", 8))
func zone_size() -> int: return clampi(int(Config.sv("anchor_size", 64)), 16, 256)
func limit_s() -> float: return float(Config.sv("anchor_empty_hours", 8.0)) * 3600.0
func budget_us() -> int: return int(Config.sv("anchor_budget_us", 2000))
func unix() -> float: return float(now_fn.call()) if now_fn.is_valid() else Time.get_unix_time_from_system()

## Overnight Machines (docs/FACTORY.md, DESIGN.md "Logic blocks, ghost plans, impacts"): the host's permission for chips, block logic and the rules of the
## world to go on inside an Anchor area while the server is empty, at a low speed. Off by default (server.cfg `overnight`).
const NIGHT_DIV := 6          ## about one frame in this many (hashed, so no periodic rule can miss it) runs the unwatched rules: one sixth of normal speed

func overnight() -> bool: return bool(Config.sv("overnight", false))

## True for an unwatched cell inside the area of a working Anchor when the host allows Overnight, nobody is online and this is the one frame in NIGHT_DIV
## that runs. Everything that checks `FactoryManager.runs_here()` therefore runs near an Anchor at a low speed overnight and not at all otherwise.
func night_slot(cell: Vector3i) -> bool:   # hashed, not a plain modulo: the water and the sim step on every 12th frame and would never see it
	if recs.is_empty() or hash(Engine.get_physics_frames()) % NIGHT_DIV != 0 or not overnight() or online() != 0: return false
	return covering(cell) != null

## Block logic and chips: may the thing at `cell` take a step now? Watched: always. Inside an active Anchor area: at 2 Hz while players are online
## elsewhere, and overnight (nobody online) only when the host allowed it. Anywhere else: no.
func cell_may_run(cell: Vector3i, key: int) -> bool:
	if not fm.pause_unwatched or fm.watched(cell): return true
	if covering(cell) == null: return false
	if online() == 0 and not overnight(): return false
	var t := fm.clock
	if t - float(_chip_at.get(key, -9.0)) < 0.5: return false
	_chip_at[key] = t
	return true

func online() -> int:
	if online_override >= 0: return online_override
	var n := 0
	for p: PlayerInfo in Game.players.values(): if p.ready: n += 1
	return n

## The area of an Anchor in cells (x, z; full height).
func zone_of(cell: Vector3i) -> Rect2i:
	var s := zone_size()
	return Rect2i(cell.x - s / 2, cell.z - s / 2, s, s)

## The active Anchor whose area holds the cell, or null.
func covering(cell: Vector3i) -> Rec:
	for r: Rec in recs.values():
		if r.on and zone_of(r.cell).has_point(Vector2i(cell.x, cell.z)): return r
	return null

# --- placing and removing --------------------------------------------------------------------------------------------

func _key_of(peer: int) -> String:
	var p: PlayerInfo = Game.players.get(peer)
	return p.uid if p != null and p.uid != "" else "peer:%d" % peer

func count_of(uid: String) -> int:
	var n := 0
	for r: Rec in recs.values(): if r.uid == uid: n += 1
	return n

## A new machine of kind anchor (called for every machine; ignores the others). Refuses it (removes the prop) over the limits.
func on_machine(m: FMachine, p: Prop) -> void:
	if m.logic != "anchor": return
	var r := Rec.new()
	r.pid = m.pid; r.cell = m.cell; r.born = unix(); r.peer = p.owner_peer
	if p.owner_peer != 0:
		r.uid = _key_of(p.owner_peer)
		var pl: PlayerInfo = Game.players.get(p.owner_peer)
		r.owner_name = pl.name if pl != null else "player"
		var why := refusal_for(p.owner_peer)
		if why != "":
			fm.world.ping.refuse(p.owner_peer, why)
			fm.world.props.remove.call_deferred(m.pid)
			return
	recs[m.pid] = r

## Why this player may not place another Anchor right now ("" = they may).
func refusal_for(peer: int) -> String:
	if server_max() <= 0: return "Anchors are switched off on this server"
	if recs.size() >= server_max(): return "The server has all %d Anchors it allows" % server_max()
	if count_of(_key_of(peer)) >= per_player(): return "You can run %d Anchors" % per_player()
	return ""

func on_removed(pid: int) -> void:
	recs.erase(pid); _ore.erase(pid)

func player_left(_peer: int) -> void: pass

func save_rec(pid: int) -> Dictionary:
	var r: Rec = recs.get(pid)
	if r == null: return {}
	return {"uid": r.uid, "name": r.owner_name, "born": r.born, "empty_s": r.empty_s, "paused": r.paused, "made": r.made, "used": r.used, "flow_s": r.flow_s}

func load_rec(pid: int, d: Dictionary) -> void:
	var r: Rec = recs.get(pid)
	if r == null: return
	r.uid = str(d.get("uid", "")); r.owner_name = str(d.get("name", "")); r.born = float(d.get("born", r.born))
	r.empty_s = maxf(0.0, float(d.get("empty_s", 0.0))); r.paused = bool(d.get("paused", false)); r.flow_s = maxf(0.0, float(d.get("flow_s", 0.0)))
	for pair: Array in [["made", r.made], ["used", r.used]]:
		var src: Variant = d.get(pair[0], {})
		if src is Dictionary: for k: String in src: if FactoryItems.has(k): (pair[1] as Dictionary)[k] = maxi(0, int(src[k]))

func save_part() -> Dictionary:
	if recs.is_empty() and reports.is_empty() and pending_clear.is_empty(): return {}
	return {"unix": unix(), "reports": reports.duplicate(), "clear": pending_clear.keys()}

## Loading a world: the time away is calculated in bulk, up to the empty-server limit (the host can switch it off with anchor_catch_up).
func load_part(d: Dictionary) -> void:
	var rp: Variant = d.get("reports", {})
	if rp is Dictionary: for k: String in rp: reports[k] = str(rp[k])
	for k: Variant in d.get("clear", []): pending_clear[int(k)] = true
	var away := unix() - float(d.get("unix", unix()))
	if away < 5.0 or not bool(Config.sv("anchor_catch_up", true)): return
	catch_up(away)

## Runs `away` seconds for every Anchor as if the server had been empty (limited by the remaining hours).
func catch_up(away: float) -> void:
	for r: Rec in recs.values():
		_update(r, 0.0)
		if not r.on: continue
		var secs := minf(away, maxf(0.0, limit_s() - r.empty_s))
		if secs < 1.0: continue
		_bulk(r, secs)
		r.empty_s += secs
		_finish_stint(r)

func _bulk(r: Rec, secs: float) -> void:
	var m: FMachine = fm.machines.get(r.pid)
	if m == null: return
	var ms := _machines_of(r)
	var left := secs
	var step := 10.0
	while left > 0.001:
		var dt := minf(left, step)
		left -= dt
		if not _burn_self(r, m, dt):
			r.why = "ran out of fuel"; break
		if not ms.is_empty(): AnchorFlow.run(self, r, ms, dt, step)
		fm.farm.grow_zone(zone_of(r.cell), dt)
	r.flow_s += secs - left

# --- the tick ----------------------------------------------------------------------------------------------------------

func tick(dt: float) -> void:
	if recs.is_empty(): return
	_acc += dt
	var t0 := Time.get_ticks_usec()
	if _acc >= 1.0:
		var sec := _acc
		_acc = 0.0
		var on_n := online()
		for r: Rec in recs.values():
			_update(r, sec)
			if on_n > 0: r.empty_s = 0.0
			elif r.on: r.empty_s += sec
			if r.on: r.owed += sec
			else: r.owed = 0.0
			if r.flow_s > 0.0 and fm.watched(r.cell) and on_n > 0: _finish_stint(r)
			_publish(r)
		if not reports.is_empty(): _deliver_reports()
	_run_owed(t0)
	load_us_tick = float(Time.get_ticks_usec() - t0)
	load_us_avg = lerpf(load_us_avg, load_us_tick, 0.02)

## Recomputes whether the Anchor keeps its area awake and why not.
func _update(r: Rec, sec: float) -> void:
	var m: FMachine = fm.machines.get(r.pid)
	if m == null:
		r.on = false; return
	r.cell = m.cell
	var why := ""
	if server_max() <= 0: why = "switched off by the host"
	elif r.paused: why = "paused by an admin"
	elif not m.enabled: why = "switched off"
	elif m.power == 0.0 or (m.power < 0.0 and m.heat_left() <= 0.0): why = "out of fuel"
	elif online() == 0 and r.empty_s >= limit_s(): why = "reached the %s hour limit" % _hours_text(limit_s())
	r.on = why == ""
	if not r.on: r.why = why
	elif r.why != "": r.why = ""
	if r.on and sec > 0.0 and not fm.is_active(m.cell): _burn_self(r, m, sec)   # nobody sees it: the real tick does not run, the flow burns for it
	r.state = 1 if r.on else (3 if why.begins_with("paused") or why.begins_with("reached") or why.begins_with("switched") else 0)
	if r.on and r.slowed: r.state = 2

func _burn_self(r: Rec, m: FMachine, sec: float) -> bool:
	if m.power >= 0.0: return m.power > 0.0
	if m.heat_left() <= 0.0: return false
	var b := m.flow_burn(sec)
	for i: String in b["items"]: r.add_used(i, int(b["items"][i]))
	return true

func _machines_of(r: Rec) -> Array:
	var rect := zone_of(r.cell)
	var ms: Array = []
	for m: FMachine in fm.machines.values():
		if m.logic == "anchor" or m.logic == "board" or not rect.has_point(Vector2i(m.cell.x, m.cell.z)): continue
		if fm.is_active(m.cell): continue
		if _owner_of(m.cell) != r: continue
		ms.append(m)
	return AnchorFlow.order(fm, ms) if not ms.is_empty() else ms

## Of the active Anchors whose area holds the cell, the nearest takes the machine (the lowest pid on a tie): two overlapping areas share their work.
func _owner_of(cell: Vector3i) -> Rec:
	var best: Rec = null
	var bd := 1e30
	var rect_pt := Vector2i(cell.x, cell.z)
	for r: Rec in recs.values():
		if not r.on or not zone_of(r.cell).has_point(rect_pt): continue
		var d := float(Vector2(r.cell.x - cell.x, r.cell.z - cell.z).length_squared())
		if d < bd or (d == bd and r.pid < best.pid): bd = d; best = r
	return best

func _run_owed(t0: int) -> void:
	var list: Array = recs.values()
	var n := list.size()
	if n == 0: return
	var budget := budget_us()
	var any_slow := false
	var did := 0
	for i in n:
		var r: Rec = list[(i + _cursor) % n]
		if r.owed < 1.0: continue
		if did > 0 and Time.get_ticks_usec() - t0 + int(r.cost_us * 1.3) > budget:   # the first Anchor of a tick always gets its turn, so a tiny budget slows everybody and starves nobody
			_cursor = (_cursor + i) % n; any_slow = true; break
		did += 1
		var c0 := Time.get_ticks_usec()
		var ms := _machines_of(r)
		var rect := zone_of(r.cell)
		var secs := minf(floorf(r.owed), 10.0)
		r.owed -= secs
		if ms.is_empty() and not fm.farm.has_unwatched(rect): continue
		var s0 := Time.get_ticks_usec()
		var made := AnchorFlow.run(self, r, ms, secs)
		fm.farm.grow_zone(rect, secs)
		r.load_us = lerpf(r.load_us, float(Time.get_ticks_usec() - s0) / secs, 0.2)
		r.flow_s += secs
		r.stall_s = 0.0 if made > 0 else r.stall_s + secs
		r.cost_us = lerpf(r.cost_us, float(Time.get_ticks_usec() - c0) / secs, 0.3)
	for r: Rec in list: r.slowed = r.owed > 3.0
	if not any_slow: _cursor = 0

# --- reports -----------------------------------------------------------------------------------------------------------

func _hours_text(s: float) -> String:
	var h := s / 3600.0
	return "%d" % roundi(h) if absf(h - roundf(h)) < 0.05 else "%.1f" % h

static func _top(d: Dictionary, n: int) -> String:
	var keys: Array = d.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(d[a]) > int(d[b]))
	var parts: Array[String] = []
	for k: String in keys.slice(0, n): parts.append("%d %s" % [int(d[k]), FactoryItems.name_of(k).to_lower()])
	return ", ".join(parts) if not parts.is_empty() else "nothing"

## What an Anchor added to or took from its area: net of made and used, so a plate made from ore does not also list the ore.
static func net_of(r: Rec) -> Dictionary:
	var gain := {}
	var spent := {}
	for k: String in r.made: gain[k] = int(r.made[k]) - int(r.used.get(k, 0))
	for k: String in r.used: if not r.made.has(k): gain[k] = -int(r.used[k])
	for k: String in gain:
		var n := int(gain[k])
		if n < 0: spent[k] = -n
	for k: String in spent: gain.erase(k)
	for k: String in gain.keys(): if int(gain[k]) <= 0: gain.erase(k)
	return {"gain": gain, "spent": spent}

## The one summary line of what an Anchor did while nobody looked; "" when there is nothing to tell.
func summary(r: Rec) -> String:
	var net := net_of(r)
	if (net.gain as Dictionary).is_empty() and (net.spent as Dictionary).is_empty() and r.why == "" and r.stall_s < 30.0: return ""
	var hours := r.flow_s / 3600.0
	var run := "%.1f h" % hours if hours >= 0.1 else "%d min" % roundi(r.flow_s / 60.0)
	var stop := r.why if r.why != "" else ("storage full or nothing to make" if r.stall_s >= 30.0 else "still running")
	var out := "Anchor at %d, %d ran %s: %s" % [r.cell.x, r.cell.z, run, "added %s" % _top(net.gain, 3)]
	if not (net.spent as Dictionary).is_empty(): out += ", took %s" % _top(net.spent, 2)
	return out + ", %s." % stop

func _finish_stint(r: Rec) -> void:
	if r.flow_s >= 30.0:
		var line := summary(r)
		if line != "":
			r.last_line = line
			var peer := _peer_of(r.uid)
			if peer > 0: fm.world.ping.notify(peer, line)
			else: reports[r.uid] = line
	r.flow_s = 0.0; r.made = {}; r.used = {}; r.stall_s = 0.0

func _peer_of(uid: String) -> int:
	if uid == "": return 0
	for p: PlayerInfo in Game.players.values():
		if p.ready and (p.uid == uid or "peer:%d" % p.id == uid): return p.id
	return 0

## The line that waits for an owner is shown when they are in the game and alive (a join, a respawn, the host of a listen server).
func _deliver_reports() -> void:
	for uid: String in reports.keys():
		var peer := _peer_of(uid)
		var p: PlayerInfo = Game.players.get(peer) if peer > 0 else null
		if p != null and p.alive:
			fm.world.ping.notify(peer, str(reports[uid])); reports.erase(uid)

func _publish(r: Rec) -> void:
	var g: Gadget = fm.world.logic.gadgets.get(r.pid)
	if g == null: return
	fm.world.logic.set_out(g, "State", float(r.state))
	fm.world.logic.set_out(g, "Hours", snappedf(r.flow_s / 3600.0, 0.01))

## What the machine panel shows for an Anchor.
func info(pid: int) -> Dictionary:
	var r: Rec = recs.get(pid)
	if r == null: return {}
	var z := zone_of(r.cell)
	var lines: Array[String] = []
	lines.append("%s%s" % [STATE_NAMES[r.state].capitalize(), "" if r.on or r.why == "" else ": " + r.why])
	lines.append("Keeps x %d to %d, z %d to %d awake" % [z.position.x, z.end.x, z.position.y, z.end.y])
	lines.append("%d of %d Anchors yours, %d of %d on the server" % [count_of(r.uid), per_player(), recs.size(), server_max()])
	lines.append("Overnight: %s" % ("allowed, chips and rules run slowly while the server is empty" if overnight() else "off, only the machines run while the server is empty"))
	if r.flow_s > 0.0: lines.append("Ran %.1f h while nobody was near" % (r.flow_s / 3600.0))
	if r.last_line != "": lines.append(r.last_line)
	return {"lines": lines, "state": r.state}

# --- chips ---------------------------------------------------------------------------------------------------------------

## LogicManager asks before it runs a chip's on_tick: watched chips run as always, unwatched chips inside an Anchor area at 2 Hz, others never.
func chip_may_run(g: Gadget) -> bool:
	if not fm.pause_unwatched: return true
	var p := fm.world.props.get_prop(g.pid)
	if p == null: return true
	return cell_may_run(Vector3i(p.global_position.floor()), g.pid)

## True when the chip sits where nobody is: its `game` API calls do nothing there.
func unwatched_chip(g: Gadget) -> bool:
	if not fm.pause_unwatched: return false
	if g.scratch.get("loading", false): return false   # a saved chip's main part runs while the world loads, before any player is in it
	if g.scratch.get("cart_trust", false): return false   # a cartridge the host approved runs its own timer before the first player is ready (Hot Potato, King of the Hill); a player's own chip does not get this
	var p := fm.world.props.get_prop(g.pid)
	return p != null and not fm.watched(Vector3i(p.global_position.floor()))

# --- the ore under drills, for the flow -----------------------------------------------------------------------------------

## The cells a drill works in, top down: [{cell, units, deep, item}]. Read from the world while the column is loaded, else from the last look.
func ore_of(m: FMachine) -> Array:
	var maxd := int(m.def.depth)
	var list: Array = []
	var loaded := fm.world.voxels.is_loaded(m.cell + Vector3i(0, -1, 0))
	if loaded:
		for d in range(m.depth, maxd + 1):
			var c := m.cell + Vector3i(0, -d, 0)
			if not fm.world.voxels.is_loaded(c): break
			var id := fm.world.voxels.get_block(c)
			if id == 0 or BlockTable.fluid[id] == 1: continue
			var v := fm.vein_at(c)
			if v.is_empty(): break
			list.append({"cell": c, "units": int(v.units), "deep": bool(v.get("deep", false)), "item": str(v.item)})
		_ore[m.pid] = list
		return list
	return _ore.get(m.pid, [])

## Takes units from an entry of ore_of(): through the manager while the cell is loaded, as counts (cleared when its column loads) otherwise.
func take_ore(e: Dictionary, n: int) -> void:
	var c: Vector3i = e.cell
	if bool(e.deep): return
	if fm.world.voxels.is_loaded(c):
		fm.vein_take(c, n)
	else:
		var k := BeltSim.key_of(c)
		var left := int(fm.veins.get(k, int(e.units))) - n
		if left <= 0:
			fm.veins.erase(k); pending_clear[k] = true
		else: fm.veins[k] = left
	e["units"] = int(e.units) - n

func _on_region(key: int, loaded: bool) -> void:
	if not loaded or pending_clear.is_empty(): return
	for k: int in pending_clear.keys():
		var c := BeltSim.cell_of(k)
		if fm.world.voxels.region_key(c) == key and fm.world.voxels.is_loaded(c):
			fm.world.voxels.set_block(c, 0, 0); pending_clear.erase(k)

# --- chat -----------------------------------------------------------------------------------------------------------------

func _sorted() -> Array:
	var pids: Array = recs.keys()
	pids.sort()
	return pids

## "/anchors": everybody sees the list (owner, place, load, age); an admin or the host can `pause`, `resume` or `remove` one by its number.
func chat(p: PlayerInfo, arg: String) -> bool:
	var ping := fm.world.ping
	var words := arg.split(" ", false)
	var pids := _sorted()
	if words.is_empty():
		if pids.is_empty(): ping.notify(p.id, "No Anchors in this world"); return true
		for i in pids.size():
			var r: Rec = recs[pids[i]]
			var age := (unix() - r.born) / 3600.0
			ping.notify(p.id, "#%d %s  x %d z %d  %s  load %.2f ms/s  %s" % [i + 1, r.owner_name if r.owner_name != "" else "world", r.cell.x, r.cell.z,
				STATE_NAMES[r.state], r.load_us / 1000.0, "%.1f h old" % age if age >= 0.1 else "new"])
		return true
	if not (fm.world.logic.perm.is_admin(p) or p.id == 1):
		ping.notify(p.id, "Only the host or an admin can change Anchors"); return true
	var n := int(words[1]) - 1 if words.size() > 1 else -1
	if n < 0 or n >= pids.size():
		ping.notify(p.id, "/anchors [pause|resume|remove <number>]"); return true
	var r: Rec = recs[pids[n]]
	match words[0]:
		"pause": r.paused = true; ping.notify(p.id, "Anchor #%d paused" % (n + 1))
		"resume": r.paused = false; ping.notify(p.id, "Anchor #%d resumed" % (n + 1))
		"remove": fm.world.props.remove(r.pid); ping.notify(p.id, "Anchor #%d removed" % (n + 1))
		_: ping.notify(p.id, "/anchors [pause|resume|remove <number>]")
	return true

## One line for the F3 overlay of a listen host.
func load_text() -> String:
	if recs.is_empty(): return ""
	var run := 0
	for r: Rec in recs.values(): if r.on: run += 1
	return "anchors %d on of %d   %.2f ms of %.1f" % [run, recs.size(), load_us_avg / 1000.0, float(budget_us()) / 1000.0]
