extends Node
## Pictures of the beam start (polish wave 4, owner's beam addition): another player holds a physgun with a prop on the beam, seen from the side;
## the beam must leave the tip of the tool. Also the flash of a tool click of another player. Listen host with rendering:
##   APPDATA=<fresh> ./gd shot 90 -- --host --port=P --no-save --no-first-run --map=meadow --mode=sandbox --no-ui --no-vsync --test=res://tests/pl2_beam_shots.gd --out=<prefix>
## Writes deliver/<prefix>_<name>.png. Works on the old beam_fx.gd too (it only draws beams and calls the feedback).
var out := "pl2beam"
var w: World
var rp: RemotePlayer
var pos := Vector3.ZERO
var held := 12
var flags := PMsg.F_GROUND | PMsg.F_ALIVE | PMsg.F_CARRY | (12 << PMsg.HELD_SHIFT)
var pitch := 0.0

func _ready() -> void:
	out = Config.args.get("out", "pl2beam")
	get_tree().create_timer(85.0).timeout.connect(func() -> void: print("[pl2bs] FAIL timeout"); get_tree().quit(1))
	await _wait(2.0)
	for i in 80:
		if Game.world and Game.world.players.local and Game.world.players.local.alive: break
		await _wait(0.25)
	await _wait(2.5)
	w = Game.world
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var l := w.players.local
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../deliver"))
	var fwd := -Vector3(sin(l.yaw), 0.0, cos(l.yaw))
	var right := fwd.cross(Vector3.UP)
	var gnd := func(p: Vector3) -> Vector3: return Vector3(p.x, w.voxels.height_at(floori(p.x), floori(p.z)), p.z)
	pos = gnd.call(l.global_position + fwd * 4.5 + right * 0.0)
	rp = w.players._remote(77)
	rp.avatar.set_view({"outfit": Outfit.default_for(7), "key": "pl2beams", "team_color": Color(0, 0, 0, 0)}, 0)
	rp.reset(pos, 0.0)
	# the player faces across our view (his yaw: looking to our right), the prop floats a metre and a half in front of him
	var face := right
	_push(atan2(-face.x, -face.z))
	var prop := w.props.spawn("proto_box_a", Transform3D(Basis(), pos + face * 2.2 + Vector3(0, 1.0, 0)), 1, true)
	prop.freeze = true
	prop.held_by = 77
	for i in 30:
		_push(atan2(-face.x, -face.z))
		await get_tree().process_frame
	w.tools.beams.set_hold(prop.pid, 77, "physgun")
	for i in 30:
		_push(atan2(-face.x, -face.z))
		await get_tree().process_frame
	await _look(pos + Vector3(0, 1.1, 0) + face * 1.0)
	await _shot("stand")
	# crouched, the prop low on the ground in front of him: the old start (1.25 m above the feet) is far from the hand here
	w.tools.beams.clear(prop.pid)
	flags |= PMsg.F_CROUCH; pitch = -0.55
	prop.global_position = pos + face * 1.9 + Vector3(0, 0.3, 0)
	w.tools.beams.set_hold(prop.pid, 77, "physgun")
	for i in 40: _push(atan2(-face.x, -face.z)); await get_tree().process_frame
	await _look(pos + Vector3(0, 0.8, 0) + face * 1.0)
	await _shot("crouch")
	flags &= ~PMsg.F_CROUCH; pitch = 0.0
	# a tool click of the other player (a weld): the flash from his tool to the point
	w.tools.beams.clear(prop.pid)
	if not Config.args.has("old"):
		Engine.time_scale = 0.1   # the flash lasts 0.1 s: slowed down, a few frames of it can be photographed
		w.tools.feedback.set("_others_t", {})
		w.tools.feedback.call("success", "weld", pos + face * 2.5 + Vector3(0, 0.3, 0), 77)
		for k in 3:
			for i in 4: _push(atan2(-face.x, -face.z)); await get_tree().process_frame
			await _shot("click_%d" % k)
		Engine.time_scale = 1.0
	if Config.args.has("dbg"):
		w.tools.beams.pulse(rp.avatar.muzzle_global(), pos + face * 2.5 + Vector3(0, 0.3, 0), Color(1, 0.2, 0.2), 2.0, 2.0)
		for i in 6: _push(atan2(-face.x, -face.z)); await get_tree().process_frame
		print("[pl2bs] pulses ", w.tools.beams._pulses.size(), " ", w.tools.beams._pulses.map(func(q: Dictionary) -> String: return "t=%.3f life=%.2f vis=%s" % [q.t, q.life, str(q.mi.is_visible_in_tree())]))
		await _shot("dbg")
	prop.held_by = 0
	print("[pl2bs] done")
	get_tree().quit(0)

func _push(yaw: float) -> void: rp.push(pos, Vector3.ZERO, yaw, pitch, flags)

func _look(at: Vector3) -> void:
	var l := w.players.local
	var d := (at - l.eye_pos()).normalized()
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(d.y)
	for i in 10: _push(rp.yaw); await get_tree().process_frame

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../deliver/%s_%s.png" % [out, n])
