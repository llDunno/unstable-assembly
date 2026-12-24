extends MapDef
## OWNER P3. Arcade Plaza: a night plaza with three working cabinets (Pong for two, Snake, Brick Breaker) and a bench with
## spare screens, chips and a seat to build your own. A cabinet is a pixel screen, a chip, a control seat (two for Pong) and a speaker,
## wired the way the chip expects (docs/VISION.md moonshot 6). The chips are the examples of the chip editor, "Arcade: ...".
const G := 12                          ## you stand at y = 12; the plaza surface is y = 11
const SZ := 46                         ## the screens stand at this z
const CABINETS := [
	{"id": "pong", "x": 40, "code": "PONG", "big": false, "seats": 2, "color": "red", "neon": "neon_pink", "title": "PONG\ntwo players, or one against the machine"},
	{"id": "snake", "x": 64, "code": "SNAKE", "big": false, "seats": 1, "color": "green", "neon": "neon_cyan", "title": "SNAKE\nsteer with the movement keys"},
	{"id": "brk", "x": 88, "code": "BREAKER", "big": true, "seats": 1, "color": "blue", "neon": "neon_pink", "title": "BRICK BREAKER\nleft and right move the bat"}]

func title() -> String: return "Arcade Plaza"
func description() -> String: return "A night plaza with three working arcade cabinets and a bench to build your own: pixel screens, chips and control seats."
func modes() -> Array: return ["sandbox"]
func sky() -> Dictionary:
	return LightLook.of("night", {"sun_deg": Vector3(-34, 150, 0), "mist": 0.002, "fog_begin": 60.0, "fog_end": 600.0, "style": "grass", "scatter": "town", "sea": -1000.0, "far_y": 12.0, "hills": 14.0,
		"far_a": Color(0.16, 0.18, 0.3), "far_b": Color(0.11, 0.13, 0.22)})

func _ground(_x: int, _z: int) -> int: return G
func surface_y(_x: float, _z: float) -> float: return float(G)
func board_spot() -> Vector3: return Vector3(52, G, 62)

## Two rows north of the cabinets, every body facing the screens (before: a ring in the middle of the plaza that faced its own centre, so half the players looked at the backs of the cabinets).
func spawns(_team: int) -> Array:
	var out := []
	for i in 12: out.append(MapUtil.face(Vector3(64.0 + (float(i % 6) - 2.5) * 2.6, float(G), 31.0 + float(i / 6) * 2.4), Vector3(64.0 + (float(i % 6) - 2.5) * 2.6, float(G), float(SZ))))
	return out

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups": for x in [24, 48, 80, 104]: for z in [30, 96]: out.append(Vector3(x, G + 0.5, z))
		"drone_spawns": for x in [30, 64, 98]: out.append(Vector3(x, G + 12.0, 64))
		"vehicles": for x in [22, 106]: out.append(Vector3(x, G + 1.0, 60))
	return out

func generate(v: VoxelWorld, _seed: int) -> void:
	MapKit.f(v, Vector3i(0, 0, 0), Vector3i(127, 0, 127), "bedrock")
	MapKit.f(v, Vector3i(0, 1, 0), Vector3i(127, 8, 127), "stone")
	MapKit.f(v, Vector3i(0, 9, 0), Vector3i(127, 10, 127), "dirt")
	MapKit.f(v, Vector3i(0, 11, 0), Vector3i(127, 11, 127), "concrete")
	for z in range(20, 108):
		for x in range(14, 114):
			if ((x >> 2) + (z >> 2)) % 2 == 0: v.gen_set(Vector3i(x, 11, z), MapKit.b("stone"))
	MapKit.f(v, Vector3i(14, 11, 20), Vector3i(113, 11, 20), "neon_cyan"); MapKit.f(v, Vector3i(14, 11, 107), Vector3i(113, 11, 107), "neon_cyan")
	MapKit.f(v, Vector3i(14, 11, 20), Vector3i(14, 11, 107), "neon_pink"); MapKit.f(v, Vector3i(113, 11, 20), Vector3i(113, 11, 107), "neon_pink")
	for c: Dictionary in CABINETS: _cabinet(v, c)
	MapKit.f(v, Vector3i(14, 12, 20), Vector3i(113, 13, 20), "black")        # a low wall round the plaza, with lamps on top
	MapKit.f(v, Vector3i(14, 12, 107), Vector3i(113, 13, 107), "black")
	MapKit.f(v, Vector3i(14, 12, 20), Vector3i(14, 13, 107), "black"); MapKit.f(v, Vector3i(113, 12, 20), Vector3i(113, 13, 107), "black")
	for x in range(14, 114, 10):
		MapKit.put(v, x, 14, 20, "lamp"); MapKit.put(v, x, 14, 107, "lamp")
	for z in range(20, 108, 10):
		MapKit.put(v, 14, 14, z, "lamp"); MapKit.put(v, 113, 14, z, "lamp")
	MapKit.f(v, Vector3i(96, 12, 78), Vector3i(112, 12, 78), "metal")        # the build bench: a long low counter
	for x in range(96, 113, 4): MapKit.f(v, Vector3i(x, 11, 78), Vector3i(x, 11, 79), "neon_cyan")

## The opening of a cabinet, as the first and the last block column: two wide for a small screen (centred on the line x), three for a big one.
func _opening(c: Dictionary) -> Vector2i:
	return Vector2i(int(c.x) - 1, int(c.x) + 1) if bool(c.big) else Vector2i(int(c.x) - 1, int(c.x))

func _middle(c: Dictionary) -> float: return float(c.x) + 0.5 if bool(c.big) else float(c.x)

func _cabinet(v: VoxelWorld, c: Dictionary) -> void:
	var o := _opening(c)
	var top := 5 if bool(c.big) else 4
	MapKit.f(v, Vector3i(o.x, G, SZ), Vector3i(o.y, G, SZ), "black")                          # plinth under the screen
	MapKit.f(v, Vector3i(o.x - 1, G, SZ - 1), Vector3i(o.y + 1, G, SZ - 1), c.color)       # the control deck in front
	MapKit.f(v, Vector3i(o.x - 1, G, SZ), Vector3i(o.x - 1, G + top, SZ + 1), c.color)      # side panels
	MapKit.f(v, Vector3i(o.y + 1, G, SZ), Vector3i(o.y + 1, G + top, SZ + 1), c.color)
	MapKit.f(v, Vector3i(o.x, G, SZ + 1), Vector3i(o.y, G + top, SZ + 1), "black")          # back panel
	MapKit.f(v, Vector3i(o.x, G + top - 1, SZ), Vector3i(o.y, G + top - 1, SZ), c.neon)    # the marquee
	MapKit.f(v, Vector3i(o.x - 1, G + top, SZ - 1), Vector3i(o.y + 1, G + top, SZ + 1), "black")   # roof
	MapKit.f(v, Vector3i(o.x, G + top, SZ - 1), Vector3i(o.y, G + top, SZ - 1), c.neon)
	MapKit.f(v, Vector3i(o.x - 1, 11, SZ - 6), Vector3i(o.y + 1, 11, SZ - 2), c.neon)       # a lit mat to sit on
	MapKit.f(v, Vector3i(o.x, 11, SZ - 5), Vector3i(o.y, 11, SZ - 3), "black")

func initial_props() -> Array:
	var out := []
	for c: Dictionary in CABINETS:
		var x := _middle(c)
		var big := bool(c.big)
		var o := _opening(c)
		out.append(_row("gadget_pixelscreen_big" if big else "gadget_pixelscreen", Vector3(x, G + 1, SZ + 0.5), 0.0, c.id + "_screen"))
		out.append(_row("gadget_chip", Vector3(float(o.x) + 0.5, G + 1, SZ - 0.5), 0.0, c.id + "_chip"))
		out.append(_row("gadget_speaker", Vector3(float(o.y) + 1.5, G + 1, SZ - 0.5), 0.0, c.id + "_speaker"))
		if int(c.seats) == 2:
			out.append(_row("gadget_controlseat", Vector3(x - 0.9, G, SZ - 3.0), 0.0, c.id + "_seat"))
			out.append(_row("gadget_controlseat", Vector3(x + 0.9, G, SZ - 3.0), 0.0, c.id + "_seat2"))
		else:
			out.append(_row("gadget_controlseat", Vector3(x, G, SZ - 3.0), 0.0, c.id + "_seat"))
	out.append(_row("furniture_table_medium_long", Vector3(104.5, G, 76.0), 0.0, ""))
	out.append(_row("gadget_pixelscreen", Vector3(102.0, G + 0.75, 76.0), 0.0, ""))
	out.append(_row("gadget_pixelscreen_big", Vector3(107.0, G + 0.75, 76.0), 0.0, ""))
	out.append(_row("gadget_chip", Vector3(103.5, G + 0.75, 74.6), 0.0, ""))
	out.append(_row("gadget_chip", Vector3(105.0, G + 0.75, 74.6), 0.0, ""))
	out.append(_row("gadget_speaker", Vector3(110.0, G + 0.75, 76.0), 0.0, ""))
	for i in 3: out.append(_row("gadget_controlseat", Vector3(100.0 + i * 2.0, G, 71.0), 0.0, ""))
	return out

func _row(id: String, base: Vector3, yaw: float, tag: String) -> Dictionary:
	var d := {"id": id, "xf": MapUtil.prop_xf(id, base, yaw), "frozen": true}
	if tag != "": d["tag"] = tag
	return d

func populate(world: World, tags: Dictionary) -> void:
	var lm := world.logic
	for c: Dictionary in CABINETS:
		var chip: Gadget = lm.gadgets.get(tags.get(c.id + "_chip", 0))
		if chip == null: continue
		var e := lm.upload_code(chip, ArcadeGames.code_of(str(c.code)))
		if e != "": push_error("arcade %s: %s" % [c.id, e])
		var wires := [["Screen", "_screen", "Link"], ["Beep", "_speaker", "Play"], ["Sound", "_speaker", "Sound"]]
		for w: Array in wires: _wire(world, tags, c.id + "_chip", w[0], c.id + w[1], w[2])
		for k in ["X", "Y", "Fire", "Seated"]:
			if chip.in_type(k) != "": _wire(world, tags, c.id + "_seat", k, c.id + "_chip", k)
		if int(c.seats) == 2:
			for k in ["Y", "Fire", "Seated"]: _wire(world, tags, c.id + "_seat2", k, c.id + "_chip", k + "2")

func _wire(world: World, tags: Dictionary, src: String, out: String, dst: String, inn: String) -> void:
	if not tags.has(src) or not tags.has(dst): return
	var e := world.logic.add_wire(tags[src], out, tags[dst], inn)
	if e != "": push_error("arcade wire %s.%s -> %s.%s: %s" % [src, out, dst, inn, e])

func build_decor(parent: Node3D) -> void:
	if Net.is_dedicated(): return
	for c: Dictionary in CABINETS:
		var top := 5 if bool(c.big) else 4
		var w := 8.0 if bool(c.big) else 6.0
		LessonSign.make(parent, str(c.title), Vector3(_middle(c), G + top + 2.2, SZ + 0.5), PI, w, 2.1, G + top + 1.1)
	LessonSign.make(parent, "BUILD YOUR OWN\nA chip, a pixel screen and a control seat.\nWire the chip's Screen output to the screen's Link.\nOpen the chip, pick an Arcade example, change it.", Vector3(104.5, G + 3.4, 82.0), PI, 9.0, 3.0, G)
	LessonSign.make(parent, "ARCADE PLAZA\nSit on a red seat (%s), then play with\nthe movement keys and the mouse buttons.\n%s stands you up again." % [KeyNames.action("use"), KeyNames.action("use")], Vector3(52.0, G + 3.0, 39.0), 0.0, 7.0, 2.6, G)
