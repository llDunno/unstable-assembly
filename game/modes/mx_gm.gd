class_name MxGm
extends RefCounted
## The Game Master seat (docs/VISION.md moonshot 2). The host (or an admin) hands the seat to one player with /gm <name>. That
## player stops playing: they fly, cannot hurt or be hurt, never count for scores, teams or wins, and direct the round from
## a bar of 14 actions. Fair play: every action is announced to everybody with the Game Master's name, dangerous ones show a
## warning ring first, every action has a cooldown, there is a short gap between any two, and the seat is shown to all players
## as a badge with the last action and the number used. Actions that need a place use where the Game Master is looking.
const ACTIONS: Array[Dictionary] = [
	{"id": "drones", "name": "Drones", "cd": 20.0, "hint": "Three drones hunt the players"},
	{"id": "zombies", "name": "Zombies", "cd": 25.0, "hint": "Four zombies shamble in"},
	{"id": "explosion", "name": "Explosion", "cd": 6.0, "hint": "A blast where you look, after a warning"},
	{"id": "meteors", "name": "Meteors", "cd": 25.0, "hint": "Five blasts around where you look"},
	{"id": "moon", "name": "Moon gravity", "cd": 30.0, "hint": "Low gravity for 10 seconds"},
	{"id": "ice", "name": "Ice floor", "cd": 30.0, "hint": "Everything is slippery for 12 seconds"},
	{"id": "fog", "name": "Fog bank", "cd": 30.0, "hint": "Thick fog for 12 seconds"},
	{"id": "swap", "name": "Swap places", "cd": 20.0, "hint": "Two players trade places"},
	{"id": "supply", "name": "Supply drop", "cd": 30.0, "hint": "A crate with medkit and ammo lands where you look"},
	{"id": "announce", "name": "Announcement", "cd": 5.0, "hint": "Say something to the whole server"},
	{"id": "slow", "name": "Slow motion", "cd": 40.0, "hint": "Everything slows down for 5 seconds"},
	{"id": "spotlight", "name": "Spotlight", "cd": 15.0, "hint": "A beam on the player you look at"},
	{"id": "burst", "name": "Adrenaline", "cd": 40.0, "hint": "Everybody runs faster for 8 seconds"},
	{"id": "barrels", "name": "Barrel drop", "cd": 25.0, "hint": "Four explosive barrels fall where you look"},
]
const GAP := 1.2
const SLOW_SCALE := 0.45
const SLOW_SECONDS := 5.0
const MAX_NPCS := 12
## The seat outlives the world: the same player stays Game Master from round to round until the host takes it away.
static var peer := 0

var mx: MxRules
var used := 0
var last := ""
var _ready_at := {}         ## action id -> msec when it can be used again
var _gap_until := 0
var _npcs: Array = []       ## [npc, msec when it leaves]

func _init(r: MxRules) -> void: mx = r

static func supported(mode_id: String) -> bool: return mode_id not in ["slipstream", "millrace"]
static func action(id: String) -> Dictionary:
	for a: Dictionary in ACTIONS: if a.id == id: return a
	return {}

func begin() -> void:
	if peer != 0 and (not Game.players.has(peer) or not supported(mx.mode.id)): peer = 0

func is_gm(p: PlayerInfo) -> bool: return p != null and peer != 0 and p.id == peer
func current() -> PlayerInfo: return Game.players.get(peer) if peer != 0 else null

## Server: give the seat to `p`, or take it away with null. Returns "" or what is wrong.
func assign(p: PlayerInfo) -> String:
	if p != null and not supported(mx.mode.id): return "There is no Game Master in this mode."
	var old := current()
	peer = p.id if p != null else 0
	used = 0; last = ""; _ready_at.clear()
	if old != null and old != p: _retire(old)
	if p != null:
		p.team = 0
		make_director(p)
		Game.announce("%s is the Game Master" % p.name, Color(0.7, 0.55, 1.0), 3.0)
		Game.services.system_message("%s is the Game Master. Everything they do is announced." % p.name)
	elif old != null:
		Game.announce("The Game Master seat is empty", Color(0.8, 0.8, 0.8), 2.5)
	mx.push()
	return ""

## The Game Master flies, holds nothing and cannot be hurt.
func make_director(p: PlayerInfo) -> void:
	if not p.alive: return
	p.noclip = true
	Net.send(p.id, PMsg.NOCLIP, [true])
	Game.set_loadout(p, [])
	Game.push_info(p)

func _retire(p: PlayerInfo) -> void:
	mx.mode.joined(p)   # the seat took the team away: team modes hand out a team again
	if not p.alive: return
	mx.world.players.spawn(p)

func player_left(p: PlayerInfo) -> void:
	if is_gm(p): peer = 0; used = 0; last = ""; mx.push()

func cooldown_left(id: String) -> float:
	return maxf(0.0, (int(_ready_at.get(id, 0)) - Time.get_ticks_msec()) / 1000.0)

func state() -> Dictionary:
	var p := current()
	if p == null: return {}
	var cd := {}
	for a: Dictionary in ACTIONS: if cooldown_left(a.id) > 0.0: cd[a.id] = snappedf(cooldown_left(a.id), 0.1)
	return {"peer": p.id, "name": p.name, "used": used, "last": last, "cd": cd}

# --- using an action ------------------------------------------------------------------------------------------
func _refuse(p: PlayerInfo, why: String) -> void:
	Game.announce(why, Color(1.0, 0.5, 0.45), 1.5, p.id)
	mx.mode._sfx("error", p.id)

## Server: the Game Master pressed an action. Returns true when it ran.
func act(from: int, id: String, text := "") -> bool:
	var p := current()
	if p == null or p.id != from or not Net.is_server(): return false
	var def := action(id)
	var m := mx.mode
	if def.is_empty(): return false
	if m.has_rounds() and m.phase not in [GameMode.Phase.BUILD, GameMode.Phase.PLAY]: _refuse(p, "Not during %s" % GameMode.PHASE_NAMES[m.phase].to_lower()); return false
	if not p.alive: _refuse(p, "You are not in the world yet"); return false
	var now := Time.get_ticks_msec()
	if now < _gap_until: return false
	if cooldown_left(id) > 0.0: _refuse(p, "%s ready in %d s" % [def.name, ceili(cooldown_left(id))]); return false
	var aim := _aim(p)
	var done := _run(id, p, aim, text)
	if done == "": _refuse(p, "Nothing to do for %s" % def.name); return false
	_ready_at[id] = now + int(m.sc(float(def.cd)) * 1000.0)
	_gap_until = now + int(GAP * 1000.0)
	used += 1
	last = "%s: %s" % [def.name, done] if done != "ok" else str(def.name)
	MxMsg.fx("gm", "%s used %s" % [p.name, last])
	mx.push()
	return true

func _aim(p: PlayerInfo) -> Dictionary:
	var pm := mx.world.players
	var eye := pm.eye(p); var dir := pm.look(p)
	var hit := mx.world.aim(eye, dir, 120.0, Layers.WORLD | Layers.PROPS, [pm.body_rid(p.id)])
	return {"pos": hit.pos if not hit.is_empty() else eye + dir * 30.0, "eye": eye, "dir": dir}

## The living player nearest to the line of sight (within 6 m of it).
func _looked_at(aim: Dictionary) -> PlayerInfo:
	var best: PlayerInfo = null
	var best_d := 6.0
	for o: PlayerInfo in mx.mode.living():
		var v: Vector3 = o.position + Vector3.UP - aim.eye
		var t: float = v.dot(aim.dir)
		if t < 0.0: continue
		var d: float = (v - (aim.dir as Vector3) * t).length()
		if d < best_d: best_d = d; best = o
	return best

func _run(id: String, p: PlayerInfo, aim: Dictionary, text: String) -> String:
	var m := mx.mode
	var pos: Vector3 = aim.pos
	match id:
		"drones":
			if m.drones == null or m.drones.count() > 5: return ""
			for i in 3: m.drones.spawn(pos + Vector3(randf_range(-3, 3), 4.0 + i, randf_range(-3, 3)))
			return "ok"
		"zombies":
			var made := 0
			for i in 4:
				if mx.world.npcs.count() >= MAX_NPCS: break
				var a := randf() * TAU
				var n := mx.world.npcs.spawn(["walker", "runner"][i % 2], pos + Vector3(cos(a), 0.2, sin(a)) * randf_range(2.0, 5.0), {"target": "players"})
				if n != null: _npcs.append([n, Time.get_ticks_msec() + 45000]); made += 1
			return "ok" if made > 0 else ""
		"explosion":
			_blast(pos, 6.5, 1.2)
			return "ok"
		"meteors":
			for i in 5:
				var a := randf() * TAU
				_blast(pos + Vector3(cos(a), 0, sin(a)) * randf_range(0.0, 8.0), 5.0, 1.0 + i * 0.7)
			return "ok"
		"moon": mx.add_timed("low_gravity", 10.0); return "ok"
		"ice": mx.add_timed("slippery", 12.0); return "ok"
		"fog": mx.add_timed("fog", 12.0); return "ok"
		"burst": mx.add_timed("double_speed", 8.0); return "ok"
		"swap":
			var named := _looked_at(aim)
			return "ok" if mx.swap_places(named) else ""
		"supply": return _supply(pos)
		"announce":
			var t := _clean(text)
			if t == "": return ""
			Game.announce(t, Color(1.0, 0.85, 0.4), 4.0)
			return "\"%s\"" % t
		"slow":
			slow_motion(SLOW_SCALE, SLOW_SECONDS)
			return "ok"
		"spotlight":
			var who := _looked_at(aim)
			if who == null:
				var live: Array = m.living()
				if live.is_empty(): return ""
				who = live.pick_random()
			MxMsg.fx("spot", str(who.id), 10.0)
			return who.name
		"barrels": mx.rain(4, pos); return "ok"
	return ""

func _clean(t: String) -> String:
	var out := ""
	for c in t: if c.unicode_at(0) >= 32 and c not in "[]<>": out += c
	return out.strip_edges().substr(0, 60)

## A warning ring for everybody, then the blast. Nobody is hit without a second of warning.
func _blast(pos: Vector3, radius: float, delay: float) -> void:
	MxMsg.fx("warn", "", 0.0, pos, radius, delay)
	var tree := mx.mode.get_tree()
	if tree == null: return
	tree.create_timer(delay).timeout.connect(func():
		if is_instance_valid(mx.mode) and mx.mode.is_inside_tree() and mx.world.combat != null:
			mx.world.combat.explode(pos, radius, 55.0, 0))

func _supply(pos: Vector3) -> String:
	var w := mx.world
	var drop := pos + Vector3.UP * 0.6
	MxMsg.fx("warn", "good", 0.0, pos, 2.2, 2.4)
	w.props.spawn("kitchen_crate", Transform3D(Basis(Vector3.UP, randf() * TAU), pos + Vector3.UP * 10.0), 0, false)
	var tree := mx.mode.get_tree()
	if tree == null: return ""
	tree.create_timer(2.4).timeout.connect(func():
		if not is_instance_valid(mx.mode) or not mx.mode.is_inside_tree(): return
		w.items.drop("heal:medkit", 1, drop)
		w.items.drop("ammo:light", 2, drop)
		w.items.drop("heal:bandage", 2, drop))
	return "ok"

## Slow motion for everybody, timed in real seconds. The clients hear about it through MxMsg.FX.
func slow_motion(scale: float, seconds: float) -> void:
	MxMsg.fx("slow", "", seconds, Vector3.ZERO, scale)
	if Net.is_dedicated(): MxClient.slow_motion(mx.mode, scale, seconds)

func tick(_dt: float) -> void:
	if _npcs.is_empty(): return
	var now := Time.get_ticks_msec()
	for e: Array in _npcs.duplicate():
		if now >= int(e[1]) or not is_instance_valid(e[0]):
			if is_instance_valid(e[0]): mx.world.npcs._remove(e[0], false)
			_npcs.erase(e)
