class_name MachineView
extends Node3D
## Client extras of one machine prop: a status light, the smelter's glow, light and smoke, the drill's rod and bit going down its shaft,
## the bin's fill level. Reads the replicated output ports (FactoryKinds): Count, Rate, Full, Starved, Power, Depth.
var fm: FactoryManager
var prop: Prop
var kind := ""
var _led: MeshInstance3D
var _glow: MeshInstance3D
var _light: OmniLight3D
var _smoke: CPUParticles3D
var _rod: MeshInstance3D
var _bit: MeshInstance3D
var _fill: MeshInstance3D
var _sign: Label3D
var _screen: Label3D
var _drill := false
var _t := 0.0
var _spin := 0.0
var _wheel: Node3D            ## a water wheel or a mill wheel: the node "wheel" of its model, turned while it works
var _ram: Node3D              ## the press: the node "ram" of its model, driven down and up while it works
var _arm: Node3D              ## the assembler: the node "arm", swung over its table while it works
var _fan: Node3D              ## the generator: the node "fan" on its front, turned while it runs
var _flap: Node3D             ## the sorter: the node "flap" (its pointer), swept side to side while it sorts
var _amp := 0.0               ## 0 at rest, 1 at full work: moving parts ease in and out instead of starting with a jolt
var _widx := -2               ## index of the Working port among the replicated values (-2: not looked up yet)
var _phase := 0.0             ## where the press (stroke) is in its cycle, 0 to 1

func setup(m: FactoryManager, p: Prop, k: String) -> void:
	fm = m; prop = p; kind = k
	_led = MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.045; sm.height = 0.09; sm.radial_segments = 10; sm.rings = 5
	_led.mesh = sm
	_led.material_override = FactoryModels.plain(Color(0.2, 0.9, 0.3), 0.0, 0.4, 1.0).duplicate()
	_led.position = Vector3(0.38, 0.5 if kind != "bin" and kind != "hopper" else 0.49, 0.38) if kind != "smelter" else Vector3(-0.38, 0.215, -0.47)
	if kind == "drill": _led.position = Vector3(0.0, 0.5, 0.0)
	add_child(_led)
	_drill = str(Recipes.machine(kind).get("logic", kind)) == "drill"
	_sign = Label3D.new()
	_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED; _sign.pixel_size = 0.0045; _sign.font_size = 40; _sign.outline_size = 12
	_sign.position = Vector3(0, 0.95, 0); _sign.no_depth_test = true; _sign.fixed_size = false; _sign.visible = false
	_sign.visibility_range_end = 18.0; _sign.shaded = false; _sign.double_sided = true
	add_child(_sign)
	if kind == "monitor":
		_screen = Label3D.new()
		_screen.pixel_size = 0.0034; _screen.font_size = 40; _screen.outline_size = 0; _screen.modulate = Color(0.45, 1.0, 0.6)
		_screen.position = Vector3(0, 0.12, -0.062); _screen.rotation = Vector3(0, PI, 0); _screen.shaded = false
		_screen.visibility_range_end = 20.0
		add_child(_screen)
	match kind:
		"smelter":
			_glow = MeshInstance3D.new()
			var q := BoxMesh.new(); q.size = Vector3(0.44, 0.28, 0.02)
			_glow.mesh = q; _glow.position = Vector3(0, -0.22, -0.455)
			var gm := StandardMaterial3D.new(); gm.albedo_color = Color(1, 0.45, 0.1); gm.emission_enabled = true; gm.emission = Color(1, 0.4, 0.08)
			gm.emission_energy_multiplier = 0.0; gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_glow.material_override = gm; add_child(_glow)
			_light = OmniLight3D.new(); _light.position = Vector3(0, -0.15, -0.9); _light.omni_range = 5.0; _light.light_color = Color(1.0, 0.55, 0.2)
			_light.light_energy = 0.0; _light.shadow_enabled = false; add_child(_light)
			_smoke = CPUParticles3D.new()
			_smoke.position = Vector3(0.24, 0.56, 0.22); _smoke.amount = 14; _smoke.lifetime = 2.4; _smoke.emitting = false
			_smoke.direction = Vector3.UP; _smoke.spread = 12.0; _smoke.initial_velocity_min = 0.5; _smoke.initial_velocity_max = 0.9
			_smoke.gravity = Vector3(0.15, 0.2, 0); _smoke.scale_amount_min = 0.5; _smoke.scale_amount_max = 1.0
			var pm := SphereMesh.new(); pm.radius = 0.11; pm.height = 0.22; pm.radial_segments = 6; pm.rings = 3
			var smat := StandardMaterial3D.new(); smat.albedo_color = Color(0.25, 0.25, 0.27, 0.45); smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			pm.material = smat; _smoke.mesh = pm
			_smoke.color_ramp = _fade(); add_child(_smoke)
		"generator":
			_smoke = CPUParticles3D.new()
			_smoke.position = Vector3(0.28, 0.62, 0.25); _smoke.amount = 12; _smoke.lifetime = 2.2; _smoke.emitting = false
			_smoke.direction = Vector3.UP; _smoke.spread = 10.0; _smoke.initial_velocity_min = 0.5; _smoke.initial_velocity_max = 0.8
			_smoke.gravity = Vector3(0.1, 0.2, 0); _smoke.scale_amount_min = 0.5; _smoke.scale_amount_max = 1.0
			var gm2 := SphereMesh.new(); gm2.radius = 0.1; gm2.height = 0.2; gm2.radial_segments = 6; gm2.rings = 3
			var gsm := StandardMaterial3D.new(); gsm.albedo_color = Color(0.2, 0.2, 0.22, 0.45); gsm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			gsm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			gm2.material = gsm; _smoke.mesh = gm2; _smoke.color_ramp = _fade(); add_child(_smoke)
		"drill":
			_rod = MeshInstance3D.new()
			var cm := CylinderMesh.new(); cm.top_radius = 0.06; cm.bottom_radius = 0.06; cm.height = 1.0; cm.radial_segments = 8; cm.rings = 1
			_rod.mesh = cm; _rod.material_override = FactoryModels.steel(Color(0.75, 0.78, 0.82)); add_child(_rod)
			_bit = MeshInstance3D.new()
			var bm := CylinderMesh.new(); bm.top_radius = 0.12; bm.bottom_radius = 0.0; bm.height = 0.3; bm.radial_segments = 6; bm.rings = 1
			_bit.mesh = bm; _bit.material_override = FactoryModels.steel(Color(0.5, 0.52, 0.58)); add_child(_bit)
		"anchor":
			_led.position = Vector3(0.0, 0.47, 0.0)
			_led.scale = Vector3.ONE * 2.6
			_light = OmniLight3D.new(); _light.position = Vector3(0, 0.55, 0); _light.omni_range = 6.0; _light.light_color = Color(0.5, 1.0, 0.75)
			_light.light_energy = 0.0; _light.shadow_enabled = false; add_child(_light)
		"bin":
			_fill = MeshInstance3D.new()
			var fb := BoxMesh.new(); fb.size = Vector3(0.78, 1.0, 0.78)
			_fill.mesh = fb; _fill.material_override = FactoryModels.plain(Color(0.45, 0.4, 0.34), 0.0, 0.95); add_child(_fill)
	_apply(0.0)

func _fade() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.5)); g.set_color(1, Color(1, 1, 1, 0.0))
	return g

## The problem sign: a billboard over the machine that says what is wrong, for players within 18 m. It blinks while the power is missing.
func _update_sign(code: int) -> void:
	var kind_ := code % 16
	var on := kind_ != 0
	if on:
		_sign.text = FactoryUI.sign_text(code)
		var col := FactoryUI.sign_color(kind_)
		_sign.modulate = col; _sign.outline_modulate = Color(0.05, 0.05, 0.08)
		if kind_ == FMachine.P_POWER: on = fmod(_t, 1.2) < 0.8
	_sign.visible = on

## Where the "Working" port is among the replicated values (-1: this machine has none, older data).
func _working_index() -> int:
	if _widx == -2:
		_widx = -1
		var outs := GadgetDefs.outs_of(str(Recipes.machine(kind).get("gadget", "")))
		for i in outs.size(): if str(outs[i][0]) == "Working": _widx = i
	return _widx

func _vis() -> Array: return fm.world.logic.vis.get(prop.pid, [])

func _process(dt: float) -> void:
	_t += dt
	_apply(dt)

func _apply(dt: float) -> void:
	var v := _vis()
	var count := float(v[0]) if v.size() > 0 else 0.0
	var full := v.size() > 2 and float(v[2]) != 0.0
	var starved := v.size() > 3 and float(v[3]) != 0.0
	var wi := _working_index()
	var working := (v.size() > wi and float(v[wi]) > 0.0) if wi >= 0 else (v.size() > 4 and float(v[4]) > 0.0)   # (Power alone said "not working" for a burner, a generator or a sorter)
	var pidx := 6 if _drill else 5
	var code := int(v[pidx]) if v.size() > pidx else 0
	var m := _led.material_override as StandardMaterial3D
	var c := Color(0.25, 0.25, 0.27)
	if kind == "anchor":   # State port: 0 dry, 1 running, 2 slowed, 3 sleeping
		var st := int(v[FactoryKinds.ANCHOR_STATE]) if v.size() > FactoryKinds.ANCHOR_STATE else 0
		working = st == 1 or st == 2
		starved = st == 0
		full = false
		c = [Color(0.95, 0.25, 0.2), Color(0.3, 1.0, 0.6), Color(1.0, 0.75, 0.2), Color(0.45, 0.45, 0.5)][clampi(st, 0, 3)]
		_light.light_energy = (1.2 + 0.4 * sin(_t * 2.0)) if working else 0.0
		_light.light_color = c
	elif working: c = Color(0.25, 0.95, 0.35)
	elif code % 16 == FMachine.P_POWER: c = Color(0.3, 0.55, 1.0)
	elif full: c = Color(0.95, 0.25, 0.2)
	elif starved and kind != "anchor": c = Color(1.0, 0.7, 0.15)
	m.albedo_color = c; m.emission = c; m.emission_energy_multiplier = 1.6 if c.g > 0.5 or c.r > 0.9 or c.b > 0.9 else 0.2
	_update_sign(code)
	if _screen != null: _screen.text = "%.1f /min\n%d stored" % [float(v[1]) if v.size() > 1 else 0.0, int(count)]
	match kind:
		"smelter":
			var flick := 0.85 + 0.15 * sin(_t * 17.0) * sin(_t * 5.3)
			(_glow.material_override as StandardMaterial3D).emission_energy_multiplier = (2.2 * flick) if working else 0.0
			_light.light_energy = (1.6 * flick) if working else 0.0
			_smoke.emitting = working
		"generator":
			_smoke.emitting = working
			if _fan == null and prop != null: _fan = prop.find_child("fan", true, false) as Node3D
			_amp = move_toward(_amp, 1.0 if working else 0.0, dt * 1.2)   # the fan spins up and runs down
			if _fan != null:
				_spin += dt * 16.0 * _amp
				_fan.rotation.z = _spin
		"sorter":
			if _flap == null and prop != null: _flap = prop.find_child("flap", true, false) as Node3D
			_amp = move_toward(_amp, 1.0 if working else 0.0, dt * 2.0)
			if _flap != null:
				_spin += dt * 2.4 * _amp
				_flap.rotation.y = sin(_spin) * 0.55 * _amp
		"waterwheel":
			if _wheel == null and prop != null: _wheel = prop.find_child("wheel", true, false) as Node3D
			if _wheel != null:
				_spin += dt * (2.2 if working else 0.0)
				_wheel.rotation = Vector3(_spin, 0, 0)
		"mill":
			if _wheel == null and prop != null: _wheel = prop.find_child("wheel", true, false) as Node3D
			_amp = move_toward(_amp, 1.0 if working else 0.0, dt * 1.5)
			if _wheel != null:
				_spin += dt * 2.6 * _amp
				_wheel.rotation = Vector3(_spin, 0, 0)
		"assembler":
			if _arm == null and prop != null: _arm = prop.find_child("arm", true, false) as Node3D
			_amp = move_toward(_amp, 1.0 if working else 0.0, dt * 2.0)
			if _arm != null:
				_spin += dt * 1.9 * _amp
				_arm.rotation.y = sin(_spin) * 0.9 * _amp
		"press":
			if _ram == null and prop != null: _ram = prop.find_child("ram", true, false) as Node3D
			_amp = move_toward(_amp, 1.0 if working else 0.0, dt * 3.0)
			if _ram != null:
				var before := _phase
				if working or _phase > 0.0: _phase = fmod(_phase + dt / STROKE_SECONDS, 1.0) if working else (0.0 if _phase > 0.62 else _phase + dt / STROKE_SECONDS)
				_ram.position.y = -STROKE_DEPTH * stroke(_phase)
				if working and before < STROKE_HIT and _phase >= STROKE_HIT: _thud()
		"drill":
			var depth := maxf(1.0, float(v[5]) if v.size() > 5 else 1.0)
			_spin += dt * (14.0 if working else 0.0)
			var len := depth - 0.5 + 0.4
			(_rod.mesh as CylinderMesh).height = len
			_rod.position = Vector3(0, -0.5 - len * 0.5 + 0.1, 0); _rod.rotation.y = _spin
			_bit.position = Vector3(0, -0.5 - len - 0.05, 0); _bit.rotation = Vector3(PI, _spin, 0)
		"bin":
			var f := clampf(count / 240.0, 0.0, 1.0)
			_fill.visible = f > 0.0
			(_fill.mesh as BoxMesh).size = Vector3(0.78, maxf(0.01, f * 0.78), 0.78)
			_fill.position = Vector3(0, -0.38 + f * 0.39, 0)

# --- the press ------------------------------------------------------------------------------------------------------------
const STROKE_SECONDS := 1.6
const STROKE_DEPTH := 0.1       ## m the ram goes down (its head stops just above the anvil)
const STROKE_HIT := 0.14        ## where in the cycle the head arrives

## How far down the ram is (0 to 1) at `p` of the cycle: a quick fall, a short hold, a slower lift, a rest.
static func stroke(p: float) -> float:
	if p < STROKE_HIT: return pow(p / STROKE_HIT, 2.0)
	if p < 0.22: return 1.0
	if p < 0.62: return 1.0 - smoothstep(0.0, 1.0, (p - 0.22) / 0.4)
	return 0.0

## The head lands: a small puff of dust at the anvil for those who are near (small for trying: one puff, a handful of grains).
func _thud() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or fm.world == null or cam.global_position.distance_to(global_position) > 24.0: return
	Fx.dust(fm.world, global_position + Vector3(0, -0.24, 0), Color(0.6, 0.6, 0.58), 2, 0.25, 0.7, 0.15)
