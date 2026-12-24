class_name ToolGunAnim
extends RefCounted
## OWNER B. What a tool gun does with its hands and parts when you click: trigger, prongs / claws, coils, core pulse,
## muzzle glow and a coloured tint, different for each outcome (see ToolFeedback.Outcome). GunView calls update() every
## rendered frame; everything is a spring or a decay, so it never needs the server and never stacks up.
const RED := Color(1.0, 0.25, 0.2)
const AMBER := Color(1.0, 0.7, 0.2)
const WHITE := Color(0.9, 0.97, 1.0)

var gun: GunView
var kind := ""
var glow := 0.0            ## extra emission, added by GunView
var _trig := 0.0
var _trig_v := 0.0
var _claw := 0.0           ## prongs: > 0 flared, < 0 clamped
var _claw_v := 0.0
var _spin := 0.0           ## extra spin speed of coils / prongs, rad/s
var _spin_angle := 0.0
var _screen := 0.0
var _tint := 0.0
var _tint_color := Color.WHITE
var _base_accent := Color.WHITE
var _tinted := false
var _flash_t := 0.0
var _flash_color := Color.WHITE
var _pending := false      ## link tools: waiting for the second click
var _working := false      ## button held with nothing in range
var _time := 0.0
var _strain := 0.0         ## 0..1 smoothed: the held thing is blocked or too heavy (ToolFeedback.hold.strain)
var _strain_in := 0.0
var _parts := {}           ## name -> [node, rest transform]
var _prongs: Array = []    ## [node, rest transform]

func attach(g: GunView, k: String) -> void:
	gun = g; kind = k; _base_accent = g.accent
	if Quality.level() < 1 and g._light != null: g._light.visible = false   # low quality: no light from the muzzle
	for n in ["Trigger", "Core", "Coils", "Prongs", "Screen", "Glow"]:
		var node := g.root.find_child(n, true, false) as Node3D
		if node != null: _parts[n] = [node, node.transform]
	if _parts.has("Prongs"):
		for c in (_parts["Prongs"][0] as Node3D).get_children():
			if c is Node3D: _prongs.append([c, (c as Node3D).transform])

## outcome: ToolFeedback.Outcome as int; action: "primary" | "secondary" | "reload"
func react(outcome: int, action: String) -> void:
	match outcome:
		ToolFeedback.Outcome.HIT:
			_trig_v += 9.0; glow = maxf(glow, 0.9); _spin += 7.0
			_claw_v += 7.0 if kind == "physgun" else (-9.0 if kind == "gravgun" and action == "secondary" else 6.0)
			_screen = 1.0
			gun.fire(0.35 if kind == "gravgun" and action == "primary" else 0.18)
			_flash(gun.accent.lerp(WHITE, 0.35), 0.8, 0.07)
		ToolFeedback.Outcome.NONE:
			_trig_v += 6.0; glow = maxf(glow, 0.25); _claw_v += 2.5; _screen = maxf(_screen, 0.25)
			gun._kick_v += 0.1
		ToolFeedback.Outcome.DENIED:
			_trig_v += 6.0; _claw_v -= 8.0; _tint_to(RED, 0.28); glow = maxf(glow, 0.4)
			gun._kick_v += 0.08
			_flash(RED, 0.5, 0.06)
		ToolFeedback.Outcome.FAR:
			_trig_v += 5.0; _claw_v -= 4.0; _tint_to(AMBER, 0.22); glow = maxf(glow, 0.3)
			gun._kick_v += 0.06
		ToolFeedback.Outcome.WAIT:
			_trig_v += 9.0; glow = maxf(glow, 1.0); _spin += 4.0; _screen = 1.0; _claw_v += 5.0
			gun.fire(0.15); _flash(gun.accent.lerp(WHITE, 0.2), 0.7, 0.08)
		ToolFeedback.Outcome.SUCCESS:
			glow = maxf(glow, 1.3); _spin += 9.0; _screen = 1.0; _claw_v += 5.0
			gun._kick_v += 0.3; _flash(gun.accent.lerp(WHITE, 0.6), 1.0, 0.09)
		ToolFeedback.Outcome.REFUSED:
			_claw_v -= 9.0; _tint_to(RED, 0.4); glow = maxf(glow, 0.5); gun._kick_v -= 0.15
			_flash(RED, 0.6, 0.08)

func set_strain(k: float) -> void: _strain_in = k

## A click inside the cooldown of the punt: the claws jolt shut, a small knock, no flash.
func cooldown() -> void:
	_claw_v -= 7.0; _trig_v += 5.0; glow = maxf(glow, 0.2); gun._kick_v += 0.05

## The wheel: the claws slide with the direction, a little glow; at the end of the range (moved false) they only knock.
func wheel(dir: int, moved: bool) -> void:
	_claw_v += (4.0 * float(dir)) if moved else -3.0
	glow = maxf(glow, 0.35 if moved else 0.15); _spin += 2.0; _trig_v += 2.0

func set_pending(on: bool) -> void: _pending = on
func set_working(on: bool) -> void: _working = on

## gravity gun punt: the claws snap open and the gun jumps back
func punt() -> void:
	_claw_v += 16.0; _spin += 14.0; glow = maxf(glow, 1.6); _trig_v += 10.0
	gun._kick_v += 2.2
	_flash(gun.accent.lerp(WHITE, 0.5), 1.4, 0.11)

func _tint_to(c: Color, seconds: float) -> void:
	if not _tinted: _base_accent = gun.accent
	_tinted = true; _tint = seconds; _tint_color = c
	gun.set_accent(c)

func _flash(c: Color, size: float, seconds: float) -> void:
	_flash_t = seconds; _flash_color = c
	if gun._flash == null: return
	var k := Comfort.flash()
	gun._flash.visible = k > 0.0
	gun._flash.rotation.z = randf() * TAU
	gun._flash.scale = Vector3.ONE * size * 0.55 * randf_range(0.85, 1.15) * k
	var m := (gun._flash.mesh as QuadMesh).material as StandardMaterial3D
	if m != null: m.albedo_color = Color(c.r, c.g, c.b, 0.9)
	if Quality.level() >= 1 and gun._light != null:
		gun._light.light_color = c; gun._light.light_energy = 1.6 * size * k
	gun._flash_t = seconds

func update(dt: float) -> void:
	_time += dt
	# springs
	_trig_v -= _trig * 220.0 * dt + _trig_v * 22.0 * dt
	_trig = clampf(_trig + _trig_v * dt, -0.1, 1.2)
	_claw_v -= _claw * 160.0 * dt + _claw_v * 14.0 * dt
	_claw = clampf(_claw + _claw_v * dt, -1.2, 1.6)
	glow = move_toward(glow, 0.0, dt * 4.0)
	_spin = move_toward(_spin, 0.0, dt * 14.0)
	_screen = move_toward(_screen, 0.0, dt * 3.0)
	if _tinted:
		_tint -= dt
		if _tint <= 0.0: _tinted = false; gun.set_accent(_base_accent)
	var want_glow := 0.0
	if _pending: want_glow = 0.35 + 0.25 * sin(_time * 7.0); _screen = maxf(_screen, 0.45 + 0.3 * sin(_time * 7.0))
	if _working:
		want_glow = 0.35 + 0.2 * sin(_time * 31.0) * sin(_time * 11.0)
		_spin = maxf(_spin, 5.0); _claw = lerpf(_claw, 0.25 + 0.15 * sin(_time * 19.0), minf(dt * 8.0, 1.0))
	# strain: the prongs tremble and the tool shivers, the core flickers and the hue turns amber; the shape of it (tremble, flicker) says it, not the hue alone
	_strain = move_toward(_strain, _strain_in, dt * 5.0)
	if _strain > 0.04:
		if not Comfort.reduced_motion():
			_claw += sin(_time * 83.0) * 0.12 * _strain
			gun.extra_pos = Vector3(sin(_time * 61.0), cos(_time * 53.0), 0.0) * 0.0025 * _strain
		want_glow = maxf(want_glow, _strain * (0.35 + 0.3 * absf(sin(_time * 47.0))))
		_spin = maxf(_spin, 2.5 * _strain)
		if _strain > 0.35:
			if not _tinted: _tint_to(AMBER, 0.1)
			else: _tint = maxf(_tint, 0.1)   # amber for as long as it strains
	elif gun.extra_pos != Vector3.ZERO: gun.extra_pos = Vector3.ZERO
	glow = maxf(glow, want_glow)
	_spin_angle += _spin * dt
	_apply()

func _apply() -> void:
	if _parts.has("Trigger"):
		var pr: Array = _parts["Trigger"]; var t: Transform3D = pr[1]
		(pr[0] as Node3D).transform = Transform3D(t.basis * Basis(Vector3.RIGHT, _trig * 0.7), t.origin)
	for n in ["Coils", "Prongs"]:
		if _parts.has(n):
			(_parts[n][0] as Node3D).transform *= Transform3D(Basis(Vector3(0, 0, 1), _spin_angle), Vector3.ZERO)
	if _parts.has("Core"):
		var pr: Array = _parts["Core"]; var t: Transform3D = pr[1]
		(pr[0] as Node3D).transform = Transform3D(t.basis.scaled(Vector3.ONE * (1.0 + glow * 0.18)), t.origin)
	var s := 1.0 + _claw * 0.7
	for pr: Array in _prongs:
		var t: Transform3D = pr[1]
		(pr[0] as Node3D).transform = Transform3D(t.basis, Vector3(t.origin.x * s, t.origin.y * s, t.origin.z))
