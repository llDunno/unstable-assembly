extends TrailerShot
## F1 (57.0-60.0 s): the title card, built in the game. The title UNSTABLE ASSEMBLY is two lines, UNSTABLE over ASSEMBLY, in letters five blocks high and two deep (a 5 x 5 pixel
## font written into voxels from the constants below, so renaming the game is one edit) in amber 'orange' blocks on a black block board that stands on the
## Yard plaza and hides everything behind it (the retake after the first cut, where letters on the open plaza tangled with the house and trees). The last
## block of the last letter is placed by the real place request at 0.5 s; a player stands at the right edge of the board with the physgun lowered.
## Low frontal view from the south, a slow push in. There is no overlay: the picture is the title.
const G1 = preload("res://trailer/takes/g1_common.gd")
const LINES := ["UNSTABLE", "ASSEMBLY"]
const Z := 60                  ## the front row of cells of the letters (two deep: Z-1 and Z; the board stands at Z-2)
const GLYPHS := {
	"U": ["#...#", "#...#", "#...#", "#...#", ".###."],
	"N": ["#...#", "##..#", "#.#.#", "#..##", "#...#"],
	"S": [".####", "#....", ".###.", "....#", "####."],
	"T": ["#####", "..#..", "..#..", "..#..", "..#.."],
	"E": ["#####", "#....", "####.", "#....", "#####"],
	"M": ["#...#", "##.##", "#.#.#", "#...#", "#...#"],
	"B": ["####.", "#...#", "####.", "#...#", "####."],
	"L": ["#....", "#....", "#....", "#....", "#####"],
	"Y": ["#...#", ".#.#.", "..#..", "..#..", "..#.."],
	"A": [".###.", "#...#", "#####", "#...#", "#...#"]}
var player: TrailerPuppet
var _last_cell := Vector3i.ZERO
var _last_key := "white"
var _placed := false

func setup() -> void:
	print("[f1] signs hidden ", G1.hide_signs(rig))
	rig.park_local(Vector3(108, 16, 112))
	rig.sun(42.0, -40.0)
	var gone: Array[int] = []
	for pr: Prop in rig.w.props.props.values():
		var p3 := pr.global_position
		if p3.z > 52.0 and p3.z < 100.0 and p3.x > 36.0 and p3.x < 96.0 and not pr.def_id.begins_with("vehicle_") and p3.y < 24.0: gone.append(pr.pid)
		elif pr.def_id.begins_with("vehicle_") or (pr.def_id == "proto_target_stand_a" and p3.z > 100.0): gone.append(pr.pid)
	for pid in gone: rig.w.props.remove(pid)
	for y in range(16, 19):
		for x in range(73, 81):
			for z in range(72, 79): rig.w.voxels.set_block(Vector3i(x, y, z), 0)
	var v := rig.w.voxels
	var black := Registry.block_id("black"); var amber := Registry.block_id("orange")
	for x in range(38, 90):
		for y in range(16, 32):
			for z in range(Z - 3, Z - 1): v.set_block(Vector3i(x, y, z), black)
	var tops := [29, 22]
	for li in LINES.size():
		var word: String = LINES[li]
		var width := word.length() * 6 - 1
		var x0 := 64 - width / 2 - 1
		for i in word.length():
			var rows: Array = GLYPHS[word[i]]
			for r in 5:
				for c in 5:
					if String(rows[r])[c] != "#": continue
					for z in [Z - 1, Z]:
						var cell := Vector3i(x0 + i * 6 + c, int(tops[li]) - r, z)
						if li == LINES.size() - 1 and i == word.length() - 1 and r == 4 and c == 2 and z == Z: _last_cell = cell; continue      # the last block is placed on camera
						v.set_block(cell, amber)
	player = rig.puppet(1, Vector3(91.0, 16.0, Z + 2.6), 0.2, 5)
	player.hold("physgun")
	await rig.wait(3.0)

func camera() -> void:
	cam = rig.path().dolly(Vector3(64.0, 20.5, 112.0), Vector3(64.0, 20.7, 106.0)).look_path(Vector3(64.0, 23.4, 60.0), Vector3(64.0, 23.3, 60.0)).lens(52.0, 50.0).easing(CamPath.SMOOTH)

func frame(t: float, _dt: float) -> void:
	if rig.recording and t >= 0.5 and not _placed:
		_placed = true
		player.avatar.act(HumanMotion.ACT_INTERACT)
		G1.place_block(rig, player, _last_cell, _last_key)
		print("[f1] last block placed ", rig.w.voxels.get_block(_last_cell) == Registry.block_id(_last_key))
