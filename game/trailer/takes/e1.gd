extends TrailerShot
## E1 (2.0 s): a plank bridge over the Millrace river is on fire; a player runs across it as the planks burn out behind. The fire is the real fire
## sim (both ends lit by the same call a flame uses, spreading by itself); the runner is a scripted player.
const GY := 21
const X0 := 80
const Z_A := 85
const Z_B := 104
const SPREAD_S := 10.0
var runner: TrailerPuppet
var fire: Variant

func setup() -> void:
	rig.park_local(Vector3(60, 24, 60))
	rig.sun(15.0, 60.0)
	var v := rig.w.voxels
	var planks := Registry.block_id("planks")
	for z in range(Z_A, Z_B + 1):
		for x in range(X0, X0 + 2): v.set_block(Vector3i(x, GY - 1, z), planks, 0)
		if z % 4 == 0: for x in [X0 - 1, X0 + 2]: v.set_block(Vector3i(x, GY, z), planks, 0)
	var grass := Registry.block_id("grass"); var dirt := Registry.block_id("dirt")
	for zr: Array in [[76, Z_A - 1], [Z_B + 1, Z_B + 8]]:      # level landings at both ends of the bridge
		for z in range(int(zr[0]), int(zr[1]) + 1):
			for x in range(X0 - 4, X0 + 6):
				for y in range(12, GY + 5): v.set_block(Vector3i(x, y, z), 0 if y >= GY else (grass if y == GY - 1 else dirt), 0)
	await rig.wait(1.0)
	fire = rig.w.sim.fire
	var by := Game.me().id
	for z in [Z_A, 89, 91, 93, 95, 97, 99, 101, 103, Z_B]:
		fire.ignite(Vector3i(X0 + (z % 2), GY - 1, z), by, Vector3i(X0, GY - 1, z))
	runner = rig.puppet(1, Vector3(X0 + 0.5, GY, Z_A - 3.5), 0.0, 3)
	await rig.wait(SPREAD_S)
	var left := 0
	for z in range(Z_A, Z_B + 1): for x in range(X0, X0 + 2): if v.get_block(Vector3i(x, GY - 1, z)) != 0: left += 1
	print("[e1] burning ", fire.cells.size(), " deck planks left ", left, " of ", (Z_B - Z_A + 1) * 2)

func play() -> void:
	runner.walk([Vector3(X0 + 0.5, GY, Z_B + 6.0)], 5.2)

func camera() -> void:
	var f := func(_u: float, t: float) -> Vector3:
		var z := Z_A - 3.5 + 5.2 * (t + 0.5)
		return Vector3(X0 - 8.0, GY + 2.0, z - 0.5)
	cam = rig.path().pos_fn(f).look_at(Callable(self, "runner_pt")).lens(40.0, 40.0)

func runner_pt() -> Vector3: return runner.position + Vector3(0.6, 1.0, 1.0)
