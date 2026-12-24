extends TrailerShot
## C1 (3.5 s): the production line beside the Millrace river, a sideways dolly at belt height at the items' own speed.
var line := G2Line.new()
var foreman: TrailerPuppet

func setup() -> void:
	rig.park_local(Vector3(60, 24, 60))
	rig.sun(50.0, 40.0)
	var gy := 21
	line.build(rig.w, gy)
	foreman = rig.puppet(2, Vector3(90.5, gy, G2Line.Z0 + 3.0), PI * 0.5, 0)       # preset 0: the site foreman, walks the line with the camera
	await rig.wait(22.0)
	for k: String in line.pids: 
		var m := rig.w.factory.machine_of_pid(line.pids[k])
		print("[c1] ", k, " ", m.kind, " work ", m.working, " in ", m.inbuf, " out ", m.outbuf, " prob ", m.problem)
	print("[c1] belts ", rig.w.factory.sim.belts.size())

func play() -> void:
	foreman.walk([Vector3(60, 21, G2Line.Z0 + 3.0)], 2.0)

func camera() -> void:
	cam = rig.path().dolly(Vector3(94, 22.9, 81.7), Vector3(85, 22.9, 81.7)).look_dir(Vector3(-0.3, -0.27, 1.0)).lens(36.0, 36.0)
