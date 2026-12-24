extends TrailerShot
## D3 (1.5 s): water-level view of one raft with its two crew, a wave (the next sea step) lifting it.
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
	print("[d3] pads ", pads, " sea ", m.sea.level, " start ", FloodMode.START_LEVEL, " final ", m.final_level())
	for i in 4:
		rafts.append(await G2Flood.raft(rig, pads[i], 1 if i == 0 else 0, 1 + i, i != 0))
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
	m.sea.rise_to(12, 0.4)
	await rig.wait(9.0)
	print("[d3] sea ", m.sea.level, " raft ", (rafts[0] as Array)[4].global_position)

func camera() -> void:
	var mid: Prop = (rafts[0] as Array)[4]
	var f := func(u: float, _t: float) -> Vector3:
		var c := mid.global_position
		return Vector3(c.x + lerpf(-4.5, 3.5, u), float(m.sea.level) - 0.35 + 0.9 + 0.0, c.z + 6.2)
	cam = rig.path().pos_fn(f).look_at(Callable(self, "raft_pt")).lens(46.0, 40.0)

func raft_pt() -> Vector3:
	var mid: Prop = (rafts[0] as Array)[4]
	return mid.global_position + Vector3(0, 1.0, 0)

func play() -> void:
	m.sea.rise_to(13, 0.6)

func frame(_t: float, _dt: float) -> void:
	for e: Array in crews:
		var mid: Prop = e[1]
		if is_instance_valid(mid): (e[0] as TrailerPuppet).stand_at(mid.global_position + (e[2] as Vector3) , (e[0] as TrailerPuppet).yaw)
