class_name MxClient
extends CanvasLayer
## Client side of the mode extras: applies the movement numbers, fog and giant props of the active twists, shows the twist
## chips, the Game Master badge (fair play) and the Game Master's action bar, the rule ballot, the awards vote and the podium
## of a challenge night, and plays the one-shot effects (warning rings, spotlight, slow motion). Every panel can be clicked or
## tapped; the keys are F5 to F8 for the ballot and 1 to 0, -, =, [ and ] for the Game Master (all InputMap actions).
const GM_KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL, KEY_BRACKETLEFT, KEY_BRACKETRIGHT]
const GM_LABELS := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=", "[", "]"]
const VIOLET := Color(0.74, 0.62, 1.0)
const TIMED_NAMES := {"low_gravity": "Moon gravity", "slippery": "Ice floor", "fog": "Fog bank", "double_speed": "Adrenaline"}

var mode: RoundMode
var world: World
var _mx := {}
var _state := {}                  ## the whole mode state (the result of the round is in it)
var _at := 0                      ## msec when the last state arrived (countdowns run from there)
var _root: Control
var _rail: VBoxContainer
var _ballot_box: PanelContainer
var _ballot_title: Label
var _ballot_list: VBoxContainer
var _awards_box: PanelContainer
var _awards_list: VBoxContainer
var _gm_bar: PanelContainer
var _gm_buttons: Array[Button] = []
var _announce_box: PanelContainer
var _announce_edit: LineEdit
var _podium: Control
var _sigs := {}
var _free := false
var _env: Environment
var _fog_on := false
var _fog_orig := {}
var _giant_hooked := false

static func attach(m: RoundMode) -> void:
	if m.world == null: return
	var c := MxClient.new(); c.name = "MxClient"; c.mode = m; c.world = m.world
	m.world.add_child(c)

## Slow motion for everybody, in real seconds.
static func slow_motion(_from: Node, scale: float, seconds: float) -> void:
	Engine.time_scale = scale
	(Engine.get_main_loop() as SceneTree).create_timer(seconds, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

func _ready() -> void:
	layer = 9
	_bind_actions()
	_build()
	Net.on_client(MxMsg.FX, _fx)
	Game.mode_state_changed.connect(_on_state)
	if not Game.mode_state.is_empty(): _on_state(Game.mode_state)

func _exit_tree() -> void:
	PMsg.set_mods([1.0, 1.0, 1.0, 1.0])
	Engine.time_scale = 1.0
	if _free: Engine.set_meta("ui_modal", false)

func _bind_actions() -> void:
	for i in 4: _bind("ballot_%d" % (i + 1), KEY_F5 + i)
	for i in GM_KEYS.size(): _bind("gm_%d" % (i + 1), GM_KEYS[i])

func _bind(action: String, key: int) -> void:
	if InputMap.has_action(action): return
	InputMap.add_action(action)
	var e := InputEventKey.new(); e.physical_keycode = key as Key
	InputMap.action_add_event(action, e)

# --- building ------------------------------------------------------------------------------------------------
func _build() -> void:
	_root = Control.new(); _root.theme = BYTheme.build(); UIKit.full_rect(_root); _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_rail = UIKit.vbox(6); _rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ModeUi.place(self, "left", _rail): _rail.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN   # the slots of the screen (m2)
	else: _root.add_child(_rail)
	_ballot_box = _side_panel(); _ballot_box.visible = false
	var bv := UIKit.vbox(8); _ballot_box.add_child(bv)
	_ballot_title = UIKit.label("", 26, BYTheme.AMBER, "Display")
	_ballot_list = UIKit.vbox(6)
	bv.add_child(_ballot_title); bv.add_child(_ballot_list)
	_awards_box = _side_panel(); _awards_box.visible = false
	_awards_list = UIKit.vbox(6); _awards_box.add_child(_awards_list)
	_build_gm_bar()
	_build_announce()
	var top := CanvasLayer.new(); top.layer = 11; add_child(top)   # above the end screen: the podium replaces it
	_podium = Control.new(); _podium.theme = BYTheme.build(); UIKit.full_rect(_podium); _podium.mouse_filter = Control.MOUSE_FILTER_IGNORE; _podium.visible = false
	top.add_child(_podium)

func _side_panel() -> PanelContainer:
	var p := UIKit.panel("Hud")
	p.custom_minimum_size = Vector2(340, 0)
	if ModeUi.place(self, "right", p): p.size_flags_horizontal = Control.SIZE_SHRINK_END
	else: _root.add_child(p)
	return p

func _build_gm_bar() -> void:
	_gm_bar = UIKit.panel("Hud")
	var g := GridContainer.new(); g.columns = 5
	g.add_theme_constant_override("h_separation", 6); g.add_theme_constant_override("v_separation", 6)
	_gm_bar.add_child(g)
	for i in MxGm.ACTIONS.size():
		var b := UIKit.button("", "", _gm_press.bind(i))
		b.custom_minimum_size = Vector2(120, 50)
		b.add_theme_font_size_override("font_size", 17)
		b.tooltip_text = str(MxGm.ACTIONS[i].hint)
		g.add_child(b); _gm_buttons.append(b)
	_gm_bar.visible = false
	if not ModeUi.place(self, "warn", _gm_bar): _root.add_child(_gm_bar)

func _build_announce() -> void:
	_announce_box = UIKit.panel("Hud")
	_announce_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE, 0)
	_announce_box.grow_horizontal = Control.GROW_DIRECTION_BOTH; _announce_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_announce_box.custom_minimum_size = Vector2(620, 0)
	var v := UIKit.vbox(8); _announce_box.add_child(v)
	v.add_child(UIKit.caps("Announcement to the whole server (Enter sends, Esc cancels)"))
	_announce_edit = UIKit.line_edit("What do you want to say?", "", 60)
	_announce_edit.text_submitted.connect(func(t: String):
		if t.strip_edges() != "": Net.to_server(MxMsg.GM_ACT, ["announce", t])
		_close_announce())
	v.add_child(_announce_edit)
	_announce_box.visible = false
	_root.add_child(_announce_box)

# --- state ---------------------------------------------------------------------------------------------------------
func _on_state(s: Dictionary) -> void:
	_mx = s.get("mx", {})
	if _mx.is_empty(): return
	_at = Time.get_ticks_msec()
	PMsg.set_mods(_mx.mods)
	_set_fog(bool(_mx.get("fog", false)))
	if "giant_props" in _mx.mut: _grow_props()
	_refresh_rail(s)
	_refresh_ballot()
	_refresh_awards()
	_refresh_gm()
	_refresh_podium(s)
	if not _wants_mouse() and _free: _free_mouse(false)

func _left(seconds: float) -> float: return maxf(0.0, seconds - (Time.get_ticks_msec() - _at) / 1000.0)

func _i_am_gm() -> bool: return _mx.has("gm") and int(_mx.gm.peer) == Net.my_id()

func _wants_mouse() -> bool:
	return _mx.has("ballot") or bool(_mx.get("awards", {}).get("voting", false)) or _i_am_gm() or _announce_box.visible

func _refresh_rail(s: Dictionary) -> void:
	var sig := str([_mx.mut, _mx.get("timed", []), _mx.get("gm"), _mx.get("night")]).md5_text()
	if _sigs.get("rail") == sig: return
	_sigs["rail"] = sig
	for c in _rail.get_children(): c.queue_free()
	for id: String in _mx.mut:
		_rail.add_child(_chip("TWIST", Mutators.title(id), Mutators.blurb(id) if _mx.mut.size() <= 2 else "", BYTheme.AMBER))
	for id: String in _mx.get("timed", []):
		_rail.add_child(_chip("GAME MASTER", TIMED_NAMES.get(id, id), "", VIOLET))
	if _mx.has("gm"):
		var g: Dictionary = _mx.gm
		var last := "Nothing used yet" if int(g.used) == 0 else "%d used. Last: %s" % [g.used, g.last]
		_rail.add_child(_chip("GAME MASTER - FAIR PLAY", str(g.name), "Not playing. Every action is announced.\n" + last, VIOLET))
	if _mx.has("night"):
		var n: Dictionary = _mx.night
		var rows := ""
		for e: Array in (n.standings as Array).slice(0, 5): rows += "%s  %d\n" % [e[0], e[1]]
		_rail.add_child(_chip("CHALLENGE NIGHT", "Round %d of %d" % [n.round, n.of], rows.strip_edges() + ("\nNext: %s" % n.next if n.has("next") else ""), BYTheme.AMBER))

func _chip(kicker: String, title: String, body: String, color: Color) -> PanelContainer:
	var p := UIKit.panel("Hud"); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = Vector2(250, 0)
	var v := UIKit.vbox(1); p.add_child(v)
	v.add_child(UIKit.caps(kicker, color))
	v.add_child(UIKit.label(title, 24, BYTheme.TEXT, "Display"))
	if body != "":
		var m := UIKit.muted(body, 16); m.custom_minimum_size.x = 250
		v.add_child(m)
	for c in v.get_children(): (c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

# --- ballot ---------------------------------------------------------------------------------------------------------
func _refresh_ballot() -> void:
	var b: Dictionary = _mx.get("ballot", {})
	_ballot_box.visible = not b.is_empty()
	if b.is_empty(): _sigs.erase("ballot"); return
	var sig := str([b.options, b.counts, _my_ballot])
	if _sigs.get("ballot") == sig: return
	_sigs["ballot"] = sig
	for c in _ballot_list.get_children(): c.queue_free()
	for i in (b.options as Array).size():
		var id: String = b.options[i]
		var label := "Keep the rules" if id == "" else Mutators.title(id)
		var key := KeyNames.key(KEY_F5 + i)
		var btn := UIKit.button("%s   %s   (%d)" % [key, label, b.counts[i]], "Primary" if i == _my_ballot else "", _ballot_vote.bind(i))
		btn.tooltip_text = Mutators.blurb(id)
		btn.custom_minimum_size.y = 50
		_ballot_list.add_child(btn)
	var hint := UIKit.muted("Press %s to use the mouse, or tap." % KeyNames.key(int(Config.setting("bind_vote", InputSetup.KEYS.vote))), 16)
	_ballot_list.add_child(hint)

var _my_ballot := -1

func _ballot_vote(i: int) -> void:
	_my_ballot = i; _sigs.erase("ballot")
	Net.to_server(MxMsg.BALLOT_VOTE, [i])
	_refresh_ballot()

# --- awards ---------------------------------------------------------------------------------------------------------
func _refresh_awards() -> void:
	var a: Dictionary = _mx.get("awards", {})
	_awards_box.visible = not a.is_empty()
	if a.is_empty(): _sigs.erase("awards"); return
	var sig := str(a)
	if _sigs.get("awards") == sig: return
	_sigs["awards"] = sig
	for c in _awards_list.get_children(): c.queue_free()
	_awards_list.add_child(UIKit.label("Contraption awards", 28, BYTheme.AMBER, "Display"))
	for l: String in a.lines: _awards_list.add_child(UIKit.muted(l, 19))
	if bool(a.voting):
		_awards_list.add_child(UIKit.caps("Best build - one vote, not for yourself"))
		for i in (a.cands as Array).size():
			var c: Array = a.cands[i]
			if int(c[0]) == Net.my_id(): continue
			var btn := UIKit.button("%s   (%d)" % [c[1], a.counts[i]], "Primary" if int(c[0]) == _my_award else "", _award_vote.bind(int(c[0])))
			btn.custom_minimum_size.y = 46
			_awards_list.add_child(btn)

var _my_award := -1

func _award_vote(peer: int) -> void:
	_my_award = peer; _sigs.erase("awards")
	Net.to_server(MxMsg.AWARD_VOTE, [peer])

# --- game master ----------------------------------------------------------------------------------------------------
func _refresh_gm() -> void:
	_gm_bar.visible = _i_am_gm()
	if not _gm_bar.visible and _announce_box.visible: _close_announce()

func _gm_cd(id: String) -> float:
	return _left(float(_mx.get("gm", {}).get("cd", {}).get(id, 0.0)))

func _gm_press(i: int) -> void:
	if not _i_am_gm(): return
	var a: Dictionary = MxGm.ACTIONS[i]
	if _gm_cd(a.id) > 0.0: Sfx.play("error"); return
	if a.id == "announce": _open_announce(); return
	Net.to_server(MxMsg.GM_ACT, [a.id, ""])

func _open_announce() -> void:
	_announce_box.visible = true; _free_mouse(true)
	_announce_edit.text = ""; _announce_edit.grab_focus()

func _close_announce() -> void:
	_announce_box.visible = false; _announce_edit.release_focus()
	if not _wants_mouse() or _i_am_gm(): _free_mouse(false)

func _free_mouse(on: bool) -> void:
	_free = on
	Engine.set_meta("ui_modal", on)

func _unhandled_key_input(e: InputEvent) -> void:
	if not e.is_pressed() or e.is_echo(): return
	var can_press := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _free
	if _announce_box.visible:
		if e.is_action_pressed("menu"): _close_announce(); get_viewport().set_input_as_handled()
		return
	if _free and e.is_action_pressed("menu"):
		_free_mouse(false); get_viewport().set_input_as_handled(); return
	if not can_press: return
	if e.is_action_pressed("vote") and _wants_mouse():
		_free_mouse(not _free); return
	for i in 4:
		if e.is_action_pressed("ballot_%d" % (i + 1)) and _mx.has("ballot") and i < (_mx.ballot.options as Array).size():
			_ballot_vote(i); return
	if _i_am_gm():
		for i in MxGm.ACTIONS.size():
			if e.is_action_pressed("gm_%d" % (i + 1)): _gm_press(i); return

func _process(_dt: float) -> void:
	if _mx.is_empty(): return
	if _ballot_box.visible:
		_ballot_title.text = "RULE BALLOT   %d s" % ceili(_left(float(_mx.ballot.left)))
	if _gm_bar.visible:
		for i in _gm_buttons.size():
			var a: Dictionary = MxGm.ACTIONS[i]
			var cd := _gm_cd(a.id)
			_gm_buttons[i].text = "%s  %s" % [GM_LABELS[i], a.name] if cd <= 0.0 else "%s  %d s" % [a.name, ceili(cd)]
			_gm_buttons[i].disabled = cd > 0.0

# --- podium of a challenge night ------------------------------------------------------------------------------------------
func _refresh_podium(_s: Dictionary) -> void:
	_state = _s
	var n: Dictionary = _mx.get("night", {})
	var show := bool(n.get("final", false))
	_podium.visible = show
	if not show: _sigs.erase("podium"); return
	var sig := str(n)
	if _sigs.get("podium") == sig: return
	_sigs["podium"] = sig
	for c in _podium.get_children(): c.queue_free()
	var dim := ColorRect.new(); dim.color = Color(0.02, 0.025, 0.035, 0.97); UIKit.full_rect(dim); dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_podium.add_child(dim)
	var p := UIKit.panel(); p.custom_minimum_size = Vector2(760, 0); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.centered(_podium, p)
	var v := UIKit.vbox(12); p.add_child(v)
	var t := UIKit.label("Challenge night", 54, BYTheme.AMBER, "Display"); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var res: Dictionary = _state.get("result", {})
	if not res.is_empty():
		var rl := UIKit.muted("Last round: %s %s" % [res.get("title", ""), res.get("text", "")], 20); rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(rl)
	var rows: Array = n.standings
	var stage := UIKit.hbox(18); stage.alignment = BoxContainer.ALIGNMENT_CENTER; stage.size_flags_vertical = Control.SIZE_SHRINK_END
	var order := [1, 0, 2]
	var heights := [120.0, 190.0, 90.0]
	var colors := [Color(0.95, 0.74, 0.28), Color(0.75, 0.78, 0.82), Color(0.78, 0.52, 0.32)]   # by rank: gold, silver, bronze
	for k in 3:
		var rank: int = order[k]
		var col := UIKit.vbox(4); col.alignment = BoxContainer.ALIGNMENT_END; col.custom_minimum_size = Vector2(200, 280)
		if rank < rows.size():
			var nm := UIKit.label(str(rows[rank][0]), 28, BYTheme.TEXT, "Display"); nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var pt := UIKit.label("%d points" % rows[rank][1], 20, BYTheme.MUTED); pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			col.add_child(nm); col.add_child(pt)
		var block := ColorRect.new(); block.color = colors[rank]; block.custom_minimum_size = Vector2(200, heights[k])
		var place := UIKit.label(str(rank + 1), 54, Color(0.1, 0.1, 0.12), "Display"); place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		block.add_child(place); place.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 6)
		col.add_child(block); stage.add_child(col)
	v.add_child(stage)
	if rows.size() > 3:
		var rest := ""
		for i in range(3, mini(rows.size(), 6)): rest += "%d. %s  %d\n" % [i + 1, rows[i][0], rows[i][1]]
		var r := UIKit.muted(rest.strip_edges(), 19); r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(r)
	var best: Array = n.get("best", [])
	if not best.is_empty():
		v.add_child(UIKit.caps("The best moments of the night"))
		for l: String in best: v.add_child(UIKit.label(l, 20))
	var plaque := UIKit.muted("A plaque with tonight's result goes up at the spawn of this server's Sandbox.", 17)
	plaque.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(plaque)

# --- fog and giant props ------------------------------------------------------------------------------------------------
func _find_env() -> Environment:
	for c in world.get_children(): if c is GfxEnv: return (c as GfxEnv).env
	return null

func _set_fog(on: bool) -> void:
	if on == _fog_on: return
	_fog_on = on
	if _env == null: _env = _find_env()
	if _env == null: return
	if on:
		_fog_orig = {"b": _env.fog_depth_begin, "e": _env.fog_depth_end, "c": _env.fog_depth_curve, "l": _env.fog_light_color}
		_env.fog_light_color = Color(0.72, 0.75, 0.8)
	var tw := create_tween().set_parallel()
	tw.tween_property(_env, "fog_depth_begin", 1.0 if on else float(_fog_orig.get("b", 260.0)), 1.0)
	tw.tween_property(_env, "fog_depth_end", 26.0 if on else float(_fog_orig.get("e", 3600.0)), 1.0)
	tw.tween_property(_env, "fog_depth_curve", 1.0 if on else float(_fog_orig.get("c", 1.25)), 1.0)
	if not on and _fog_orig.has("l"): tw.chain().tween_callback(func(): _env.fog_light_color = _fog_orig.l)

func _grow_props() -> void:
	for pr: Prop in world.props.props.values(): if is_instance_valid(pr): MxProps.scale_prop(pr, MxRules.GIANT, false)
	if not _giant_hooked:
		_giant_hooked = true
		world.props.prop_added.connect(func(pr: Prop): if "giant_props" in _mx.get("mut", []): MxProps.scale_prop(pr, MxRules.GIANT, false))

# --- one-shot effects ---------------------------------------------------------------------------------------------------------
func _fx(d: Array) -> void:
	match str(d[0]):
		"gm":
			_say(str(d[1]), VIOLET); Sfx.play("toggle")
		"warn": _ring(d[3], float(d[4]), float(d[5]), str(d[1]) == "good")
		"spot": _spotlight(int(str(d[1])), float(d[2]))
		"slow":
			slow_motion(self, float(d[5]), float(d[2])); _say("Slow motion", Color(0.6, 0.85, 1.0))

func _say(text: String, color: Color) -> void: ModeUi.note("mx_say", text, color, 3.6, Marks.Kind.USABLE)

func _ring(pos: Vector3, radius: float, delay: float, good: bool) -> void:
	var m := MeshInstance3D.new(); var t := TorusMesh.new()
	t.inner_radius = radius - 0.18; t.outer_radius = radius; t.rings = 48
	m.mesh = t
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.45, 1.0, 0.55, 0.9) if good else Color(1.0, 0.3, 0.25, 0.9)
	m.material_override = mat; m.scale = Vector3(1, 0.1, 1); m.position = pos + Vector3.UP * 0.15
	world.add_child(m)
	var tw := m.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.25, delay * 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(mat, "albedo_color:a", 0.95, delay * 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(m.queue_free)
	Sfx.play("countdown", pos)

class Spot extends Node3D:
	var world: World
	var peer := 0
	var left := 10.0
	func _process(dt: float) -> void:
		left -= dt
		var n: Node3D = world.players.node_of(peer) if world != null and world.players != null else null
		if n != null: global_position = n.global_position
		scale = Vector3.ONE * clampf(left * 2.0, 0.0, 1.0)
		if left <= 0.0: queue_free()

func _spotlight(peer: int, seconds: float) -> void:
	var s := Spot.new(); s.world = world; s.peer = peer; s.left = seconds
	var beam := MeshInstance3D.new(); var c := CylinderMesh.new()
	c.top_radius = 0.2; c.bottom_radius = 1.7; c.height = 16.0; c.radial_segments = 24
	beam.mesh = c; beam.position.y = 8.0
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.96, 0.8, 0.16); mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = mat; s.add_child(beam)
	var light := SpotLight3D.new(); light.position.y = 16.0; light.rotation_degrees.x = -90.0
	light.spot_range = 22.0; light.spot_angle = 14.0; light.light_energy = 7.0; light.shadow_enabled = false
	s.add_child(light)
	world.add_child(s)
