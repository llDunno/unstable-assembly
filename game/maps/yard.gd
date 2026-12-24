class_name Yard
extends MapDef
## The starter world (docs/LOOP_AND_CLIPS.md A6): a small workshop yard with five machines that really work, built from the
## game's own gadgets and props, and three things to try (maps/yard_guide.gd). Flat ground, so every machine sits on a
## known level (G). Everything here is deterministic: clients rebuild the decor from the same constants.
##   door with keypad (wired wrong on purpose)   NW  the brick shed
##   catapult: button -> piston -> pumpkin        NE  fires east at three targets
##   lamp counter: button -> chip -> 3 lamps      SW  counts in binary
##   car on a ramp                                SE  a platform with a slope
##   target range                                 S   five targets, a firing line plate and a lamp
const G := 16                       ## surface height: you stand at y = G
const CENTRE := Vector2(64, 62)
const PLAZA := Rect2i(30, 36, 68, 56)   ## concrete, x 30..97, z 36..91
const SHED := Rect2i(35, 38, 14, 11)    ## brick shed, x 35..48, z 38..48 (front wall z = 48)
const DOOR_X := 41                      ## opening cell of the shed door
const CAT_AT := Vector3(80.0, G, 49.0)  ## the catapult: a trough 9 blocks long, the ram starts at its back end
const CAT_RAIL_TOP := G + 2.0           ## height of the trough floor
const CAT_STROKE := 6.0                 ## how far the ram travels; the pumpkin leaves it at about 2 x stroke metres per second
const COUNTER_AT := Vector3(46.0, G, 80.0)
const RAMP_PLATFORM := Rect2i(73, 72, 8, 7)   ## x 73..80, z 72..78, three blocks high
const RANGE_Z := 106.0
const TOYS_Z := 56.0                    ## the first minute (docs/POLISH_PLAN.md 5.1): a car that works and a stack that falls over, 4 to 9 m in front of the spawn ring
const PIN := "kitchen_pillar_a"          ## what the skittles are made of: six barrels (as wide as tall) only slid, these 2.5 m posts fall over (tests/p2y_pins.gd measures which prop really falls)
const BOWL_X := 55.6                    ## the bowling triangle of the toys (west of the stack)
const WALL_X := 72.5                    ## the wall of small boxes (south-east of the car, off the way to the catapult)
const SPAWN_R := 2.0
const PAD := Rect2(54.0, 70.0, 16.0, 12.0)   ## "build here": a marked patch of the plaza that nothing stands on
const CODE := "2468"
const SHED_WALL_FULL := 182             ## blocks in the four walls of the shed when whole: 46 columns x 4 rows, less the 2 of the doorway (tests/rf_yard_wreck.gd checks it)
const LESSON_AT := Vector3(49.0, G, 61.0)   ## the lessons board: three buttons, one per lesson (lessons/lesson_board.gd)
const GRENADE_SPOT := Vector3(52.9, G, 43.6)   ## the marked patch east of the shed: 4 m from its east wall, where a thrown grenade digs it best (tests/rf_yard_wreck.gd explore); the door wall is not the one to throw at
const TRAFFIC_AT := Vector3(62.6, G, 49.6)   ## the traffic light table (the Machine Zoo's machine, ZooMachines.TRAFFIC): it runs by itself, in view of the spawn
const TRAFFIC_LAMP_GAP := 0.9           ## m between the three lamps of the traffic light: a tinted lamp glows with a big ball (GadgetView), 0.8 m across
const TRAFFIC_COLORS := [Vector3(1.0, 0.12, 0.08), Vector3(1.0, 0.78, 0.05), Vector3(0.15, 1.0, 0.25)]   ## red, yellow, green: a lit lamp is its own colour, not the pale cream of every lamp
const COUNTER_CODE := """--@inputs Add Reset
--@outputs B1 B2 B4 Text:string Screen:string
-- The lamps count in binary (1 2 4) by themselves until somebody presses a button: then they are yours. Wire more things to Text or B1..B4.
-- The pixel screen next to the table is wired to Screen: gfx.text, gfx.disc and gfx.rect draw on it.
state.n = state.n or 0
state.auto = state.auto ~= false

local function draw()
  gfx.clear(1)
  gfx.text(2, 2, "COUNT", 10)
  gfx.text(14, 11, tostring(state.n), 7)
  for i = 0, 2 do
    local on = math.floor(state.n / 2 ^ i) % 2 == 1
    gfx.disc(8 + i * 8, 25, 3, on and 11 or 5)
  end
end

local function show()
  outputs.B1 = state.n % 2
  outputs.B2 = math.floor(state.n / 2) % 2
  outputs.B4 = math.floor(state.n / 4) % 2
  outputs.Text = "Count: " .. state.n
  draw()
end

function on_input(name, value)
  if value ~= 0 then
    if state.auto then state.auto = false; state.n = 0 end
    if name == "Add" then state.n = (state.n + 1) % 8 else state.n = 0 end
  end
  show()
end

function on_timer(name)
  if not state.auto then return end
  state.n = (state.n + 1) % 8
  show()
  timer("tick", 2.0, false)
end

show()
if state.auto then timer("tick", 2.0, false) end
"""
const DOOR_YAW := 0.0
const KEYPAD_YAW := PI    ## which way the keypad model faces (+z outward from the shed wall)

func title() -> String: return "Yard"
func description() -> String: return "A small workshop yard with five working machines to poke at: a keypad door, a catapult, a lamp counter, a car on a ramp and a target range."
func modes() -> Array: return ["sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 32, 0), "style": "grass", "scatter": "trees", "sea": -1000.0, "far_y": 15.0, "hills": 22.0,
		"far_a": Color(0.31, 0.42, 0.2), "far_b": Color(0.22, 0.31, 0.17)})

func _ground(_x: int, _z: int) -> int: return G
func surface_y(_x: float, _z: float) -> float: return float(G)

## A ring around the middle, everybody looking north, where the welcome sign is.
func spawns(_team: int) -> Array:
	var out := []
	for xf: Transform3D in MapUtil.ring(Vector3(CENTRE.x, 0, CENTRE.y), SPAWN_R, 8, _ground):
		out.append(MapUtil.face(xf.origin, xf.origin + Vector3(0, 0, -1)))
	return out

func board_spot() -> Vector3: return Vector3(CENTRE.x, G, CENTRE.y)

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups":
			for p: Vector2 in [Vector2(40, 60), Vector2(90, 60), Vector2(64, 40), Vector2(58, 88), Vector2(50, 70), Vector2(78, 66), Vector2(36, 90), Vector2(94, 90)]:
				out.append(Vector3(p.x, G + 0.5, p.y))
		"drone_spawns":
			for p: Vector2 in [Vector2(44, 56), Vector2(84, 56), Vector2(44, 84), Vector2(84, 84)]: out.append(Vector3(p.x, G + 12.0, p.y))
		"vehicles":
			for p: Vector2 in [Vector2(56, 70), Vector2(72, 66)]: out.append(Vector3(p.x, G + 1.0, p.y))
	return out

# --- terrain ----------------------------------------------------------------------------------------------
func generate(v: VoxelWorld, _seed: int) -> void:
	MapUtil.fill(v, 0, 0, 0, 127, 0, 127, "bedrock")
	MapUtil.fill(v, 0, 1, 0, 127, 11, 127, "stone")
	MapUtil.fill(v, 0, 12, 0, 127, 14, 127, "dirt")
	MapUtil.fill(v, 0, 15, 0, 127, 15, 127, "grass")
	var concrete := MapUtil.b("concrete"); var stone := MapUtil.b("stone"); var cobble := MapUtil.b("cobble")
	for z in range(PLAZA.position.y, PLAZA.end.y):
		for x in range(PLAZA.position.x, PLAZA.end.x):
			var edge := x == PLAZA.position.x or z == PLAZA.position.y or x == PLAZA.end.x - 1 or z == PLAZA.end.y - 1
			var joint := (x - PLAZA.position.x) % 8 == 7 or (z - PLAZA.position.y) % 8 == 7
			v.gen_set(Vector3i(x, G - 1, z), cobble if edge else (stone if joint else concrete))
	_shed(v)
	_ramp(v)
	_trough(v)
	var rng := MapUtil.rng(4242)
	for t: Vector3i in _trees(rng): MapUtil.tree(v, rng, t.x, t.y, t.z)
	if MapDress.enabled(): _backdrop(v)

## Takes whole trees away that touch a box (plus one block all round): a crown that is cut by, or leans on, a building of the backdrop looks broken.
func _clear_trees(v: VoxelWorld, x0: int, z0: int, x1: int, z1: int) -> void:
	var log_id := MapUtil.b("log"); var leaf := MapUtil.b("leaves")
	var open: Array[Vector3i] = []; var seen := {}
	for z in range(z0 - 1, z1 + 2): for x in range(x0 - 1, x1 + 2): for y in range(G, G + 16):
		var c := Vector3i(x, y, z)
		var id := v.get_block(c)
		if id == log_id or id == leaf: open.append(c); seen[c] = true
	var i := 0
	while i < open.size():   # the rest of each tree: neighbouring tree blocks, in all 26 directions
		var c := open[i]; i += 1
		for dz in range(-1, 2): for dy in range(-1, 2): for dx in range(-1, 2):
			var n := c + Vector3i(dx, dy, dz)
			if seen.has(n): continue
			var id := v.get_block(n)
			if id == log_id or id == leaf: open.append(n); seen[n] = true
	for c: Vector3i in open: v.gen_set(c, 0)

## Plain workshop buildings and two silos beyond the north fence and in the east: they finish the view from the spawn (a wall of sky and
## lawn before). Solid blocks, outside the plaza, away from the trees; nothing here is a route or a place of use.
func _backdrop(v: VoxelWorld) -> void:
	for r: Array in [[50, 17, 82, 27], [34, 19, 46, 27], [88, 19, 100, 25], [108, 40, 120, 52]]: _clear_trees(v, r[0] - 1, r[1] - 1, r[2] + 1, r[3] + 1)
	# the warehouse: a long hall with a window band, three orange roll-up doors and an amber stripe under the roof
	var z0 := 17; var z1 := 27
	MapUtil.fill(v, 50, G, z0, 82, G + 6, z1, "concrete")
	MapUtil.fill(v, 49, G + 7, z0 - 1, 83, G + 7, z1 + 1, "metal")                 # roof, one block overhang
	MapUtil.fill(v, 49, G + 8, z0 - 1, 83, G + 8, z0 - 1, "stone"); MapUtil.fill(v, 49, G + 8, z1 + 1, 83, G + 8, z1 + 1, "stone")
	MapUtil.fill(v, 49, G + 8, z0 - 1, 49, G + 8, z1 + 1, "stone"); MapUtil.fill(v, 83, G + 8, z0 - 1, 83, G + 8, z1 + 1, "stone")
	MapUtil.fill(v, 50, G + 6, z1, 82, G + 6, z1, "yellow")
	MapKit.windows(v, 52, z1, 80, z1, G + 4, G + 5, 4, "black")
	for x0 in [55, 64, 73]:
		MapUtil.fill(v, x0, G, z1, x0 + 3, G + 3, z1, "orange")
		MapUtil.fill(v, x0 - 1, G, z1, x0 - 1, G + 4, z1, "black"); MapUtil.fill(v, x0 + 4, G, z1, x0 + 4, G + 4, z1, "black"); MapUtil.fill(v, x0, G + 4, z1, x0 + 3, G + 4, z1, "black")
	# a lower depot to the west of it with one door and a flat roof
	MapUtil.fill(v, 34, G, 20, 46, G + 4, 27, "brick")
	MapUtil.fill(v, 33, G + 5, 19, 47, G + 5, 28, "planks")
	MapUtil.fill(v, 40, G, 27, 42, G + 2, 27, "metal"); MapKit.windows(v, 35, 27, 39, 27, G + 2, G + 3, 3, "black"); MapKit.windows(v, 43, 27, 46, 27, G + 2, G + 3, 3, "black")
	# two silos beside the warehouse
	for sx in [90, 97]:
		MapKit.disc(v, sx, 22, 3.2, G, G + 12, "white")
		MapKit.disc(v, sx, 22, 3.4, G + 13, G + 13, "metal")
		MapKit.disc(v, sx, 22, 1.4, G + 14, G + 15, "metal")
		MapUtil.fill(v, sx, G + 4, 22 + 3, sx, G + 4, 22 + 3, "black")
	# east of the plaza: a long low store with a lean-to
	MapUtil.fill(v, 108, G, 40, 120, G + 5, 52, "concrete")
	MapUtil.fill(v, 107, G + 6, 39, 121, G + 6, 53, "metal")
	MapUtil.fill(v, 108, G + 5, 40, 108, G + 5, 52, "yellow")
	MapKit.windows(v, 108, 41, 108, 51, G + 3, G + 4, 3, "black")
	MapUtil.fill(v, 108, G, 44, 108, G + 3, 46, "orange")

func _trees(rng: RandomNumberGenerator) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var spots := [Vector2(12, 14), Vector2(26, 8), Vector2(46, 10), Vector2(66, 12), Vector2(86, 9), Vector2(104, 14), Vector2(116, 30), Vector2(112, 52),
		Vector2(118, 76), Vector2(110, 100), Vector2(94, 116), Vector2(70, 114), Vector2(46, 118), Vector2(22, 112), Vector2(10, 92), Vector2(14, 66), Vector2(8, 40),
		Vector2(20, 28), Vector2(104, 32), Vector2(106, 88), Vector2(22, 100), Vector2(116, 64)]
	for s: Vector2 in spots: out.append(Vector3i(int(s.x + rng.randi_range(-2, 2)), G, int(s.y + rng.randi_range(-2, 2))))
	return out

## Blocks standing in the shed's four walls (y G+1 to G+4, the corner columns included): the second job counts what is gone from SHED_WALL_FULL.
static func shed_wall_cells(v: VoxelWorld) -> int:
	var n := 0
	var x0 := SHED.position.x; var z0 := SHED.position.y; var x1 := SHED.end.x - 1; var z1 := SHED.end.y - 1
	for y in range(G + 1, G + 5):
		for x in range(x0, x1 + 1):
			if v.get_block(Vector3i(x, y, z0)) != 0: n += 1
			if v.get_block(Vector3i(x, y, z1)) != 0: n += 1
		for z in range(z0 + 1, z1):
			if v.get_block(Vector3i(x0, y, z)) != 0: n += 1
			if v.get_block(Vector3i(x1, y, z)) != 0: n += 1
	return n

func _shed(v: VoxelWorld) -> void:
	var x0 := SHED.position.x; var z0 := SHED.position.y; var x1 := SHED.end.x - 1; var z1 := SHED.end.y - 1
	MapUtil.fill(v, x0, G, z0, x1, G, z1, "planks")            # floor (replaces the grass top layer)
	MapUtil.shell(v, x0, G, z0, x1, G + 4, z1, "brick")
	MapUtil.fill(v, x0, G, z0, x1, G, z1, "planks")
	for x in range(x0, x1 + 1):                                  # roof with a one block overhang
		for z in range(z0 - 1, z1 + 2): v.gen_set(Vector3i(x, G + 5, z), MapUtil.b("planks"))
	MapUtil.fill(v, x0 - 1, G + 5, z0 - 1, x1 + 1, G + 5, z1 + 1, "planks")
	MapUtil.fill(v, DOOR_X, G + 1, z1, DOOR_X, G + 2, z1, "air")   # the doorway: 1 wide, 2 high
	MapUtil.fill(v, DOOR_X, G, z1, DOOR_X, G, z1, "stone")          # sill
	for y in range(G + 1, G + 4): v.gen_set(Vector3i(DOOR_X - 1, y, z1), MapUtil.b("stone")); v.gen_set(Vector3i(DOOR_X + 1, y, z1), MapUtil.b("stone"))
	v.gen_set(Vector3i(DOOR_X, G + 3, z1), MapUtil.b("stone"))
	MapUtil.fill(v, x0 + 1, G + 4, z0 + 1, x0 + 1, G + 4, z0 + 1, "lamp")
	MapUtil.fill(v, x1 - 1, G + 4, z0 + 1, x1 - 1, G + 4, z0 + 1, "lamp")
	MapUtil.fill(v, x0 + 3, G + 1, z0 + 1, x1 - 1, G + 1, z0 + 1, "air")

func _trough(v: VoxelWorld) -> void:
	var x0 := int(CAT_AT.x); var z := int(CAT_AT.z)
	for x in range(x0, x0 + 9):
		MapUtil.fill(v, x, G, z, x, G + 1, z, "metal")
		v.gen_set(Vector3i(x, G + 1, z - 1), MapUtil.b("yellow") if x % 2 == 0 else MapUtil.b("black"))
	MapUtil.fill(v, x0 - 1, G, z - 1, x0 - 1, G + 2, z + 1, "planks")   # back wall behind the ram

func _ramp(v: VoxelWorld) -> void:
	var r := RAMP_PLATFORM
	MapUtil.fill(v, r.position.x, G, r.position.y, r.end.x - 1, G + 2, r.end.y - 1, "concrete")
	MapUtil.fill(v, r.position.x, G + 2, r.position.y, r.end.x - 1, G + 2, r.end.y - 1, "metal")
	for x in range(r.position.x, r.end.x):      # painted edge
		v.gen_set(Vector3i(x, G + 2, r.position.y), MapUtil.b("yellow")); v.gen_set(Vector3i(x, G + 2, r.end.y - 1), MapUtil.b("yellow"))
	# finish strip where the car should land, on the plaza
	MapUtil.fill(v, 90, G - 1, 70, 91, G - 1, 78, "white")

# --- machines (initial props) -----------------------------------------------------------------------------
func initial_props() -> Array:
	var out := []
	# the toys in front of the spawn: a car (E to get in), and a tall stack of ten boxes that falls over at the first shove
	out.append(_p("vehicle_car_sedan", Vector3(CENTRE.x + 4.0, G, TOYS_Z), PI / 2, false, "toy_car"))
	var lean := [0.0]   # each box sits a little further out than the one below, by a quarter of what could just hold (a harmonic stack; at 40% it fell by itself): it stands, a hit knocks boxes out and the rest drop
	for j in range(1, 10): lean.append(lean[j - 1] + 0.25 * 0.6 / (2.0 * (10 - j)))
	for j in 10: out.append(_p("proto_box_c", Vector3(CENTRE.x - 3.0 + lean[j] - lean[9] * 0.5, G + j * 0.304, TOYS_Z), 0.0, false, "toy_box"))
	# two more things that fall, either side of them: six tall posts in a bowling triangle with a pumpkin to bowl (a round thing rolls, grab it or punt it),
	# and a wall of 24 small boxes laid like bricks (they come apart; the small boxes of the dungeon set are containers, E would open them). The middle of the plaza stays free to build.
	for r in 3: for k in r + 1: out.append(_p(PIN, Vector3(BOWL_X + (k - r * 0.5) * 0.82, G, TOYS_Z - 0.9 - r * 0.8), 0.0, false, "toy_pin"))
	out.append(_p("halloween_pumpkin_orange", Vector3(BOWL_X, G, TOYS_Z + 2.4), 0.0, false, "toy_ball"))
	for r in 6: for k in 4: out.append(_p("proto_box_c", Vector3(WALL_X + (k - 1.5) * 0.62 + (r % 2) * 0.3 - 0.15, G + r * 0.304, TOYS_Z + 2.5), 0.0, false, "toy_wall"))
	# door and keypad on the shed wall (outside face is z = SHED.end.y)
	var wall_z := float(SHED.end.y)
	out.append(_p("gadget_door", Vector3(DOOR_X + 0.5, G, wall_z + 0.13), DOOR_YAW, false, "door"))
	out.append(_p("gadget_keypad", Vector3(DOOR_X - 1.4, G + 1.0, wall_z + 0.09), KEYPAD_YAW, true, "keypad"))
	out.append(_p("gadget_lamp", Vector3(DOOR_X + 0.5, G + 3.75, wall_z + 0.3), 0.0, true, "door_lamp"))
	out.append(_p("dungeon_chest_gold", Vector3(SHED.position.x + 3.0, G + 1.0, SHED.position.y + 2.0), 0.4, false, ""))
	out.append(_p("furniture_lamp_table", Vector3(SHED.end.x - 3.0, G + 1.0, SHED.position.y + 2.0), 0.0, false, ""))
	# catapult: the ram (a piston lying on its side) slides along the trough and shoves the pumpkin off the end
	var m := CAT_AT
	var lying := Basis(Vector3.BACK, -PI / 2.0)
	out.append({"id": "gadget_piston", "xf": Transform3D(lying, Vector3(m.x + 1.0, CAT_RAIL_TOP + 0.33, m.z + 0.5)), "frozen": false, "tag": "piston"})
	out.append({"id": "halloween_pumpkin_orange", "xf": Transform3D(Basis(Vector3.UP, 0.4), Vector3(m.x + 2.5, CAT_RAIL_TOP + 0.3, m.z + 0.5)), "frozen": false, "tag": "pumpkin"})
	out.append(_p("dungeon_table_medium", Vector3(m.x - 3.0, G, m.z + 3.5), 0.0, true, ""))
	out.append(_p("gadget_button", Vector3(m.x - 3.0, G + 0.75, m.z + 3.5), 0.0, true, "cat_button"))
	out.append(_p("kitchen_crate", Vector3(m.x - 1.0, G, m.z + 5.5), 0.3, false, ""))
	for i in 3: out.append(_p("halloween_pumpkin_orange", Vector3(m.x - 1.0 + (i - 1) * 0.4, G + 0.5, m.z + 5.5 + (i % 2) * 0.2), i * 1.1, false, ""))
	for i in 3: out.append(_p("proto_target_stand_a", Vector3(m.x + 19.0 + i * 0.5, G, m.z - 2.0 + i * 3.0), -PI / 2, false, ""))
	# lamp counter
	var c := COUNTER_AT
	out.append(_p("furniture_table_medium_long", c, 0.0, true, ""))
	var top_y := c.y + 0.75
	out.append(_p("gadget_button", Vector3(c.x - 0.8, top_y, c.z + 0.3), 0.0, true, "add_button"))
	out.append(_p("gadget_button", Vector3(c.x - 0.8, top_y, c.z - 0.3), 0.0, true, "reset_button"))
	out.append(_p("gadget_chip", Vector3(c.x - 0.2, top_y, c.z), 0.0, true, "chip"))
	for i in 3: out.append(_p("gadget_lamp", Vector3(c.x + 0.2 + i * 0.5, top_y, c.z), 0.0, true, "lamp%d" % i))
	out.append(_p("gadget_screen", Vector3(c.x - 2.1, G, c.z), 0.0, true, "screen"))
	out.append(_p("gadget_pixelscreen", Vector3(c.x + 2.6, G + 0.75, c.z), 0.0, true, "pixels"))   # the counter on a pixel screen (arcade/)
	out.append(_p("furniture_table_medium", Vector3(c.x + 2.6, G, c.z), 0.0, true, ""))
	# the traffic light of the Machine Zoo, near the shed: three lamps that change by themselves (the first thing that moves in the first view)
	var t := TRAFFIC_AT
	out.append(_p("furniture_table_medium_long", t, 0.0, true, ""))   # long enough for three big lamps (TRAFFIC_LAMP_GAP apart) that read from the spawn
	out.append(_p("gadget_chip", Vector3(t.x, t.y + 0.75, t.z + 0.4), 0.0, true, "tl_chip"))
	for i in 3: out.append(_p("gadget_lamp", Vector3(t.x + (i - 1) * TRAFFIC_LAMP_GAP, t.y + 0.75, t.z - 0.2), 0.0, true, "tl_%d" % i))
	# car on the ramp
	var rp := RAMP_PLATFORM
	out.append(_p("vehicle_car_hatchback", Vector3(rp.position.x + 3.5, G + 3.0, rp.position.y + 3.5), -PI / 2, false, "car"))
	out.append(_p("proto_primitive_slope", Vector3(rp.end.x + 1.5, G, rp.position.y + 1.5), 0.0, true, ""))
	out.append(_p("proto_primitive_slope", Vector3(rp.end.x + 1.5, G, rp.position.y + 4.5), 0.0, true, ""))
	for i in 3: out.append(_p("kitchen_crate", Vector3(rp.end.x + 12.0, G + i * 0.48, rp.position.y + 3.0), 0.2 * i, false, ""))
	out.append(_p("proto_barrel_a", Vector3(rp.end.x + 13.0, G, rp.position.y + 1.2), 0.0, false, ""))
	# target range
	for i in 5: out.append(_p("proto_target_stand_a", Vector3(52.0 + i * 6.0, G, RANGE_Z), PI, false, ""))
	out.append(_p("gadget_plate", Vector3(64.0, G, 88.0), 0.0, true, "plate"))
	out.append(_p("gadget_lamp", Vector3(66.0, G, 88.0), 0.0, true, "range_lamp"))
	return out

func _p(id: String, base: Vector3, yaw: float, frozen: bool, tag: String) -> Dictionary:
	var d := {"id": id, "xf": MapUtil.prop_xf(id, base, yaw), "frozen": frozen}
	if tag != "": d["tag"] = tag
	return d

# --- wiring ------------------------------------------------------------------------------------------------
func populate(world: World, tags: Dictionary) -> void:
	var lm := world.logic
	var keypad: Gadget = lm.gadgets.get(tags.get("keypad", 0))
	if keypad != null: keypad.cfg["code"] = CODE
	var piston: Gadget = lm.gadgets.get(tags.get("piston", 0))
	if piston != null: piston.cfg["distance"] = CAT_STROKE; piston.cfg["speed"] = 20.0
	var cat_button: Gadget = lm.gadgets.get(tags.get("cat_button", 0))
	if cat_button != null: cat_button.cfg["duration"] = 1.6   # long enough for the whole stroke
	var slick := PhysicsMaterial.new(); slick.friction = 0.12; slick.bounce = 0.25   # pumpkins slide and bounce (server side only)
	for p: Prop in world.props.props.values():
		if p.def_id == "halloween_pumpkin_orange": p.physics_material_override = slick; world.props.set_tint(p, 2)   # tint 2 = orange: the model's own colour reads as flesh in daylight
		elif p.def_id == "proto_primitive_slope": world.props.set_tint(p, 13)   # grey, to match the concrete platform
	# the door is miswired: the keypad lights the lamp above it but nothing opens the door
	_wire(lm, tags, "keypad", "Out", "door_lamp", "On")
	_wire(lm, tags, "cat_button", "Out", "piston", "Extend")
	var chip: Gadget = lm.gadgets.get(tags.get("chip", 0))
	if chip != null:
		var e := lm.upload_code(chip, COUNTER_CODE)
		if e != "": push_error("yard counter chip: " + e)
	_wire(lm, tags, "add_button", "Out", "chip", "Add")
	_wire(lm, tags, "reset_button", "Out", "chip", "Reset")
	for i in 3: _wire(lm, tags, "chip", ["B1", "B2", "B4"][i], "lamp%d" % i, "On")
	_wire(lm, tags, "chip", "Text", "screen", "Text")
	_wire(lm, tags, "chip", "Screen", "pixels", "Link")
	_wire(lm, tags, "plate", "Pressed", "range_lamp", "On")
	var tl_chip: Gadget = lm.gadgets.get(tags.get("tl_chip", 0))
	if tl_chip != null:
		var te := lm.upload_code(tl_chip, ZooMachines.TRAFFIC)
		if te != "": push_error("yard traffic light chip: " + te)
	for i in 3:
		_wire(lm, tags, "tl_chip", ["Red", "Yellow", "Green"][i], "tl_%d" % i, "On")
		var tl: Prop = world.props.props.get(tags.get("tl_%d" % i, 0))
		if tl != null: world.props.set_tint(tl, [1, 3, 4][i])
		var tlg: Gadget = lm.gadgets.get(tags.get("tl_%d" % i, 0))
		if tlg != null: tlg.ins["Color"] = TRAFFIC_COLORS[i]
	LessonBoard.start_lessons(world, LESSON_AT)
	var guide := YardGuide.new(); guide.name = "YardGuide"
	guide.tags = tags
	world.add_child(guide)

func _wire(lm: LogicManager, tags: Dictionary, src: String, out: String, dst: String, inn: String) -> void:
	if not tags.has(src) or not tags.has(dst): return
	var e := lm.add_wire(tags[src], out, tags[dst], inn)
	if e != "": push_error("yard wire %s.%s -> %s.%s: %s" % [src, out, dst, inn, e])

# --- decor (both sides; meshes only on clients) -----------------------------------------------------------
func build_decor(parent: Node3D) -> void:
	var rng := MapUtil.rng(77)
	for d: Array in _decor():
		MapUtil.add_decor(parent, d[0], Vector3(d[1], G, d[2]), d[3])
	MapDress.place(parent, dress())
	if Net.is_dedicated(): return
	YardCrew.add_to(parent, float(G))
	for s: Array in _signs(): _sign(parent, s[0], s[1], s[2], s[3], s[4], s.size() < 6 or s[5])
	LessonBoard.labels(parent, LESSON_AT, Lessons.ALL.map(func(l: Dictionary) -> String: return str(l.get("short", l.title))), "LESSONS")
	rng.randf()

func _decor() -> Array:
	var out := []
	# fence along the north and the sides of the plaza, open to the south
	var x := PLAZA.position.x + 1.5
	while x < PLAZA.end.x - 1.0:
		if x < SHED.position.x - 2.0 or x > SHED.end.x + 2.0: out.append(["halloween_fence", x, PLAZA.position.y - 1.2, 0.0])
		x += 3.0
	var z := PLAZA.position.y + 1.5
	while z < PLAZA.end.y - 5.0:
		out.append(["halloween_fence", PLAZA.position.x - 1.2, z, PI / 2]); out.append(["halloween_fence", PLAZA.end.x + 0.2, z, PI / 2])
		z += 3.0
	for p: Vector2 in [Vector2(PLAZA.position.x - 1.2, PLAZA.position.y - 1.2), Vector2(PLAZA.end.x + 0.2, PLAZA.position.y - 1.2)]: out.append(["halloween_fence_pillar", p.x, p.y, 0.0])
	for p: Vector2 in [Vector2(34, 56), Vector2(94, 56), Vector2(34, 86), Vector2(94, 86), Vector2(CENTRE.x - 12.5, 51.5), Vector2(CENTRE.x + 14, 44)]:   # (the west one stood on the grenade patch, east of the shed)
		out.append(["city_streetlight", p.x, p.y, PI if p.y > 60 else 0.0])
	for p: Array in [[56.0, 66.0, 0.3], [72.0, 66.0, -0.3]]: out.append(["city_bench", p[0], p[1], p[2]])
	for p: Vector2 in [Vector2(55.5, 37.6), Vector2(76, 41), Vector2(33, 70), Vector2(96, 64), Vector2(100, 92), Vector2(28, 96), Vector2(92, 98), Vector2(70, 110)]:
		out.append(["city_bush", p.x, p.y, p.x * 0.7])
	out.append(["city_dumpster", 94.0, 44.0, -0.5])
	for i in 3: out.append(["proto_barrel_b" if i % 2 == 0 else "dungeon_barrel_small", 56.0 + i * 1.1, 41.0, i * 0.7])
	out.append(["dungeon_crates_stacked", 70.0, 41.5, 0.5])
	for p: Vector2 in [Vector2(53, 66), Vector2(75, 66)]: out.append(["halloween_lantern_standing", p.x, p.y + 1.3, 0.0])
	out.append(["city_firehydrant", 53.0, 90.0, 0.0])
	out.append(["halloween_lantern_standing", DOOR_X - 2.5, SHED.end.y + 0.8, 0.0]); out.append(["halloween_lantern_standing", DOOR_X + 3.5, SHED.end.y + 0.8, 0.0])
	for i in 4: out.append(["halloween_pumpkin_orange_small", 100.0 + (i % 2) * 0.9, 100.0 + (i / 2) * 0.9, i * 0.9])
	return out

## Calm dressing (polish wave 6, maps/map_dress.gd): edges that finish the picture, planters and bollards at the open south side,
## floor marks where things are used, and rocks and shrubs outside the fence. Nothing stands inside the open plaza, on the spawn ring,
## the toys, the machines or the way to the range. tests/pl1d_dress.gd checks that nothing clashes with blocks or props.
func dress() -> Array:
	var out := []
	var rng := MapUtil.rng(606)
	var y := float(G)
	# hedge behind the fence: north (not behind the shed), west and east
	for x in range(30, 98, 3):
		if x > SHED.position.x - 4 and x < SHED.end.x + 4: continue
		out.append(["shrub_" + "abc"[rng.randi() % 3], Vector3(x + rng.randf_range(-0.5, 0.5), y, PLAZA.position.y - 2.4), rng.randf() * TAU, Vector3(1.2, rng.randf_range(1.5, 1.9), 1.2), {"tint": _hedge(rng)}])
	for z in range(38, 86, 3):
		out.append(["shrub_" + "abc"[rng.randi() % 3], Vector3(PLAZA.position.x - 2.6, y, z + rng.randf_range(-0.5, 0.5)), rng.randf() * TAU, Vector3(1.2, rng.randf_range(1.5, 1.9), 1.2), {"tint": _hedge(rng)}])
		out.append(["shrub_" + "abc"[rng.randi() % 3], Vector3(PLAZA.end.x + 2.8, y, z + rng.randf_range(-0.5, 0.5)), rng.randf() * TAU, Vector3(1.2, rng.randf_range(1.5, 1.9), 1.2), {"tint": _hedge(rng)}])
	# planters with a shrub in each: both corners of the open south side and beside the shed door
	for p: Vector2 in [Vector2(33.2, 89.3), Vector2(96.4, 89.3), Vector2(DOOR_X - 6.0, SHED.end.y + 1.6), Vector2(DOOR_X + 7.0, SHED.end.y + 1.6)]:
		out.append(["planter", Vector3(p.x, y, p.y), 0.0, 1.0, {"solid": true}])
		out.append(["shrub_a", Vector3(p.x, y + 0.5, p.y), rng.randf() * TAU, 0.5, {"tint": _leaf(rng), "air": true}])
	# bollards mark the open south edge, with the way to the range left open in the middle
	for x in [38, 44, 50, 78, 84, 90]: out.append(["bollard", Vector3(x, y, PLAZA.end.y - 1.2), 0.0, 1.0, {"solid": true}])
	# the shed: air-conditioning units on its east side, at the two ends: the middle of that wall is where the grenade is meant to go (the first job that breaks something)
	for z in [39.4, 46.6]: out.append(["ac_unit", Vector3(SHED.end.x + 0.25, y, z), PI * 0.5, 1.0, {"solid": true}])
	# floor marks where things are used: the toys, the catapult table, the counter, the door
	out.append_array(MapDress.floor_rect(54.5, 52.5, 74.5, 59.5, y + 0.02))
	out.append_array(MapDress.floor_rect(CAT_AT.x - 5.0, 50.0, CAT_AT.x - 1.0, 57.0, y + 0.02))
	out.append_array(MapDress.floor_rect(PAD.position.x, PAD.position.y, PAD.end.x, PAD.end.y, y + 0.02))
	out.append_array(MapDress.floor_rect(COUNTER_AT.x - 3.5, COUNTER_AT.z - 2.5, COUNTER_AT.x + 4.5, COUNTER_AT.z + 2.5, y + 0.02))
	out.append_array(MapDress.floor_rect(DOOR_X - 2.0, SHED.end.y + 1.0, DOOR_X + 2.0, SHED.end.y + 3.5, y + 0.02))
	out.append_array(MapDress.floor_rect(GRENADE_SPOT.x - 1.8, GRENADE_SPOT.z - 2.4, GRENADE_SPOT.x + 1.8, GRENADE_SPOT.z + 2.4, y + 0.02))   # where to stand to throw a grenade at the shed
	# stepping stones from the plaza to the range
	for i in 5: out.append(["stone_path", Vector3(64 + (i % 2) * 1.4 - 0.7, y, 94.5 + i * 2.6), rng.randf() * TAU, 1.0])
	# rocks and shrubs in the grass, away from the trees: they finish the edges of the picture
	for r: Array in [[14, 23, "rock_a", 1.5], [22, 20.5, "rock_b", 0.8], [111, 22, "rock_c", 1.3], [107, 25.5, "rock_b", 0.7], [9, 77, "rock_a", 1.1], [12, 82, "rock_c", 0.6],
			[118, 82, "rock_b", 1.3], [111, 60, "rock_a", 0.9], [18, 106, "rock_c", 1.5], [105, 108, "rock_a", 1.2], [56, 120, "rock_b", 1.4], [78, 121, "rock_c", 0.9]]:
		out.append([r[2], Vector3(r[0], y, r[1]), rng.randf() * TAU, r[3], {"solid": true, "box": 0.7}])
		for k in 3: out.append(["shrub_" + "abc"[k], Vector3(r[0] + rng.randf_range(-3.2, 3.2), y, r[1] + rng.randf_range(-3.2, 3.2)), rng.randf() * TAU, rng.randf_range(0.8, 1.2), {"tint": _leaf(rng)}])
		for k in 5: out.append(["pebble_" + "abc"[k % 3], Vector3(r[0] + rng.randf_range(-2.8, 2.8), y, r[1] + rng.randf_range(-2.8, 2.8)), rng.randf() * TAU, rng.randf_range(1.0, 1.8)])
	return out

func _hedge(rng: RandomNumberGenerator) -> Color:
	return Color(rng.randf_range(0.62, 0.78), rng.randf_range(0.78, 0.92), rng.randf_range(0.6, 0.78))

func _leaf(rng: RandomNumberGenerator) -> Color:
	return Color(rng.randf_range(0.85, 1.05), rng.randf_range(0.92, 1.08), rng.randf_range(0.8, 1.0))

## [text, position, yaw, width, height]
func _signs() -> Array:
	return [
		["WELCOME TO THE YARD\nEverything here breaks.\nGrab a crate, drive the car, throw a grenade.", Vector3(CENTRE.x + 4.5, G + 3.1, CENTRE.y - 11.0), 0.0, 8.0, 2.3, false],   # east of the toys, so the stack does not stand in front of its text; big letters (0.4 m): readable from the spawn, 11 m away. The three jobs are in the corner panel, not repeated here
		["BUILD HERE\nThis patch is yours: blocks and props", Vector3(PAD.position.x + 2.6, G + 1.7, PAD.position.y - 0.6), PI, 4.6, 1.1],   # faces the spawn, at the corner: nobody walks into it on the way in
		["DOOR\nCode  %s\nNot wired up.\nThe Wiring lesson shows how." % CODE, Vector3(DOOR_X - 1.4, G + 2.9, SHED.end.y + 0.14), 0.0, 1.7, 1.0],
		["SHED WALL\nStand on the patch.\nAim at the wall's foot.", Vector3(GRENADE_SPOT.x + 0.4, G + 2.5, GRENADE_SPOT.z - 3.4), 0.36, 4.8, 1.7],   # turned to the spawn (20 degrees), short lines so the letters are big
		["CATAPULT\nPress the button", Vector3(CAT_AT.x - 3.0, G + 3.2, CAT_AT.z + 3.5), 0.0, 2.2, 0.8],
		["LAMP COUNTER\nPress the button", Vector3(COUNTER_AT.x, G + 2.3, COUNTER_AT.z - 1.6), 0.0, 2.4, 0.8],
		["RAMP\nGet in, {use} to drive", Vector3(RAMP_PLATFORM.position.x + 3.5, G + 4.9, RAMP_PLATFORM.position.y - 0.4), 0.0, 2.4, 0.8],
		["TARGET RANGE\nStand on the plate, fire away", Vector3(59.5, G + 2.5, 88.2), 0.0, 3.2, 0.9],
	]

func _sign(parent: Node3D, text_raw: String, pos: Vector3, yaw: float, w: float, h: float, both_sides := true) -> void:
	var text := KeyNames.apply(text_raw)   # the keys this player has bound
	var holder := Node3D.new()
	holder.position = pos; holder.rotation.y = yaw
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(w, h, 0.08)
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.16, 0.12, 0.09); mat.roughness = 0.8
	back.mesh = bm; back.material_override = mat
	holder.add_child(back)
	var rim := MeshInstance3D.new()
	var rm := BoxMesh.new(); rm.size = Vector3(w + 0.14, h + 0.14, 0.05)
	var rmat := StandardMaterial3D.new(); rmat.albedo_color = Color(0.85, 0.62, 0.2); rmat.roughness = 0.6
	rim.mesh = rm; rim.material_override = rmat; rim.position.z = -0.012
	holder.add_child(rim)
	var lines := text.split("\n")
	var chars := 1
	for l in lines: chars = maxi(chars, l.length())
	var font := 48
	var px := minf(w * 0.9 / (chars * font * 0.5), h * 0.82 / (lines.size() * font * 1.2))   # metres per pixel so the text fills the board
	for side in ([1.0, -1.0] if both_sides else [1.0]):   # the welcome sign has a plain back: seen from behind it would write through the panels
		var l := Label3D.new()
		l.text = text; l.font_size = font; l.pixel_size = px
		l.font = BYTheme.font(BYTheme.FONT_BODY_BOLD)   # Barlow, as everything else on screen
		l.modulate = Color(1.0, 0.97, 0.88); l.outline_size = 8; l.outline_modulate = Color(0.1, 0.07, 0.05)
		l.position.z = 0.05 * side; l.rotation.y = 0.0 if side > 0 else PI
		l.double_sided = false; l.shaded = false
		holder.add_child(l)
	var drop := pos.y - h * 0.5 - G   # posts down to the ground
	for sx in [-0.42, 0.42]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new(); pm.size = Vector3(0.12, drop, 0.12)
		post.mesh = pm; post.material_override = mat
		post.position = Vector3(sx * w, -h * 0.5 - drop * 0.5 + 0.02, -0.0)
		holder.add_child(post)
	holder.set_meta("label_board", Vector2(minf(w, chars * font * 0.5 * px), minf(h, lines.size() * font * 1.2 * px))); holder.add_to_group("label_boards")   # the text block: world labels (chip state, notes) keep off it, as on the lesson and zoo signs
	parent.add_child(holder)

## The chip of the traffic light carries no "Chip running" label: it would hang over the three lamps and the crew figure's board (ui/world_labels.gd asks).
static func chip_label_quiet(p: Vector3) -> bool:
	return Vector2(p.x, p.z).distance_to(Vector2(TRAFFIC_AT.x, TRAFFIC_AT.z + 0.4)) < 0.5 and absf(p.y - (G + 0.75)) < 1.5
