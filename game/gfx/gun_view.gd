class_name GunView
extends Node3D
## First-person gun, a child of the camera: composes physgun, gravity gun, tool gun, blaster and repeater from
## primitive meshes, with sway, walk bob, equip animation, recoil and energy glow. Parts use gfx/gun.gdshader,
## which keeps the model in front of walls.
const REST := Vector3(0.21, -0.2, -0.42)
const KINDS := {
	"physgun": {"accent": Color(0.25, 0.85, 1.0), "pos": Vector3(0.2, -0.2, -0.46)},
	"gravgun": {"accent": Color(1.0, 0.55, 0.12), "pos": Vector3(0.2, -0.2, -0.46)},
	"toolgun": {"accent": Color(1.0, 0.85, 0.2), "pos": Vector3(0.2, -0.2, -0.46)},
	"blaster": {"accent": Color(1.0, 0.62, 0.15), "pos": Vector3(0.19, -0.175, -0.44), "scale": 0.9},
	"repeater": {"accent": Color(1.0, 0.3, 0.22), "pos": Vector3(0.18, -0.17, -0.46), "scale": 0.7},
	"shotgun": {"accent": Color(1.0, 0.62, 0.15), "pos": Vector3(0.17, -0.17, -0.5), "scale": 0.7},
	"smg": {"accent": Color(1.0, 0.62, 0.15), "pos": Vector3(0.2, -0.175, -0.42), "scale": 0.85},
	"rifle": {"accent": Color(1.0, 0.62, 0.15), "pos": Vector3(0.17, -0.17, -0.5), "scale": 0.7, "sight": 0.115},
	"marksman": {"accent": Color(1.0, 0.62, 0.15), "pos": Vector3(0.17, -0.17, -0.5), "scale": 0.58, "sight": 0.14},
	"launcher": {"accent": Color(1.0, 0.62, 0.15), "pos": Vector3(0.19, -0.18, -0.5), "scale": 0.7},
	"grenade": {"accent": Color(1.0, 0.62, 0.15), "pos": Vector3(0.22, -0.2, -0.45)},
	"knife": {"accent": Color(1.0, 0.62, 0.15), "pos": Vector3(0.24, -0.22, -0.4)},
	"bat": {"accent": Color(1.0, 0.62, 0.15), "pos": Vector3(0.26, -0.26, -0.45), "scale": 0.6},
	"axe": {"accent": Color(1.0, 0.62, 0.15), "pos": Vector3(0.26, -0.26, -0.45), "scale": 0.6},
}
const VIEW_DIR := "res://assets/weapons/view/"
const GLOW_PARTS := ["Core", "Glow", "Screen", "Coils", "Prongs"]
static var _shader: Shader

var kind := ""
var accent := Color.WHITE
var muzzle := Node3D.new()
var energy := 0.0          ## 0..1 extra glow, driven by the grab state of the physgun / gravity gun
var local: LocalController
var _glow_mats: Array[ShaderMaterial] = []
var _glow_base: Array[float] = []
var _rest := REST
var _t := 0.0
var _equip := 0.0
var _kick := 0.0
var _kick_v := 0.0
var _sway := Vector2.ZERO
var _last_look := Vector2.ZERO
var _look_init := false
var _land := 0.0
var _prev_vy := 0.0
var _flash_t := 0.0
var _flash_size := 1.0
const FLASH_T := 0.06     ## seconds a muzzle flash lives; it shrinks to nothing over that time
var _flash: MeshInstance3D
var _light: OmniLight3D
var root := Node3D.new()
var ads := 0.0             ## 0..1 aim down sights (set by Viewmodel): the gun slides so its sight line meets the crosshair
var extra_pos := Vector3.ZERO   ## swing, reload and similar poses added on top of the idle motion, about the grip
var extra_rot := Vector3.ZERO
var reload := 0.0          ## 0..1..0 during a reload: the magazine drops out and returns
var sight := -1.0          ## height of the sight line above the grip in gun space (-1: no aiming down sights)
var _gscale := 1.0
var _parts := {}           ## animated parts of a GLB gun by name -> [node, rest transform]
var tool_anim: ToolGunAnim ## physgun, gravity gun, tool gun: click reactions (tools_game/tool_gun_anim.gd)

static func clear_cache() -> void: _shader = null

static func shader() -> Shader:
	if _shader == null: _shader = load("res://gfx/gun.gdshader")
	return _shader

func build(k: String, accent_color := Color.TRANSPARENT) -> void:
	kind = k; name = "GunView"
	var info: Dictionary = KINDS.get(k, KINDS.toolgun)
	accent = accent_color if accent_color.a > 0.0 else info.accent
	_rest = info.pos
	_gscale = float(info.get("scale", 1.0)); sight = float(info.get("sight", -1.0))
	position = _rest
	add_child(root)
	root.scale = Vector3.ONE * 0.6; root.rotation_degrees = Vector3(1.5, 4.0, 0)
	var path := VIEW_DIR + k + ".glb"
	if not (ResourceLoader.exists(path) and _build_glb(path, k)):
		_build_code(k)
	root.add_child(muzzle)
	_finish_build()
	if k == "physgun" or k == "gravgun" or k == "toolgun":
		tool_anim = ToolGunAnim.new(); tool_anim.attach(self, k)

func _build_code(k: String) -> void:
	match k:
		"physgun": _build_physgun(false)
		"gravgun": _build_physgun(true)
		"blaster": _build_blaster(false)
		"repeater": _build_blaster(true)
		_: _build_toolgun()

func _finish_build() -> void:
	_flash = MeshInstance3D.new()
	var q := QuadMesh.new(); q.size = Vector2(0.26, 0.26)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_texture = Fx.soft_texture(); m.albedo_color = Color(1.0, 0.85, 0.55, 1.0).lerp(accent, 0.3)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; m.billboard_keep_scale = true; m.no_depth_test = true; m.disable_receive_shadows = true   # keep_scale: without it the flash ignored its scale (always one size)
	q.material = m; _flash.mesh = q; _flash.visible = false; _flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.set_meta("gfx_styled", true)   # keep the additive material, PropStyle would replace it
	muzzle.add_child(_flash)
	_light = OmniLight3D.new(); _light.light_color = accent.lerp(Color.WHITE, 0.3); _light.omni_range = 5.0; _light.light_energy = 0.0
	_light.shadow_enabled = false; muzzle.add_child(_light)
	for c in root.find_children("*", "GeometryInstance3D", true, false):
		(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	equip()

func equip() -> void: _equip = 1.0

func fire(power := 1.0) -> void:
	_kick_v += 1.0 * power
	_flash_t = FLASH_T
	var k := Comfort.flash() * (1.0 - 0.8 * clampf(ads, 0.0, 1.0))   # aimed in, the muzzle sits on the crosshair: a small spark, never a ball over the target (effects rule 5.3)
	_flash.visible = k > 0.0; _flash.rotation.z = randf() * TAU
	_flash_size = randf_range(0.8, 1.15) * k
	_flash.scale = Vector3.ONE * _flash_size
	_light.light_energy = 2.2 * k if Quality.level() >= 1 else 0.0   # Low: no light, the flash sprite stays

func set_accent(c: Color) -> void:
	accent = c
	for i in _glow_mats.size(): _glow_mats[i].set_shader_parameter("emit", c)

# --- GLB guns --------------------------------------------------------------------------------------
## Builds the gun from res://assets/weapons/view/<kind>.glb (barrel along -Z, origin at the grip, metres).
## Named nodes: "Muzzle" (empty, beam / bullet origin), "Body", "Core", "Glow", "Screen" (emissive, follow the
## accent colour), "Prongs" / "Coils" (spin while holding), "Slide" / "Barrel" (kick back), "Trigger" (pulls).
## Returns false (and builds nothing) when the file is not a usable scene, so the code-built gun is used.
func _build_glb(path: String, k: String) -> bool:
	var ps := load(path) as PackedScene
	if ps == null: return false
	var model := ps.instantiate() as Node3D
	if model == null: return false
	root.add_child(model)
	root.scale = Vector3.ONE * _gscale; root.rotation_degrees = Vector3(1.0, 3.0, 0.0)
	var mz := model.find_child("Muzzle", true, false) as Node3D
	if mz != null:
		var xf := Transform3D.IDENTITY
		var q: Node3D = mz
		while q != null and q != root:
			xf = q.transform * xf; q = q.get_parent() as Node3D
		muzzle.position = xf.origin
	else:
		muzzle.position = Vector3(0, 0.02, -0.4)
	for n in ["Body", "Core", "Glow", "Screen", "Prongs", "Coils", "Slide", "Barrel", "Trigger", "Pump", "Bolt", "Mag", "Drum", "Pin", "Lever"]:
		var node := model.find_child(n, true, false) as Node3D
		if node != null: _parts[n] = [node, node.transform]
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var glowing := false
		var q: Node = mi
		while q != null and q != model:
			if q.name in GLOW_PARTS: glowing = true
			q = q.get_parent()
		_restyle(mi as MeshInstance3D, glowing)
	return true

func _restyle(mi: MeshInstance3D, glowing: bool) -> void:
	if mi.mesh == null: return
	mi.set_meta("gfx_styled", true)
	for s in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
		var m := ShaderMaterial.new(); m.shader = shader()
		if src != null:
			m.set_shader_parameter("albedo", src.albedo_color)
			if src.albedo_texture: m.set_shader_parameter("albedo_tex", src.albedo_texture)
			m.set_shader_parameter("metallic", maxf(src.metallic, 0.4)); m.set_shader_parameter("roughness", clampf(src.roughness, 0.25, 0.7))
		if glowing or (src != null and src.emission_enabled):
			m.set_shader_parameter("emit", accent); m.set_shader_parameter("emit_energy", 2.4)
			_glow_mats.append(m); _glow_base.append(2.4)
		mi.set_surface_override_material(s, m)

func _animate_parts(dt: float) -> void:
	if _parts.is_empty(): return
	for n: String in ["Slide", "Barrel"]:
		if _parts.has(n):
			var pr: Array = _parts[n]; var t: Transform3D = pr[1]
			(pr[0] as Node3D).transform = Transform3D(t.basis, t.origin + Vector3(0, 0, _kick * 0.05))
	if _parts.has("Trigger"):
		var pr: Array = _parts["Trigger"]; var t: Transform3D = pr[1]
		(pr[0] as Node3D).transform = Transform3D(t.basis * Basis(Vector3.RIGHT, _kick * 0.5 + energy * 0.25), t.origin)
	for n: String in ["Mag", "Drum"]:
		if _parts.has(n):
			var pr: Array = _parts[n]; var t: Transform3D = pr[1]
			(pr[0] as Node3D).transform = Transform3D(t.basis, t.origin + Vector3(0, -0.12 * reload, 0))
	for n: String in ["Prongs", "Coils"]:
		if _parts.has(n):
			var pr: Array = _parts[n]; var t: Transform3D = pr[1]
			(pr[0] as Node3D).transform = Transform3D(t.basis * Basis(Vector3(0, 0, 1), Time.get_ticks_msec() * 0.001 * (0.6 + energy * 6.0)), t.origin)

# --- parts -----------------------------------------------------------------------------------------

func _mat(c: Color, metal := 0.6, rough := 0.45, glow := 0.0, em := Color.TRANSPARENT) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = shader()
	m.set_shader_parameter("albedo", c); m.set_shader_parameter("metallic", metal); m.set_shader_parameter("roughness", rough)
	if glow > 0.0:
		m.set_shader_parameter("emit", em if em.a > 0.0 else accent); m.set_shader_parameter("emit_energy", glow)
		_glow_mats.append(m); _glow_base.append(glow)
	return m

func _part(mesh: Mesh, mat: Material, pos: Vector3, rot_deg := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = mat
	mi.position = pos; mi.rotation_degrees = rot_deg
	(parent if parent else root).add_child(mi)
	return mi

func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new(); b.size = size; return b

func _cyl(r_top: float, r_bot: float, h: float, seg := 20) -> CylinderMesh:
	var c := CylinderMesh.new(); c.top_radius = r_top; c.bottom_radius = r_bot; c.height = h; c.radial_segments = seg; c.rings = 1; return c

func _torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new(); t.inner_radius = inner; t.outer_radius = outer; t.rings = 20; t.ring_segments = 8; return t

func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new(); s.radius = r; s.height = r * 2.0; s.radial_segments = 14; s.rings = 8; return s

func _build_physgun(grav: bool) -> void:
	var dark := _mat(Color(0.17, 0.18, 0.21), 0.7, 0.42)
	var steel := _mat(Color(0.42, 0.44, 0.48), 0.75, 0.35)
	var grip := _mat(Color(0.08, 0.08, 0.09), 0.1, 0.75)
	var glow := _mat(Color(0.05, 0.05, 0.05), 0.0, 0.5, 2.6)
	var glow2 := _mat(Color(0.05, 0.05, 0.05), 0.0, 0.5, 1.2)
	# body: rear housing, main barrel
	_part(_box(Vector3(0.075, 0.095, 0.16)), dark, Vector3(0, 0, 0.1))
	_part(_cyl(0.034, 0.04, 0.26), dark, Vector3(0, 0.005, -0.1), Vector3(90, 0, 0))
	_part(_cyl(0.037, 0.037, 0.03), steel, Vector3(0, 0.005, -0.215), Vector3(90, 0, 0))
	_part(_cyl(0.037, 0.037, 0.03), steel, Vector3(0, 0.005, -0.02), Vector3(90, 0, 0))
	# grip and trigger guard
	_part(_box(Vector3(0.05, 0.12, 0.06)), grip, Vector3(0, -0.095, 0.12), Vector3(-14, 0, 0))
	_part(_box(Vector3(0.012, 0.012, 0.07)), steel, Vector3(0, -0.04, 0.045))
	# energy rings along the barrel
	for z in [-0.055, -0.115, -0.175]:
		_part(_torus(0.036, 0.044), glow, Vector3(0, 0.005, z), Vector3(90, 0, 0))
	# power cell on top
	_part(_box(Vector3(0.03, 0.02, 0.1)), steel, Vector3(0, 0.062, 0.1))
	_part(_box(Vector3(0.018, 0.012, 0.085)), glow2, Vector3(0, 0.074, 0.1))
	if not grav:
		# forked prongs with a glowing core between them
		for sx in [-1.0, 1.0]:
			_part(_box(Vector3(0.012, 0.022, 0.2)), steel, Vector3(0.04 * sx, 0.005, -0.285), Vector3(0, -5.0 * sx, 0))
			_part(_sphere(0.011), glow, Vector3(0.026 * sx, 0.005, -0.385))
		_part(_cyl(0.012, 0.022, 0.12), glow, Vector3(0, 0.005, -0.3), Vector3(90, 0, 0))
		_part(_sphere(0.021), glow, Vector3(0, 0.005, -0.365))
		muzzle.position = Vector3(0, 0.005, -0.4)
	else:
		# gravity gun: open claw ring around a focus orb
		_part(_torus(0.05, 0.06), steel, Vector3(0, 0.005, -0.27), Vector3(90, 0, 0))
		for a in [0.0, 120.0, 240.0]:
			var d := Vector3(sin(deg_to_rad(a)), cos(deg_to_rad(a)), 0)
			_part(_box(Vector3(0.014, 0.014, 0.12)), dark, Vector3(d.x * 0.055, 0.005 + d.y * 0.055, -0.3))
			_part(_sphere(0.012), glow, Vector3(d.x * 0.055, 0.005 + d.y * 0.055, -0.365))
		_part(_sphere(0.026), glow, Vector3(0, 0.005, -0.27))
		muzzle.position = Vector3(0, 0.005, -0.38)

func _build_toolgun() -> void:
	var dark := _mat(Color(0.18, 0.19, 0.22), 0.7, 0.4)
	var steel := _mat(Color(0.42, 0.44, 0.48), 0.75, 0.35)
	var grip := _mat(Color(0.08, 0.08, 0.09), 0.1, 0.75)
	var glow := _mat(Color(0.05, 0.05, 0.05), 0.0, 0.5, 2.0)
	_part(_box(Vector3(0.08, 0.1, 0.26)), dark, Vector3(0, 0, 0.04))
	_part(_box(Vector3(0.045, 0.05, 0.14)), steel, Vector3(0, 0.005, -0.15))
	_part(_cyl(0.016, 0.02, 0.07), steel, Vector3(0, 0.005, -0.24), Vector3(90, 0, 0))
	_part(_torus(0.02, 0.027), glow, Vector3(0, 0.005, -0.275), Vector3(90, 0, 0))
	_part(_box(Vector3(0.05, 0.12, 0.06)), grip, Vector3(0, -0.095, 0.1), Vector3(-14, 0, 0))
	# screen on top
	_part(_box(Vector3(0.062, 0.012, 0.09)), steel, Vector3(0, 0.056, 0.02), Vector3(-6, 0, 0))
	_part(_box(Vector3(0.05, 0.006, 0.07)), glow, Vector3(0, 0.063, 0.02), Vector3(-6, 0, 0))
	for sx in [-1.0, 1.0]: _part(_box(Vector3(0.008, 0.03, 0.12)), glow, Vector3(0.042 * sx, 0.01, 0.03))
	muzzle.position = Vector3(0, 0.005, -0.3)

func _build_blaster(rep: bool) -> void:
	var dark := _mat(Color(0.17, 0.18, 0.21), 0.7, 0.42)
	var steel := _mat(Color(0.42, 0.44, 0.48), 0.75, 0.35)
	var grip := _mat(Color(0.08, 0.08, 0.09), 0.1, 0.75)
	var glow := _mat(Color(0.05, 0.05, 0.05), 0.0, 0.5, 2.8)
	var zl := 0.26 if rep else 0.2
	_part(_box(Vector3(0.05, 0.065, zl)), dark, Vector3(0, 0.0, 0.03 - (zl - 0.2) * 0.2))
	_part(_box(Vector3(0.042, 0.02, zl * 0.9)), steel, Vector3(0, 0.043, 0.03))
	_part(_cyl(0.014, 0.014, 0.12 if rep else 0.09), steel, Vector3(0, 0.005, -zl * 0.5 - 0.05), Vector3(90, 0, 0))
	_part(_cyl(0.019, 0.019, 0.025), dark, Vector3(0, 0.005, -zl * 0.5 - 0.1), Vector3(90, 0, 0))
	_part(_box(Vector3(0.045, 0.11, 0.05)), grip, Vector3(0, -0.085, 0.09), Vector3(-12, 0, 0))
	_part(_box(Vector3(0.012, 0.012, 0.06)), steel, Vector3(0, -0.04, 0.035))
	# energy cell + muzzle glow
	_part(_box(Vector3(0.056, 0.022, 0.09 if not rep else 0.15)), glow, Vector3(0, 0.0, 0.0 - (0.03 if rep else 0.0)))
	_part(_torus(0.012, 0.018), glow, Vector3(0, 0.005, -zl * 0.5 - 0.075), Vector3(90, 0, 0))
	if rep:
		_part(_cyl(0.028, 0.028, 0.1), steel, Vector3(0, 0.052, -0.02), Vector3(90, 0, 0))
		_part(_box(Vector3(0.012, 0.012, 0.1)), glow, Vector3(0, 0.082, -0.02))
		_part(_box(Vector3(0.04, 0.06, 0.04)), dark, Vector3(0, -0.07, -0.04))
	muzzle.position = Vector3(0, 0.005, -zl * 0.5 - 0.125)

# --- animation -------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if local == null:
		local = Game.world.players.local if Game.world != null and Game.world.players != null else null
	var shown := local != null and local.alive and not local.is_third()
	if visible != shown: visible = shown
	if not shown: return
	var cam := local.cam
	# look sway: the gun lags behind turning
	var look := Vector2(cam.global_rotation.y, cam.global_rotation.x)
	if not _look_init: _last_look = look; _look_init = true
	var dl := Vector2(angle_difference(_last_look.x, look.x), angle_difference(_last_look.y, look.y))
	_last_look = look
	_sway = _sway.lerp((-dl * 1.4).limit_length(0.12), minf(dt * 10.0, 1.0)) if dl.length() > 0.0001 else _sway.lerp(Vector2.ZERO, minf(dt * 7.0, 1.0))
	var bk := Comfort.bob()                                  # view bob switch: walk bob, landing dip and the lift with vertical speed
	var calm := 0.0 if Comfort.reduced_motion() else 1.0     # reduced motion also stops the idle sway and the lag behind turning
	# walk bob
	var speed := 0.0
	if local.is_on_floor(): speed = Vector2(local.velocity.x, local.velocity.z).length()
	_t += dt * (speed * 1.25 + 1.2)
	var bob := clampf(speed / 8.0, 0.0, 1.0)
	var vy := local.velocity.y
	if _prev_vy < -6.0 and local.is_on_floor(): _land = clampf(-_prev_vy / 18.0, 0.1, 0.8)
	_prev_vy = vy
	_land = move_toward(_land, 0.0, dt * 2.5)
	# recoil spring
	# the spring is stepped in slices of at most 1/60 s: one long frame on a slow computer used to blow it up to infinity and the gun vanished for good
	var left := minf(dt, 0.25)
	while left > 0.0:
		var h := minf(left, 1.0 / 60.0)
		_kick_v -= _kick * 120.0 * h + _kick_v * 12.0 * h
		_kick += _kick_v * h
		left -= h
	if not (is_finite(_kick) and is_finite(_kick_v)): _kick = 0.0; _kick_v = 0.0
	_equip = move_toward(_equip, 0.0, dt * 2.6)
	var eq := _equip * _equip
	var p := _rest
	p.x += (sin(_t * 0.9) * 0.006 * (1.0 + bob * bk * 3.5) + _sway.x * 0.35) * calm
	p.y += absf(sin(_t * 1.8)) * 0.014 * bob * bk + (sin(_t * 0.55) * 0.0025 + _sway.y * 0.25) * calm - _land * 0.05 * bk - eq * 0.22 + clampf(-vy, -3.0, 6.0) * -0.004 * bk
	p.z += _kick * 0.09 + eq * 0.05
	var aim_k := ease(ads, -2.0)
	if sight >= 0.0:   # slide from the hip position to straight ahead with the sight line on the crosshair, no sway or yaw
		var target := Vector3(0.0, -sight * _gscale - 0.01, _rest.z)   # a hand's breadth under the crosshair: the gun's rear block does not sit on the target
		p = p.lerp(target, aim_k)
	root.rotation_degrees = Vector3(1.0, 3.0, 0.0) * (1.0 - aim_k)
	position = p + extra_pos
	rotation = Vector3(_kick * 0.22 + _sway.y * 0.3 * calm + eq * -0.9 + _land * 0.15 * bk, _sway.x * 0.5 * calm + eq * 0.25 + sin(_t * 0.9) * 0.004 * bob * bk, -_sway.x * 0.4 * calm + eq * 0.2) * (1.0 - aim_k * 0.8) + extra_rot
	_animate_parts(dt)
	if tool_anim != null: tool_anim.update(dt)
	# flash
	if _flash_t > 0.0:
		_flash_t -= dt
		if _flash_t <= 0.0: _flash.visible = false; _light.light_energy = 0.0
		else: _flash.scale = Vector3.ONE * _flash_size * (_flash_t / FLASH_T)
	# glow: grab state and pulse
	var holding := false
	if (kind == "physgun" or kind == "gravgun") and Game.world != null and Game.world.tools != null: holding = Game.world.tools.local_hold != 0
	energy = move_toward(energy, 1.0 if holding else 0.0, dt * 4.0)
	var pulse := 1.0 + energy * (0.45 + 0.35 * sin(Time.get_ticks_msec() * 0.018)) + _kick * 0.8 + (tool_anim.glow if tool_anim != null else 0.0)
	for i in _glow_mats.size(): _glow_mats[i].set_shader_parameter("emit_energy", _glow_base[i] * (0.55 + 0.45 * pulse + energy * 0.8))
