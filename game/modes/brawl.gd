extends RoundMode
## OWNER E. Blaster Brawl: free for all with respawns. First to 15 kills (score = kills) or the most after
## 5 minutes. Weapon pickups (repeater) and health packs sit at the map points "pickups" and respawn; explosive
## Barrel C props are scattered near them and explode when destroyed (Combat.explode). Solo: shoot drones.
## Drone kills count as score. This mode never touches PlayerInfo.kills / deaths: Combat owns those.
const KILL_TARGET := 15
const PICKUP_RESPAWN := 20.0
const BARREL := "proto_barrel_c"
var pickups: Array[Dictionary] = []     ## {id, kind, pos, active, back}
var _barrels := {}                      ## pid -> last position
var _barrel_q: Array[Vector3] = []
var _barrel_t := 0.0
var _drone_t := 0.0
var _lead_t := 0.0
# client
var _root: Node3D
var _nodes := {}
var _ui_l: Label                    ## own kills out of the target (score slot)
var _ui_bar: ProgressBar
var _ui_box: Control
var _barrel_look := 0.0

func title() -> String: return "Blaster Brawl"
func description() -> String: return "Free for all. First to 15 kills."
func min_players() -> int: return 2
func supports_solo() -> bool: return true
func play_seconds() -> float: return 300.0

func setup_client() -> void:
	Net.on_client(EMsg.PICKUPS, _cl_pickups)
	Net.on_client(PUtil.GG_PROTECT, _cl_protect)

func start() -> void:
	var pts := world.map.points("pickups")
	for i in pts.size():
		pickups.append({"id": i, "kind": "health" if i % 2 == 0 else "repeater", "pos": pts[i], "active": true, "back": 0.0})
		if i % 2 == 1 or pts.size() < 4: _barrel_q.append((pts[i] as Vector3) + Vector3(2.0, 0.0, 2.0))
	objective = "First to %d kills" % KILL_TARGET

func joined(p: PlayerInfo) -> void:
	_send_pickups(p.id)

func spawned(p: PlayerInfo) -> void: Game.set_loadout(p, get_loadout(p))
func respawn_protect_for(_p: PlayerInfo) -> float: return PUtil.SPAWN_PROTECT
func pick_spawn(p: PlayerInfo) -> Transform3D: return PUtil.spawn_away(world, p, members())   # the one respawn rule: far from enemies and out of their sight

func rule_loadout(p: PlayerInfo) -> Array:
	var l := ["weapon:blaster"]
	if p.meta.get("repeater", false): l.append("weapon:repeater")
	return l
func rule_can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return false
func rule_can_spawn_prop(_p: PlayerInfo, _prop_id: String, _pos: Vector3) -> bool: return false
func allows_spawning(_p: PlayerInfo = null) -> bool: return false
func rule_can_use_tool(_p: PlayerInfo, _tool: String, _prop: Node) -> bool: return false
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return phase != Phase.END
func rule_can_damage(_att: PlayerInfo, _vic: PlayerInfo) -> bool: return phase == Phase.PLAY

func solo_setup() -> void:
	objective = "Shoot %d drones" % KILL_TARGET

func play_started() -> void:
	for p: PlayerInfo in members(): p.score = 0; Game.push_info(p)
	for i in _barrel_q.size(): _spawn_barrel(_barrel_q[i])
	_barrel_q.clear()
	objective = ("Shoot %d drones" if solo else "First to %d kills") % KILL_TARGET
	push_state()

# --- scoring ---------------------------------------------------------------------------------------------
func killed(vic: PlayerInfo, att: PlayerInfo, _cause: String) -> void:
	if phase != Phase.PLAY or att == null or att == vic: return
	add_score(att, 1); _check_target(att)

func on_drone_killed(_d: Drone, by: int) -> void:
	var p: PlayerInfo = Game.players.get(by)
	if p and phase == Phase.PLAY: add_score(p, 1); _check_target(p)

func _check_target(p: PlayerInfo) -> void:
	if p.score >= KILL_TARGET:
		end_round({"title": "%s wins!" % p.name, "text": "%d %s" % [p.score, "drones shot" if solo else "kills"], "winners": [p.id]})

func time_up() -> void:
	var top := 0
	for p: PlayerInfo in members(): top = maxi(top, p.score)
	var w := members().filter(func(p: PlayerInfo): return p.score == top and top > 0).map(func(p: PlayerInfo): return p.id)
	if w.is_empty(): end_round({"title": "Nobody scored", "text": "", "winners": []}); return
	var names := ", ".join(w.map(func(i): return Game.players[i].name))
	end_round({"title": wins_title(w.map(func(i): return Game.players[i].name), true), "text": "Most kills: %d" % top, "winners": w})

# --- tick: pickups, barrels, drones ----------------------------------------------------------------------
func tick(dt: float) -> void:
	if phase == Phase.END: return
	_tick_pickups(dt)
	if phase != Phase.PLAY: return
	_tick_barrels(dt)
	if solo:
		_drone_t -= dt
		if _drone_t <= 0.0 and drones.count() < 6: _drone_t = 2.5; _spawn_drone()
	_lead_t -= dt
	if _lead_t <= 0.0 and not solo:
		_lead_t = 2.0
		var lead: PlayerInfo = null
		for p: PlayerInfo in members(): if lead == null or p.score > lead.score: lead = p
		var o := "First to %d kills" % KILL_TARGET
		if lead and lead.score > 0: o = "%s leads with %d (first to %d)" % [lead.name, lead.score, KILL_TARGET]
		if o != objective: objective = o; push_state()

func _spawn_drone() -> void:
	var ps := living()
	if ps.is_empty(): return
	var tgt: PlayerInfo = ps.pick_random()
	var spawns := world.map.points("drone_spawns")
	var pos: Vector3 = spawns.pick_random() if not spawns.is_empty() else tgt.position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 22.0 + Vector3.UP * 9.0
	drones.spawn(pos)

func _tick_pickups(dt: float) -> void:
	var changed := false
	for pk in pickups:
		if not pk.active:
			pk.back -= dt
			if pk.back <= 0.0: pk.active = true; changed = true
			continue
		for p: PlayerInfo in living():
			var d: Vector3 = p.position - pk.pos
			if Vector2(d.x, d.z).length() > 1.4 or absf(d.y) > 2.2: continue
			if pk.kind == "health":
				if p.health >= 100: continue
				world.combat.heal(p, 50)
			else:
				p.meta["repeater"] = true
				Game.set_loadout(p, get_loadout(p))
			pk.active = false; pk.back = sc(PICKUP_RESPAWN); changed = true
			_sfx("pickup", p.id)
			break
	if changed: _send_pickups(0)

func _pickup_data() -> Array:
	return pickups.map(func(pk): return [pk.id, pk.kind, pk.pos, pk.active])

func _send_pickups(peer: int) -> void:
	if pickups.is_empty(): return
	if peer == 0: Net.broadcast(EMsg.PICKUPS, [_pickup_data()])
	else: Net.send(peer, EMsg.PICKUPS, [_pickup_data()])

func _spawn_barrel(pos: Vector3) -> void:
	var pr := world.props.spawn(BARREL, Transform3D(Basis(), pos + Vector3.UP * 0.5), 0, false)
	if pr: _barrels[pr.pid] = pr.global_position

func _tick_barrels(dt: float) -> void:
	for pid: int in _barrels.keys():
		var pr := world.props.get_prop(pid)
		var gone := pr == null or not is_instance_valid(pr)
		if not gone:
			_barrels[pid] = pr.global_position
			continue
		var pos: Vector3 = _barrels[pid]   # PropManager already exploded it (Prop.EXPLOSIVE)
		_barrels.erase(pid)
		_barrel_q.append(pos)
	_barrel_t -= dt
	if _barrel_t <= 0.0 and not _barrel_q.is_empty():
		_barrel_t = sc(25.0)
		_spawn_barrel(_barrel_q.pop_front())

# --- client visuals ------------------------------------------------------------------------------------------
func _cl_pickups(d: Array) -> void:
	if Net.is_dedicated() or world == null: return
	if _root == null:
		_root = Node3D.new(); _root.name = "Pickups"; world.add_child(_root)
	for e: Array in d[0]:
		var n: Node3D = _nodes.get(e[0])
		if n == null:
			n = _make_pickup(e[1]); n.position = e[2] + Vector3.UP * 0.9; _root.add_child(n); _nodes[e[0]] = n
		n.visible = e[3]

func _make_pickup(kind: String) -> Node3D:
	var n := Node3D.new()
	var tag := mark3d(Marks.Kind.USABLE, "HEALTH" if kind != "repeater" else "REPEATER", 0.034, 28.0)   # what it is, from across the arena (a ring: walk into it)
	tag.position.y = 2.7; n.add_child(tag)   # above the model, not inside it
	if kind == "repeater":
		var ps := load("res://assets/weapons/blaster-repeater.glb") as PackedScene
		if ps:
			var m: Node3D = ps.instantiate(); m.scale = Vector3.ONE * 2.2; n.add_child(m)
	else:
		var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.9, 0.15, 0.15); mat.emission_enabled = true; mat.emission = Color(0.8, 0.1, 0.1)
		for s: Vector3 in [Vector3(0.6, 0.2, 0.2), Vector3(0.2, 0.6, 0.2)]:
			var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = s; bm.material = mat; mi.mesh = bm; n.add_child(mi)
	return n

## The explosive barrels carry the danger mark (a triangle) so that nobody learns what they are by standing next to one. Props are mirrored on every client.
func _mark_barrels() -> void:
	if world == null or world.props == null: return
	for pr: Prop in world.props.props.values():
		if is_instance_valid(pr) and pr.def_id == BARREL and not pr.has_meta("danger_mark"):
			var m := mark3d(Marks.Kind.DANGER, "", 0.042, 26.0); m.position = Vector3(0, 1.2, 0); pr.add_child(m); pr.set_meta("danger_mark", true)

func _build_score() -> void:
	var v := ModeUi.box(self, "score", 3)   # your own count: the banner only names the leader
	_ui_box = ModeUi.panel_of(v)
	var h := UIKit.hbox(10); v.add_child(h)
	h.add_child(Marks.icon(Marks.Kind.GOAL, 24))
	_ui_l = UIKit.label("", 26, BYTheme.TEXT, "Display"); h.add_child(_ui_l)
	_ui_bar = ProgressBar.new(); _ui_bar.max_value = KILL_TARGET; _ui_bar.show_percentage = false
	_ui_bar.custom_minimum_size = Vector2(0, 8); _ui_bar.add_theme_stylebox_override("fill", BYTheme.box(BYTheme.AMBER, 2))
	v.add_child(_ui_bar)

func _process(dt: float) -> void:
	if _ui_box == null and not PUtil.no_visuals() and world != null and not Net.is_dedicated(): _build_score()
	if _ui_box != null:
		_barrel_look -= dt
		if _barrel_look <= 0.0: _barrel_look = 0.7; _mark_barrels()
	if _ui_box != null:
		var me := Game.me()
		_ui_box.visible = phase == Phase.PLAY and me != null
		if me != null:
			var solo_now: bool = str(Game.mode_state.get("objective", "")).begins_with("Shoot")
			_ui_l.text = "%s %d of %d" % ["Drones" if solo_now else "Kills", me.score, KILL_TARGET]
			_ui_bar.value = me.score
	if _root == null: return
	var t := Time.get_ticks_msec() / 1000.0
	for n: Node3D in _nodes.values():
		n.rotation.y = t * 2.0
		n.position.y += sin(t * 3.0 + n.position.x) * 0.002
