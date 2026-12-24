class_name V4BaseView
extends Node3D
## Client side of Turncoat's "The Base Turns On You": the console panel a saboteur gets at the hidden terminal (three buttons, tappable), a line when
## the base is used against the crew, and the turrets: their sensor glows and their head follows the nearest player while they are armed.
var mode: Node
var _root: Control
var _scr: GameScreen
var _panel: PanelContainer
var _head: Label
var _rows: VBoxContainer
var _info: Label
var _toast: Label
var _toast_until := 0.0
var _data: Array = []
var _powered := false
var _gap := 0.0
var _open := false
var _grid := {}
var _armed := false
var _turrets: Array = []
var _eyes := {}
var _aim := {}   ## turret prop id -> [point it shot at, seconds on the clock until the head keeps looking there]
var _console := Vector3.ZERO
const CLOSE_AT := 7.0   ## the panel closes when the saboteur walks this far from the console

func _ready() -> void:
	name = "V4BaseView"
	Net.on_client(V4Msg.BASE_STATE, _cl_state)
	Net.on_client(V4Msg.BASE_FX, _cl_fx)
	Game.mode_state_changed.connect(_on_state)
	if PUtil.no_visuals(): return
	_root = PUtil.ui_layer(self)
	_scr = GameScreen.current
	if _scr == null: _scr = GameScreen.new(); _root.add_child(_scr)   # no interface (a headless test): a private screen
	_panel = UIKit.panel("Hud"); _scr.adopt_end(_panel); _panel.visible = false   # the console opens in the middle, clear of the banner and the hotbar
	var v := UIKit.vbox(8); _panel.add_child(v)
	_head = UIKit.label("BASE CONSOLE", 30, BYTheme.AMBER, "Display"); v.add_child(_head)
	_info = UIKit.label("", 19); v.add_child(_info)
	_rows = UIKit.vbox(8); v.add_child(_rows)
	var close := UIKit.button("Close", "", close_console); close.custom_minimum_size = Vector2(420, 52); v.add_child(close)
	_toast = UIKit.label("", 24, BYTheme.AMBER, "OutlinedBody"); _toast.visible = false
	_scr.adopt("warn", _toast)
	if not Game.mode_state.is_empty(): _on_state(Game.mode_state)

func _exit_tree() -> void:
	Net.on_client(V4Msg.BASE_STATE, func(_d: Array): pass)
	Net.on_client(V4Msg.BASE_FX, func(_d: Array): pass)
	if _open: Engine.set_meta("ui_modal", false)
	for c: Control in [_panel, _toast]: if c != null and is_instance_valid(c): c.queue_free()

func _cl_state(d: Array) -> void:
	_powered = bool(d[0]); _gap = float(d[1]); _data = d[2]
	_open = true
	if _panel == null: return
	_panel.visible = true
	Engine.set_meta("ui_modal", true)
	_fill()

## Esc (the "menu" action) closes the panel first, so it does not also open the pause menu.
func _input(e: InputEvent) -> void:
	if _open and e.is_action_pressed("menu"): close_console(); get_viewport().set_input_as_handled()

func close_console() -> void:
	_open = false
	if _panel != null: _panel.visible = false
	Engine.set_meta("ui_modal", false)

func _fill() -> void:
	for c in _rows.get_children(): c.queue_free()
	_info.text = "Console powered. The crew can cut its cable." if _powered else "NO CURRENT. The console cable is cut: mend it (hold %s at the gap)." % KeyNames.action("use")
	_info.add_theme_color_override("font_color", BYTheme.TEXT if _powered else Color(0.85, 0.45, 0.4))
	for r: Array in _data:
		var wait := maxf(float(r[3]), _gap)
		var b := UIKit.button("%s\n%s" % [r[1], r[2] if wait <= 0.05 else "ready in %d s" % ceili(wait)], "", func() -> void: Net.to_server(V4Msg.BASE_ACT, [r[0]]))
		b.custom_minimum_size = Vector2(420, 66); b.disabled = not _powered or wait > 0.05 or float(r[4]) > 0.05
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_rows.add_child(b)

func _cl_fx(d: Array) -> void:
	if Net.is_server() or mode == null: return
	if str(d[0]) == "shot":   # the nearest turret to the muzzle flash turned to its target
		var best := -1; var bd := 99.0
		for t: Array in _turrets:
			var dd: float = (t[1] as Vector3).distance_to(d[1])
			if dd < bd: bd = dd; best = int(t[0])
		if best >= 0: _aim[best] = [d[2], Time.get_ticks_msec() / 1000.0 + 1.2]
		return
	var text: String = {"lights": "The lights went out", "doors": "The doors are locked", "turrets": "The turrets are armed", "breaker": "The breaker was reset"}.get(str(d[0]), "")
	if _toast != null and text != "": _toast.text = text; _toast.visible = true; _toast_until = Time.get_ticks_msec() / 1000.0 + 4.0
	Sfx.play("toggle" if d[0] == "breaker" else "error", d[1], -2.0)

func _on_state(s: Dictionary) -> void:
	_grid = (s.get("tc", {}) as Dictionary).get("grid", {})
	_armed = bool(_grid.get("armed", false))
	_turrets = _grid.get("turrets", [])
	_console = _grid.get("console", Vector3.ZERO)
	var me := Game.me()
	if _open and (me == null or not me.alive or s.get("phase", 0) != GameMode.Phase.PLAY): close_console()

func _process(_dt: float) -> void:
	if _open:
		var me := Game.me()
		if me == null or (_console != Vector3.ZERO and me.position.distance_to(_console) > CLOSE_AT): close_console()
	if _toast != null and _toast.text != "" and Time.get_ticks_msec() / 1000.0 > _toast_until: _toast.text = ""; _toast.visible = false
	if mode == null or mode.world == null: return
	var cam: Camera3D = mode.world.players.camera()
	for t: Array in _turrets:
		var pr: Prop = mode.world.props.get_prop(t[0])
		if pr == null: continue
		var eye: MeshInstance3D = _eyes.get(t[0])
		if eye == null or not is_instance_valid(eye):
			eye = pr.find_child("Armed", true, false) as MeshInstance3D
			if eye == null: continue
			_eyes[t[0]] = eye
			eye.material_override = eye.material_override.duplicate()
		var m: StandardMaterial3D = eye.material_override as StandardMaterial3D
		m.emission_enabled = true; m.emission = Color(1.0, 0.15, 0.1); m.emission_energy_multiplier = 3.0 if _armed else 0.0
		var head := pr.find_child("Head", true, false) as Node3D
		if head != null and _armed and cam != null:
			var aim: Array = _aim.get(t[0], [])
			var target: Vector3 = aim[0] if not aim.is_empty() and float(aim[1]) > Time.get_ticks_msec() / 1000.0 else cam.global_position   # the one it shot at, else the nearest view
			var d: Vector3 = target - head.global_position
			head.global_rotation.y = lerp_angle(head.global_rotation.y, atan2(-d.x, -d.z), 0.15)
