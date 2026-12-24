extends MapDef
## Team V5. Whisper Hall: a dark concrete floor with eight build plots (a colour each) in two rows, a stage in the middle with a dais and a row of
## lamps, and the audience line in front of it. Made for Build Telephone (party/tele_layout.gd has every position).
## Yaw of the sun: the light travels towards -x and +z, so the shafts through the roof openings land south-west of them (generate() places the openings for that).
const SUN_YAW := 135.0
const ROOF_Y := 27   ## the hall roof, one block of metal; builds stop at y 22
func title() -> String: return "Whisper Hall"
func description() -> String: return "Eight coloured build plots around a stage. Build, pass it on, and see what is left of the message."
func modes() -> Array: return ["telephone"]
func sky() -> Dictionary:
	return LightLook.of("indoor", {"sun_deg": Vector3(-62, SUN_YAW, 0), "style": "sand", "far_y": 4.0, "hills": 2.0, "far_a": Color(0.5, 0.46, 0.4), "far_b": Color(0.38, 0.35, 0.31)})

## The record board stands beside the audience line, out of the way between the spawn and the stage.
func board_spot() -> Vector3: return Vector3(45.0, float(TeleLayout.FLOOR_Y + 1), 33.0)
func surface_y(_x: float, _z: float) -> float: return float(TeleLayout.FLOOR_Y + 1)
func spawns(_team: int) -> Array:
	var out := []
	for k in 8: out.append(TeleLayout.audience_xf(k))
	return out

## Free floor beside the audience line: nothing in this mode uses them, the map keeps the common promise of docs/DESIGN.md.
func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups": for i in 8: out.append(Vector3(10.0 + i * 15.0, float(TeleLayout.FLOOR_Y) + 1.5, 46.0))
		"drone_spawns": for i in 4: out.append(Vector3(20.0 + i * 30.0, 30.0, 46.0))
		"vehicles": for i in 2: out.append(Vector3(30.0 + i * 60.0, float(TeleLayout.FLOOR_Y) + 1.0, 90.0))
	return out

## The mood of the hall (after beta 4): a quiet listening room. Four lounges behind the stage and one on each side of the audience, each a carpet, a couch, two armchairs, a low table, a standing
## lamp and a plant, turned towards the stage; warm lights over them (not on Low). The furniture is the ordinary frozen props of the project (data/props.json), the carpets are dress pieces.
## Nothing stands in a plot, on the audience line, on a spawn or a pickup point, or on the way from the plots to the stage.
const LOUNGES := [[24.0, 88.0], [40.0, 88.0], [88.0, 88.0], [104.0, 88.0], [37.0, 40.0], [91.0, 40.0]]   ## centre x, z (the last two flank the audience line; the two that stood at the sides of the stage gave way to the terraces of the art pass, x 38 to 44 and 83 to 89)
const CABINETS := [[30.0, 3.6, 0.0], [64.0, 3.6, 0.0], [98.0, 3.6, 0.0], [30.0, 124.4, PI], [64.0, 124.4, PI], [98.0, 124.4, PI]]   ## x, z, yaw (against the hall wall, facing into the hall)
const CAB_TOP := 0.75   ## the top of furniture_cabinet_medium (data/props.json); prop_xf lifts every prop by 0.02 m more
const WARM := Color(1.0, 0.78, 0.5)
const CARPETS := [Color(0.62, 0.3, 0.26), Color(0.27, 0.43, 0.46), Color(0.72, 0.52, 0.22), Color(0.4, 0.3, 0.5), Color(0.27, 0.43, 0.46), Color(0.62, 0.3, 0.26)]

## Yaw that turns a piece that faces +z to look at the stage from (x, z).
func _toward_stage(x: float, z: float) -> float: return atan2(TeleLayout.STAGE_CENTER.x - x, TeleLayout.STAGE_CENTER.y - z)

## A point of a lounge: `side` to the right of the way it looks, `fwd` ahead of its middle.
func _at(c: Array, side: float, fwd: float) -> Vector3:
	var yaw := _toward_stage(c[0], c[1])
	var f := Vector3(sin(yaw), 0, cos(yaw)); var r := Vector3(cos(yaw), 0, -sin(yaw))
	return Vector3(c[0], float(TeleLayout.FLOOR_Y + 1), c[1]) + r * side + f * fwd

func initial_props() -> Array:
	var out := []
	for i in LOUNGES.size():
		var c: Array = LOUNGES[i]
		var yaw := _toward_stage(c[0], c[1])
		var flank := i in [4, 5]
		out.append(_row("furniture_couch", _at(c, 0.0, -1.5), yaw))
		out.append(_row("furniture_table_low", _at(c, 0.0, 0.4), yaw))
		out.append(_row("furniture_lamp_standing", _at(c, -2.3, -1.8), 0.0))
		out.append(_row("furniture_cactus_medium_a" if i % 2 == 0 else "furniture_cactus_medium_b", _at(c, 2.3, -1.8), 0.0))
		if not flank:
			out.append(_row("furniture_armchair", _at(c, -2.1, 0.5), yaw + PI * 0.5))
			out.append(_row("furniture_armchair", _at(c, 2.1, 0.5), yaw - PI * 0.5))
	for k in CABINETS.size():   # along the north and the south wall: a cabinet, a lamp on it, a book set (the wall side of the hall is the quiet one)
		var cb: Array = CABINETS[k]
		var base := Vector3(cb[0], float(TeleLayout.FLOOR_Y + 1), cb[1])
		var yaw: float = cb[2]
		out.append(_row("furniture_cabinet_medium_decorated", base, yaw))
		out.append(_row("furniture_lamp_standing", base + Vector3(1.35 if cb[2] == 0.0 else -1.35, 0, 0), 0.0))   # the cabinet already carries a plant, a book and a photo: the lamp stands beside it
	# frozen benches on every tier of both terraces, facing the stage (two on the top one)
	for t in 5:
		var surf := float(TeleLayout.FLOOR_Y + 2 + t)
		var bx: float = [40.0, 33.0, 26.0, 19.0, 8.0][t]
		for z: float in ([56.0, 72.0] if t == 4 else [54.0, 64.0, 74.0]):
			out.append(_row("city_bench", Vector3(bx, surf, z), PI * 0.5))
			out.append(_row("city_bench", Vector3(127.0 - bx, surf, z), -PI * 0.5))
	# a dozen small things to knock about (not frozen): a book and a bottle on every lounge table
	for i in LOUNGES.size():
		var c: Array = LOUNGES[i]
		out.append({"id": "furniture_book_single", "xf": MapUtil.prop_xf("furniture_book_single", _at(c, -0.5, 0.4) + Vector3(0, 0.375, 0), yaw_of(c) + 0.4), "frozen": false})
		out.append({"id": "dungeon_bottle_a_green", "xf": MapUtil.prop_xf("dungeon_bottle_a_green", _at(c, 0.5, 0.4) + Vector3(0, 0.375, 0), 0.0), "frozen": false})
	return out

func yaw_of(c: Array) -> float: return _toward_stage(c[0], c[1])

func _row(id: String, base: Vector3, yaw: float) -> Dictionary:
	return {"id": id, "xf": MapUtil.prop_xf(id, base, yaw), "frozen": true}

func build_decor(parent: Node3D) -> void:
	MapDress.place(parent, dress())
	if Net.is_dedicated() or Quality.level() == 0: return
	for c: Array in LOUNGES:   # a warm pool of light over each lounge, and one over each end of the stage: no shadows, 19 lights in all
		var l := OmniLight3D.new(); l.light_color = WARM; l.omni_range = 9.0; l.omni_attenuation = 1.3; l.light_energy = 1.4; l.shadow_enabled = false
		parent.add_child(l); l.position = _at(c, 0.0, 0.0) + Vector3(0, 3.4, 0)
	for cb: Array in CABINETS:   # the lamp on each cabinet
		var l := OmniLight3D.new(); l.light_color = WARM; l.omni_range = 7.0; l.omni_attenuation = 1.2; l.light_energy = 1.3; l.shadow_enabled = false
		parent.add_child(l); l.position = Vector3(cb[0] + (1.35 if cb[2] == 0.0 else -1.35), float(TeleLayout.FLOOR_Y) + 1.0 + 1.6, cb[1] + (0.6 if cb[2] == 0.0 else -0.6))
	for x: float in [TeleLayout.STAGE_CENTER.x - 6.0, TeleLayout.STAGE_CENTER.x + 6.0]:
		var l := OmniLight3D.new(); l.light_color = WARM; l.omni_range = 11.0; l.omni_attenuation = 1.3; l.light_energy = 0.8; l.shadow_enabled = false
		parent.add_child(l); l.position = Vector3(x, float(TeleLayout.FLOOR_Y) + 5.0, TeleLayout.STAGE_CENTER.y - 10.0)

## A hall wall round the world and a floor band behind the stage (generate, flat or at the rim: no sight line changes), columns, masts and floor marks where the audience stands.
func dress() -> Array:
	var out := []
	var f := float(TeleLayout.FLOOR_Y + 1)
	out.append_array(MapDress.floor_rect(53.5, 38.7, 74.5, 42.3, f + 0.02))
	for x: float in [43.5, 85.5]:   # steel masts with a lamp bar at both ends of the back wall
		out.append(["post_steel", Vector3(x, f + 1.0, 77.0), 0.0, Vector3(1.0, 2.2, 1.0), {"solid": true, "box": 1.0}])
		out.append(["lamp_floor", Vector3(x, f + 7.6, 76.4), 0.0, 1.0, {"pitch": PI * 0.88, "air": true}])
	for i in TeleLayout.MAX_PLOTS:   # a bollard pair at the open side of each plot
		var a := TeleLayout.plot_min(i); var b := TeleLayout.plot_max(i)
		var z := float(b.z + 2.6) if i < 4 else float(a.z - 3.6)
		for dx in [1.5, 13.5]: out.append(["bollard", Vector3(a.x + dx, f, z), 0.0, 1.0, {"solid": true}])
	for i in LOUNGES.size():   # a carpet under each lounge (a flat dress piece, no collision)
		var c: Array = LOUNGES[i]
		var m := _at(c, 0.0, -0.2)
		out.append(["platform", Vector3(m.x, f + 0.02, m.z), _toward_stage(c[0], c[1]), Vector3(1.5, 1.0, 1.15) if i in [4, 5] else Vector3(1.75, 1.0, 1.35), {"tint": CARPETS[i]}])
		out.append(["platform", Vector3(m.x, f + 0.03, m.z), _toward_stage(c[0], c[1]), Vector3(1.2, 1.0, 0.85) if i in [4, 5] else Vector3(1.45, 1.0, 1.05), {"tint": CARPETS[i].lerp(Color(1, 0.92, 0.8), 0.28)}])   # an inner field in a lighter tone: a border
	for x: float in [47.0, 81.0]:   # a planter with a shrub at each end of the audience line
		out.append(["planter", Vector3(x, f, 40.5), 0.0, 1.0, {"solid": true, "box": 0.95}])
		out.append(["shrub_b", Vector3(x, f + 0.6, 40.5), x, 1.0, {"air": true}])
	for z: float in [50.0, 78.0]:   # a planter at each end of the top galleries
		for x: float in [6.0, 121.0]:
			out.append(["planter", Vector3(x, f + 5.0, z), 0.0, 1.0, {"solid": true, "box": 0.95}])
			out.append(["shrub_b", Vector3(x, f + 5.6, z), x + z, 1.0, {"air": true}])
	return out

func generate(v: VoxelWorld, _seed: int) -> void:
	var f := TeleLayout.FLOOR_Y
	MapUtil.fill(v, 0, 0, 0, 127, 0, 127, "bedrock")
	MapUtil.fill(v, 0, 1, 0, 127, f, 127, "stone")
	for i in TeleLayout.MAX_PLOTS:
		var a := TeleLayout.plot_min(i); var b := TeleLayout.plot_max(i)
		MapUtil.fill(v, a.x, f, a.z, b.x, f, b.z, "concrete")
		MapUtil.fill(v, a.x - 1, f, a.z - 1, b.x + 1, f, a.z - 1, TeleLayout.COLORS[i]); MapUtil.fill(v, a.x - 1, f, b.z + 1, b.x + 1, f, b.z + 1, TeleLayout.COLORS[i])
		MapUtil.fill(v, a.x - 1, f, a.z, a.x - 1, f, b.z, TeleLayout.COLORS[i]); MapUtil.fill(v, b.x + 1, f, a.z, b.x + 1, f, b.z, TeleLayout.COLORS[i])
		for corner: Vector2i in [Vector2i(a.x - 1, a.z - 1), Vector2i(b.x + 1, a.z - 1), Vector2i(a.x - 1, b.z + 1), Vector2i(b.x + 1, b.z + 1)]:
			MapUtil.fill(v, corner.x, f + 1, corner.y, corner.x, f + 4, corner.y, "metal")
			v.gen_set(Vector3i(corner.x, f + 5, corner.y), MapUtil.b("lamp"))
	var s := TeleLayout.stage_min(); var e := TeleLayout.stage_max()
	MapUtil.fill(v, s.x - 3, f, s.z - 3, e.x + 3, f, e.z + 3, "black")
	MapUtil.fill(v, s.x - 3, f, s.z - 3, e.x + 3, f, s.z - 3, "orange"); MapUtil.fill(v, s.x - 3, f, e.z + 3, e.x + 3, f, e.z + 3, "orange")
	MapUtil.fill(v, s.x - 3, f, s.z - 3, s.x - 3, f, e.z + 3, "orange"); MapUtil.fill(v, e.x + 3, f, s.z - 3, e.x + 3, f, e.z + 3, "orange")
	MapUtil.fill(v, s.x, f, s.z, e.x, f, e.z, "planks")   # the stage floor is wood (the build area stays at floor height)
	for x in range(s.x - 3, e.x + 4, 2):   # a lamp edge: every other block of the front and back frame glows
		v.gen_set(Vector3i(x, f, s.z - 3), MapUtil.b("lamp")); v.gen_set(Vector3i(x, f, e.z + 3), MapUtil.b("lamp"))
	for x in range(s.x - 3, e.x + 4, 8):   # footlights: one block high, along the front of the stage
		v.gen_set(Vector3i(x, f + 1, s.z - 4), MapUtil.b("lamp"))
	MapUtil.fill(v, 50, f, 38, 78, f, 43, "metal")   # the audience line
	MapUtil.fill(v, 50, f, 43, 78, f, 43, "orange")
	for r: Array in [[16, 80, 43, 99], [84, 80, 111, 99], [29, 31, 43, 46], [84, 31, 98, 46]]:   # wooden fields under the lounges: a second floor material in large pieces
		MapUtil.fill(v, r[0], f, r[1], r[2], f, r[3], "planks")
		MapUtil.fill(v, r[0], f, r[1], r[2], f, r[1], "black"); MapUtil.fill(v, r[0], f, r[3], r[2], f, r[3], "black")
		MapUtil.fill(v, r[0], f, r[1], r[0], f, r[3], "black"); MapUtil.fill(v, r[2], f, r[1], r[2], f, r[3], "black")
	_lines(v, f)
	_terraces(v, f)
	_roof(v, f)
	_proscenium(v, f)
	if not MapDress.enabled(): return
	MapDress.hall(v, f, ROOF_Y - f)
	_wall_dress(v, f)
	# behind the stage: a dark floor band with an amber edge instead of a wall, so every sight line across the hall stays as it was
	MapUtil.fill(v, 46, f, 77, 82, f, 79, "black")
	MapUtil.fill(v, 46, f, 77, 82, f, 77, "orange")

## One block line of colour on the floor along (x0,z0) -> (x1,z1) (straight, one axis).
func _line(v: VoxelWorld, x0: int, z0: int, x1: int, z1: int, key: String) -> void:
	MapUtil.fill(v, mini(x0, x1), TeleLayout.FLOOR_Y, mini(z0, z1), maxi(x0, x1), TeleLayout.FLOOR_Y, maxi(z0, z1), key)

## The telephone lines: from the stage side of every plot straight towards the stage, along a row of its own beside the audience, then down to the stage's black surround.
## North plots 0..3; the south ones are the same mirrored about z = 63.5. No two lines touch except at a corner.
func _lines(v: VoxelWorld, f: int) -> void:
	const LINE_X := [16, 44, 79, 100]     ## the column each plot's line runs in (inside its own width)
	const ROW_Z := [45, 44, 44, 45]       ## the row it runs along beside the audience
	const END_X := [55, 57, 71, 73]       ## where it turns down to the stage
	for i in 8:
		var k := i % 4
		var south := i >= 4
		var key: String = TeleLayout.COLORS[i]
		var z_edge := 27; var z_row: int = ROW_Z[k]; var z_end := 52
		if south: z_edge = 127 - z_edge; z_row = 127 - z_row; z_end = 127 - z_end
		_line(v, LINE_X[k], z_edge, LINE_X[k], z_row, key)
		_line(v, LINE_X[k], z_row, END_X[k], z_row, key)
		_line(v, END_X[k], z_row, END_X[k], z_end, key)

## Five tiers either side of the stage, each one block higher than the one nearer it: planks on top, a black nosing along the edge facing the stage.
func _terraces(v: VoxelWorld, f: int) -> void:
	const TIERS := [[38, 44], [31, 37], [24, 30], [17, 23], [4, 16]]   ## x range of the left terrace from the stage out; the right one is the mirror about x = 63.5
	for side in 2:
		for t in TIERS.size():
			var x0: int = TIERS[t][0]; var x1: int = TIERS[t][1]
			var front := x1
			if side == 1:
				var m0 := 127 - x1; var m1 := 127 - x0
				x0 = m0; x1 = m1; front = x0
			var top := f + 1 + t
			MapUtil.fill(v, x0, f + 1, 48, x1, top, 80, "concrete")
			MapUtil.fill(v, x0, top, 48, x1, top, 80, "planks")
			MapUtil.fill(v, front, top, 48, front, top, 80, "metal")

## The roof (one block of metal at ROOF_Y): open to the sky in the two strips over the plots and in the oculus over the stage, a downstand beam on every edge, six columns.
## Nothing in the first 22 blocks above a plot or the stage changes.
func _roof(v: VoxelWorld, f: int) -> void:
	MapUtil.fill(v, 0, ROOF_Y, 0, 127, ROOF_Y, 127, "metal")
	v.gen_fill(Vector3i(2, ROOF_Y, 2), Vector3i(125, ROOF_Y, 24), 0)      # over the north plots
	v.gen_fill(Vector3i(2, ROOF_Y, 93), Vector3i(125, ROOF_Y, 118), 0)    # over the south plots
	v.gen_fill(Vector3i(46, ROOF_Y, 46), Vector3i(90, ROOF_Y, 72), 0)     # over the stage
	for z in [25, 92, 119]: MapUtil.fill(v, 2, ROOF_Y - 2, z, 125, ROOF_Y - 1, z, "metal")
	for z in [45, 73]: MapUtil.fill(v, 45, ROOF_Y - 2, z, 91, ROOF_Y - 1, z, "metal")
	for x in [45, 91]: MapUtil.fill(v, x, ROOF_Y - 2, 45, x, ROOF_Y - 1, 73, "metal")
	for z in [25, 92, 119]:   # a row of lamps under each long beam: the shade is warm, not grey
		for x in range(6, 125, 8):
			if not (z != 92 and (x in [28, 29, 30, 56, 57, 58, 84, 85, 86])): v.gen_set(Vector3i(x, ROOF_Y - 3, z), MapUtil.b("lamp"))
	for x in [29, 57, 85]:
		for z in [25, 119]: MapUtil.fill(v, x, f + 1, z, x + 1, ROOF_Y - 1, z + 1, "metal")

## An open frame behind the stage: two pylons and a lintel with a row of lamps along its front. Sight lines stay (you see through the middle).
func _proscenium(v: VoxelWorld, f: int) -> void:
	for x in [46, 80]: MapUtil.fill(v, x, f + 1, 76, x + 2, f + 20, 78, "concrete")
	MapUtil.fill(v, 46, f + 20, 76, 82, f + 22, 78, "metal")
	for x in range(49, 80, 3): v.gen_set(Vector3i(x, f + 20, 75), MapUtil.b("lamp"))
	# a stage curtain: a scalloped valance under the lintel and a drape down each side, in deep red; the middle stays open
	for x in range(49, 80):
		var drop := 3 if (x - 48) % 4 < 2 else 2
		MapUtil.fill(v, x, f + 20 - drop, 77, x, f + 19, 77, "red")
	for x in [49, 50, 51, 77, 78, 79]: MapUtil.fill(v, x, f + 1, 77, x, f + 19, 77, "red")

## A planks wainscot round the hall, and on the wall behind each plot a band of the plot's colour and its number (flush: no change of shape).
func _wall_dress(v: VoxelWorld, f: int) -> void:
	var concrete := MapUtil.b("concrete"); var planks := MapUtil.b("planks")
	for t in 128:
		for y in range(f + 2, f + 6):
			for c: Vector3i in [Vector3i(t, y, 0), Vector3i(t, y, 127), Vector3i(0, y, t), Vector3i(127, y, t)]:
				if v.get_block(c) == concrete: v.gen_set(c, planks)
	for t in range(2, 126):   # a foot for every pilaster: the plinth runs out under it (the shared wall leaves that block empty)
		if not _pilaster(t): continue
		for c: Vector3i in [Vector3i(t, f + 1, 1), Vector3i(t, f + 1, 126), Vector3i(1, f + 1, t), Vector3i(126, f + 1, t)]: v.gen_set(c, MapUtil.b("black"))
	for side in 2:   # a banner above each terrace, on the long walls between the pilasters
		var wx := 0 if side == 0 else 127
		for z0 in [53, 70]:
			MapUtil.fill(v, wx, f + 7, z0, wx, f + 17, z0 + 4, "blue")
			MapUtil.fill(v, wx, f + 12, z0, wx, f + 13, z0 + 4, "white")
			MapUtil.fill(v, wx, f + 7, z0 + 2, wx, f + 17, z0 + 2, "orange")
	for i in TeleLayout.MAX_PLOTS:
		var a := TeleLayout.plot_min(i)
		var south := i >= 4
		var z := 127 if south else 0
		MapUtil.fill(v, a.x, f + 7, z, a.x + TeleLayout.PLOT - 1, f + 9, z, TeleLayout.COLORS[i])
		# the number: white on a black panel, in the widest stretch of wall between two pilasters that lies nearest the plot's middle
		var best := a.x + 8; var best_d := 999
		var x0 := a.x - 4
		while x0 < a.x + TeleLayout.PLOT + 4:   # the stretches between two pilasters: the one whose middle is nearest the plot's middle
			if _pilaster(x0): x0 += 1; continue
			var x1 := x0
			while not _pilaster(x1 + 1): x1 += 1
			if x1 - x0 + 1 >= 7 and absi((x0 + x1) / 2 - (a.x + 8)) < best_d: best = (x0 + x1) / 2; best_d = absi(best - (a.x + 8))
			x0 = x1 + 1
		MapUtil.fill(v, best - 3, f + 10, z, best + 3, f + 18, z, "black")
		var rows: Array = MapDress.DIGITS[str(i + 1)]
		for r in rows.size():
			for c in 5:
				if rows[r][c] != "x": continue
				var x := best - 2 + (4 - c if south else c)   # the south wall is read facing +z, where +x runs to the left
				v.gen_set(Vector3i(x, f + 17 - r, z), MapUtil.b("white"))

## Whether MapDress.hall() puts a pilaster at x (the same rule, counted from both ends).
func _pilaster(x: int) -> bool: return x >= 2 and x <= 125 and mini(x, 127 - x) % 12 < 3
