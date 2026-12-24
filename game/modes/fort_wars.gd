class_name FortWars
extends RoundMode
## OWNER E. Fort Wars: two teams, a BUILD phase on your own half (the arena splits at x = 64), then PLAY with
## blasters. Each team owns a 2x2x2 core (core_red / core_blue blocks at the map points core_1 / core_2) with
## 40 HP. Core blocks have hardness 0 so they never break: instead damage is dealt through
##  - can_edit_block(break) by an enemy: 2 HP per hit, at most one hit per 0.4 s and player,
##  - on_block_changed when something removed a core cell anyway (5 HP, the cell is restored),
##  - on_explosion(pos, radius, damage, by) which Combat.explode should call on the mode,
##  - damage_core(team, amount, by) for any other source (a blaster hitting a core block).
## Solo: you defend the core against waves of flying drones.
const MIDLINE := 64
const CORE_HP := 40
const CELL_HP := 5
var core_base := {}               ## team -> Vector3i base cell
var core_hp := {1: CORE_HP, 2: CORE_HP}
var _placing := false
var _tp_cool := {}
var _hit_cool := {}
var _wave := 0
var _wave_t := 0.0
# client
var _ui_box: Control
var _ui_cells := {}               ## team -> {cell, bar, num}
var _marks := {}                  ## team -> world marker over that core
var _had_weapon := false
var _own_hp := -1

func title() -> String: return "Fort Wars"
func description() -> String: return "Build a fort, then destroy the enemy core."
func uses_teams() -> bool: return true
## The Red / Blue chips of the screen would show core health as if it were a score: the mode draws its own (cores, below).
## The Tab list still groups by team: "tab_groups" gives its headings (team, text).
func state() -> Dictionary:
	var s := super()
	s["uses_teams"] = false
	if not solo: s["tab_groups"] = [1, 2].map(func(t: int) -> Array: return [t, "%s team   core %d" % [PlayerInfo.TEAM_NAMES[t], team_scores[t]]])
	return s
func min_players() -> int: return 2
func supports_solo() -> bool: return true
func dig_scale() -> float: return 1.0 if phase == Phase.PLAY else 0.0   ## the fight: hard blocks take time (Dig)
func build_seconds() -> float: return 180.0
func play_seconds() -> float: return 300.0
func _core_block(team: int) -> int: return Registry.block_id("core_red" if team == 1 else "core_blue")

func start() -> void:
	for t in [1, 2]:
		var pts := world.map.points("core_%d" % t)
		if pts.is_empty(): continue
		core_base[t] = Vector3i((pts[0] as Vector3).floor())
		_fill_core(t, _core_block(t))
	team_scores = [0, CORE_HP, CORE_HP]

func _fill_core(team: int, id: int) -> void:
	_placing = true
	var b: Vector3i = core_base[team]
	for x in 2: for y in 2: for z in 2: world.voxels.set_block(b + Vector3i(x, y, z), id, 0)
	_placing = false

func core_center(team: int) -> Vector3: return Vector3(core_base.get(team, Vector3i(MIDLINE, 8, MIDLINE))) + Vector3.ONE

func _core_of(cell: Vector3i) -> int:
	for t: int in core_base:
		var d: Vector3i = cell - core_base[t]
		if d.x >= 0 and d.y >= 0 and d.z >= 0 and d.x < 2 and d.y < 2 and d.z < 2: return t
	return 0

func _own_half(team: int, x: float) -> bool: return x < MIDLINE if team == 1 else x >= MIDLINE

# --- players ---------------------------------------------------------------------------------
func joined(p: PlayerInfo) -> void:
	if solo: Game.set_team(p, 1); return   # a late joiner defends the one core: team 2 has none, and would be shot at by the first player
	var a := members(1).filter(func(o): return o != p).size()
	var b := members(2).filter(func(o): return o != p).size()
	Game.set_team(p, 1 if a < b else (2 if b < a else [1, 2].pick_random()))

func left(_p: PlayerInfo) -> void:
	if phase in [Phase.BUILD, Phase.PLAY] and not solo and (members(1).is_empty() or members(2).is_empty()):
		var win := 2 if members(1).is_empty() else 1
		if rv != null and rv.applies() and (rv as RvSwap).half == 2: (rv as RvSwap).forfeit(win)
		else: _end_win(win, "The other team left")

func spawned(p: PlayerInfo) -> void: Game.set_loadout(p, get_loadout(p))

func rule_loadout(_p: PlayerInfo) -> Array:
	var l := ["block:planks", "block:stone", "block:brick", "block:glass", "block:metal", "tool:physgun", "tool:weld", "tool:remover", ""]
	if phase == Phase.PLAY: l[8] = "weapon:blaster"
	return l

func rule_can_edit_block(p: PlayerInfo, cell: Vector3i, id: int) -> bool:
	if swapping(): return false
	var ct := _core_of(cell)
	if ct != 0:
		if id == 0 and phase == Phase.PLAY and p.team != ct and Time.get_ticks_msec() - _hit_cool.get(p.id, 0) > 400:
			_hit_cool[p.id] = Time.get_ticks_msec()
			damage_core(ct, 2, p.id)
		return false
	match phase:
		Phase.PLAY: return true
		Phase.END: return false
	return _own_half(p.team, cell.x + 0.5)

func rule_can_spawn_prop(p: PlayerInfo, _prop_id: String, pos: Vector3) -> bool:
	if swapping(): return false
	match phase:
		Phase.PLAY: return true
		Phase.END: return false
	return _own_half(p.team, pos.x)

func rule_can_use_weapon(_p: PlayerInfo) -> bool: return phase == Phase.PLAY
func rule_can_damage(att: PlayerInfo, vic: PlayerInfo) -> bool:
	return phase == Phase.PLAY and (att == null or att == vic or att.team != vic.team)
func rule_respawn_delay(_p: PlayerInfo) -> float: return 2.0 if phase == Phase.PLAY else 1.5

# --- rounds --------------------------------------------------------------------------------------------
func solo_setup() -> void:
	for p: PlayerInfo in members(): Game.set_team(p, 1)
	if core_base.has(2): _fill_core(2, 0)
	core_hp[2] = 0; team_scores[2] = 0
	objective = "Defend your core from the drones"; push_state()

func build_started() -> void:
	objective = "Build your fort on your half. Protect your core!"
	_loadouts(); push_state()

func play_started() -> void:
	objective = "Defend your core from the drones" if solo else "Destroy the enemy core"
	_loadouts(); push_state()
	_wave = 0; _wave_t = 3.0

func _loadouts() -> void:
	for p: PlayerInfo in members(): Game.set_loadout(p, get_loadout(p))

func tick(dt: float) -> void:
	if (phase == Phase.BUILD and not swapping()) or phase == Phase.WARMUP: _enforce_midline()
	if phase == Phase.PLAY and solo: _waves(dt)

func _enforce_midline() -> void:
	var now := Time.get_ticks_msec()
	for p: PlayerInfo in members():
		if not p.alive or p.team == 0: continue
		var bad := p.position.x >= MIDLINE - 0.3 if p.team == 1 else p.position.x < MIDLINE + 0.3
		if bad and now - _tp_cool.get(p.id, 0) > 400:
			_tp_cool[p.id] = now
			var x := MIDLINE - 0.8 if p.team == 1 else MIDLINE + 0.8
			world.players.teleport(p, Transform3D(Basis(Vector3.UP, p.yaw), Vector3(x, p.position.y, p.position.z)))
			announce_to(p, "Stay on your half while building", Color(1, 0.7, 0.3), 1.5)

func _waves(dt: float) -> void:
	if _wave > 0 and drones.count() == 0: _wave_t = minf(_wave_t, 4.0)
	_wave_t -= dt
	if _wave_t > 0.0: return
	_wave += 1; _wave_t = 35.0
	var spawns := world.map.points("drone_spawns")
	var n := mini(3 + _wave * 2, 14)
	for i in n:
		var pos: Vector3 = spawns[i % spawns.size()] if not spawns.is_empty() else core_center(2) + Vector3(randf_range(-12, 12), 14, randf_range(-12, 12))
		var d := drones.spawn(pos + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)))
		if i % 2 == 0 and core_base.has(1):
			d.core_target = core_center(1)
			d.core_hit = func(): damage_core(1, 3, 0)
	Game.announce("Wave %d" % _wave, Color(1, 0.5, 0.4), 2.0)

func on_drone_killed(_d: Drone, by: int) -> void:
	var p: PlayerInfo = Game.players.get(by)
	if p: add_score(p, 1)

# --- core damage ----------------------------------------------------------------------------------------
func damage_core(team: int, amount: int, by: int) -> void:
	if phase != Phase.PLAY or core_hp.get(team, 0) <= 0 or not core_base.has(team): return
	core_hp[team] = maxi(0, core_hp[team] - amount)
	team_scores[team] = core_hp[team]
	push_state()
	_sfx("hit", 0, core_center(team))
	if core_hp[team] == 0:
		_fill_core(team, 0)
		if world.combat: world.combat.fx("explosion", core_center(team))
		if solo: end_round({"title": "Core destroyed", "text": "The drones got through on wave %d." % _wave, "winners": []})
		else: _win(3 - team, "Core destroyed")

func on_block_changed(cell: Vector3i, old: int, new: int, by: int) -> void:
	if _placing or new == old: return
	if rv != null and phase == Phase.PLAY: (rv as RvSwap).block_changed(cell, old, new)
	var t := _core_of(cell)
	if t != 0 and old == _core_block(t) and new != old:
		_placing = true; world.voxels.set_block(cell, old, 0); _placing = false
		damage_core(t, CELL_HP, by)

## Blasters chip an enemy core block: 1 HP per hit, at most four hits per second and player.
func on_shot(att: PlayerInfo, hit: Dictionary, _victim: PlayerInfo) -> void:
	var ct := _core_of(hit.cell) if hit.get("kind", "") == "world" else 0
	if ct == 0 or att.team == ct or Time.get_ticks_msec() - _hit_cool.get(att.id, 0) < 250: return
	_hit_cool[att.id] = Time.get_ticks_msec()
	damage_core(ct, 1, att.id)

func on_explosion(pos: Vector3, radius: float, damage: float, by: int) -> void:
	for t: int in core_base:
		var d := pos.distance_to(core_center(t))
		if d < radius + 1.5:
			var p: PlayerInfo = Game.players.get(by)
			if p == null or p.team != t: damage_core(t, maxi(1, roundi(damage * 0.25 * (1.0 - d / (radius + 1.5)))), by)

## V3 Swap Sides: the half-time pause (nobody builds, nobody is held to a half).
func swapping() -> bool: return rv != null and (rv as RvSwap).prep

func _win(team: int, why: String) -> void:
	if rv != null and (rv as RvSwap).half_done(team, why): return
	_end_win(team, why)

func _end_win(team: int, why: String) -> void:
	var name: String = PlayerInfo.TEAM_NAMES[team]
	for p: PlayerInfo in members(team): add_score(p, 10)
	end_round({"title": "%s team wins!" % name, "text": why, "winners": winners_of(team)})

func time_up() -> void:
	if solo:
		var ps := members().map(func(p): return p.id)
		end_round({"title": "You held the core!", "text": "Survived %d waves." % _wave, "winners": ps}); return
	if core_hp[1] == core_hp[2]:
		if rv != null and (rv as RvSwap).half_done(0, "equal cores"): return
		end_round({"title": "Draw", "text": "Time is up and both cores have %d HP left." % core_hp[1], "winners": []})
	else:
		_win(1 if core_hp[1] > core_hp[2] else 2, "Higher core HP at time up")

# --- client: the two cores, in the language of the screen ---------------------------------------------------
## A strip in the score slot with the health of each core (bar, number, the team's own shape), and a marker over each core in the world:
## a diamond over the one to destroy, a chevron over your own. When the fight starts the blaster is put in the hand (it sits in slot 9).
func _process(_dt: float) -> void:
	if PUtil.no_visuals() or world == null: return
	if _ui_box == null: _build_cores()
	var me := Game.me()
	var live: bool = phase in [Phase.BUILD, Phase.PLAY] and me != null
	_ui_box.visible = live
	var one := int(team_scores[2]) <= 0 and phase != Phase.END   # solo: no second core
	for t: int in _ui_cells:
		var c: Dictionary = _ui_cells[t]
		(c.cell as Control).visible = not (t == 2 and one)
		(c.bar as ProgressBar).value = team_scores[t]; (c.num as Label).text = str(team_scores[t])
	var role: int = me.team if me != null and me.team in [1, 2] and not (one and me.team == 2) else 0   # 0: nobody's side (a spectator): neutral words
	for t: int in _marks:
		var m: Node3D = _marks[t]
		m.visible = live and not (t == 2 and one)
		var mine := role == t   # a team change (Swap Sides) changes which core is which
		var kind := Marks.Kind.TEAMMATE if mine else Marks.Kind.GOAL
		var words := "YOUR CORE" if mine else ("ENEMY CORE" if role != 0 else "%s CORE" % PlayerInfo.TEAM_NAMES[t].to_upper())
		if m.get_meta("words", "") != words:
			m.set_meta("words", words); (m.get_node("Shape") as Sprite3D).texture = Marks.texture(kind, 64)
			var tx := m.get_node("Text") as Label3D
			tx.text = words; tx.modulate = Marks.color(kind)
	if me != null and me.team in [1, 2]:   # your core lost health: say so once, at the place the warnings go
		var hp := int(team_scores[me.team])
		if _own_hp >= 0 and hp < _own_hp and phase == Phase.PLAY: ModeUi.note("core_hit", "Your core is under attack!", Marks.color(Marks.Kind.DANGER), 2.5, Marks.Kind.DANGER)
		_own_hp = hp
	var has_weapon := Game.hotbar.any(func(it: String) -> bool: return it.begins_with("weapon:"))
	if phase == Phase.PLAY and has_weapon and not _had_weapon:
		for i in 9: if str(Game.hotbar[i]).begins_with("weapon:"): Game.select(i); break
	_had_weapon = has_weapon

func _build_cores() -> void:
	var v := ModeUi.box(self, "score", 2)
	_ui_box = ModeUi.panel_of(v)
	var h := UIKit.hbox(22); v.add_child(h)
	for t in [1, 2]:
		var cell := UIKit.hbox(8); h.add_child(cell)
		var col := Palette.team(t)
		cell.add_child(Marks.team_icon(t, col, 22))
		cell.add_child(UIKit.label("%s core" % PlayerInfo.TEAM_NAMES[t], 22, col))
		var bar := ProgressBar.new(); bar.max_value = CORE_HP; bar.show_percentage = false
		bar.custom_minimum_size = Vector2(96, 14); bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("fill", BYTheme.box(col, 2)); cell.add_child(bar)
		var n := UIKit.label(str(CORE_HP), 26, col); n.custom_minimum_size.x = 34; cell.add_child(n)
		_ui_cells[t] = {"cell": cell, "bar": bar, "num": n}
		var pts := world.map.points("core_%d" % t)
		if pts.is_empty(): continue
		var m := mark3d(Marks.Kind.GOAL, "ENEMY CORE", 0.05)   # _process sets the kind and the words for whoever looks
		world.add_child(m); m.global_position = Vector3((pts[0] as Vector3).floor()) + Vector3(1.0, 3.2, 1.0)
		_marks[t] = m
