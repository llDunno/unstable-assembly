extends Node
## C3 pictures of the human motion, driven through the real Avatar class: a scenario is a function of time that gives velocity, view, flags.
## ./gd shot 100 -- --no-ui --no-save --test=res://tests/c3_shot.gd --scene=jog --cam=side --n=14 --dt=0.12 --prefix=shot_c3 [--body=7] [--held=1]
## Pictures are written as <prefix>_<scene>_<cam>_<index>.png into the project's parent folder (git-ignored).
var cam: Camera3D
var av: Avatar
var prefix := "shot_c3"
var t := 0.0
var scene := "walk"
var held := 0
var _y := 0.0
var _vy := 0.0
var _events := {}
var _pos := Vector3.ZERO
var _fired := {}

func _ready() -> void:
	prefix = str(Config.args.get("prefix", "shot_c3"))
	scene = str(Config.args.get("scene", "walk"))
	get_tree().create_timer(95.0).timeout.connect(func(): print("[c3] timeout"); get_tree().quit(1))
	_env()
	var body := int(Config.args.get("body", 7))
	av = Avatar.new(); add_child(av); av.show_tag = false
	var o := Outfit.default_for(body)
	av.set_view({"outfit": o, "key": "k", "team_color": Color(0, 0, 0, 0)}, int(Config.args.get("lod", 0)))
	held = int(Config.args.get("held", 0))
	if scene in ["aim", "aimflat", "shoot", "reload", "aimup", "aimdown"]: held = maxi(held, 1)
	if scene in ["carry", "carryidle", "carrywalk"]: held = maxi(held, 12)
	av.set_held(held)
	av.set("carry_load", float(Config.args.get("load", 0.0)))
	var props := str(Config.args.get("props", "")) == "1"
	if props:
		for id: String in ["furniture_table_medium", "dungeon_barrel_large", "furniture_chair_a"]:
			if Registry.has_prop(id):
				var v := Registry.prop_visual(id); add_child(v)
				v.position = {"furniture_table_medium": Vector3(-1.8, 0, 0.5), "dungeon_barrel_large": Vector3(1.4, 0, 0.3), "furniture_chair_a": Vector3(1.0, 0, 1.6)}[id] + Vector3(0, Registry.prop_size(id).y * 0.5, 0)
	await get_tree().create_timer(0.3).timeout
	var total := float(Config.args.get("dur", 2.0))
	var n := int(Config.args.get("n", 14))
	var every := total / n
	var cams := str(Config.args.get("cam", "side")).split(",")
	var idx := 0
	var next_t := 0.0
	var last := Time.get_ticks_usec()
	while t < total + 0.001:
		var now := Time.get_ticks_usec()
		var dt := minf((now - last) / 1e6, 0.05)
		if str(Config.args.get("fixed", "1")) == "1": dt = 1.0 / 60.0
		last = now
		t += dt
		_step(dt)
		if t >= next_t:
			next_t += every
			for c: String in cams:
				_cam(c)
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://../%s_%s_%s_%02d.png" % [prefix, scene, c, idx])
			idx += 1
		await get_tree().process_frame
	print("[c3] done ", scene, " frames ", idx, " final state ", av._motion.state if av._motion else "?", " fall ", av._motion.fall_h if av._motion else 0.0)
	get_tree().quit()

func _env() -> void:
	cam = Camera3D.new(); add_child(cam); cam.current = true
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, 35, 0); sun.shadow_enabled = true; sun.light_energy = 1.1; add_child(sun)
	var we := WorldEnvironment.new(); var e := Environment.new()
	var sky := Sky.new(); var pm := ProceduralSkyMaterial.new(); sky.sky_material = pm
	e.background_mode = Environment.BG_SKY; e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = e; add_child(we)
	var fl := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(80, 80); fl.mesh = pl
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.42, 0.55, 0.38); pl.material = m; add_child(fl)
	# a tile grid so sliding feet show against the floor
	var grid := MeshInstance3D.new(); var im := ImmediateMesh.new(); grid.mesh = im
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(-30, 31):
		im.surface_add_vertex(Vector3(i * 0.5, 0.004, -15)); im.surface_add_vertex(Vector3(i * 0.5, 0.004, 15))
		im.surface_add_vertex(Vector3(-15, 0.004, i * 0.5)); im.surface_add_vertex(Vector3(15, 0.004, i * 0.5))
	im.surface_end()
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.2, 0.3, 0.2); gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; im.surface_set_material(0, gm)
	add_child(grid)

## Camera positions around the avatar (which stands near the origin and faces -Z).
func _cam(c: String) -> void:
	var focus := av.position + Vector3(0, float(Config.args.get("fy", 0.95)), 0)
	var d := float(Config.args.get("dist", 4.2))
	var fov := float(Config.args.get("fov", 34.0))
	var from := focus
	match c:
		"front": from = focus + Vector3(0, 0.35, -d)
		"back": from = focus + Vector3(0, 0.35, d)
		"side": from = focus + Vector3(d, 0.25, 0)
		"left": from = focus + Vector3(-d, 0.25, 0)
		"three": from = focus + Vector3(d * 0.7, 0.5, -d * 0.7)
		"top": from = focus + Vector3(0.001, d, 0.001)
		"hi": from = focus + Vector3(d * 0.6, 1.6, -d * 0.5)
	cam.fov = fov; cam.position = from; cam.look_at(focus)

func _flags(extra := 0) -> int: return PMsg.F_GROUND | PMsg.F_ALIVE | extra

func _step(dt: float) -> void:
	var vel := Vector3.ZERO; var yaw := 0.0; var pitch := 0.0; var flags := _flags()
	var speed := float(Config.args.get("speed", 0.0))
	match scene:
		"idle": pass
		"walk": vel = Vector3(0, 0, -1.0) * (speed if speed > 0 else 1.0)
		"jog": vel = Vector3(0, 0, -(speed if speed > 0 else 5.0))
		"sprint": vel = Vector3(0, 0, -(speed if speed > 0 else 8.0)); flags |= PMsg.F_SPRINT
		"back": vel = Vector3(0, 0, (speed if speed > 0 else 3.0))
		"strafe_r": vel = Vector3(speed if speed > 0 else 4.0, 0, 0)
		"strafe_l": vel = Vector3(-(speed if speed > 0 else 4.0), 0, 0)
		"diag": vel = Vector3(3.5, 0, -3.5)
		"diagb": vel = Vector3(3.0, 0, 3.0)
		"crouch": flags |= PMsg.F_CROUCH
		"crouchwalk": vel = Vector3(0, 0, -(speed if speed > 0 else 2.5)); flags |= PMsg.F_CROUCH
		"slide": vel = Vector3(0, 0, -7.0); flags |= PMsg.F_CROUCH
		"turn":   # stand still and swing the view round: the hips follow after 50 degrees
			yaw = clampf((t - 0.3) * 1.3, 0.0, 2.4) - clampf((t - 1.6) * 1.3, 0.0, 2.4)
		"circle":   # jog on a circle, view follows the direction of travel: leans into the turn
			var ang := t * 1.4
			vel = Vector3(-cos(ang), 0, -sin(ang)) * 5.0 * -1.0
			yaw = -ang + PI * 0.5 + PI
			yaw = wrapf(ang * -1.0, -PI, PI)
			vel = Vector3(0, 0, -5.0).rotated(Vector3.UP, yaw)
		"jump": _jump(1.6, flags); return
		"fall": _jump(6.0, flags); return
		"hop": _jump(0.9, flags); return
		"aim": pitch = sin(t * 2.0) * 0.8
		"aimmove": vel = Vector3(3.5, 0, -3.5); pitch = 0.0
		"shoot": if _once("shoot", 0.3): av.shoot()
		"reload": if _once("reload", 0.2): av.act(HumanMotion.ACT_RELOAD)
		"melee": if _once("melee", 0.2): av.act(HumanMotion.ACT_MELEE, 0)
		"sword": if _once("melee", 0.2): av.act(HumanMotion.ACT_MELEE, 1)
		"throw": if _once("throw", 0.2): av.act(HumanMotion.ACT_THROW)
		"hit": if _once("hit", 0.2): av.hurt(0)
		"hit_back": if _once("hit", 0.2): av.hurt(4)
		"hit_left": if _once("hit", 0.2): av.hurt(2)
		"hit_right": if _once("hit", 0.2): av.hurt(6)
		"knock": if _once("hit", 0.2): av.hurt(8)
		"dead": if t > 0.3: flags = PMsg.F_GROUND
		"spawn": flags = (PMsg.F_GROUND if t > 0.3 else PMsg.F_GROUND | 0) | (PMsg.F_ALIVE if t > 0.3 else 0)
		"sit": flags |= PMsg.F_SEATED
		"drive": flags |= PMsg.F_SEATED | PMsg.F_DRIVER
		"fly": flags = PMsg.F_ALIVE | PMsg.F_NOCLIP; vel = Vector3(0, 0, -9.0)
		"surf": flags = PMsg.F_ALIVE | PMsg.F_SURF; vel = Vector3(-6.0, -2.0, -6.0)
		"swim": flags = PMsg.F_ALIVE | PMsg.F_SWIM; vel = Vector3(0, 0, -1.6)
		"carry", "carrywalk": flags |= PMsg.F_CARRY; vel = Vector3(0, 0, -(speed if speed > 0 else 1.2))
		"carryidle": flags |= PMsg.F_CARRY
		"wave": flags |= 1 << PMsg.EMOTE_SHIFT
		"point": flags |= 2 << PMsg.EMOTE_SHIFT; pitch = 0.1
		"yes": flags |= 3 << PMsg.EMOTE_SHIFT
		"no": flags |= 4 << PMsg.EMOTE_SHIFT
		"dance": flags |= 5 << PMsg.EMOTE_SHIFT
		"fold": flags |= 6 << PMsg.EMOTE_SHIFT
		"ground": flags |= 7 << PMsg.EMOTE_SHIFT
		"talk": flags |= 8 << PMsg.EMOTE_SHIFT
		"aimflat": pass
		"aimup": pitch = 0.9
		"aimdown": pitch = -0.9
	_pos += vel * dt
	if str(Config.args.get("travel", "0")) == "1":
		av.position = Vector3(0, 0, 0) + Vector3(_pos.x, 0, _pos.z)
		cam.position += Vector3.ZERO
	av.update_motion(dt, vel, yaw, pitch, flags)

func _once(k: String, at: float) -> bool:
	if t >= at and not _fired.has(k): _fired[k] = true; return true
	return false

## A ballistic hop (h < 3: a jump from the ground) or a fall of h metres from a ledge, starting at 0.3 s.
var _jstate := 0
func _jump(h: float, flags: int) -> void:
	var dt := 1.0 / 60.0
	var fl := flags
	var vx := Vector3(0, 0, -2.0 if h > 3.0 else 0.0)
	if _jstate == 0 and t >= 0.3:
		_jstate = 1
		if h < 3.0: _vy = sqrt(2.0 * 20.0 * h) if h < 1.0 else 7.2
		else: _y = h; _vy = 0.0
	if _jstate == 1:
		_vy -= 20.0 * dt; _y += _vy * dt
		fl = PMsg.F_ALIVE
		if _y <= 0.0 and _vy < 0.0: _y = 0.0; _jstate = 2; fl = flags
	av.position.y = _y
	av.update_motion(dt, Vector3(vx.x, _vy if _jstate == 1 else 0.0, vx.z), 0.0, 0.0, fl)
