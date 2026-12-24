extends TrailerShot
## C2 (1.5 s cut): close on the smelter of the production line. The game's press model has no animated ram (checked in machine_view.gd:
## only drill, smelter, generator, wheel and bin move), so the retake films what really moves: ore on the belt arriving, the smelter's
## fire glowing and smoking, the drills spinning, the camera pushing in at belt height.
var line := G2Line.new()
var folk: Array[TrailerPuppet] = []

func setup() -> void:
	rig.park_local(Vector3(60, 24, 60))
	rig.sun(30.0, 40.0)
	var gy := 21
	line.build(rig.w, gy)
	folk.append(rig.puppet(2, Vector3(82.0, gy, G2Line.Z0 - 1.8), PI * 0.5, 0))
	folk.append(rig.puppet(3, Vector3(90.5, gy, G2Line.Z0 + 3.2), PI, 5))
	await rig.wait(22.0)

func play() -> void:
	folk[0].walk([Vector3(70.0, 21, G2Line.Z0 - 1.8)], 1.4)

func camera() -> void:
	var z0 := G2Line.Z0
	cam = rig.path().dolly(Vector3(92.0, 21.9, z0 - 3.6), Vector3(88.4, 21.6, z0 - 3.0)).look_path(Vector3(85.8, 22.0, z0 + 0.2), Vector3(85.2, 22.1, z0 + 0.1)).lens(42.0, 38.0)
