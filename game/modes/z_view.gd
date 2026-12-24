class_name ZView
extends Node3D
## OWNER Z. What Barricade draws in the 3D world: the Beacon (a pulsing crystal on a pad with a tall beam you can see across
## the map), the four gates (red when zombies come through them), tar patches and the markers of downed players.
## Reads the server's mode state (state.bar); nothing here is networked on its own.
var mode: Node
var _beacon: Node3D
var _crystal: MeshInstance3D
var _light: OmniLight3D
var _beam: MeshInstance3D
var _ring: MeshInstance3D
var _gates: Array[Dictionary] = []
var _tar: Node3D
var _down: Node3D
var _bar := {}
var _t := 0.0
var _beacon_marks: Array[Node3D] = []   ## the name and the diamond: they hide while they would sit under the banner, a card, the message or the result
var _shield := 0.0

func _ready() -> void:
	_tar = Node3D.new(); add_child(_tar)
	_down = Node3D.new(); add_child(_down)
	Game.mode_state_changed.connect(_on_state)
	if not Game.mode_state.is_empty(): _on_state(Game.mode_state)

static func _mat(color: Color, glow := 0.0, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	if glow > 0.0: m.emission_enabled = true; m.emission = color; m.emission_energy_multiplier = glow
	if alpha < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED if alpha < 1.0 else BaseMaterial3D.CULL_BACK
	return m

func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = mat; mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _on_state(s: Dictionary) -> void:
	_bar = s.get("bar", {})
	if _bar.is_empty(): return
	if _beacon == null: _build_beacon(_bar.beacon[0])
	if not (_bar.get("truck", {}) as Dictionary).is_empty(): _beacon.scale = Vector3.ONE * 0.6   # on the truck the Beacon is smaller than on the ground
	if _gates.is_empty(): _build_gates()
	var b: Array = _bar.beacon
	var frac := clampf(float(b[1]) / maxf(1.0, float(b[2])), 0.0, 1.0)
	var col := Color(0.25, 0.9, 1.0).lerp(Color(1.0, 0.3, 0.25), 1.0 - frac)
	(_crystal.material_override as StandardMaterial3D).albedo_color = col; (_crystal.material_override as StandardMaterial3D).emission = col
	_light.light_color = col
	(_beam.material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.16)
	(_beam.material_override as StandardMaterial3D).emission = col
	_shield = float(b[3])
	_ring.visible = _shield > 0.0
	for i in _gates.size():
		if i < _bar.gates.size(): (_gates[i].node as Node3D).position = _bar.gates[i][0]   # the gates follow the truck of Rolling Fortress
		var on: bool = i < _bar.gates.size() and _bar.gates[i][1] and _bar.sub == "wave"
		var scout: bool = mode.me.get("role", "") == "scout"
		var next_on: bool = int(i) in _bar.next and ((_bar.sub == "break" and scout) or _bar.sub == "setup")   # before wave 1 everybody sees where it comes from
		var c := Color(1.0, 0.25, 0.2) if on else (Color(1.0, 0.75, 0.25) if next_on else Color(0.35, 0.37, 0.4))
		for mi: MeshInstance3D in _gates[i].frame:
			(mi.material_override as StandardMaterial3D).albedo_color = c; (mi.material_override as StandardMaterial3D).emission = c
			(mi.material_override as StandardMaterial3D).emission_energy_multiplier = 2.0 if on else (1.2 if next_on else 0.0)
		_gates[i].beam.visible = on
		_gates[i].light.visible = on or next_on
		_gates[i].mark.visible = on or next_on
	_sync_tar(); _sync_downed()

func _build_beacon(pos: Vector3) -> void:
	_beacon = Node3D.new(); _beacon.position = pos; add_child(_beacon)
	var pad := CylinderMesh.new(); pad.top_radius = 1.9; pad.bottom_radius = 2.2; pad.height = 0.3
	_mesh(_beacon, pad, _mat(Color(0.18, 0.2, 0.24)), Vector3(0, 0.15, 0))
	var step := CylinderMesh.new(); step.top_radius = 1.2; step.bottom_radius = 1.4; step.height = 0.25
	_mesh(_beacon, step, _mat(Color(0.28, 0.3, 0.34), 0.2), Vector3(0, 0.42, 0))
	var pillar := CylinderMesh.new(); pillar.top_radius = 0.28; pillar.bottom_radius = 0.4; pillar.height = 2.0
	_mesh(_beacon, pillar, _mat(Color(0.22, 0.25, 0.3)), Vector3(0, 1.5, 0))
	var gem := PrismMesh.new(); gem.size = Vector3(1.0, 1.4, 1.0)
	_crystal = _mesh(_beacon, gem, _mat(Color(0.25, 0.9, 1.0), 2.5), Vector3(0, 3.1, 0))
	var beam := CylinderMesh.new(); beam.top_radius = 0.25; beam.bottom_radius = 0.6; beam.height = 70.0; beam.radial_segments = 12
	_beam = _mesh(_beacon, beam, _mat(Color(0.25, 0.9, 1.0), 1.5, 0.16), Vector3(0, 36.0, 0))
	var sh := SphereMesh.new(); sh.radius = 3.2; sh.height = 6.4
	_ring = _mesh(_beacon, sh, _mat(Color(0.3, 0.6, 1.0), 1.0, 0.18), Vector3(0, 1.5, 0))
	_ring.visible = false
	_light = OmniLight3D.new(); _light.omni_range = 16.0; _light.light_energy = 2.2; _light.position = Vector3(0, 3.0, 0); _light.shadow_enabled = false
	_beacon.add_child(_light)
	var lab := Label3D.new(); lab.text = "BEACON"; lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED; lab.pixel_size = 0.0055; lab.font_size = 64
	lab.modulate = Color(0.8, 1.0, 1.0); lab.outline_size = 12; lab.position = Vector3(0, 4.7, 0); lab.no_depth_test = true
	_beacon.add_child(lab)
	_beacon_marks = [lab, _mark(_beacon, Marks.Kind.GOAL, 5.7)]   # the goal's diamond over its name

## A billboard of a shared mark (shape as well as colour) over a world label.
func _mark(parent: Node3D, kind: int, y: float) -> Sprite3D:
	var sp := Sprite3D.new(); sp.texture = Marks.texture(kind); sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED; sp.pixel_size = 0.016
	sp.no_depth_test = true; sp.shaded = false; sp.position = Vector3(0, y, 0)
	parent.add_child(sp)
	return sp

func _build_gates() -> void:
	var list: Array = _bar.gates
	for i in list.size():
		var g := Node3D.new(); g.position = list[i][0]; add_child(g)
		var frame: Array[MeshInstance3D] = []
		for dx in [-1.8, 1.8]:
			var post := BoxMesh.new(); post.size = Vector3(0.6, 4.5, 0.6)
			frame.append(_mesh(g, post, _mat(Color(0.35, 0.37, 0.4), 0.0), Vector3(dx, 2.25, 0)))
		var lin := BoxMesh.new(); lin.size = Vector3(4.2, 0.6, 0.6)
		frame.append(_mesh(g, lin, _mat(Color(0.35, 0.37, 0.4)), Vector3(0, 4.5, 0)))
		var beam := CylinderMesh.new(); beam.top_radius = 0.9; beam.bottom_radius = 1.6; beam.height = 40.0
		var bm := _mesh(g, beam, _mat(Color(1.0, 0.25, 0.2), 1.4, 0.14), Vector3(0, 20.0, 0)); bm.visible = false
		var lamp := OmniLight3D.new(); lamp.light_color = Color(1.0, 0.3, 0.2); lamp.omni_range = 12.0; lamp.light_energy = 2.0; lamp.position = Vector3(0, 3.5, 0); lamp.visible = false
		g.add_child(lamp)
		var lab := Label3D.new(); lab.text = "GATE %d" % (i + 1); lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED; lab.pixel_size = 0.0065; lab.font_size = 64
		lab.modulate = Color(1.0, 0.85, 0.7); lab.outline_size = 12; lab.position = Vector3(0, 5.4, 0)
		g.add_child(lab)
		var mk := _mark(g, Marks.Kind.DANGER, 6.6); mk.visible = false
		_gates.append({"node": g, "frame": frame, "beam": bm, "light": lamp, "mark": mk})

func _sync_tar() -> void:
	var zones: Array = _bar.tar
	while _tar.get_child_count() > zones.size(): var c := _tar.get_child(0); _tar.remove_child(c); c.queue_free()
	while _tar.get_child_count() < zones.size():
		var disc := CylinderMesh.new(); disc.top_radius = 1.0; disc.bottom_radius = 1.0; disc.height = 0.06
		_mesh(_tar, disc, _mat(Color(0.07, 0.06, 0.08), 0.0, 0.92))
	for i in zones.size():
		var mi := _tar.get_child(i) as MeshInstance3D
		mi.position = (zones[i][0] as Vector3) + Vector3(0, 0.05, 0); mi.scale = Vector3(zones[i][1], 1, zones[i][1])

func _sync_downed() -> void:
	var list: Array = _bar.downed
	while _down.get_child_count() > list.size(): var c := _down.get_child(0); _down.remove_child(c); c.queue_free()
	while _down.get_child_count() < list.size():
		var n := Node3D.new(); _down.add_child(n)
		var ring := TorusMesh.new(); ring.inner_radius = 0.7; ring.outer_radius = 0.9
		_mesh(n, ring, _mat(Color(1.0, 0.8, 0.2), 2.0), Vector3(0, 0.1, 0))
		var lab := Label3D.new(); lab.name = "L"; lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED; lab.pixel_size = 0.0055; lab.font_size = 64; lab.outline_size = 12
		lab.modulate = Color(1.0, 0.85, 0.3); lab.position = Vector3(0, 1.4, 0); lab.no_depth_test = true; n.add_child(lab)
	for i in list.size():
		var n := _down.get_child(i) as Node3D
		n.position = list[i][1]
		var p: PlayerInfo = Game.players.get(list[i][0])
		(n.get_node("L") as Label3D).text = "%s  HOLD E" % (p.name if p != null else "Teammate")

func _process(dt: float) -> void:
	_t += dt
	_hide_marks_under_hud()
	if _beacon != null and not (_bar.get("truck", {}) as Dictionary).is_empty() and mode != null and mode.world != null:   # Rolling Fortress: the Beacon rides on the truck
		var tr: Prop = mode.world.props.get_prop(int(_bar.truck.pid))
		if tr != null and tr.is_inside_tree(): _beacon.global_position = tr.global_transform * V4Truck.BEACON_AT
	if _crystal != null:
		_crystal.rotation.y += dt * 0.8
		_crystal.position.y = 3.1 + sin(_t * 1.6) * 0.12
		_light.light_energy = 2.0 + sin(_t * 3.0) * 0.4

## The Beacon is 7 m ahead of the spawn at level pitch, so its name and diamond project into the top-centre HUD stack: there they hide (no_depth_test would draw them over it).
func _hide_marks_under_hud() -> void:
	var cam := get_viewport().get_camera_3d()
	var scr := GameScreen.current
	for m in _beacon_marks:
		if not is_instance_valid(m): continue
		m.add_to_group("beacon_marks")
		m.visible = cam == null or scr == null or cam.is_position_behind(m.global_position) or not scr.top_stack_covers(cam.unproject_position(m.global_position))
