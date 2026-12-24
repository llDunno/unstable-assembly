class_name GadgetView
extends Node3D
## Client-side extras of one gadget prop: status label, lamp glow, screen text, LEDs, thruster flame.
## Child of the Prop; reads replicated values from the LogicManager.
var lm: LogicManager
var prop: Prop
var kind := ""
var half := Vector3(0.3, 0.3, 0.3)
var _label: Label3D
var _tag: Label3D               ## state word over the LED of a breaker or spark gap
var _back: Label3D
var _glow: MeshInstance3D
var _light: OmniLight3D
var _led: MeshInstance3D
var _flame: MeshInstance3D
var _mat: StandardMaterial3D
var _lamp_shown := false        ## the lamp is lit on screen (a chip can switch it faster than the eye may be flashed)
var _lamp_since := -9.0         ## when the last lit period began
var _lamp_wait := false         ## a refresh is already planned
var pivot: WheelPivot

func _process(dt: float) -> void:
	if pivot != null: pivot.step(dt)

func setup(manager: LogicManager, p: Prop, k: String) -> void:
	lm = manager; prop = p; kind = k
	set_process(kind == "wheel")
	if kind == "wheel": pivot = WheelPivot.new(p, manager)   # the wheel's picture swings with the bend (vehicles/wheel_pivot.gd)
	half = Registry.prop_size(p.def_id) * 0.5
	match kind:
		"chip":
			_label = _make_label(Vector3(0, half.y + 0.25, 0), 0.004, true, 20.0)
			_label.set_meta("chip_pid", p.pid)
			WorldLabels.adopt(_label, WorldLabels.CHIP)   # drawn by one layout on the screen (ui/world_labels.gd)
		"screen":
			_label = _make_label(Vector3(0, half.y * 0.05, -half.z - 0.01), 0.006, false, 25.0)
			_label.rotation.y = PI
			_back = _make_label(Vector3(0, half.y * 0.05, half.z + 0.01), 0.006, false, 25.0)
			_label.width = 1000; _back.width = 1000
			_label.double_sided = false; _back.double_sided = false   # each face shows its own copy only: a double sided text showed the other face's mirrored copy through the screen
		"lamp":
			_glow = _make_sphere(0.22, Vector3(0, 0.08, 0))
			_light = OmniLight3D.new(); _light.omni_range = 7.0; _light.light_energy = 0.0; _light.position = Vector3(0, 0.12, 0)
			_light.shadow_enabled = false
			add_child(_light)
		"button", "toggle", "plate", "keypad": _led = _make_sphere(0.05, Vector3(half.x * 0.7, half.y + 0.03, half.z * 0.7))
		"spark", "breaker":
			_led = _make_sphere(0.06, Vector3(half.x * 0.6, half.y + 0.05, half.z * 0.6))
			_tag = _make_label(_led.position + Vector3(0, 0.13, 0), 0.0022, true, 8.0)   # the state in words: the LED colour alone would not be enough
		"probe": _label = _make_label(Vector3(0, half.y + 0.3, 0), 0.004, true, 20.0)
		"thruster":
			_flame = MeshInstance3D.new()
			var cm := CylinderMesh.new(); cm.top_radius = 0.12; cm.bottom_radius = 0.0; cm.height = 0.6
			_flame.mesh = cm
			_mat = StandardMaterial3D.new(); _mat.albedo_color = Color(1, 0.6, 0.15); _mat.emission_enabled = true; _mat.emission = Color(1, 0.5, 0.1)
			_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_flame.material_override = _mat
			_flame.position = Vector3(0, -half.y - 0.3, 0)
			_flame.visible = false
			add_child(_flame)
	lm.vis_changed.connect(_on_vis)
	lm.status_changed.connect(_on_status)
	if kind in ["spark", "breaker", "probe", "lamp"]: lm.world.sim.electric.state_changed.connect(_on_vis)
	_refresh()

## A screen's text is drawn on both faces with its own pixel size: 6 mm per font pixel, but a long line is made smaller until the whole line is no wider
## than SCREEN_TEXT_W metres (a three line offer was 6 m wide, floating in the air beside a 0.4 m screen).
const SIGNAL_SCALE := 1.8
const SCREEN_PX := 0.006
const SCREEN_TEXT_W := 2.4
func _screen_pixel(t: String) -> float:
	var f := ThemeDB.get_default_theme().get_default_font()
	var widest := 0.0
	for line: String in t.split("\n"): widest = maxf(widest, f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x)
	widest += 20.0   # the outline
	return clampf(SCREEN_TEXT_W / maxf(widest, 1.0), 0.0015, SCREEN_PX)

func _make_label(pos: Vector3, pixel: float, billboard: bool, range_end: float) -> Label3D:
	var l := Label3D.new()
	l.position = pos; l.pixel_size = pixel; l.font_size = 48; l.outline_size = 10
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	l.visibility_range_end = range_end * 1.5
	l.no_depth_test = false
	add_child(l)
	return l

func _make_sphere(r: float, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new(); s.radius = r; s.height = r * 2.0
	m.mesh = s; m.position = pos
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material_override = mat
	add_child(m)
	return m

func _on_vis(pid: int) -> void:
	if pid == prop.pid: _refresh()

func _on_status(pid: int) -> void:
	if pid == prop.pid: _refresh()

func _set_glow(m: MeshInstance3D, c: Color, on: bool) -> void:
	var mat := m.material_override as StandardMaterial3D
	var col := c if on else c.darkened(0.8)
	mat.albedo_color = col; mat.emission = col; mat.emission_energy_multiplier = 2.0 if on else 0.2

## A lamp that a chip or a switch flips faster than 3 times a second would strobe the room. Lit periods start at least FLASH_GAP
## apart and last at least half of it; the real state is shown as soon as that allows.
func _lamp_gate(want: bool) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	var late := 0.0
	if want and not _lamp_shown:
		late = Comfort.FLASH_GAP - (now - _lamp_since)
		if late <= 0.0: _lamp_shown = true; _lamp_since = now
	elif not want and _lamp_shown:
		late = Comfort.FLASH_GAP * 0.5 - (now - _lamp_since)
		if late <= 0.0: _lamp_shown = false
	if late > 0.0 and not _lamp_wait and is_inside_tree():
		_lamp_wait = true
		get_tree().create_timer(late + 0.02).timeout.connect(_lamp_retry)
	return _lamp_shown

func _lamp_retry() -> void:
	_lamp_wait = false
	_refresh()

func _refresh() -> void:
	var v: Array = lm.vis.get(prop.pid, [])
	match kind:
		"chip":
			var st: Dictionary = lm.statuses.get(prop.pid, {})
			var s: int = st.get("state", 0)
			var owner_name := ""
			var pl: PlayerInfo = Game.players.get(prop.owner_peer)
			if pl: owner_name = pl.name
			var text := "Chip %s\n" % owner_name
			match s:
				Gadget.S_RUN: text += "running"; _label.modulate = Color(0.5, 1, 0.55)
				Gadget.S_ERROR: text += "ERROR: " + str(st.get("text", "")).substr(0, 90); _label.modulate = Color(1, 0.4, 0.35)
				Gadget.S_STOPPED: text += "stopped"; _label.modulate = Color(1, 0.85, 0.4)
				_: text += "empty"; _label.modulate = Color(0.8, 0.8, 0.8)
			_label.text = text
		"screen":
			var t := ""
			if v.size() >= 2: t = str(v[0]) if str(v[0]) != "" else BLVm.fmt_num(float(v[1]))
			_label.text = t; _back.text = t
			var px := _screen_pixel(t)
			_label.pixel_size = px; _back.pixel_size = px
		"spark":
			var e: Array = lm.world.sim.electric.info.get(prop.pid, [])
			var fl: int = int(e[0]) if not e.is_empty() else 0
			var on_s: bool = v.size() >= 1 and float(v[0]) != 0.0
			_set_glow(_led, Color(1, 0.3, 0.25) if fl & SimElectric.F_TRIPPED != 0 else Color(0.5, 0.85, 1.0), on_s and (fl & SimElectric.F_LIVE != 0 or fl & SimElectric.F_TRIPPED != 0))
			_tag.text = "TRIPPED" if fl & SimElectric.F_TRIPPED != 0 else ("LIVE" if on_s and fl & SimElectric.F_LIVE != 0 else "")
		"breaker":
			var closed: bool = v.size() >= 1 and float(v[0]) != 0.0
			_set_glow(_led, Color(0.3, 1, 0.4) if closed else Color(1, 0.3, 0.25), true)
			_tag.text = "CLOSED" if closed else "OPEN"
		"probe": _label.text = _probe_text(); _label.modulate = Color(0.55, 0.9, 1.0) if lm.world.sim.electric.is_live(prop.pid) else Color(1, 0.6, 0.5)
		"lamp":
			if v.size() >= 2:
				var el: SimElectric = lm.world.sim.electric
				var powered: bool = el.is_live(prop.pid)
				var on: bool = _lamp_gate(float(v[0]) != 0.0 or powered)
				var c := Color(v[1].x, v[1].y, v[1].z) if v[1] is Vector3 else Color(1, 0.85, 0.45)
				_set_glow(_glow, c, on)
				var signal_lamp := prop.tint > 0   # a tinted lamp is a signal lamp (the Yard's traffic light): a bigger ball, to be read from afar
				_glow.scale = Vector3.ONE * (SIGNAL_SCALE if signal_lamp else 1.0)
				_glow.position.y = 0.08 + (0.22 * (SIGNAL_SCALE - 1.0) if signal_lamp else 0.0)
				_light.light_color = c; _light.light_energy = (2.5 * (el.dim(prop.pid) if powered and float(v[0]) == 0.0 else 1.0)) if on else 0.0
		"button", "toggle", "plate":
			if v.size() >= 1: _set_glow(_led, Color(0.3, 1, 0.4), float(v[0]) != 0.0)
		"keypad": _set_glow(_led, Color(1, 0.7, 0.2), true)
		"thruster":
			if v.size() >= 1:
				_flame.visible = float(v[0]) != 0.0
				_flame.scale = Vector3(1, clampf(absf(float(v[0])) / 300.0, 0.3, 2.0), 1)

## The readout of a Probe: state, supply and load in W, size of the net.
func _probe_text() -> String:
	var e: Array = lm.world.sim.electric.info.get(prop.pid, [])
	if e.is_empty() or int(e[0]) == 0 and int(e[4]) == 0: return "PROBE\nno net"
	var fl: int = int(e[0])
	var head := "LIVE" if fl & SimElectric.F_LIVE != 0 else ("TRIPPED" if fl & SimElectric.F_TRIPPED != 0 else "DEAD")
	return "%s%s\nload %d W / supply %d W (%d%%)\n%d cells" % [head, " (wet)" if fl & SimElectric.F_WET != 0 else "", int(e[3]), int(e[2]), int(e[1]), int(e[4])]
