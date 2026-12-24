class_name KingHill
extends RoundMode
## OWNER P. King of the Hill. A glowing zone (visible volume plus a beam) scores for the player (FFA, under 4
## players) or team (from 4) that holds it alone; mixed occupants contest it and nobody scores. The zone moves
## every 60 s to another flat spot found at run time, with a 10 s warning that shows the next spot. Blocks and
## props cannot be placed inside the zone, and props left inside the new zone are thrown out when it moves.
## First to 100 points or the best score after 5 minutes wins. Solo: hold it against drones.
const ZONE_R := 6.0
const WIN_SCORE := 100
const RATE := 2.0              ## points per second for the holder
const MOVE_EVERY := 60.0
const WARN := 10.0
const RESPAWN := 2.0
const PROP_LIMIT := 10
const TOOLS := ["physgun", "gravgun", "remover", "weld"]
var zone := Vector3.ZERO
var next_zone := Vector3.ZERO
var spots: Array[Vector3] = []
var teams_on := false
var status := 0                ## 0 free, 1 held, 2 contested
var holder := 0                ## team (teams) or -peer (FFA) of the holder
var afk := PUtil.Afk.new()
var moves := 0
var _move_in := 0.0
var _warned := false
var _acc := {}
var _sec := {}
var _send_t := 0.0
var _obj_t := 0.0
var _drone_t := 0.0
# client
var _c := {}
var _c_at := 0
var _fx: Node3D
var _beam: MeshInstance3D
var _vol: MeshInstance3D
var _ring: MeshInstance3D
var _tag: Node3D                ## the goal mark over the hill (Marks language), children Shape and Text
var _ghost: Node3D
var _root: Control
var _status_l: Label
var _dist_l: Label
var _arrow: Label
var _rows: VBoxContainer

func title() -> String: return "King of the Hill"
func description() -> String: return "Hold the glowing zone alone. First to 100 points."
func uses_teams() -> bool: return teams_on
func min_players() -> int: return 2
func supports_solo() -> bool: return true
func play_seconds() -> float: return 300.0

# --- rules ---------------------------------------------------------------------------------------
func rule_loadout(_p: PlayerInfo) -> Array:
	return ["weapon:blaster", "tool:physgun", "tool:gravgun", "block:planks", "block:stone", "block:concrete", "tool:remover"]
func rule_max_props() -> int: return PROP_LIMIT
func rule_can_use_tool(_p: PlayerInfo, tool: String, _prop: Node) -> bool: return tool in TOOLS
func rule_can_edit_block(p: PlayerInfo, cell: Vector3i, id: int) -> bool:
	if rv != null: return (rv as RvHill).can_edit(p, cell, id)
	if phase == Phase.END: return false
	var c := Vector3(cell) + Vector3(0.5, 0.5, 0.5)
	return not (phase == Phase.PLAY and PUtil.hdist(c, zone) < ZONE_R + 0.6 and c.y > zone.y - 1.5 and c.y < zone.y + 9.0)
func rule_can_spawn_prop(_p: PlayerInfo, _prop_id: String, pos: Vector3) -> bool:
	return phase != Phase.END and not (phase == Phase.PLAY and PUtil.hdist(pos, zone) < ZONE_R + 1.0)
func rule_can_damage(_att: PlayerInfo, _vic: PlayerInfo) -> bool: return phase == Phase.PLAY
func rule_respawn_delay(_p: PlayerInfo) -> float: return RESPAWN
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return phase != Phase.END

func pick_spawn(p: PlayerInfo) -> Transform3D:
	var foes: Array = members().filter(func(o: PlayerInfo): return not teams_on or o.team != p.team)
	return PUtil.spawn_away(world, p, foes, [[zone, ZONE_R + 6.0]], p.team if teams_on else -1)

# --- flow ---------------------------------------------------------------------------------------
func start() -> void:
	spots = PUtil.flat_spots(world, 8, ZONE_R, 22.0)
	zone = spots[0] if not spots.is_empty() else Vector3(64, 20, 64)
	next_zone = zone
	objective = "Hold the glowing zone"

func on_block_changed(cell: Vector3i, old: int, new_id: int, _by: int) -> void:
	if rv != null: (rv as RvHill).block_changed(cell, old, new_id)

func joined(p: PlayerInfo) -> void:
	if teams_on and phase != Phase.WARMUP:
		var a := members(1).size(); var b := members(2).size()
		Game.set_team(p, 1 if a <= b else 2)
	elif p.team != 0 and not teams_on: Game.set_team(p, 0)
	_send(p.id)

func left(p: PlayerInfo) -> void:
	afk.forget(p.id); _acc.erase(p.id); _sec.erase(p.id)

func respawn_protect_for(_p: PlayerInfo) -> float: return PUtil.SPAWN_PROTECT
func spawned(p: PlayerInfo) -> void:
	Game.set_loadout(p, rule_loadout(p))

func play_started() -> void:
	var ps := members()
	teams_on = ps.size() >= 4 and not solo
	for p: PlayerInfo in ps: p.score = 0; Game.push_info(p)
	team_scores = [0, 0, 0]
	if teams_on:
		ps.shuffle()
		for i in ps.size(): Game.set_team(ps[i], 1 + i % 2)
	else:
		for p: PlayerInfo in ps: if p.team != 0: Game.set_team(p, 0)
	_move_in = sc(MOVE_EVERY); _warned = false; _acc.clear(); _sec.clear(); moves = 0
	for p: PlayerInfo in ps: world.players.teleport(p, pick_spawn(p))
	objective = "Hold the zone: first to %d" % WIN_SCORE
	push_state(); _send(0)

func start_text() -> String: return "Hold the hill!"   # the word of the start; no "GO!" before it

func solo_setup() -> void: objective = "Hold the zone against drones"

# --- tick ----------------------------------------------------------------------------------------
func tick(dt: float) -> void:
	if phase != Phase.PLAY: return
	afk.tick(members(), dt)
	_move_in -= dt
	if not _warned and _move_in <= sc(WARN) and _move_in > 0.0:
		_warned = true; _pick_next()
		Game.announce("The hill moves in %d seconds" % WARN, BYTheme.AMBER, 2.5)
		_sfx("countdown")
		_send(0)
	if _move_in <= 0.0: _move_zone()
	_count(dt)
	if solo: _tick_drones(dt)
	_send_t -= dt
	if _send_t <= 0.0: _send_t = 0.5; _send(0)
	_obj_t -= dt
	if _obj_t <= 0.0: _obj_t = 1.0; _update_objective()

func _inside() -> Array:
	return living().filter(func(p: PlayerInfo):
		return not afk.is_afk(p.id) and PUtil.hdist(p.position, zone) <= ZONE_R and p.position.y > zone.y - 2.0 and p.position.y < zone.y + 8.0)

func _key(p: PlayerInfo) -> int: return p.team if teams_on else -p.id

func _count(dt: float) -> void:
	var inside := _inside()
	var keys := {}
	for p: PlayerInfo in inside: keys[_key(p)] = true
	var prev := status
	if keys.is_empty(): status = 0; holder = 0
	elif keys.size() == 1: status = 1; holder = keys.keys()[0]
	else: status = 2; holder = 0
	if prev != status: _send(0)
	if status != 1: return
	_acc[holder] = _acc.get(holder, 0.0) + RATE * dt / Config.rule_scale
	var whole := int(_acc[holder])
	if whole > 0:
		_acc[holder] -= whole
		if teams_on: team_scores[holder] += whole
		else: for p: PlayerInfo in inside: p.score += whole; Game.push_info(p)
		if teams_on: push_state()
		_check_win()
	for p: PlayerInfo in inside:
		_sec[p.id] = _sec.get(p.id, 0.0) + dt / Config.rule_scale
		if _sec[p.id] >= 1.0:
			_sec[p.id] -= 1.0
			if teams_on: add_score(p, 1)

func _check_win() -> void:
	if teams_on:
		var a: int = team_scores[1]; var b: int = team_scores[2]
		if a < WIN_SCORE and b < WIN_SCORE: return
		if a == b: end_round({"title": "Draw", "text": "Both teams scored %d" % a, "winners": []})
		else: _win_team(1 if a > b else 2, true)
		return
	var top := 0
	for p: PlayerInfo in members(): top = maxi(top, p.score)
	if top < WIN_SCORE: return
	# two players may cross the line in one tick: the one with more points wins, equal points share it
	var w := members().filter(func(p: PlayerInfo) -> bool: return p.score == top)
	end_round({"title": wins_title(w.map(func(p: PlayerInfo) -> String: return p.name), true), "text": "Held the hill to %d points" % top, "winners": w.map(func(p: PlayerInfo) -> int: return p.id)})

## `reached`: the side got to WIN_SCORE; else time ran out and it is the side with more points (the text says so, with the real points).
func _win_team(t: int, reached := false) -> void:
	var mine: int = team_scores[t]; var other: int = team_scores[3 - t]
	end_round({"title": "%s team wins!" % PlayerInfo.TEAM_NAMES[t], "text": ("Held the hill to %d points" % mine) if reached else "Most hill points: %d to %d" % [mine, other], "winners": winners_of(t)})

func time_up() -> void:
	if teams_on:
		var a: int = team_scores[1]; var b: int = team_scores[2]
		if a == b: end_round({"title": "Draw", "text": "Both teams scored %d" % a, "winners": []})
		else: _win_team(1 if a > b else 2)
		return
	var top := 0
	for p: PlayerInfo in members(): top = maxi(top, p.score)
	var w := members().filter(func(p: PlayerInfo): return p.score == top and top > 0).map(func(p: PlayerInfo): return p.id)
	if w.is_empty(): end_round({"title": "Nobody held the hill", "text": "", "winners": []}); return
	end_round({"title": wins_title(w.map(func(i: int): return Game.players[i].name), true), "text": "Most hill points: %d" % top, "winners": w})

func _update_objective() -> void:
	var o := "Hold the zone: first to %d" % WIN_SCORE
	if _warned: o = "The hill moves in %d s" % ceili(_move_in / Config.rule_scale)
	elif status == 2: o = "The hill is contested"
	if o != objective: objective = o; push_state()

# --- moving the zone ----------------------------------------------------------------------------
func _pick_next() -> void:
	var far: Array[Vector3] = spots.filter(func(s: Vector3): return PUtil.hdist(s, zone) > 20.0)
	var pool: Array[Vector3] = far if not far.is_empty() else spots
	next_zone = pool.pick_random() if not pool.is_empty() else zone

func _move_zone() -> void:
	if not _warned: _pick_next()
	if rv != null: (rv as RvHill).before_move()
	zone = next_zone; moves += 1
	if rv != null: (rv as RvHill).after_move()
	_move_in = sc(MOVE_EVERY); _warned = false; status = 0; holder = 0
	_throw_props()
	_sfx("round_start")
	Game.announce("The hill has moved!", BYTheme.AMBER, 2.0)
	_send(0)

## Props inside the new zone are shoved out so that nobody can wall it in.
func _throw_props() -> void:
	for pr: Prop in world.props.props.values():
		if not is_instance_valid(pr): continue
		var d := PUtil.flat(pr.global_position) - PUtil.flat(zone)
		if d.length() > ZONE_R + 0.8 or pr.global_position.y < zone.y - 2.0 or pr.global_position.y > zone.y + 10.0: continue
		if pr.user_frozen: world.props.set_user_frozen(pr, false)
		var dir := d.normalized() if d.length() > 0.1 else Vector3.RIGHT
		pr.sleeping = false
		pr.apply_central_impulse(dir * pr.mass * 9.0 + Vector3.UP * pr.mass * 4.0)

# --- solo ----------------------------------------------------------------------------------------
func _tick_drones(dt: float) -> void:
	_drone_t -= dt
	if _drone_t > 0.0 or drones.count() >= 4: return
	_drone_t = sc(5.0)
	var a := randf() * TAU
	drones.spawn(zone + Vector3(cos(a) * 22.0, 8.0, sin(a) * 22.0))

func on_drone_killed(_d: Drone, by: int) -> void:
	var p: PlayerInfo = Game.players.get(by)
	if p != null and phase == Phase.PLAY and solo: add_score(p, 1)

# --- state to clients --------------------------------------------------------------------------
func _send(peer: int) -> void:
	var d := [zone, ZONE_R, status, holder, not teams_on, maxf(0.0, _move_in / Config.rule_scale), _warned, next_zone if _warned else Vector3.ZERO]
	if peer == 0: Net.broadcast(PUtil.KOTH, d)
	else: Net.send(peer, PUtil.KOTH, d)

# --- client ----------------------------------------------------------------------------------------
func setup_client() -> void:
	Net.on_client(PUtil.KOTH, _cl_state)
	Net.on_client(PUtil.GG_PROTECT, _cl_protect)

func _cl_state(d: Array) -> void:
	_c = {"zone": d[0], "r": d[1], "status": d[2], "key": d[3], "ffa": d[4], "move": d[5], "warn": d[6], "next": d[7]}
	_c_at = Time.get_ticks_msec()
	if PUtil.no_visuals() or world == null: return
	if _fx == null: _build_client()

func _build_client() -> void:
	_fx = Node3D.new(); _fx.name = "HillFx"; world.add_child(_fx)
	var r: float = _c.r
	_vol = MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = r; cm.bottom_radius = r; cm.height = 8.0; cm.radial_segments = 48
	_vol.mesh = cm; _vol.position.y = 4.0; _fx.add_child(_vol)
	_ring = MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = r - 0.35; tm.outer_radius = r; tm.rings = 48; tm.ring_segments = 6
	_ring.mesh = tm; _ring.position.y = 0.12; _fx.add_child(_ring)
	_beam = MeshInstance3D.new(); var bm := CylinderMesh.new(); bm.top_radius = 0.45; bm.bottom_radius = 0.45; bm.height = 120.0; bm.radial_segments = 12
	_beam.mesh = bm; _beam.position.y = 60.0; _fx.add_child(_beam)
	_tag = mark3d(Marks.Kind.GOAL, "HILL"); _tag.position.y = 9.0; _fx.add_child(_tag)
	_ghost = Node3D.new(); _fx.get_parent().add_child(_ghost)
	var gr := MeshInstance3D.new(); var gt := TorusMesh.new(); gt.inner_radius = r - 0.2; gt.outer_radius = r; gt.rings = 48; gt.ring_segments = 6
	gr.mesh = gt; gr.material_override = PUtil.glow(BYTheme.AMBER, 0.55); gr.position.y = 0.12; _ghost.add_child(gr)
	var gb := MeshInstance3D.new(); var gm := CylinderMesh.new(); gm.top_radius = 0.25; gm.bottom_radius = 0.25; gm.height = 120.0; gm.radial_segments = 8
	gb.mesh = gm; gb.material_override = PUtil.glow(BYTheme.AMBER, 0.3); gb.position.y = 60.0; _ghost.add_child(gb)
	var gl := mark3d(Marks.Kind.GOAL, "NEXT HILL"); gl.position.y = 6.0; _ghost.add_child(gl)
	_ghost.visible = false
	_build_ui()

func _build_ui() -> void:
	var v := ModeUi.box(self, "left", 6)   # the left rail of the screen: it goes with the mode
	_root = ModeUi.panel_of(v)
	_status_l = UIKit.label("", 26, BYTheme.AMBER, "Display")
	v.add_child(_status_l)
	var h := UIKit.hbox(10)
	_arrow = UIKit.label("^", 30, BYTheme.AMBER); _arrow.pivot_offset = Vector2(10, 18); _arrow.custom_minimum_size = Vector2(26, 36)
	_dist_l = UIKit.label("", 22)
	h.add_child(_arrow); h.add_child(_dist_l)
	v.add_child(h)
	_rows = UIKit.vbox(4)
	v.add_child(_rows)

func _process(_dt: float) -> void:
	if _fx == null or _c.is_empty(): return
	var t := Time.get_ticks_msec() / 1000.0
	var zone_p: Vector3 = _c.zone
	_fx.position = zone_p
	var me := Game.me()
	var mine: bool = me != null and ((not _c.ffa and _c.key == me.team) or (_c.ffa and _c.key == -me.id))
	var col := BYTheme.AMBER
	match int(_c.status):
		1: col = PUtil.team_color(_c.key) if not _c.ffa else (BYTheme.AMBER if mine else BYTheme.TEXT)
		2: col = BYTheme.TEXT if int(t * 4.0) % 2 == 0 else BYTheme.AMBER
	var pulse := 0.5 + 0.5 * sin(t * 3.0)
	# the beam and the walls of the zone must not cover what the player is doing: up close (inside the ring, beside the beam) they thin out
	var cam := world.players.camera()
	var near := 1.0
	var inside := false
	if cam != null:
		var dc := PUtil.hdist(cam.global_position, zone_p)
		near = clampf((dc - 1.5) / 7.0, 0.12, 1.0)
		inside = dc < float(_c.r)
	if _vol.material_override == null:   # one material each, recoloured every frame (a new one per frame was three allocations a frame)
		_vol.material_override = PUtil.glow(col, 0.2); _ring.material_override = PUtil.glow(col, 0.75); _beam.material_override = PUtil.glow(col, 0.3)
	(_vol.material_override as StandardMaterial3D).albedo_color = Color(col, (0.15 + 0.08 * pulse) * (0.3 if inside else 1.0))
	(_ring.material_override as StandardMaterial3D).albedo_color = Color(col, 0.75)
	(_beam.material_override as StandardMaterial3D).albedo_color = Color(col, (0.30 + 0.15 * pulse) * near)
	(_tag.get_node("Text") as Label3D).modulate = col
	var left: float = maxf(0.0, _c.move - (Time.get_ticks_msec() - _c_at) / 1000.0)
	_ghost.visible = _c.warn
	if _c.warn: _ghost.position = _c.next
	if _root == null: return
	_root.visible = phase != Phase.END   # the result panel has the scores
	var state := "FREE"
	match int(_c.status):
		1: state = "YOU HOLD THE HILL" if mine else "HELD BY " + (PlayerInfo.TEAM_NAMES[_c.key].to_upper() if not _c.ffa else _name_of(-int(_c.key)).to_upper())
		2: state = "CONTESTED"
	if _c.warn: state = "MOVES IN %d" % ceili(left)
	_status_l.text = state
	var cam_pos := Vector3.ZERO
	if cam != null: cam_pos = cam.global_position
	_dist_l.text = ("%d m   moves in %s" % [roundi(PUtil.hdist(cam_pos, zone_p)), UIKit.time_text(left)]) if phase == Phase.PLAY else "%d m" % roundi(PUtil.hdist(cam_pos, zone_p))
	_arrow.rotation = PUtil.bearing(world, zone_p)
	if int(t * 2.0) != int((t - 0.016) * 2.0): _fill_rows()

func _name_of(peer: int) -> String:
	var p: PlayerInfo = Game.players.get(peer)
	return p.name if p != null else "?"

func _fill_rows() -> void:
	for c in _rows.get_children(): c.queue_free()
	var entries: Array = []
	if uses_teams_client():
		for t in [1, 2]: entries.append([PlayerInfo.TEAM_NAMES[t], team_scores[t], PUtil.team_color(t)])
	else:
		var ps: Array = Game.players.values().filter(func(p: PlayerInfo): return p.ready)
		ps.sort_custom(func(a: PlayerInfo, b: PlayerInfo): return a.score > b.score)
		for i in mini(3, ps.size()): entries.append([ps[i].name, ps[i].score, BYTheme.AMBER if ps[i].id == Net.my_id() else BYTheme.TEXT])
	for e: Array in entries:
		var row := UIKit.hbox(8)
		var l := UIKit.label(String(e[0]), 20, e[2]); l.custom_minimum_size = Vector2(110, 0); l.clip_text = true
		var bar := ProgressBar.new(); bar.max_value = WIN_SCORE; bar.value = e[1]; bar.show_percentage = false
		bar.custom_minimum_size = Vector2(120, 18); bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("fill", BYTheme.box(e[2], 2))
		var n := UIKit.label(str(e[1]), 20)
		row.add_child(l); row.add_child(bar); row.add_child(n)
		_rows.add_child(row)

func uses_teams_client() -> bool: return not _c.get("ffa", true)
