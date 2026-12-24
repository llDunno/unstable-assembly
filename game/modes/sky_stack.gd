class_name SkyStack
extends RoundMode
## OWNER E. Sky Stack: every player gets an 8x8 pad (6x6 until beta 4; map points "pads" are the min corners at floor level) and a
## timed stream of random props dropped above it. Physgun and 3 welds only, no freezing (props are unfrozen
## every 0.25 s), blocks and spawning are off. The last 10 s are an earthquake of server impulses. Score =
## height in decimetres of the highest prop connected to your pad by contact or welds. Solo: beat the par
## height; the personal best is stored in user://skystack_best.cfg.
const PAD_CELLS := 8              ## the pads of the maps (maps/stackpads.gd, maps/topout.gd) are this many blocks square
const PAD := 8.0
const PAR := 6.0
const MAX_WELDS := 3
const SHAKE_SECONDS := 10.0
const STREAM := ["city_box_a", "proto_barrel_a", "proto_pallet_small", "furniture_table_medium", "kitchen_crate", "dungeon_barrel_small", "proto_table_medium", "city_box_b"]
var heights := {}                 ## peer -> metres
var _pads: Array[Vector3] = []
var _stream_t := 1.0
var _measure_t := 0.0
var _thaw_t := 0.0
var _shake_t := 0.0
var _shaking := false
var _owned := {}                  ## peer -> Array of pids spawned by the stream
# client
var _ui_box: Control
var _ui_l: Label
var _ui_sub: Label

func title() -> String: return "Sky Stack"
func description() -> String: return "Stack the falling props as high as you can."
func min_players() -> int: return 1
func supports_solo() -> bool: return true
func decide_solo() -> bool: return members().size() == 1
func play_seconds() -> float: return 300.0 if tower() else 150.0 + SHAKE_SECONDS

## V3 One Shared Tower is in force (it steps aside for a lone player).
func tower() -> bool: return rv != null and rv.applies()

func start() -> void:
	for v in world.map.points("pads"): _pads.append(v)
	if _pads.is_empty():
		for i in 12: _pads.append(Vector3(10.0 + i * (PAD + 4.0), 8.0, 20.0))   # the fallback: a row, with a gap of 4 m between the pads
	objective = "Stack props on your pad"

func pad_of(p: PlayerInfo) -> int: return p.meta.get("pad", -1)
func pad_center(p: PlayerInfo) -> Vector3: return _pads[pad_of(p)] + Vector3(PAD * 0.5, 0, PAD * 0.5)

func joined(p: PlayerInfo) -> void:
	var used := members().filter(func(o): return o != p).map(func(o: PlayerInfo): return o.meta.get("pad", -1))
	for i in _pads.size():
		if i not in used: p.meta["pad"] = i; return
	p.meta["pad"] = randi() % _pads.size()

func pick_spawn(p: PlayerInfo) -> Transform3D:
	if tower(): return (rv as RvTower).spawn_for(p)
	return pick_spawn_stock(p)

func pick_spawn_stock(p: PlayerInfo) -> Transform3D:
	if pad_of(p) < 0: return super.pick_spawn(p)
	return Transform3D(Basis(Vector3.UP, PI), _pads[pad_of(p)] + Vector3(PAD * 0.5, 0.1, 1.3))

func spawned(p: PlayerInfo) -> void: Game.set_loadout(p, get_loadout(p))
func rule_loadout(p: PlayerInfo) -> Array:
	if tower(): return (rv as RvTower).loadout(p)
	return ["tool:physgun", "tool:weld"]
func rule_can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return false
func rule_can_spawn_prop(_p: PlayerInfo, _prop_id: String, _pos: Vector3) -> bool: return false
func allows_spawning(_p: PlayerInfo = null) -> bool: return false
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return false
func rule_can_damage(_att: PlayerInfo, _vic: PlayerInfo) -> bool: return false
func rule_respawn_delay(_p: PlayerInfo) -> float: return 1.0
func rule_can_use_tool(p: PlayerInfo, tool: String, prop: Node) -> bool:
	if tower(): return (rv as RvTower).can_use_tool(p, tool, prop)
	if phase != Phase.PLAY: return false
	if tool == "physgun": return true
	return tool == "weld" and welds_used(p) < MAX_WELDS

## Welds in use: each group of connected props of the player counts size - 1.
func welds_used(p: PlayerInfo) -> int:
	var seen := {}; var n := 0
	for pr: Prop in _props_of(p.id):
		if seen.has(pr.pid): continue
		var grp: Array = world.constraints.connected_props(pr.pid)
		for g in grp: seen[g] = true
		n += maxi(0, grp.size() - 1)
	return n

func _props_of(peer: int) -> Array:
	var out := []
	for pr: Prop in world.props.props.values():
		if is_instance_valid(pr) and pr.owner_peer == peer: out.append(pr)
	return out

func solo_setup() -> void: objective = "Beat the par of %.1f m" % PAR
func last_ten_text() -> String: return ""   # the earthquake of the last ten seconds is its own warning

func play_started() -> void:
	objective = "Props fall onto your pad: grab and stack them" if solo else "Stack the props that fall on your pad. Highest stack wins"
	_loadouts(); push_state()

func _loadouts() -> void:
	for p: PlayerInfo in members(): Game.set_loadout(p, get_loadout(p))

func tick(dt: float) -> void:
	if phase != Phase.PLAY or tower(): return
	_stream_t -= dt; _measure_t -= dt; _thaw_t -= dt
	if time_left <= sc(SHAKE_SECONDS) and not _shaking:
		_shaking = true; objective = "EARTHQUAKE!"; push_state()
		Game.announce("Earthquake!", Color(1, 0.4, 0.3), 2.5); _sfx("explode")
	if _shaking:
		_shake_t -= dt
		if _shake_t <= 0.0: _shake_t = 0.25; _shake()
	elif _stream_t <= 0.0:
		_stream_t = sc(7.0)
		for p: PlayerInfo in members(): _drop_for(p)
	if _thaw_t <= 0.0:
		_thaw_t = 0.25
		for pr: Prop in world.props.props.values():
			if is_instance_valid(pr) and pr.owner_peer > 0 and pr.user_frozen: world.props.set_user_frozen(pr, false)
	if _measure_t <= 0.0:
		_measure_t = 0.5; _score_all()

func _drop_for(p: PlayerInfo) -> void:
	if pad_of(p) < 0: return
	var h: float = heights.get(p.id, 0.0)
	var pos := pad_center(p) + Vector3(randf_range(-2.0, 2.0), maxf(7.0, h + 5.0), randf_range(-2.0, 2.0))
	var pr := world.props.spawn(STREAM.pick_random(), Transform3D(Basis(Vector3.UP, randf() * TAU), pos), p.id, false)
	if pr == null: return
	pr.contact_monitor = true; pr.max_contacts_reported = 12
	_owned.get_or_add(p.id, []).append(pr.pid)
	_sfx("spawn", p.id)

func _shake() -> void:
	for pr: Prop in world.props.props.values():
		if not is_instance_valid(pr) or pr.owner_peer <= 0: continue
		pr.sleeping = false
		pr.apply_central_impulse(Vector3(randf_range(-1, 1), 0.3, randf_range(-1, 1)) * pr.mass * 2.2)
		pr.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * pr.mass * 0.4)

# --- measuring -----------------------------------------------------------------------------------------
func _extent_y(pr: Prop) -> float:
	var s := Registry.prop_size(pr.def_id) * 0.5
	var b := pr.global_transform.basis
	return absf(b.x.y) * s.x + absf(b.y.y) * s.y + absf(b.z.y) * s.z

## Height in metres above the pad of the highest prop connected to it.
func measure(p: PlayerInfo) -> float:
	if pad_of(p) < 0: return 0.0
	var corner := _pads[pad_of(p)]
	var mine := {}
	for pr: Prop in _props_of(p.id):
		mine[pr.pid] = pr
		if not pr.contact_monitor: pr.contact_monitor = true; pr.max_contacts_reported = 12
	var open := []; var seen := {}
	for pr: Prop in mine.values():
		var q := pr.global_position
		if q.x > corner.x - 0.5 and q.x < corner.x + PAD + 0.5 and q.z > corner.z - 0.5 and q.z < corner.z + PAD + 0.5 \
				and q.y - _extent_y(pr) <= corner.y + 0.45:
			open.append(pr.pid); seen[pr.pid] = true
	var top := 0.0
	while not open.is_empty():
		var pid: int = open.pop_back()
		var pr: Prop = mine[pid]
		top = maxf(top, pr.global_position.y + _extent_y(pr) - corner.y)
		var nb: Array = world.constraints.connected_props(pid).duplicate()
		if pr.contact_monitor:
			for o: Node in pr.get_colliding_bodies(): if o is Prop: nb.append(o.pid)
		for n in nb:
			if mine.has(n) and not seen.has(n): seen[n] = true; open.append(n)
	return maxf(0.0, top)

func _score_all() -> void:
	for p: PlayerInfo in members():
		var h := measure(p)
		heights[p.id] = h
		var sc_dm := roundi(h * 10.0)
		if sc_dm != p.score:
			p.score = sc_dm; Game.push_info(p); _event("score", {"peer": p.id, "score": p.score})

func time_up() -> void:
	if tower(): (rv as RvTower).time_up(); return
	_score_all()
	var ms := members()
	if ms.is_empty(): end_round({"title": "Round over", "text": "", "winners": []}); return
	if solo:
		var p: PlayerInfo = ms[0]
		var h: float = heights.get(p.id, 0.0)
		var best := _best()
		var note := ""
		if h > best: _save_best(h); note = " New personal best!"
		end_round({"title": "Height %.1f m" % h, "text": ("Par %.1f m, best %.1f m." % [PAR, maxf(best, h)]) + note,
			"winners": [p.id] if h >= PAR else []}); return
	var top := 0
	for p: PlayerInfo in ms: top = maxi(top, p.score)
	var w := ms.filter(func(p: PlayerInfo): return p.score == top and top > 0).map(func(p: PlayerInfo): return p.id)
	var names := ", ".join(w.map(func(i): return Game.players[i].name))
	end_round({"title": wins_title(w.map(func(i): return Game.players[i].name), true) if not w.is_empty() else "Nobody stacked anything",
		"text": "Highest stack %.1f m" % (top / 10.0), "winners": w})

func _best() -> float:
	var cf := ConfigFile.new()
	return float(cf.get_value("best", "height", 0.0)) if cf.load("user://skystack_best.cfg") == OK else 0.0

func _save_best(h: float) -> void:
	if Config.args.has("no-save"): return
	var cf := ConfigFile.new(); cf.set_value("best", "height", h); cf.save("user://skystack_best.cfg")

func state() -> Dictionary:
	var s := super()
	s["par"] = PAR; s["heights"] = heights.duplicate(); s["solo"] = solo
	return s

# --- client: how high you are ----------------------------------------------------------------------------------
## The stack was only a number in the Tab list. One panel under the banner: your height, and what to beat (the par when alone, else the best
## of the others). Everyone's score is their height in decimetres, which the player info already carries. The shared tower has its own panel.
func _process(_dt: float) -> void:
	if PUtil.no_visuals() or world == null: return
	if _ui_box == null: _build_height()
	var me := Game.me()
	var rv_on: bool = Game.mode_state.get("rv", {}).get("on", false) and not Game.mode_state.get("rv", {}).is_empty()
	_ui_box.visible = phase == Phase.PLAY and me != null and not rv_on
	if not _ui_box.visible: return
	_ui_l.text = "Your stack  %.1f m" % (me.score / 10.0)
	if bool(Game.mode_state.get("solo", false)):
		var par: float = float(Game.mode_state.get("par", PAR))
		_ui_sub.text = "Par %.1f m: reached" % par if me.score / 10.0 >= par else "Par %.1f m" % par
	else:
		var best: PlayerInfo = null
		for p: PlayerInfo in Game.players.values():
			if p.ready and p.id != me.id and (best == null or p.score > best.score): best = p
		if best == null: _ui_sub.text = ""
		elif me.score >= best.score and me.score > 0: _ui_sub.text = "You lead"
		else: _ui_sub.text = "Highest: %s %.1f m" % [best.name, best.score / 10.0]
	_ui_sub.visible = _ui_sub.text != ""

func _build_height() -> void:
	var v := ModeUi.box(self, "score", 1)
	_ui_box = ModeUi.panel_of(v)
	var h := UIKit.hbox(10); v.add_child(h)
	h.add_child(Marks.icon(Marks.Kind.GOAL, 24))
	_ui_l = UIKit.label("", 28, BYTheme.TEXT, "Display"); h.add_child(_ui_l)
	_ui_sub = UIKit.label("", 20, BYTheme.MUTED); v.add_child(_ui_sub)
