class_name RobotArena
extends MapDef
## OWNER P3. The robot arena: a round steel-and-concrete platform in a pit (a robot that leaves it is out), a glass wall and
## tiers of seats round it for the audience, and eight garage bays in a row where machines are built and entered.
## Used by the Robot League mode; in Sandbox it is a place to test a robot against the pit.
const G := 16                          ## you stand at y = 16
const CX := 64.5                       ## centre of the platform: the middle of block column 64, row 48
const CZ := 48.5
const R := 10.0                        ## platform radius
const PIT_R := 12.6
const PIT_BOTTOM := 5
const GALLERY_TIERS := 4
const BAYS := 8
const BAY_Z0 := 88
const BAY_Z1 := 100
const BAY_W := 12

func title() -> String: return "Robot Arena"
func description() -> String: return "A round platform over a pit, tiers of seats, eight garage bays. Robots fight here; whoever leaves the platform is out."
func modes() -> Array: return ["robots", "sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 200, 0), "fog_begin": 100.0, "fog_end": 900.0, "style": "grass", "scatter": "town", "sea": -1000.0, "far_y": 14.0, "hills": 16.0,
		"far_a": Color(0.3, 0.38, 0.26), "far_b": Color(0.21, 0.27, 0.19)})

func _ground(_x: int, _z: int) -> int: return G
func surface_y(_x: float, _z: float) -> float: return float(G)
func board_spot() -> Vector3: return Vector3(36.0, G, 76.0)   ## beside the gallery, never on the platform

## Distance of the middle of block column (x, z) from the middle of the platform.
static func column_radius(x: int, z: int) -> float: return Vector2(x + 0.5 - CX, z + 0.5 - CZ).length()

## Where robot `slot` (0 or 1) starts: on opposite sides of the middle, facing it.
static func start_xf(slot: int) -> Transform3D:
	var x := CX - 6.0 if slot == 0 else CX + 6.0
	return Transform3D(Basis(Vector3.UP, -PI * 0.5 if slot == 0 else PI * 0.5), Vector3(x, float(G) + 0.02, CZ))

static func bay_x0(i: int) -> int: return 8 + (BAY_W + 2) * i
## The space a builder may fill in bay i (world coordinates): inside the dividers, from the floor to 5 m up.
static func bay_box(i: int) -> AABB:
	return AABB(Vector3(bay_x0(i) + 0.3, G, BAY_Z0 + 0.3), Vector3(BAY_W - 0.6, 5.0, BAY_Z1 - BAY_Z0 - 4.0))
static func bay_spawn(i: int) -> Transform3D:
	return MapUtil.face(Vector3(bay_x0(i) + BAY_W * 0.5, G, BAY_Z0 + 2.0), Vector3(bay_x0(i) + BAY_W * 0.5, G, BAY_Z1))

func spawns(_team: int) -> Array:
	var out := []
	for i in 16:
		var a := TAU * i / 16.0
		var r := 15.0 + 1.5 * (GALLERY_TIERS - 1) + 0.7   # the top row of the seats: the eye is over the glass and the whole platform is in sight
		out.append(MapUtil.face(Vector3(CX + cos(a) * r, G + GALLERY_TIERS + 0.2, CZ + sin(a) * r), Vector3(CX, G + 1.0, CZ)))
	return out

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups": for x in [14, 40, 90, 114]: for z in [20, 70]: out.append(Vector3(x, G + 0.5, z))
		"drone_spawns": for x in [30, 64, 98]: out.append(Vector3(x, G + 14.0, 70))
		"vehicles": for x in [16, 112]: out.append(Vector3(x, G + 1.0, 64))
	return out

func generate(v: VoxelWorld, _seed: int) -> void:
	MapKit.f(v, Vector3i(0, 0, 0), Vector3i(127, 0, 127), "bedrock")
	MapKit.f(v, Vector3i(0, 1, 0), Vector3i(127, 12, 127), "stone")
	MapKit.f(v, Vector3i(0, 13, 0), Vector3i(127, 14, 127), "dirt")
	MapKit.f(v, Vector3i(0, 15, 0), Vector3i(127, 15, 127), "concrete")
	var cx := int(CX); var cz := int(CZ)
	for z in range(cz - 40, cz + 40):
		for x in range(cx - 52, cx + 52):
			var d := column_radius(x, z)
			if d < PIT_R:
				v.gen_fill(Vector3i(x, PIT_BOTTOM + 1, z), Vector3i(x, G - 1, z), 0)
				v.gen_set(Vector3i(x, PIT_BOTTOM, z), MapKit.b("black"))
				if d < R:
					v.gen_fill(Vector3i(x, PIT_BOTTOM + 1, z), Vector3i(x, G - 1, z), MapKit.b("concrete"))
					var key := "concrete" if (((x - cx) >> 1) + ((z - cz) >> 1)) % 2 == 0 else "stone"
					if d > R - 1.1: key = "neon_cyan"
					elif absf(x - cx) < 1.0 and absf(z - cz) < 1.0: key = "yellow"
					v.gen_set(Vector3i(x, G - 1, z), MapKit.b(key))
				elif d > PIT_R - 0.9:
					v.gen_set(Vector3i(x, PIT_BOTTOM + 1, z), MapKit.b("neon_pink"))
			elif d < PIT_R + 1.8 and d >= PIT_R + 0.4:   # the glass wall on a metal foot
				v.gen_set(Vector3i(x, G, z), MapKit.b("metal"))
				v.gen_set(Vector3i(x, G + 1, z), MapKit.b("glass"))   # one pane on the foot (2 m): at three, the rim hid the near part of the platform from the top row
			elif d >= 15.0 and d < 15.0 + 1.5 * GALLERY_TIERS:
				var k := int((d - 15.0) / 1.5)
				v.gen_fill(Vector3i(x, G, z), Vector3i(x, G + k, z), MapKit.b("concrete" if k % 2 == 0 else "stone"))
				v.gen_set(Vector3i(x, G + k, z), MapKit.b("blue" if k % 2 == 0 else "purple"))
	for sl in 2:   # the start squares
		var sx := int(start_xf(sl).origin.x)
		var col := "red" if sl == 0 else "blue"
		MapKit.f(v, Vector3i(sx - 1, G - 1, cz - 1), Vector3i(sx + 0, G - 1, cz + 0), col)
	for i in 16:   # floodlight poles round the gallery
		var a := TAU * (i + 0.5) / 16.0
		MapKit.lamp_post(v, cx + roundi(cos(a) * 25.5), G, cz + roundi(sin(a) * 25.5), 6)
	for i in BAYS: _bay(v, i)
	MapKit.f(v, Vector3i(8, G, BAY_Z1), Vector3i(8 + (BAY_W + 2) * BAYS - 3, G + 4, BAY_Z1 + 1), "white")   # the back wall
	MapKit.f(v, Vector3i(8, G + 5, BAY_Z1), Vector3i(8 + (BAY_W + 2) * BAYS - 3, G + 5, BAY_Z1 + 1), "yellow")

func _bay(v: VoxelWorld, i: int) -> void:
	var x0 := bay_x0(i)
	MapKit.f(v, Vector3i(x0, 15, BAY_Z0), Vector3i(x0 + BAY_W - 1, 15, BAY_Z1 - 1), "concrete")
	MapKit.f(v, Vector3i(x0, 15, BAY_Z0), Vector3i(x0 + BAY_W - 1, 15, BAY_Z0), ["red", "orange", "yellow", "green", "blue", "purple", "neon_pink", "neon_cyan"][i])
	MapKit.f(v, Vector3i(x0 - 1, G, BAY_Z0), Vector3i(x0 - 1, G + 2, BAY_Z1), "white")   # the divider on the left of the bay
	MapKit.f(v, Vector3i(x0 - 1, G + 3, BAY_Z0), Vector3i(x0 - 1, G + 3, BAY_Z1), "yellow")
	if i == BAYS - 1:
		MapKit.f(v, Vector3i(x0 + BAY_W, G, BAY_Z0), Vector3i(x0 + BAY_W, G + 2, BAY_Z1), "white")
		MapKit.f(v, Vector3i(x0 + BAY_W, G + 3, BAY_Z0), Vector3i(x0 + BAY_W, G + 3, BAY_Z1), "yellow")
	MapKit.f(v, Vector3i(x0 + BAY_W - 3, G, BAY_Z0 + 1), Vector3i(x0 + BAY_W - 2, G, BAY_Z0 + 1), "black")   # the plinth of the terminal

## The terminal of bay i: a pixel screen the league draws the bay's status on.
static func terminal_xf(i: int) -> Transform3D:
	return MapUtil.prop_xf("gadget_pixelscreen", Vector3(bay_x0(i) + BAY_W - 2.0, G + 1, BAY_Z0 + 1.5), 0.0)

func initial_props() -> Array:
	var out := []
	for i in BAYS: out.append({"id": "gadget_pixelscreen", "xf": terminal_xf(i), "frozen": true, "tag": "term_%d" % i})
	return out

func populate(world: World, tags: Dictionary) -> void:
	world.set_meta("robot_terms", tags)   # the mode finds the terminals of the bays here

func build_decor(parent: Node3D) -> void:
	if Net.is_dedicated(): return
	for i in BAYS:
		LessonSign.make(parent, "GARAGE %d" % (i + 1), Vector3(bay_x0(i) + BAY_W * 0.5, G + 4.3, BAY_Z1 - 0.6), PI, 5.0, 1.0, G + 3.6)
	LessonSign.make(parent, "ROBOT LEAGUE\nBuild a robot in your garage, then press {use} on the screen\nto enter it. Robots are driven by their chips alone.", Vector3(CX, G + 5.5, BAY_Z0 - 4.0), 0.0, 14.0, 3.0, G)
