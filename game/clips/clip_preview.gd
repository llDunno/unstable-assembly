class_name ClipPreview
extends Control
## OWNER H. The live preview of the clip editor: a ReplayStage in its own 3D world drawn into a SubViewport at the
## output aspect, with the same overlay as the renderer. Silent. Holds the fly camera used to place free keyframes.
const BOX := Vector2(880, 500)
var data: ReplayData
var stage: ReplayStage
var spec: Dictionary
var vp: SubViewport
var overlay: ClipOverlay
var rig := ClipSpec.Rig.new()
var fly := {"pos": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0, "fov": 75.0, "on": false}
var _port: SubViewportContainer
var _t := 0.0

func setup(d: ReplayData, s: Dictionary) -> void:
	data = d; spec = s
	_port = SubViewportContainer.new(); _port.stretch = false; _port.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_port)
	vp = SubViewport.new(); vp.own_world_3d = true; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; vp.handle_input_locally = false
	_port.add_child(vp)
	stage = ReplayStage.new(); vp.add_child(stage)
	stage.setup(d, "share" if Game.world != null else "full")
	stage.sound = false
	overlay = ClipOverlay.new(); vp.add_child(overlay)
	apply_spec()
	stage.seek(float(spec["in"]))
	stage.voxels.focus = stage.player_pos(stage.me)
	var rec := stage.recorded_camera()
	if not rec.is_empty():
		var xf: Transform3D = rec.xf
		fly.pos = xf.origin; fly.yaw = xf.basis.get_euler().y; fly.pitch = xf.basis.get_euler().x; fly.fov = float(rec.fov)

func output_size() -> Vector2i: return ClipSpec.size(spec)

## Preview pixel size: the output aspect inside BOX.
func fit() -> Vector2:
	var o := Vector2(output_size())
	var k := minf(BOX.x / o.x, BOX.y / o.y)
	return (o * k).floor()

func apply_spec() -> void:
	var sz := fit()
	vp.size = Vector2i(sz); _port.size = sz; _port.custom_minimum_size = sz; custom_minimum_size = sz; size = sz
	overlay.configure(spec, sz)
	stage.hide_names = bool(spec.hide_names)

## Show clip time t.
func show_time(t: float, dt: float, flying := false) -> void:
	_t = t
	stage.advance(t)
	stage.voxels.pump(6, 3500)
	var c: Dictionary
	if flying or (spec.camera == "free" and (spec.keys as Array).is_empty() and fly.on):
		c = {"xf": Transform3D(Basis.from_euler(Vector3(fly.pitch, fly.yaw, 0.0)), fly.pos), "fov": fly.fov}
	else: c = rig.evaluate(spec, stage, t, dt)
	stage.cam.global_transform = c.xf
	ClipSpec.apply_camera(stage.cam, c.fov, output_size())
	overlay.update_feed(stage, t)

func seek(t: float) -> void:
	stage.seek(t)
	rig.primed = false

func fly_step(dt: float, input: Vector3, fast: bool) -> void:
	var b := Basis.from_euler(Vector3(fly.pitch, fly.yaw, 0.0))
	var sp := (22.0 if fast else 8.0) * dt
	fly.pos += (b * Vector3(input.x, 0.0, -input.z) + Vector3.UP * input.y) * sp
	fly.on = true

func fly_look(rel: Vector2) -> void:
	fly.yaw -= rel.x * 0.003; fly.pitch = clampf(fly.pitch - rel.y * 0.003, -1.5, 1.5); fly.on = true
