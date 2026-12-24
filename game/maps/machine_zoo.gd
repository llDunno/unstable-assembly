extends MapDef
## Team V1, idea 80 "Machine Zoo": thirty working example machines on thirty plots, each with a short sign. They are made of the parts a player has: take one
## apart, change its chip, copy it with the Blueprint tool (every one is also in the blueprint library as "Zoo: ..."). The red button at a plot's corner puts
## its machine back as it was. The machines come from zoo/zoo_machines.gd; tests/v1_zoo.sh runs every one of them.
## The size of things (zoo/zoo_world.gd has the numbers): a machine is 1.5 to 3 m wide, so it stands on a stand (a block-high plinth) as wide as it is, with an orange viewing mark 1.5 m in front of the stand
## and the white panel of the row wall 3 to 5 m behind it; rows are 13 m apart; the vehicles' row has 19.5 m of lane behind every machine.
const G := 12                         ## you stand at y = 12; the floor surface is y = 11
const ROW_COL := ["blue", "green", "red", "purple", "yellow", "white"]   ## one colour a row: the stage edge and the band on the row wall

func title() -> String: return "Machine Zoo"
func description() -> String: return "Thirty small machines that really work: switches and doors, chips, lifts, carts with wheels, a vending machine. A last row of signal blocks. Take them apart, copy them."
func modes() -> Array: return ["sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-58, 215, 0), "fog_begin": 100.0, "fog_end": 900.0, "style": "grass", "scatter": "trees", "sea": -1000.0, "far_y": 12.0, "hills": 10.0,
		"far_a": Color(0.31, 0.4, 0.24), "far_b": Color(0.22, 0.3, 0.18)})

func _ground(_x: int, _z: int) -> int: return G
func surface_y(_x: float, _z: float) -> float: return float(G)
func board_spot() -> Vector3: return Vector3(56, G, 119)   ## the west side of the entrance square, off the way in
## Everyone starts on the entrance square in front of the gate (two rows of six) and looks in through it: the gate and its title are the first thing seen.
func spawns(_team: int) -> Array:
	var out := []
	for k in 12:
		var p := Vector3(58.0 + (k % 6) * 2.4, float(G), 124.8 - (k / 6) * 2.6)
		out.append(MapUtil.face(p, p + Vector3(0, 0, -10)))
	return out

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups": for x in [34, 50, 80, 100]: out.append(Vector3(x, G + 0.5, 118))
		"drone_spawns": for x in [30, 64, 98]: out.append(Vector3(x, G + 12.0, 64))
	return out

const ROW_NAMES := ["Switches and doors", "Pistons, lifts and fans", "Locks and signals", "Screens, levers and panels", "Carts, tanks and sleds", "Signal blocks"]
const GAPS := [41, 52, 63, 74, 85]   ## first cell of each 3-wide cross aisle (between two plots)
const VEHICLE_ROW := 4
const RIM_X0 := 20                   ## the wall round the zoo: x = 20 and x = 107 at the sides (the world is 128 wide; the rest outside is lawn)
const RIM_X1 := 107
const HALL_X0 := 33                  ## the row walls run from x = 33 to x = 95
const HALL_X1 := 95

func generate(v: VoxelWorld, _seed: int) -> void:
	MapKit.f(v, Vector3i(0, 0, 0), Vector3i(127, 0, 127), "bedrock")
	MapKit.f(v, Vector3i(0, 1, 0), Vector3i(127, 8, 127), "stone")
	MapKit.f(v, Vector3i(0, 9, 0), Vector3i(127, 10, 127), "dirt")
	MapKit.f(v, Vector3i(0, 11, 0), Vector3i(127, 11, 127), "grass")                        # lawns round the hall
	MapKit.f(v, Vector3i(RIM_X0 + 6, 11, 5), Vector3i(RIM_X1 - 6, 11, 126), "stone")        # paths: stone
	var n := ZooMachines.IDS.size() + ZooBlocks.IDS.size()
	for i in n:
		var c := ZooWorld.plot_cells(i)
		var rc: String = ROW_COL[c.row]
		var lane: float = ZooWorld.LANE[c.row]
		var wz_lane: int = c.wz
		MapKit.f(v, Vector3i(c.cx - 4, 11, c.wz + 1), Vector3i(c.cx + 3, 11, c.mark + 1), "concrete")   # the apron: pale concrete from the row wall to just past the viewing mark
		if lane > 0.0:                                                                                      # a drive lane: dark, a dashed edge, a white line every 5 m
			MapKit.f(v, Vector3i(c.cx - 3, 11, c.wz + 1), Vector3i(c.cx + 2, 11, c.z0 - 1), "black")
			for z in range(c.wz + 1, c.z0, 2):
				MapKit.put(v, c.cx - 3, 11, z, "yellow"); MapKit.put(v, c.cx + 2, 11, z, "yellow")
			for d in range(5, int(lane), 5): MapKit.f(v, Vector3i(c.cx - 2, 11, c.z0 - d), Vector3i(c.cx + 1, 11, c.z0 - d), "white")
		MapKit.f(v, Vector3i(c.x0, 11, c.z0), Vector3i(c.x1, 11, c.z1), "metal")              # the stand: a dark pad round the machine, edged in the row's colour
		for x in range(c.x0, c.x1 + 1):
			MapKit.put(v, x, 11, c.z0, rc); MapKit.put(v, x, 11, c.z1, rc)
		for z in range(c.z0, c.z1 + 1):
			MapKit.put(v, c.x0, 11, z, rc); MapKit.put(v, c.x1, 11, z, rc)
		if ZooWorld.plinth_of(i) > 0.0:                                                          # the plinth: a block high, dark on top, the row's colour all round
			MapKit.f(v, Vector3i(c.x0, 12, c.z0), Vector3i(c.x1, 12, c.z1), "metal")
			for x in range(c.x0, c.x1 + 1):
				MapKit.put(v, x, 12, c.z0, rc); MapKit.put(v, x, 12, c.z1, rc)
			for z in range(c.z0, c.z1 + 1):
				MapKit.put(v, c.x0, 12, z, rc); MapKit.put(v, c.x1, 12, z, rc)
		MapKit.f(v, Vector3i(c.cx - 1, 11, c.mark), Vector3i(c.cx, 11, c.mark), "orange")     # the viewing mark: stand here
	# the entrance square: cobble with an amber front edge
	MapKit.f(v, Vector3i(54, 11, 114), Vector3i(74, 11, 125), "cobble")
	MapKit.f(v, Vector3i(54, 11, 113), Vector3i(74, 11, 113), "orange")
	_rows(v)
	_gate(v)
	_tower(v)
	_rim(v)
	_flanks(v)

## Row walls, the backdrops: brick one high, a row-coloured band, a white panel five high that carries the title and the note of the plot, a concrete cap; 3-wide gaps at the cross aisles,
## one 8 m piece to a plot, a brick pier with a cap at each side of every gap. At the far end of the vehicles' lanes the panel is seven high, with bigger letters (it is 20 m from the viewer).
## Everything stands in the aisles: nothing is built on a plot.
func _rows(v: VoxelWorld) -> void:
	for r in ZooWorld.ROW_F.size():
		var wz: int = ZooWorld.WALL_Z[r]
		var top := 18 if r != VEHICLE_ROW else 20                                       # the last cell of the panel
		MapKit.f(v, Vector3i(HALL_X0, 12, wz), Vector3i(HALL_X1, 12, wz), "brick")
		MapKit.f(v, Vector3i(HALL_X0, 13, wz), Vector3i(HALL_X1, 13, wz), ROW_COL[r])
		MapKit.f(v, Vector3i(HALL_X0, 14, wz), Vector3i(HALL_X1, top, wz), "white")
		MapKit.f(v, Vector3i(HALL_X0, top + 1, wz), Vector3i(HALL_X1, top + 1, wz), "concrete")
		for c in ZooWorld.COLS:                                                          # a machine with a door: its panel is two blocks higher, so that the boards are not behind the doors
			if r * ZooWorld.COLS + c < ZooMachines.IDS.size() and ZooWorld.TALL.has(ZooMachines.IDS[r * ZooWorld.COLS + c]):
				var px := int(ZooWorld.X0) + c * int(ZooWorld.DX)
				MapKit.f(v, Vector3i(px - 4, top + 1, wz), Vector3i(px + 3, top + 2, wz), "white")
				MapKit.f(v, Vector3i(px - 4, top + 3, wz), Vector3i(px + 3, top + 3, wz), "concrete")
		if r == VEHICLE_ROW:                                                             # a low wall between neighbouring lanes (and one at each end): a rover or a stray cart cannot drive into the next plot
			var front: int = ZooWorld.ROW_F[r]
			var walls: Array = [HALL_X0 - 1, HALL_X1 + 1]                                # the two ends, and two walls at the edges of every cross aisle, so that the 3 m passage through the row wall (the central aisle to the tower too) stays free
			for g: int in GAPS: walls.append_array([g - 1, g + 3])
			for d: int in walls:
				MapKit.f(v, Vector3i(d, 12, wz + 1), Vector3i(d, 13, front - 11), "concrete")   # two high at the back, only one block high in the front 10 blocks: the vehicles are seen over them, walking down the row
				MapKit.f(v, Vector3i(d, 12, front - 10), Vector3i(d, 12, front - 5), "concrete")
			var rc: int = int(ZooWorld.X0) + (ZooMachines.IDS.find("rover_avoider") % ZooWorld.COLS) * int(ZooWorld.DX)   # the rover roams on its own: its lane is closed in front by a one-block kerb with a gap (too narrow for it) where its switch stands; the other vehicles are driven by visitors
			MapKit.f(v, Vector3i(rc - 4, 12, front - 4), Vector3i(rc - 4, 12, front), "concrete"); MapKit.f(v, Vector3i(rc + 3, 12, front - 4), Vector3i(rc + 3, 12, front), "concrete")
			MapKit.f(v, Vector3i(rc - 3, 12, front), Vector3i(rc - 1, 12, front), "concrete"); MapKit.f(v, Vector3i(rc + 1, 12, front), Vector3i(rc + 2, 12, front), "concrete")
		for g: int in GAPS:                                                              # the gaps
			MapKit.f(v, Vector3i(g, 12, wz), Vector3i(g + 2, top + 3, wz), "air")
		for g: int in GAPS + [HALL_X0 - 4, HALL_X1 + 2]:                                 # a pier with a cap at each side of every gap and at the two ends, on the aisle side of the wall
			for gx in ([g - 1, g + 3] if g != HALL_X0 - 4 and g != HALL_X1 + 2 else [g + 3 if g == HALL_X0 - 4 else g - 1]):
				MapKit.f(v, Vector3i(gx, 12, wz - 1), Vector3i(gx, top + 1, wz), "brick")
				MapKit.f(v, Vector3i(gx, top + 2, wz - 1), Vector3i(gx, top + 2, wz), "concrete")

## The entrance gate in front of the spawn ring: two brick pylons with a white band and a steel lintel that carries the title board.
func _gate(v: VoxelWorld) -> void:
	for x0 in [53, 73]:
		MapKit.f(v, Vector3i(x0, 12, 115), Vector3i(x0 + 2, 18, 116), "brick")
		MapKit.f(v, Vector3i(x0, 15, 115), Vector3i(x0 + 2, 15, 116), "white")
		MapKit.f(v, Vector3i(x0 - 1, 19, 114), Vector3i(x0 + 3, 19, 117), "concrete")
	MapKit.f(v, Vector3i(53, 16, 115), Vector3i(75, 17, 116), "metal")
	MapKit.f(v, Vector3i(53, 19, 114), Vector3i(75, 19, 117), "concrete")

const TZ := 8   ## the end tower stands on z = 8 to 12; its arch faces the central aisle (+z)
## The end tower on the axis of the central aisle: brick, a white band, a ring of lamps, a steel cap.
func _tower(v: VoxelWorld) -> void:
	var f := TZ + 4                                                                           # z of the face with the arch
	MapKit.f(v, Vector3i(62, 12, TZ), Vector3i(66, 33, f), "brick")
	MapKit.f(v, Vector3i(62, 12, TZ), Vector3i(66, 12, f), "concrete")
	MapKit.f(v, Vector3i(62, 30, TZ), Vector3i(66, 30, f), "white")
	for y in [18, 24]:                                                                       # slits: cut 1 in, black at the bottom, one in the middle of every face
		for t in [63, 64, 65]:
			for dy in 2:
				MapKit.put(v, t, y + dy, f, "air"); MapKit.put(v, t, y + dy, f - 1, "black")
				MapKit.put(v, 62, y + dy, TZ + t - 62, "air"); MapKit.put(v, 63, y + dy, TZ + t - 62, "black")
				MapKit.put(v, 66, y + dy, TZ + t - 62, "air"); MapKit.put(v, 65, y + dy, TZ + t - 62, "black")
	MapKit.f(v, Vector3i(63, 12, f - 1), Vector3i(65, 14, f), "air")                         # the arch at the end of the central aisle, with a lit back and a steel frame
	MapKit.f(v, Vector3i(63, 12, f - 2), Vector3i(65, 14, f - 2), "lamp")
	MapKit.f(v, Vector3i(62, 12, f), Vector3i(62, 15, f), "metal"); MapKit.f(v, Vector3i(66, 12, f), Vector3i(66, 15, f), "metal"); MapKit.f(v, Vector3i(62, 15, f), Vector3i(66, 15, f), "metal")
	MapKit.f(v, Vector3i(63, 25, f), Vector3i(65, 28, f), "white")                           # a clock face over the arch
	MapKit.f(v, Vector3i(64, 26, f), Vector3i(64, 27, f), "black"); MapKit.put(v, 65, 27, f, "black")
	MapKit.f(v, Vector3i(62, 33, TZ), Vector3i(66, 33, f), "lamp")
	MapKit.f(v, Vector3i(61, 34, TZ - 1), Vector3i(67, 34, f + 1), "metal")
	MapKit.f(v, Vector3i(63, 35, TZ + 1), Vector3i(65, 35, f - 1), "metal")
	MapKit.f(v, Vector3i(64, 36, TZ + 2), Vector3i(64, 37, TZ + 2), "metal")

## The rim of the world: a brick wall 4 high, a hedge 2 high inside it, and a tree about every nine blocks in the margins.
func _rim(v: VoxelWorld) -> void:
	for p: Array in [[RIM_X0, 0, RIM_X1, 0], [RIM_X0, 127, RIM_X1, 127], [RIM_X0, 0, RIM_X0, 127], [RIM_X1, 0, RIM_X1, 127]]:
		MapKit.f(v, Vector3i(p[0], 12, p[1]), Vector3i(p[2], 15, p[3]), "brick")
		MapKit.f(v, Vector3i(p[0], 15, p[1]), Vector3i(p[2], 15, p[3]), "concrete")
	for p: Array in [[RIM_X0 + 1, 1, RIM_X1 - 1, 1], [RIM_X0 + 1, 126, RIM_X1 - 1, 126], [RIM_X0 + 1, 1, RIM_X0 + 1, 126], [RIM_X1 - 1, 1, RIM_X1 - 1, 126]]:
		MapKit.f(v, Vector3i(p[0], 12, p[1]), Vector3i(p[2], 13, p[3]), "leaves")
	var rng := MapUtil.rng(80)
	for k in range(9, 120, 9):
		MapUtil.tree(v, rng, RIM_X0 + 2, 12, k + rng.randi_range(-1, 1))
		MapUtil.tree(v, rng, RIM_X1 - 2, 12, k + rng.randi_range(-1, 1))
	for x in range(RIM_X0 + 6, RIM_X1 - 4, 9):
		if (x > 48 and x < 80) or (x > 86 and x < 104) or (x > 24 and x < 40): continue                           # not over the entrance square, the crash pad or the shed
		MapUtil.tree(v, rng, x + rng.randi_range(-1, 1), 12, 125)
	for x in [30, 42, 51, 77, 88, 98]:                                                                       # a few trees on the lawn behind the hall, not on the central aisle
		MapUtil.tree(v, rng, x + rng.randi_range(-1, 1), 12, 16 + rng.randi_range(-3, 3))
	for k in range(4, 124, 8):                                                                                # and outside the wall, to be seen over it
		MapUtil.tree(v, rng, 7 + rng.randi_range(-3, 3), 12, k); MapUtil.tree(v, rng, 120 + rng.randi_range(-3, 3), 12, k)

## The two things on the flanks of the entrance that are made to be broken: a planks wall with a glass middle (west) and a pad with a painted approach lane (east).
func _flanks(v: VoxelWorld) -> void:
	# west: a small shed to be broken: planks, brick, concrete and a glass panel in the back wall, a plank roof, open at the front
	MapKit.f(v, Vector3i(29, 12, 121), Vector3i(35, 14, 121), "planks")
	MapKit.f(v, Vector3i(29, 12, 121), Vector3i(30, 14, 121), "brick")
	MapKit.f(v, Vector3i(34, 12, 121), Vector3i(35, 14, 121), "concrete")
	MapKit.f(v, Vector3i(31, 13, 121), Vector3i(33, 14, 121), "glass")
	MapKit.f(v, Vector3i(29, 12, 122), Vector3i(29, 14, 123), "planks"); MapKit.f(v, Vector3i(35, 12, 122), Vector3i(35, 14, 123), "planks")
	MapKit.f(v, Vector3i(29, 15, 121), Vector3i(35, 15, 123), "planks")
	# east: a dark pad for the crash stack and a clear lane marked with two solid lines and arrows
	MapKit.f(v, Vector3i(91, 11, 119), Vector3i(99, 11, 123), "black")
	MapKit.f(v, Vector3i(93, 11, 114), Vector3i(93, 11, 118), "yellow"); MapKit.f(v, Vector3i(97, 11, 114), Vector3i(97, 11, 118), "yellow")
	for z in [117, 115]:
		MapKit.f(v, Vector3i(94 + (117 - z) / 2, 11, z), Vector3i(96 - (117 - z) / 2, 11, z), "yellow")   # arrow heads pointing at the stack (towards +z)

func initial_props() -> Array:
	var out := []
	# the crash stack on the east flank: loose, to be driven into (a Pallet Cart or a Jet Sled)
	var cx := 95.0
	var sz := 122.0
	for j in 5:                                    # five courses of seven long boxes, every other one shifted half a box
		for i in 7:
			out.append(_loose("proto_box_c", Vector3(cx - 1.9 + i * 0.64 + (j % 2) * 0.32, G + 0.02 + j * 0.31, sz), 0.0))
	for i in 4: out.append(_loose("proto_box_a", Vector3(cx - 0.9 + i * 0.6, G + 0.02 + 1.55, sz), 0.0))
	for i in 2: out.append(_loose("proto_box_a", Vector3(cx - 0.3 + i * 0.6, G + 0.02 + 1.95, sz), 0.0))
	for dx in [-2.6, 2.6, -3.3, 3.3]: out.append(_loose("proto_barrel_a", Vector3(cx + dx, G + 0.02, sz + 0.5), 0.0))
	# a bench in the cross aisle at every row, at the west edge, turned to the plot on its east
	for r in 6: out.append({"id": "city_bench", "xf": MapUtil.prop_xf("city_bench", Vector3(42.5, G, ZooWorld.ROW_F[r] - 2.5), PI * 0.5), "frozen": true})
	return out

func _loose(id: String, base: Vector3, yaw: float) -> Dictionary:
	return {"id": id, "xf": MapUtil.prop_xf(id, base, yaw), "frozen": false}

func populate(world: World, _tags: Dictionary) -> void:
	var zoo := ZooWorld.new(); zoo.name = "Zoo"
	world.add_child(zoo)
	zoo.setup(world, float(G))
	world.set_meta("zoo", zoo)
	var blocks := ZooBlocks.new(); blocks.name = "ZooBlocks"   # the last row: signal blocks
	world.add_child(blocks)
	blocks.setup(world, float(G))
	world.set_meta("zoo_blocks", blocks)

func build_decor(parent: Node3D) -> void:
	MapDress.place(parent, dress())   # before the dedicated check: the server builds the few collision boxes
	if Net.is_dedicated(): return
	# the title board is fixed to the lintel of the gate, facing the spawn; the rows are listed on a board at the back of the entrance square
	LessonSign.make(parent, "MACHINE ZOO", Vector3(64.0, G + 5.2, 117.1), 0.0, 14.0, 1.8, G, false)
	var dir := "THE ROWS"
	for r in ROW_NAMES.size(): dir += "\n%d   %s" % [r + 1, ROW_NAMES[r]]
	LessonSign.make(parent, dir, Vector3(80.0, G + 2.4, 121.0), 0.0, 6.6, 3.2, G, true, 0.0075)
	LessonSign.make(parent, "BREAK ME\nDig it, shoot it, blow it up.", Vector3(25.0, G + 1.4, 121.0), 0.0, 4.4, 1.2, G, true, 0.0075)
	LessonSign.make(parent, "CRASH TEST\nDrive a cart or a sled into it.", Vector3(87.0, G + 1.4, 121.0), 0.0, 4.4, 1.2, G, true, 0.0075)
	for i in ZooMachines.IDS.size():
		var id: String = ZooMachines.IDS[i]
		_plot_signs(parent, "%02d  %s" % [i + 1, ZooMachines.title(id)], ZooMachines.note(id), i)
	for i in ZooBlocks.IDS.size():
		var id2: String = ZooBlocks.IDS[i]
		_plot_signs(parent, "%02d  %s" % [ZooMachines.IDS.size() + i + 1, ZooBlocks.title(id2)], ZooBlocks.note(id2), ZooMachines.IDS.size() + i)

## Two boards to a plot, both on the white panel of the row wall behind the machine: the title (number and name, letters of 0.55 m, readable down a row) high up, the note under it (letters of
## 0.4 m, the size of the common signs of beta 4, as wide as its text needs and no wider than the 8 m piece of wall, the lines made even). The vehicles' lane ends 20 m behind the machine, so there
## the letters are half as big again.
const TITLE_PX := 0.0115
const TEXT_PX := 0.0085
const NOTE_FADE := 38.0
func _plot_signs(parent: Node3D, title_text: String, note: String, index: int) -> void:
	var c := ZooWorld.plot_cells(index)
	var x := float(c.cx)
	var face := float(c.wz) + 1.07                                                          # the +z face of the wall, where the viewers are
	var k := 1.5 if c.row == VEHICLE_ROW else 1.0
	var top := (7.0 if c.row != VEHICLE_ROW else 9.0) + (2.0 if ZooWorld.TALL.has(ZooMachines.IDS[index] if index < ZooMachines.IDS.size() else "") else 0.0)                                         # the top of the panel above the floor
	var tpx := TITLE_PX * k
	var w := minf(title_text.length() * 48.0 * 0.5 * tpx / 0.9 + 1.0, 7.6)
	var th := 1.0 * k
	LessonSign.make(parent, title_text, Vector3(x, G + top - 0.15 - th * 0.5, face), 0.0, w, th, G, false, tpx, 60.0)
	var wrapped := note_lines(note, int(WRAP / k))
	var chars := 1
	for l in wrapped.split("\n"): chars = maxi(chars, l.length())
	var npx := TEXT_PX * k
	var nw := minf(chars * 48.0 * 0.5 * npx / 0.9 + 0.9, 7.8)
	var nh := (wrapped.count("\n") + 1) * 48.0 * 1.2 * npx / 0.82 + 0.3
	LessonSign.make(parent, wrapped, Vector3(x, G + top - 0.15 - th - 0.1 - nh * 0.5, face), 0.0, nw, nh, G, false, npx, 60.0 if c.row == VEHICLE_ROW else NOTE_FADE)

## A note in as few lines as WRAP gives, with the lines made as even as that allows: no single word left over on the last line (from the branch next_minor_b).
const WRAP := 30            ## characters to a line of a note (at most)
static func note_lines(note: String, wrap := WRAP) -> String:
	var n := LessonMap.wrap_text(note, wrap).count("\n") + 1
	var best := LessonMap.wrap_text(note, wrap)
	for width in range(wrap - 1, 9, -1):
		var t := LessonMap.wrap_text(note, width)
		if t.count("\n") + 1 != n: break
		best = t
	return best

## Dress pieces (one merged mesh per 32 m cell): bollards in every cross-aisle gap, planters with shrubs at the gate.
func dress() -> Array:
	var out := []
	var f := float(G)
	for r in range(1, 6):
		var z := float(ZooWorld.WALL_Z[r]) + 0.5
		for g: int in GAPS: for dx: float in [0.35, 2.65]: out.append(["bollard", Vector3(g + dx, f, z), 0.0, 1.3, {"solid": true}])
	var themes := [["crate_a", "barrel"], ["barrel", "crate_b"], ["chest", "computer"], ["computer", "crate_b"], ["barrel", "crate_a"], ["rock_a", "shrub_b"]]
	for i in ZooMachines.IDS.size() + ZooBlocks.IDS.size():   # two props of the row's theme and two shrubs at the sides of every stand, on the apron
		var o := ZooWorld.plot_of(i, 0.0)
		var th: Array = themes[i / ZooWorld.COLS]
		var side := 3.6 if i < ZooMachines.IDS.size() else 5.4
		if i / ZooWorld.COLS == VEHICLE_ROW: continue                                  # the lanes are walled and the vehicles drive there: nothing on the apron to wedge them
		if i < ZooMachines.IDS.size():
			out.append([th[0], Vector3(o.x - side, f, o.z + 0.8), 0.3, 0.75, {"solid": true}])
			out.append([th[1], Vector3(o.x + side, f, o.z + 0.8), -0.3, 0.75, {"solid": true}])
		out.append(["shrub_a", Vector3(o.x - side, f, o.z - 1.2), 0.0, 0.8, {}])
		out.append(["shrub_c", Vector3(o.x + side, f, o.z - 1.2), 0.0, 0.8, {}])
	for side in 2:
		var x := 54.5 if side == 0 else 74.5
		out.append(["planter", Vector3(x, f, 119.5), 0.0, 1.0, {"solid": true}])
		out.append([("shrub_a" if side == 0 else "shrub_c"), Vector3(x + (-1.6 if side == 0 else 1.6), f, 119.5), 0.4 * side, 1.0, {}])
	return out
