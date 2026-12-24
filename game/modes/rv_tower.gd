class_name RvTower
extends RvBase
## TEAM V3, Sky Stack variant "One Shared Tower" (idea 107). Up to six players share one pad. In turn each gets a prop that hangs over
## the tower and ten seconds to place it with the physgun; then four seconds settle. A prop that ends up off the pad, or a tower that
## loses height, is a collapse: the player whose turn it was is out, the tower is cleared and the rest go on. The last one standing
## wins (with more than six players there are several towers, each with its own winner). No welding, no earthquake.
const MAX_PER_TOWER := 6
const TURN_SECONDS := 10.0
const SETTLE_SECONDS := 4.0
const INTRO_SECONDS := 3.0
const RESET_SECONDS := 2.5
const DROP_ABOVE := 2.4        ## the new prop hangs this far above the top of the tower
const FALL_MARGIN := 0.4       ## beyond the pad edge by this much and below the pad = on the ground
const DROP_LIMIT := 0.6        ## the tower lost this much height during a turn = it came down
const PROPS := ["city_box_a", "proto_barrel_a", "proto_pallet_small", "furniture_table_medium", "kitchen_crate", "dungeon_barrel_small",
	"proto_table_medium", "city_box_b", "furniture_couch", "furniture_armchair", "furniture_chair_a", "dungeon_box_large"]
var groups: Array[Dictionary] = []
var _push_t := 0.0
var _thaw_t := 0.0

func key() -> String: return "tower"
func rules() -> Array:
	return ["Everybody builds one tower on one pad, in turns. Your prop hangs over the tower: place it with the physgun in 10 seconds.",
		"A prop on the ground, or a tower that loses height, brings the tower down: the player whose turn it was is out.",
		"Last player standing wins. Up to six players share a tower. No welding."]
func chip() -> String: return ""

# --- groups ----------------------------------------------------------------------------------------------
func _group_of_peer(peer: int) -> int:
	for i in groups.size(): if peer in groups[i].order: return i
	return -1

func _sc(s: float) -> float: return mode.sc(s)
func _pad(g: Dictionary) -> Vector3: return (mode as SkyStack)._pads[int(g.pad) % (mode as SkyStack)._pads.size()]
func _center(g: Dictionary) -> Vector3: return _pad(g) + Vector3(SkyStack.PAD * 0.5, 0, SkyStack.PAD * 0.5)
func _player(peer: int) -> PlayerInfo: return Game.players.get(peer)
func _alive(g: Dictionary) -> Array: return (g.order as Array).filter(func(i: int): return not g.out.has(i) and Game.is_ready(i))

func play_started() -> void:
	groups.clear()
	var ms := mode.members()
	if ms.is_empty(): return
	ms.sort_custom(func(a: PlayerInfo, b: PlayerInfo): return a.id < b.id)
	var n := ceili(ms.size() / float(MAX_PER_TOWER))
	n = mini(n, (mode as SkyStack)._pads.size())
	for i in n: groups.append({"pad": i, "order": [], "out": {}, "score": {}, "turn": -1, "phase": "intro", "left": _sc(INTRO_SECONDS), "prop": 0, "props": [], "h0": 0.0, "done": false, "winners": []})
	for i in ms.size():
		var g: Dictionary = groups[i % n]
		(g.order as Array).append(ms[i].id); g.score[ms[i].id] = 0
	for g: Dictionary in groups:
		for i in (g.order as Array).size():
			var p := _player(g.order[i])
			p.meta["pad"] = g.pad; p.meta["tower_out"] = false; p.score = 0; Game.push_info(p)
			world.players.teleport(p, _spot(g, i))
			Game.set_loadout(p, mode.get_loadout(p))
	mode.objective = "Build the tower in turns. Do not bring it down"
	mode.push_state()
	Game.announce("One tower. Place your prop when it is your turn", BYTheme.AMBER, 3.0)

## Where a player stands: on the rim of the pad, one place each, looking at the tower.
func _spot(g: Dictionary, i: int) -> Transform3D:
	var a := TAU * float(i) / float(MAX_PER_TOWER) + PI * 0.5
	var c := _center(g)
	var at := c + Vector3(cos(a), 0.0, sin(a)) * 3.0 + Vector3(0, 0.1, 0)
	return Transform3D(Basis(Vector3.UP, atan2(-(c.x - at.x), -(c.z - at.z)) ), at)

func spawn_for(p: PlayerInfo) -> Transform3D:
	var gi := _group_of_peer(p.id)
	if gi < 0: gi = 0
	if groups.is_empty(): return (mode as SkyStack).pick_spawn_stock(p)
	var g: Dictionary = groups[gi]
	return _spot(g, maxi(0, (g.order as Array).find(p.id)))

# --- late join and leaving ----------------------------------------------------------------------------------
func joined(p: PlayerInfo) -> void:
	if mode.phase != GameMode.Phase.PLAY or groups.is_empty(): return
	for g: Dictionary in groups:
		if not g.done and (g.order as Array).size() < MAX_PER_TOWER and p.id not in g.order:
			(g.order as Array).append(p.id); g.score[p.id] = 0
			p.meta["pad"] = g.pad; p.meta["tower_out"] = false
			world.players.teleport(p, _spot(g, (g.order as Array).size() - 1))
			Game.set_loadout(p, mode.get_loadout(p))
			mode.announce_to(p, "You join the tower: wait for your turn", BYTheme.AMBER, 3.0)
			mode.push_state(); return
	p.meta["tower_out"] = true; p.meta["pad"] = int(groups[0].pad)
	world.players.teleport(p, _spot(groups[0], 5))
	mode.announce_to(p, "Every tower is full or finished: watch this round", BYTheme.AMBER, 3.0)

func left(p: PlayerInfo) -> void:
	var gi := _group_of_peer(p.id)
	if gi < 0: return
	var g: Dictionary = groups[gi]
	var was_turn: bool = g.turn >= 0 and g.turn < (g.order as Array).size() and g.order[g.turn] == p.id
	var idx: int = (g.order as Array).find(p.id)
	(g.order as Array).erase(p.id); g.out.erase(p.id)
	if idx >= 0 and idx < g.turn: g.turn -= 1
	if g.done: return
	if _alive(g).size() <= 1: _decide(g); return
	if was_turn and g.phase in ["place", "settle"]:
		g.turn -= 1
		_clear_props(g)
		g.phase = "reset"; g.left = _sc(RESET_SECONDS)
		mode.push_state()

# --- rules -------------------------------------------------------------------------------------------------------
func loadout(p: PlayerInfo) -> Array:
	return [] if bool(p.meta.get("tower_out", false)) else ["tool:physgun"]

func can_use_tool(p: PlayerInfo, tool: String, prop: Node) -> bool:
	if tool != "physgun" or mode.phase != GameMode.Phase.PLAY: return false
	var gi := _group_of_peer(p.id)
	if gi < 0: return false
	var g: Dictionary = groups[gi]
	if g.phase != "place" or g.turn < 0 or g.turn >= (g.order as Array).size() or g.order[g.turn] != p.id: return false
	return prop == null or (prop is Prop and (prop as Prop).pid == int(g.prop))

# --- tick -------------------------------------------------------------------------------------------------------
func tick(dt: float) -> void:
	if mode.phase != GameMode.Phase.PLAY or groups.is_empty(): return
	_thaw_t -= dt
	if _thaw_t <= 0.0:
		_thaw_t = 0.25
		var turn_props := {}
		for g: Dictionary in groups: if g.phase == "place": turn_props[int(g.prop)] = true
		for pr: Prop in world.props.props.values():
			if is_instance_valid(pr) and pr.owner_peer > 0 and pr.user_frozen and not turn_props.has(pr.pid): world.props.set_user_frozen(pr, false)
	for g: Dictionary in groups: if not g.done: _tick_group(g, dt)
	_push_t -= dt
	if _push_t <= 0.0: _push_t = 1.0; mode.push_state()

func _tick_group(g: Dictionary, dt: float) -> void:
	g.left = float(g.left) - dt
	match str(g.phase):
		"intro", "reset":
			if g.left <= 0.0: _next_turn(g)
		"place":
			if _collapsed(g, false): _eliminate(g); return
			if g.left <= 0.0:
				world.tools.release(int(g.order[g.turn]))
				var pr := world.props.get_prop(int(g.prop))
				if pr != null and pr.user_frozen: world.props.set_user_frozen(pr, false)
				g.phase = "settle"; g.left = _sc(SETTLE_SECONDS); mode.push_state()
		"settle":
			if _collapsed(g, g.left <= 0.0): _eliminate(g); return
			if g.left <= 0.0:
				var p := _player(int(g.order[g.turn]))
				g.score[p.id] = int(g.score[p.id]) + 1
				p.score = int(g.score[p.id]); Game.push_info(p)
				mode._sfx("pickup", p.id)
				_next_turn(g)

func _next_turn(g: Dictionary) -> void:
	var alive := _alive(g)
	if alive.size() <= 1: _decide(g); return
	var n: int = (g.order as Array).size()
	var t: int = int(g.turn)
	for k in n:
		t = (t + 1) % n
		if not g.out.has(g.order[t]) and Game.is_ready(g.order[t]): break
	g.turn = t
	var p := _player(g.order[t])
	g.phase = "place"; g.left = _sc(TURN_SECONDS); g.h0 = _height(g)
	var top := maxf(float(g.h0), 0.0)
	var pos := _center(g) + Vector3(randf_range(-0.2, 0.2), top + DROP_ABOVE + 0.5, randf_range(-0.2, 0.2))
	var pr := world.props.spawn(PROPS.pick_random(), Transform3D(Basis(Vector3.UP, randf() * TAU), pos), p.id, true)
	if pr != null:
		pr.contact_monitor = true; pr.max_contacts_reported = 8
		g.prop = pr.pid; (g.props as Array).append(pr.pid)
	else: g.prop = 0
	mode._sfx("spawn", p.id)
	for i: int in g.order:
		if i == p.id: mode.announce_to(p, "Your turn: place the prop on the tower!", BYTheme.AMBER, 2.5)
		else: mode.announce_to(_player(i), "%s places a prop" % p.name, BYTheme.TEXT, 1.5)
	mode.push_state()

# --- measuring ---------------------------------------------------------------------------------------------------
func _pr(pid: int) -> Prop:
	var pr := world.props.get_prop(pid)
	return pr if pr != null and is_instance_valid(pr) else null

## Height of the highest tower prop that rests on the pad, in metres above it.
func _height(g: Dictionary) -> float:
	var corner := _pad(g)
	var top := 0.0
	for pid: int in g.props:
		var pr := _pr(pid)
		if pr == null or pid == int(g.prop) and g.phase == "place": continue
		var q := pr.global_position
		if q.x > corner.x - 0.4 and q.x < corner.x + SkyStack.PAD + 0.4 and q.z > corner.z - 0.4 and q.z < corner.z + SkyStack.PAD + 0.4 and q.y > corner.y - 0.2:
			top = maxf(top, q.y + (mode as SkyStack)._extent_y(pr) - corner.y)
	return top

## True when a tower prop lies beyond the pad and below it, or (once the turn settled) when the tower is lower than before the turn.
func _collapsed(g: Dictionary, check_height: bool) -> bool:
	var corner := _pad(g)
	for pid: int in g.props:
		var pr := _pr(pid)
		if pr == null: continue
		var q := pr.global_position
		var off := q.x < corner.x - FALL_MARGIN or q.x > corner.x + SkyStack.PAD + FALL_MARGIN or q.z < corner.z - FALL_MARGIN or q.z > corner.z + SkyStack.PAD + FALL_MARGIN
		if off and q.y < corner.y - 0.8: return true
		if q.y < corner.y - 6.0: return true
	return check_height and float(g.h0) >= 1.0 and _height(g) < float(g.h0) - DROP_LIMIT

func _clear_props(g: Dictionary) -> void:
	for pid: int in g.props:
		if world.props.get_prop(pid) != null: world.props.remove(pid)
	(g.props as Array).clear(); g.prop = 0

# --- outcomes ----------------------------------------------------------------------------------------------------
func _eliminate(g: Dictionary) -> void:
	var p := _player(int(g.order[g.turn]))
	g.out[p.id] = true
	p.meta["tower_out"] = true
	world.tools.release(p.id)
	Game.set_loadout(p, [])
	_clear_props(g)
	Game.announce("%s brought the tower down and is out!" % p.name, Color(1, 0.5, 0.4), 3.0)
	mode._sfx("explode", 0, _center(g))
	if _alive(g).size() <= 1: _decide(g); return
	g.phase = "reset"; g.left = _sc(RESET_SECONDS)
	mode.push_state()

func _decide(g: Dictionary) -> void:
	if g.done: return
	g.done = true; g.phase = "done"
	g.winners = _alive(g)
	for i: int in g.winners: mode.add_score(_player(i), 3)
	_clear_props(g)
	for i: int in g.order: world.tools.release(i)
	var names := ", ".join((g.winners as Array).map(func(i: int): return _player(i).name))
	if not (g.winners as Array).is_empty(): Game.announce("%s is the last one standing" % names, BYTheme.AMBER, 3.0)
	mode.push_state()
	if groups.all(func(x: Dictionary): return x.done): _end()

func _end() -> void:
	var ids: Array = []
	for g: Dictionary in groups: ids.append_array(g.winners)
	var names := ", ".join(ids.map(func(i: int): return _player(i).name if _player(i) != null else "?"))
	if ids.is_empty(): mode.end_round({"title": "Nobody was left", "text": "", "winners": []}); return
	mode.end_round({"title": "%s wins" % names if groups.size() == 1 else "%s win" % names,
		"text": "Last player standing on the tower", "winners": ids})

## The clock ran out: everybody still in a tower shares the win, the player with the most turns survived leads.
func time_up() -> void:
	for g: Dictionary in groups:
		if g.done: continue
		var alive := _alive(g)
		var top := -1
		for i: int in alive: top = maxi(top, int(g.score.get(i, 0)))
		g.winners = alive.filter(func(i: int): return int(g.score.get(i, 0)) == top)
		g.done = true; _clear_props(g)
	for g: Dictionary in groups: for i: int in g.winners: mode.add_score(_player(i), 1)
	_end()

func finish() -> void: groups.clear()

# --- state --------------------------------------------------------------------------------------------------------
func extra() -> Dictionary:
	var out := []
	for g: Dictionary in groups:
		var rows := []
		for i: int in g.order: rows.append([i, int(g.score.get(i, 0)), g.out.has(i)])
		var turn_peer: int = int(g.order[g.turn]) if g.turn >= 0 and g.turn < (g.order as Array).size() else 0
		out.append({"pad": g.pad, "turn": turn_peer, "left": snappedf(maxf(0.0, float(g.left)) / Config.rule_scale, 0.1), "phase": g.phase,
			"rows": rows, "h": snappedf(_height(g), 0.1), "done": g.done})
	return {"groups": out}
