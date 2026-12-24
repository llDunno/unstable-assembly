extends TrailerShot
## B3 (12.5-14.5 s): the Yard's lamp counter. The wire from the Add button to the chip is drawn with the real wire request (the Yard guide's lesson),
## then the player presses the button twice with the real use action: the three lamps count in binary and the pixel screen shows the number.
## Close over the table from the player's side, the focus racks from the button to the lamps and the screen.
const G1 = preload("res://trailer/takes/g1_common.gd")
const C := Vector3(46.0, 16.0, 80.0)         # the Yard's COUNTER_AT
var player: TrailerPuppet
var add_button: Prop
var chip: Prop
var _wired := false
var _p1 := false
var _p2 := false
var _foc := 2.2
var _log_t := -9.0

func setup() -> void:
	print("[b3] signs hidden ", G1.hide_signs(rig))
	rig.park_local(Vector3(108, 16, 112))
	rig.sun(40.0, -52.0)
	var buttons: Array[Prop] = []
	for pr: Prop in rig.w.props.props.values():
		if pr.def_id == "gadget_button" and pr.global_position.distance_to(C + Vector3(-0.8, 0.8, 0.0)) < 1.0: buttons.append(pr)
	for b: Prop in buttons: if b.global_position.z > C.z: add_button = b
	chip = rig.prop_near("gadget_chip", C + Vector3(-0.2, 0.8, 0.0))
	rig.w.logic._remove_wire(add_button.pid, "Out", chip.pid, "Add", true)      # the guide's task: the wire is missing
	print("[b3] wires of the button now: ", rig.w.logic.wires_of(add_button.pid))
	for def in ["gadget_pixelscreen", "gadget_screen"]:      # both screens stand with their faces to the north; turn them to the player's side
		var sc := rig.prop_near(def, C + Vector3(2.6 if def == "gadget_pixelscreen" else -2.1, 0.8, 0.0))
		if sc != null:
			sc.global_transform = Transform3D(sc.global_transform.basis.rotated(Vector3.UP, PI), sc.global_position)
	player = rig.puppet(1, Vector3(44.9, 16.0, 81.5), -0.35, 5)
	player.info.admin = true          # the host of a Yard may wire the map's gadgets; so may this player
	player.face(Vector3(45.2, 16.8, 80.3))
	await rig.wait(1.0)

func camera() -> void:
	cam = rig.path().dolly(Vector3(47.0, 17.9, 83.6), Vector3(48.6, 17.9, 83.2)).look_path(Vector3(45.9, 17.0, 80.2), Vector3(47.5, 17.3, 80.0)).lens(50.0, 44.0).easing(CamPath.SMOOTH)
	rig.dof(func() -> float: return _foc, 3.0, 0.1)

func frame(t: float, _dt: float) -> void:
	if not rig.recording: return
	# focus: the button first (2.2 m), then the lamps and the screen (3 m)
	_foc = lerpf(3.9, 5.2, CamPath.shape((t - 0.2) / 0.6, CamPath.SMOOTH))
	if t >= -0.3 and not _wired:
		_wired = true
		player.avatar.act(HumanMotion.ACT_INTERACT)
		var e := rig.w.logic.add_wire(add_button.pid, "Out", chip.pid, "Add", player.info.id)
		print("[b3] wire drawn: '", e, "'")
	if t >= 0.5 and not _p1:
		_p1 = true; _press()
	if t >= 1.1 and not _p2:
		_p2 = true; _press()
	if t - _log_t >= 0.5:
		_log_t = t
		var lamps := []
		for pr: Prop in rig.w.props.props.values():
			if pr.def_id == "gadget_lamp" and pr.global_position.distance_to(C) < 3.0: lamps.append(float((rig.w.logic.gadgets[pr.pid] as Gadget).ins.get("On", 0.0)))
		print("[b3] t=%.2f lamps %s" % [t, lamps])

func _press() -> void:
	player.avatar.act(HumanMotion.ACT_INTERACT)
	var ok := rig.w.logic.on_use(player.info, {"kind": "prop", "ref": add_button.pid})
	print("[b3] press ", ok)
