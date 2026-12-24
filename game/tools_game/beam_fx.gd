class_name BeamFx
extends Node3D
## OWNER B. Client: energy beams from a player's tool to the prop they hold (physgun cyan, gravity gun orange):
## a curved ribbon with a hot core, flicker, a light and sparks at the grab point.
const COLORS := {"physgun": Color(0.25, 0.85, 1.0), "gravgun": Color(1.0, 0.55, 0.12)}
const STEPS := 26
var world: World
var _beams := {}  ## pid -> {node, peer, kind, outer, core, light, sparks, glow, last_end, bend}
var _pulses: Array = []  ## short beams from the gun to the aim point: {mi, from (a Node3D, or an Avatar: its muzzle), to, t, life, col, width, stub}
var strain := 0.0  ## 0..1 how hard the own held prop is blocked or too heavy (ToolFeedback.hold.strain): the own beam shivers, thins and turns amber
const AMBER := Color(1.0, 0.72, 0.25)
const MAX_LIGHTS := 4   ## beam lights lit at once (the rule is 8 effect lights for everything)
const SPARKS := 14      ## particles of the sparks at one grab point; only the beams that may light (the MAX_LIGHTS nearest) spark, none on Low

## Runs after the bodies and the held props of the frame, so the muzzle and the grab point it reads are the ones drawn in this frame.
func _init() -> void: process_priority = 100

func set_hold(pid: int, peer: int, kind: String) -> void:
	clear(pid)
	if Net.is_dedicated() or kind == "hand": return   # carried by hand: no beam
	var col: Color = COLORS.get(kind, Color.WHITE)
	var root := Node3D.new()
	var outer := MeshInstance3D.new(); outer.mesh = ImmediateMesh.new(); outer.material_override = Fx.ribbon_material(1.3)
	var core := MeshInstance3D.new(); core.mesh = ImmediateMesh.new(); core.material_override = Fx.ribbon_material(2.0)
	for m: MeshInstance3D in [outer, core]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.top_level = true
		m.custom_aabb = AABB(Vector3(-300, -300, -300), Vector3(600, 600, 600)); root.add_child(m)
	var light := OmniLight3D.new(); light.light_color = col; light.omni_range = 5.0; light.light_energy = 1.4; light.shadow_enabled = false
	light.visible = Quality.level() >= 1; root.add_child(light)
	var sp := CPUParticles3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(0.018, 0.018, 0.11)
	var sm := StandardMaterial3D.new(); sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.vertex_color_use_as_albedo = true; sm.albedo_color = Color(2, 2, 2, 1); sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; bm.material = sm
	sp.mesh = bm; sp.amount = SPARKS; sp.lifetime = 0.35; sp.explosiveness = 0.0; sp.randomness = 0.6; sp.direction = Vector3.UP; sp.spread = 180.0
	sp.initial_velocity_min = 0.8; sp.initial_velocity_max = 2.6; sp.gravity = Vector3(0, -6, 0)
	sp.color_ramp = Fx._ramp([Color(1, 1, 1, 1), col, Color(col.r, col.g, col.b, 0.0)], [0.0, 0.3, 1.0])
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; sp.top_level = true; sp.emitting = false   # _process switches it on by quality and rank
	root.add_child(sp)
	var glow := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2.ONE * 0.16   # small and faint: the glow at the grab point never hides the prop
	var gm := StandardMaterial3D.new(); gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; gm.albedo_texture = Fx.soft_texture()
	gm.albedo_color = Color(col.r, col.g, col.b, 0.3); qm.material = gm; glow.mesh = qm; glow.top_level = true
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; root.add_child(glow)
	add_child(root)
	_beams[pid] = {"node": root, "peer": peer, "kind": kind, "outer": outer, "core": core, "light": light, "sparks": sp, "glow": glow, "last_end": Vector3.ZERO, "bend": Vector3.ZERO, "col": col}

## A short beam from the gun's muzzle to the aim point (a tool click). stub: a dim flicker that just shows the gun working. from_node may be a fixed Vector3 start, or an
## Avatar (another player's body, or the own one in third person): the beam then starts at the tool in its hand.
func pulse(from_node: Variant, to: Vector3, col: Color, life := 0.1, width := 1.0, stub := false) -> void:
	if Net.is_dedicated() or not (from_node is Vector3 or is_instance_valid(from_node)): return
	if _pulses.size() >= 6: _free_pulse(_pulses.pop_front())
	var mi := MeshInstance3D.new(); mi.mesh = ImmediateMesh.new(); mi.material_override = Fx.ribbon_material(1.2)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.top_level = true
	mi.custom_aabb = AABB(Vector3(-300, -300, -300), Vector3(600, 600, 600))
	add_child(mi)
	_pulses.append({"mi": mi, "from": from_node, "to": to, "t": 0.0, "life": life, "col": col, "width": width, "stub": stub})

## The flash of another player's tool click (weld, rope, paint, remove: ToolServer.FLASH): from the tool in that body's hand to the spot.
func flash(peer: int, to: Vector3, col: Color) -> void:
	var av := _avatar_of(peer)
	if av == null: return
	av.aim_at(to, 0.3)
	pulse(av, to, col, 0.12, 1.1)

func _free_pulse(p: Dictionary) -> void:
	if is_instance_valid(p.mi): p.mi.queue_free()

func _update_pulses(dt: float, cp: Vector3) -> void:
	for i in range(_pulses.size() - 1, -1, -1):
		var p: Dictionary = _pulses[i]
		p.t += dt
		if p.t >= p.life or not (p.from is Vector3 or is_instance_valid(p.from)): _free_pulse(p); _pulses.remove_at(i); continue
		var k: float = p.t / p.life
		var a: Vector3 = p.from if p.from is Vector3 else ((p.from as Avatar).muzzle_global() if p.from is Avatar else (p.from as Node3D).global_position)
		var b: Vector3 = p.to
		var head := a.lerp(b, minf(k * 3.0, 1.0))
		var tail := a.lerp(b, maxf((k - 0.35) * 1.55, 0.0))
		var col: Color = p.col
		var alpha := (1.0 - k) * (0.5 if p.stub else 1.0)
		var pts := PackedVector3Array([tail, tail.lerp(head, 0.5), head])
		Fx.ribbon_mesh(p.mi.mesh, pts, cp, 0.011 * float(p.width), Color(col.r, col.g, col.b, alpha) * Color(2.2, 2.2, 2.2, 1.0), 0.6)

func clear(pid: int) -> void:
	var b: Dictionary = _beams.get(pid, {})
	if b.is_empty(): return
	_beams.erase(pid)
	if is_instance_valid(b.node): b.node.queue_free()

## The drawn body of a player when it can carry the beam: another player's, or the own one in third person (hidden in first person, where the tool
## in the camera carries it). null: no body to read.
func _avatar_of(peer: int) -> Avatar:
	var n := world.players.node_of(peer)
	var av: Avatar = null
	if n is LocalController: av = (n as LocalController).avatar
	elif n is RemotePlayer: av = (n as RemotePlayer).avatar
	return av if av != null and av.visible and av.is_inside_tree() and n.visible else null

## Where the beam of `peer` leaves the tool: the muzzle in that body's hand, read from the skeleton in this frame (the body is told where the beam ends, so
## it holds the barrel on it and is updated every frame while the beam lives, at any distance); the own tool in the camera in first person.
func muzzle_of(peer: int, end: Vector3) -> Vector3:
	var av := _avatar_of(peer)
	if av != null:
		av.aim_at(end, 0.3)
		return av.muzzle_global()
	if peer == Net.my_id():
		var h := world.handler_for("tool:physgun") as ToolHandler
		if h: return h.muzzle_pos()
	var n := world.players.node_of(peer)
	if n: return n.global_position + Vector3(0, 1.25, 0)
	return Vector3.ZERO

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var cp: Vector3 = cam.global_position if cam else Vector3.ZERO
	var t := Time.get_ticks_msec() * 0.001
	_update_pulses(dt, cp)
	var lit := _lit(cp)
	var sparking := 0
	for pid: int in _beams.keys():
		var b: Dictionary = _beams[pid]
		var prop := world.props.get_prop(pid)
		if prop == null or prop.held_by == 0: clear(pid); continue
		var e := prop.shown_xf() * (prop.grab_local if b.kind == "physgun" else Vector3.ZERO)   # the pose that is drawn, not the body
		var a := muzzle_of(b.peer, e)
		b.start = a   # where this frame's beam leaves the tool (tests compare it with the drawn tip)
		var root: Node3D = b.node
		var d := e - a
		var len := d.length()
		root.visible = len > 0.05 and a != Vector3.ZERO
		if not root.visible: (b.sparks as CPUParticles3D).emitting = false; continue
		var y := d / len
		var sk: float = strain if b.peer == Net.my_id() else 0.0   # the own hold only: the others' aim is not known here
		var sm := 0.0 if Comfort.reduced_motion() else sk   # what moves (the shiver, the faster flicker) asks Comfort; the thinner beam and the amber stay, they are still
		# the beam trails behind a moving prop
		var end_v: Vector3 = (e - b.last_end) / maxf(dt, 0.001) if b.last_end != Vector3.ZERO else Vector3.ZERO
		b.last_end = e
		b.bend = (b.bend as Vector3).lerp((-end_v * 0.05).limit_length(len * 0.25), minf(dt * 6.0, 1.0))
		var side := y.cross(Vector3.UP if absf(y.y) < 0.98 else Vector3.RIGHT).normalized()
		var up := side.cross(y)
		var flick := 0.8 + 0.2 * sin(t * (53.0 + 40.0 * sm)) + 0.1 * sin(t * 17.0 + pid)
		var pts := PackedVector3Array()
		var pts2 := PackedVector3Array()
		var shiver := 1.0 + 2.2 * sm   # blocked or too heavy: the ribbon shivers more, and gets thinner, so the strain reads by shape and not by colour alone
		for i in STEPS + 1:
			var k := float(i) / STEPS
			var arch := sin(k * PI)
			var base := a + d * k + (b.bend as Vector3) * arch * 1.6
			var rip := arch * 0.045 * (1.0 + 0.6 * sin(t * 3.0)) * shiver
			var wob := side * sin(k * 17.0 - t * 22.0 * shiver) * rip + up * cos(k * 13.0 - t * 19.0 * shiver) * rip
			pts.append(base + wob)
			pts2.append(base + wob * 0.5 + side * sin(k * 31.0 + t * 40.0) * arch * 0.012)
		var col: Color = (b.col as Color).lerp(AMBER, sk * 0.6)
		Fx.ribbon_mesh(b.outer.mesh, pts, cp, 0.085 * flick * (1.0 - 0.4 * sk), Color(col.r, col.g, col.b, 0.75 * flick), 0.5)
		Fx.ribbon_mesh(b.core.mesh, pts2, cp, 0.022, Color(1.0, 1.0, 1.0, 1.0) * Color(1.6, 1.6, 1.6, 1.0) * flick * (1.0 - 0.45 * sk), 0.4)   # strain: the hot core dims, so the end of the beam never whitens the prop
		var li: OmniLight3D = b.light
		li.global_position = e + (a - e).normalized() * minf(0.7, len * 0.4) + Vector3.UP * 0.2   # off the prop's face: a light 10 cm above it whitens the face it lights
		li.light_energy = (0.8 + 0.5 * flick) * (1.0 - 0.4 * sk)
		li.visible = Quality.level() >= 1 and lit.has(pid)
		var spark_on: bool = Quality.level() >= 1 and lit.has(pid)   # Low: no sparks and no light, a ribbon only; the farther beams are a ribbon only too
		(b.sparks as CPUParticles3D).emitting = spark_on
		if spark_on: sparking += SPARKS
		(b.sparks as CPUParticles3D).global_position = e
		(b.sparks as CPUParticles3D).speed_scale = 1.0 + 1.2 * sm
		(b.glow as Node3D).global_position = e
		(b.glow as Node3D).scale = Vector3.ONE * (0.8 + 0.4 * flick) * (1.0 - 0.35 * sk)
	FxPool.set_ambient("beams", sparking)   # the held beams take their sparks from the one particle budget: the bursts get what is left

## The pids whose beam may light the scene: the MAX_LIGHTS nearest to the camera (effect lights are capped for everything).
func _lit(cp: Vector3) -> Dictionary:
	var out := {}
	if _beams.size() <= MAX_LIGHTS:
		for pid: int in _beams: out[pid] = true
		return out
	var order: Array = _beams.keys()
	order.sort_custom(func(x: int, y: int) -> bool: return (_beams[x].last_end as Vector3).distance_squared_to(cp) < (_beams[y].last_end as Vector3).distance_squared_to(cp))
	for i in MAX_LIGHTS: out[order[i]] = true
	return out
