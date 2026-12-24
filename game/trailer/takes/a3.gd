extends TrailerShot
## A3 (4.0-5.5 s): the Yard catapult. A player presses the button (the real use action), the piston ram shoves the pumpkin along the trough and it
## flies at the targets. Low side view from the south, then a fast pan right with the pumpkin to the targets. Nothing is staged but the camera.
const G1 = preload("res://trailer/takes/g1_common.gd")
const PRESS_T := -0.15
var player: TrailerPuppet
var button: Prop
var pumpkin: Prop
var _cam_p := P0
var _look_p := L0
var _pressed := false
var _log_t := -9.0

func setup() -> void:
	print("[a3] signs hidden ", G1.hide_signs(rig))
	rig.park_local(Vector3(40, 16, 100))
	rig.sun(40.0, -35.0)
	button = rig.prop_near("gadget_button", Vector3(77.0, 16.75, 52.5))
	for pr: Prop in rig.w.props.props.values():
		if pr.def_id == "halloween_pumpkin_orange" and absf(pr.global_position.z - 49.5) < 0.6 and pr.global_position.x > 80.0 and pr.global_position.x < 86.0: pumpkin = pr
	var pg: Gadget = rig.w.logic.gadgets.get(prop_tag("piston"))
	if pg != null: pg.cfg["speed"] = 34.0; pg.cfg["distance"] = 9.0          # a brisker stroke than the Yard's default so the pumpkin reaches the targets inside the shot
	var tg := rig.prop_near("proto_target_stand_a", Vector3(99.5, 16.0, 50.0))     # the middle target stands nearer, so the hit is inside the shot
	if tg != null:
		tg.global_position = Vector3(95.8, tg.global_position.y, 49.9); tg.linear_velocity = Vector3.ZERO
	player = rig.puppet(1, Vector3(75.4, 16.0, 52.5), -PI / 2.0, 5)
	await rig.wait(1.0)
	print("[a3] button ", button.pid if button else -1, " pumpkin ", pumpkin.global_position if pumpkin else "none")

const P0 := Vector3(76.0, 17.15, 54.7)      ## on the button and the hand
const L0 := Vector3(77.0, 17.0, 52.5)
const P1 := Vector3(83.0, 18.0, 55.6)       ## the whip lands on the ram and the pumpkin
const L1 := Vector3(85.0, 18.4, 49.6)
const WHIP_A := 0.12
const WHIP_B := 0.42

func camera() -> void:
	cam = rig.path().pos_fn(func(_u: float, _t: float) -> Vector3: return _cam_p).look_at(func() -> Vector3: return _look_p).lens(42.0, 40.0)
	rig.dof(30.0, 20.0, 0.05)

func frame(t: float, dt: float) -> void:
	if pumpkin == null: return
	var pp := pumpkin.global_position
	var s := CamPath.shape((t - WHIP_A) / (WHIP_B - WHIP_A), CamPath.SMOOTHER)
	var k := clampf((pp.x - 87.0) / 5.0, 0.0, 1.0)           # 0 until the pumpkin is leaving the trough, 1 once it flies
	var want_p := P0.lerp(P1, s)
	var want_l := L0.lerp(L1, s)
	want_p = want_p.lerp(Vector3(clampf(pp.x - 9.0, P1.x, 89.0), 17.9, 55.8), k)
	want_l = want_l.lerp(Vector3(pp.x + 1.0, maxf(pp.y, 17.0), pp.z), k)
	var rate := 14.0 if (t > WHIP_A - 0.05 and t < WHIP_B + 0.1) else 6.0
	_cam_p = G1.smooth(_cam_p, want_p, dt, rate)
	_look_p = G1.smooth(_look_p, want_l, dt, rate + 3.0)
	if rig.recording and t >= PRESS_T - 0.35 and not _pressed and t < PRESS_T:
		player.avatar.act(HumanMotion.ACT_INTERACT)
		_pressed = true
	if rig.recording and t >= PRESS_T and _pressed and not _go:
		_go = true
		print("[a3] press -> ", rig.w.logic.on_use(player.info, {"kind": "prop", "ref": button.pid}))
	if rig.recording and t - _log_t >= 0.2:
		_log_t = t; print("[a3] t=%.2f pumpkin %s v=%s" % [t, pumpkin.global_position, pumpkin.linear_velocity])
var _go := false

func prop_tag(_t: String) -> int:
	var best: Prop = rig.prop_near("gadget_piston", Vector3(83.0, 18.3, 49.5))
	return best.pid if best != null else 0
