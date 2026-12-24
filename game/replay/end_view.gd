class_name EndView
extends CanvasLayer
## OWNER H. The 8 s highlight on the end screen: the best moment of the round, replayed from the recording in its own 3D
## world behind the scores and the vote (this layer sits just under the interface layer). Silent, loops until the next round.
const SECONDS := 8.0
var _port: SubViewportContainer
var _vp: SubViewport
var _stage: ReplayStage
var _rig := ClipSpec.Rig.new()
var _spec := {}
var _t := 0.0
var _label: Control   ## the plate with the name of the moment: in the left rail of the screen, clear of the result chip and the end panel
var _root_3d_was := false

func _init() -> void:
	layer = 9; name = "EndView"

## best: {data: ReplayData, kind, text, pos, peers, t}
func show_highlight(best: Dictionary) -> void:
	var d: ReplayData = best.data
	_port = SubViewportContainer.new(); _port.stretch = true
	_port.set_anchors_preset(Control.PRESET_FULL_RECT); _port.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_port)
	_vp = SubViewport.new(); _vp.own_world_3d = true; _vp.handle_input_locally = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_port.add_child(_vp)
	_stage = ReplayStage.new(); _vp.add_child(_stage)
	_stage.setup(d, "share")
	_stage.sound = false
	_stage.hide_names = ReplayRecorder.hide_names_default()
	_stage.voxels.radius = 70.0
	_stage.voxels.focus = best.pos
	_spec = ClipSpec.default(d)
	var tc: float = best.t
	_spec["in"] = clampf(tc - SECONDS * 0.5, d.t_start(), d.t_end()); _spec["out"] = minf(float(_spec["in"]) + SECONDS, d.t_end())
	if float(_spec["out"]) - float(_spec["in"]) < SECONDS - 0.5: _spec["in"] = maxf(d.t_start(), float(_spec["out"]) - SECONDS)
	var peers: Array = best.get("peers", [])
	if not peers.is_empty() and Game.players.has(int(peers[0])):
		_spec.camera = "follow_player"; _spec.target = int(peers[0])
	else:
		_spec.camera = "orbit"
		var p: Vector3 = best.pos
		_spec.orbit = {"center": [p.x, p.y, p.z], "radius": 11.0, "height": 4.0, "speed": 14.0}
	_stage.seek(float(_spec["in"]))
	_t = float(_spec["in"])
	_label = _make_label(best.text)
	_root_3d_was = get_tree().root.disable_3d
	get_tree().root.disable_3d = true     # the live world is hidden behind this layer: do not draw it twice

## A plate in the toast slot (the top of the left rail): the centre column belongs to the banner, the You win / You lose chip and the end panel.
## Without a screen (tests without the interface) it falls back to a label at the top centre.
func _make_label(text: String) -> Control:
	var scr := GameScreen.current
	if scr == null:
		var l := UIKit.label("HIGHLIGHT REPLAY   %s" % text, 30, BYTheme.AMBER, "Outlined")
		l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 0)
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		l.offset_top = 100
		add_child(l)
		return l
	var p := UIKit.panel("Hud"); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UIKit.vbox(2); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.add_child(v)
	v.add_child(UIKit.caps("Highlight replay", BYTheme.AMBER))
	var t := UIKit.label(text, 22)
	var w := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 4.0
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = minf(w, maxf(120.0, scr.size.x * GameScreen.RAIL - 28.0))
	v.add_child(t)
	scr.adopt("toast", p)
	return p

func _process(dt: float) -> void:
	if _stage == null: return
	_t += dt
	if _t > float(_spec["out"]):
		_t = float(_spec["in"]); _stage.seek(_t)
	_stage.advance(_t)
	_stage.voxels.pump(4, 3000)
	var c := _rig.evaluate(_spec, _stage, _t, dt)
	_stage.cam.global_transform = c.xf
	_stage.cam.fov = c.fov

func _exit_tree() -> void:
	if _label != null and is_instance_valid(_label) and _label.get_parent() != self: _label.queue_free()   # the plate lives in the screen, not in this layer
	if get_tree() != null: get_tree().root.disable_3d = _root_3d_was
