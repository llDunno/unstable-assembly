extends TrailerShot
## C4 (3.5 s): the Lighthouse lights. The orders are completed through the real phase delivery (what the board does), so the lamp room and the
## four window rings are lit and the beam stands. Crane up from the factory line to reveal the tower, the beam swings through the lens at the end.
var line := G2Line.new()
var beam_client: Variant
const LAMP := Vector3(42.5, 35.0, 60.5)

func setup() -> void:
	rig.park_local(Vector3(60, 24, 60))
	rig.sun(24.0, 38.0)
	line.build(rig.w, 21)
	await G2Line.finish_phases(rig.w, 5)
	rig.puppet(3, Vector3(79.5, 21, 83.0), PI * 0.65, 1).hold("")
	var p2 := rig.puppet(4, Vector3(70.0, 21, 83.5), -PI * 0.3, 3)
	p2.walk([Vector3(62.0, 21, 83.5)], 1.2)
	await rig.wait(16.0)
	beam_client = rig.w.mode.get("_client")
	print("[c4] phase ", rig.w.mode.lh_phase, " client ", beam_client, " beam ", beam_client._beam if beam_client != null else null)

func camera() -> void:
	cam = rig.path().spline([Vector3(88, 22.6, 92.0), Vector3(82, 26.0, 91.0), Vector3(76, 31.0, 89.0), Vector3(71, 37.2, 87.0)]).look_spline([Vector3(70, 22.0, 84), Vector3(58, 26.0, 74), Vector3(46, 32.0, 63), Vector3(43, 35.0, 60.5)]).lens(62.0, 56.0).easing(CamPath.SMOOTH)

func frame(t: float, _dt: float) -> void:
	if beam_client != null and beam_client._beam != null:
		beam_client._spin = 0.29 + 0.4 * (t + 0.5)        # retake: the beam stays 50 to 140 degrees off the camera axis, it never sweeps over the lens (it greyed the picture in the first cut)
