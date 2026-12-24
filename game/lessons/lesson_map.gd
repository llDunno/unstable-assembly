class_name LessonMap
extends MapDef
## Base of the three lesson worlds (docs/LOOP_AND_CLIPS.md A6 asks for short guided lessons): a walled workshop yard in
## daylight with a lobby in the south and three open bays in a row along the north wall, one per task. A subclass builds the
## machines of its bays (blocks in _build, props in _props, wires and chip code in _wire) and says how a task is done
## (check). The LessonGuide node (lessons/lesson_guide.gd) watches the world, ticks the tasks off and runs the lobby board.
const G := 16
const CX := [27.5, 63.5, 100.0]                    ## the middle of each bay
const WALL_Z := 26                                  ## the north wall is z 26..27, the bays run from z 28 to the lobby at z 63
const BAY_COLORS := ["blue", "green", "orange"]
const BOARD_AT := Vector3(100.0, G, 76.0)           ## the lobby board: restart, back to the Yard, next lesson

func lesson_id() -> String: return ""
func lesson() -> Dictionary: return Lessons.get_lesson(lesson_id())
func title() -> String: return "Lesson: %s" % lesson().get("title", "")
func description() -> String: return str(lesson().get("blurb", ""))
func modes() -> Array: return ["sandbox"]
func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 32, 0), "style": "grass", "scatter": "trees", "sea": -1000.0, "far_y": 15.0, "hills": 18.0,
		"far_a": Color(0.31, 0.42, 0.2), "far_b": Color(0.22, 0.31, 0.17)})
func surface_y(_x: float, _z: float) -> float: return float(G)
func _ground(_x: int, _z: int) -> int: return G
func board_spot() -> Vector3: return Vector3(112.0, G, 80.0)

func spawns(_team: int) -> Array:
	var out := []
	for z in [74, 78]: for x in [57, 60.5, 64, 67.5, 71]: out.append(MapUtil.face(Vector3(x, G, z), Vector3(x, G, 40)))
	return out

func points(tag: String) -> Array:
	var out := []
	match tag:
		"pickups": for x in [16, 30, 44, 84, 98, 112]: for z in [68, 80]: out.append(Vector3(x, G + 0.5, z))
		"drone_spawns": for x in [30, 64, 98]: out.append(Vector3(x, G + 10.0, 70))
		"vehicles": for x in [20, 108]: out.append(Vector3(x, G + 1.0, 78))
	return out

## What each player carries in the hotbar here.
func kit() -> Array: return ["tool:physgun", "tool:wire", "tool:remover"]
## Called every physics tick on the server: set g.done[i] when task i has been done.
func check(_g: LessonGuide) -> void: pass
## Server: wire gadgets, upload chip code. `tags` maps the "tag" of an initial prop to its prop id.
func _wire(_world: World, _tags: Dictionary) -> void: pass
func _build(_v: VoxelWorld) -> void: pass
func _props() -> Array: return []
func _signs() -> Array: return []                    ## [text, position, yaw, width, height]

func populate(world: World, tags: Dictionary) -> void:
	_wire(world, tags)
	var g := LessonGuide.new(); g.name = "LessonGuide"
	g.map = self; g.tags = tags
	world.add_child(g)

# --- blocks -------------------------------------------------------------------------------------------
func generate(v: VoxelWorld, seed_value: int) -> void:
	MapKit.f(v, Vector3i(0, 0, 0), Vector3i(127, 0, 127), "bedrock")
	MapKit.f(v, Vector3i(0, 1, 0), Vector3i(127, 11, 127), "stone")
	MapKit.f(v, Vector3i(0, 12, 0), Vector3i(127, 14, 127), "dirt")
	MapKit.f(v, Vector3i(0, 15, 0), Vector3i(127, 15, 127), "grass")
	for z in range(26, 86):
		for x in range(8, 120): v.gen_set(Vector3i(x, 15, z), MapKit.b("stone") if ((x - 8) % 8 == 7 or (z - 26) % 8 == 7) else MapKit.b("concrete"))
	MapKit.f(v, Vector3i(8, 16, 26), Vector3i(119, 21, 27), "white")               # the north wall, 6 high
	MapKit.f(v, Vector3i(8, 22, 26), Vector3i(119, 22, 27), "yellow")
	MapKit.f(v, Vector3i(8, 16, 26), Vector3i(9, 18, 85), "white"); MapKit.f(v, Vector3i(118, 16, 26), Vector3i(119, 18, 85), "white")
	MapKit.f(v, Vector3i(8, 19, 26), Vector3i(9, 19, 85), "yellow"); MapKit.f(v, Vector3i(118, 19, 26), Vector3i(119, 19, 85), "yellow")
	for x in range(8, 120):                                                           # the south wall, with a gate in the middle
		if x >= 58 and x <= 69: continue
		MapKit.f(v, Vector3i(x, 16, 84), Vector3i(x, 18, 85), "white"); MapKit.put(v, x, 19, 84, "yellow"); MapKit.put(v, x, 19, 85, "yellow")
	for x: int in [45, 46, 81, 82]:                                                   # dividers between the bays
		MapKit.f(v, Vector3i(x, 16, 28), Vector3i(x, 19, 62), "white")
		MapKit.f(v, Vector3i(x, 20, 28), Vector3i(x, 20, 62), "yellow")
	for i in 3:                                                                       # a coloured mat across the front of every bay
		var x0 := int(CX[i]) - 16; var x1 := int(CX[i]) + 16
		MapKit.f(v, Vector3i(x0, 15, 60), Vector3i(x1, 15, 62), BAY_COLORS[i])
		MapKit.f(v, Vector3i(x0, 20, 26), Vector3i(x1, 21, 26), BAY_COLORS[i])
		var fx0 := int(CX[i]) - 13; var fx1 := int(CX[i]) + 13
		MapKit.f(v, Vector3i(fx0, 15, 33), Vector3i(fx1, 15, 33), BAY_COLORS[i]); MapKit.f(v, Vector3i(fx0, 15, 56), Vector3i(fx1, 15, 56), BAY_COLORS[i])
		MapKit.f(v, Vector3i(fx0, 15, 33), Vector3i(fx0, 15, 56), BAY_COLORS[i]); MapKit.f(v, Vector3i(fx1, 15, 33), Vector3i(fx1, 15, 56), BAY_COLORS[i])
		var px := int(CX[i])                                                           # a coloured path from the gate to the bay
		MapKit.f(v, Vector3i(mini(px, 64) - 1, 15, 68), Vector3i(maxi(px, 64) + 1, 15, 69), BAY_COLORS[i])
		MapKit.f(v, Vector3i(px - 1, 15, 63), Vector3i(px + 1, 15, 69), BAY_COLORS[i])
	for p: Vector2i in [Vector2i(58, 83), Vector2i(69, 83)]: MapKit.lamp_post(v, p.x, 16, p.y, 5)
	var rng := MapUtil.rng(seed_value % 997 + 11)
	for p: Vector2i in [Vector2i(13, 72), Vector2i(111, 72), Vector2i(38, 79), Vector2i(88, 79)]:     # planters in the lobby
		MapKit.f(v, Vector3i(p.x, 16, p.y), Vector3i(p.x + 2, 16, p.y + 2), "brick"); MapKit.put(v, p.x + 1, 16, p.y + 1, "dirt")
		MapUtil.tree(v, rng, p.x + 1, 17, p.y + 1, 4)
	for p: Vector2i in [Vector2i(3, 40), Vector2i(4, 70), Vector2i(124, 40), Vector2i(123, 70), Vector2i(30, 98), Vector2i(98, 100), Vector2i(12, 104), Vector2i(116, 106), Vector2i(40, 8), Vector2i(90, 10), Vector2i(64, 6), Vector2i(8, 12), Vector2i(120, 14), Vector2i(48, 96), Vector2i(80, 94)]:
		MapUtil.tree(v, rng, p.x, G, p.y)
	_build(v)

func initial_props() -> Array:
	var out := []
	for p: Array in _props():
		var d := {"id": p[0], "xf": MapUtil.prop_xf(p[0], p[1], p[2]), "frozen": p[3]}
		if p.size() > 4 and p[4] != "": d["tag"] = p[4]
		out.append(d)
	return out

## Wire helper for _wire: source tag and output name, destination tag and input name.
static func wire(world: World, tags: Dictionary, src: String, out: String, dst: String, inn: String) -> void:
	if not tags.has(src) or not tags.has(dst): return
	var e := world.logic.add_wire(tags[src], out, tags[dst], inn)
	if e != "": push_error("lesson wire %s.%s -> %s.%s: %s" % [src, out, dst, inn, e])

# --- decor and signs (both sides; the boards only on clients) -------------------------------------------
func build_decor(parent: Node3D) -> void:
	if Net.is_dedicated(): return
	var l := lesson()
	var i := Lessons.index_of(lesson_id())
	for s: Array in _signs(): LessonSign.make(parent, s[0], s[1], s[2], s[3], s[4], G)
	# Four short lines on a board that hangs above head height at the top of the lobby, 12 m from the spawns: it used to stand 4 m in front of them
	# and fill the whole first picture. Letters 0.4 m high: readable from the spawn, and one walks under it to the bays.
	LessonSign.make(parent, "LESSON %d OF %d\n%s\nThree tasks, about %d minutes.\nWalk north to the first bay." % [i + 1, Lessons.ALL.size(), str(l.get("title", "")).to_upper(), int(l.get("minutes", 4))],
		Vector3(64.0, G + 7.2, 65.0), 0.0, 7.4, 2.4, G, false)   # no posts (from the spawns they stood across the task signs in the bays), and high: from the westmost spawn the lesson panel in the left rail covered it at 4.8
	var tasks: Array = l.get("tasks", [])
	for b in mini(3, tasks.size()):
		LessonSign.make(parent, "TASK %d\n%s" % [b + 1, wrap_text(str(tasks[b]), 30)], Vector3(CX[b], G + 6.4, 28.7), 0.0, 11.0, 3.4, G)   # high enough to clear the machine signs in the bays (COUNTER and the like: from 11 m in front of one its lower edge must be seen above it)
	LessonBoard.labels(parent, BOARD_AT, ["RESTART", "YARD", "NEXT"], "LESSON BOARD")

static func wrap_text(text: String, width: int) -> String:
	var out := []
	var line := ""
	for word in text.split(" "):
		if line != "" and line.length() + word.length() + 1 > width: out.append(line); line = word
		else: line = word if line == "" else line + " " + word
	if line != "": out.append(line)
	return "\n".join(out)
