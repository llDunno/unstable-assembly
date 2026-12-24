extends TrailerShot
## D2 (3.0 s, retake; it also takes D3's slot): a low view across one raft with its crew in the foreground, the real SeaLevel rising until the raft lifts, the striped lighthouse behind.
## (first cut: 2.5 s high view of all four rafts.) the sea rises through the Tidewater valley (the real SeaLevel rising from 7 to 12) and four rafts lift off their boatyards.
## Each raft is nine welded pallets with barrels and a crate stack; two crew members stand on each (they ride the raft: staged).
var m: FloodMode
var rafts: Array = []
var crews: Array = []        # [puppet, raft index, offset]

func setup() -> void:
	var me := Game.me()
	m = rig.w.mode as FloodMode
	m.solo = true
	rig.sun(40.0, 30.0)
	m.force_phase(GameMode.Phase.BUILD)
	await rig.wait(0.5)
	var pads: Array[Vector3] = m.pads
	print("[d2] pads ", pads, " sea ", m.sea.level, " start ", FloodMode.START_LEVEL, " final ", m.final_level())
	for i in 4:
		rafts.append(await G2Flood.raft(rig, pads[i], 1 if i == 0 else 0, 1 + i, i != 0, i != 0))     # the raft in front carries no barrels or crates: it rides high enough for its crew to stay dry
	for i in 4:
		var mid: Prop = (rafts[i] as Array)[4]
		var top := mid.size.y * 0.5
		var inw := G2Flood.inward(pads[i]); var side := Vector3(-inw.z, 0, inw.x)
		for j in 2:
			var off := side * (-0.9 + 1.8 * float(j)) + inw * 0.2 + Vector3(0, top + 0.02, 0)
			var pp := rig.puppet(1 + i * 2 + j, mid.global_position + off, atan2(-inw.x, -inw.z), [5, 1, 3, 0, 2, 4, 7, 1][i * 2 + j])
			pp.hold("")
			crews.append([pp, mid, off])
	rig.park_local(Vector3(68.5, 31.6, 63.5))
	m.force_phase(GameMode.Phase.PLAY)
	await rig.wait(1.0)
	print("[d2] playing, sea ", m.sea.level, " target ", m.sea.target)

func camera() -> void:
	cam = rig.path().dolly(Vector3(96.0, 12.8, 69.0), Vector3(95.0, 13.2, 59.5)).look_path(Vector3(86.5, 10.3, 63.5), Vector3(84.5, 11.5, 63.5)).lens(54.0, 50.0).easing(CamPath.SMOOTH)

func play() -> void:
	m.sea.rise_to(10, 0.7)

func frame(_t: float, _dt: float) -> void:
	for e: Array in crews:
		var mid: Prop = e[1]
		if is_instance_valid(mid): (e[0] as TrailerPuppet).stand_at(mid.global_position + (e[2] as Vector3) , (e[0] as TrailerPuppet).yaw)
