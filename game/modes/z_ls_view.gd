class_name ZLsView
extends Node3D
## OWNER Z. What Last Stand draws in the 3D world: price tags at doors, wall weapons, machines, the crate and the switch,
## a board counter over damaged windows, and downed markers. Reads state.ls.
var mode: Node
var _tags := {}      ## item id -> Node3D
var _boards := {}    ## window id -> Label3D
var _down: Node3D
var _ls := {}

func _ready() -> void:
	_down = Node3D.new(); add_child(_down)
	Game.mode_state_changed.connect(_on_state)
	if not Game.mode_state.is_empty(): _on_state(Game.mode_state)

## `near`: a tag that hangs in a door or against a wall (price tags): drawn whole (never cut to one letter by the wall) while there is a clear
## line to it from the camera (_check_sight) and it is within 12 m; behind a wall it is not drawn at all.
func _label(text: String, color: Color, size := 0.0055, near := false) -> Label3D:
	var l := Label3D.new(); l.text = text; l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.pixel_size = size; l.font_size = 64
	l.modulate = color; l.outline_size = 14; l.no_depth_test = near; l.double_sided = true
	if near: l.render_priority = 5; l.visibility_range_end = 12.0; l.visibility_range_end_margin = 2.0; l.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return l

## The mark of a tag: an open ring for what can be used, an amber diamond for the switch (the goal until the power is on). The switch's one stays
## visible through walls and from far away (see _check_sight): the generator room is the first thing a new player has to find.
func _mark(goal: bool, icon: bool) -> Sprite3D:
	var m := Sprite3D.new(); m.name = "M"
	m.texture = Marks.texture(Marks.Kind.GOAL if goal else Marks.Kind.USABLE)
	m.billboard = BaseMaterial3D.BILLBOARD_ENABLED; m.pixel_size = 0.006
	m.position = Vector3(0, 1.0 if icon else 0.62, 0); m.no_depth_test = goal; m.render_priority = 6
	if goal:
		m.fixed_size = true; m.pixel_size = 0.0016; m.position = Vector3(0, 0.5, 0)
		var l := Label3D.new(); l.text = "Power switch"; l.modulate = Marks.color(Marks.Kind.GOAL); l.outline_size = 10; l.outline_modulate = Color(0, 0, 0, 0.9)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.fixed_size = true; l.pixel_size = 0.0009; l.font_size = 64; l.no_depth_test = true; l.render_priority = 6
		l.offset = Vector2(0, -90); m.add_child(l)   # the diamond says where, the word says what (below it, in label pixels: a fixed-size pair keeps its look at any distance)
	return m

func _on_state(s: Dictionary) -> void:
	_ls = s.get("ls", {})
	if _ls.is_empty(): return
	var live := {}
	for it: Array in _ls.items:
		live[it[0]] = true
		var tag: Node3D = _tags.get(it[0])
		var done: bool = int(it[5]) == 2 and it[1] != "switch"
		if tag == null:
			tag = Node3D.new(); tag.position = (it[2] as Vector3) + Vector3(0, 0.3, 0); add_child(tag); _tags[it[0]] = tag
			var l := _label("", Color.WHITE, 0.0055, true); l.name = "L"; tag.add_child(l)
			if str(it[6]) != "":
				var sp := Sprite3D.new(); sp.texture = Registry.item_icon("weapon:" + str(it[6])); sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED; sp.pixel_size = 0.0045
				sp.position = Vector3(0, 0.45, 0); sp.no_depth_test = false; tag.add_child(sp)
			tag.add_child(_mark(false, str(it[6]) != ""))
			if it[1] == "switch": var g := _mark(true, false); g.name = "G"; tag.add_child(g)   # the goal diamond, as well as the ring: it goes when the power is on
		var lab := tag.get_node("L") as Label3D
		var power_ok := int(it[5]) == 0
		lab.text = "%s\n%d" % [it[4], int(it[3])] if int(it[3]) > 0 else str(it[4])
		lab.modulate = Color(1.0, 0.8, 0.35) if power_ok else (Color(0.6, 0.6, 0.65) if int(it[5]) == 1 else Color(0.5, 0.9, 0.5))
		tag.set_meta("done", done)
		if done: tag.visible = false
		if it[1] == "switch":   # the goal until the power is on; then a tag like the others (Keep The Lights On: the power can fail again)
			var goal := int(it[5]) != 2
			tag.set_meta("goal", goal); (tag.get_node("G") as Sprite3D).visible = goal
	for id in _tags.keys():
		if not live.has(id): _tags[id].queue_free(); _tags.erase(id)
	for w: Array in _ls.windows:
		var l: Label3D = _boards.get(w[0])
		if l == null:
			l = _label("", Color(1.0, 0.55, 0.3), 0.005); l.position = (w[1] as Vector3) + Vector3(0, 1.4, 0); add_child(l); _boards[w[0]] = l
			var tri := Sprite3D.new(); tri.texture = Marks.texture(Marks.Kind.DANGER); tri.billboard = BaseMaterial3D.BILLBOARD_ENABLED   # where they come in: a triangle (danger), as well as the pink frame
			tri.pixel_size = 0.006; tri.position = Vector3(0, 0.55, 0); tri.render_priority = 5; l.add_child(tri)
		l.text = "Boards %d/6" % int(w[2])
		l.visible = bool(w[3]) and int(w[2]) < 6
	_sync_downed()

var _sight_t := 0.0

func _process(dt: float) -> void:
	_sight_t -= dt
	if _sight_t <= 0.0: _sight_t = 0.2; _check_sight()
	_scale_tags()
	_declutter(dt)

## A price tag is a metre-high word: from three metres it would fill the middle of the screen. Inside 7 m it keeps the size it has at 7 m.
func _scale_tags() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null: return
	for id: String in _tags:
		var tag: Node3D = _tags[id]
		if not tag.visible or bool(tag.get_meta("goal", false)): continue
		var l := tag.get_node("L") as Label3D
		if l.visible: l.pixel_size = 0.0055 * clampf(cam.global_position.distance_to(tag.global_position) / 7.0, 0.3, 1.0)

## Five times a second: a price tag shows when nothing solid is between the camera and it (the last 0.8 m are left out: the tag hangs inside its door).
func _check_sight() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or mode == null or mode.world == null: return
	var space := get_world_3d().direct_space_state
	for id: String in _tags:
		var tag: Node3D = _tags[id]
		if bool(tag.get_meta("done", false)): continue
		var to := tag.global_position
		var d := to - cam.global_position
		var dist := d.length()
		var goal := bool(tag.get_meta("goal", false))
		(tag.get_node("L") as Label3D).visible = dist > 2.0 and not goal   # at arm's length the line at the foot of the screen says it; the goal's word is under its diamond
		if goal: tag.visible = true; continue                              # the goal: a fixed-size diamond and word, seen through walls from anywhere
		if dist < 1.0 or dist > 13.0: tag.visible = dist < 1.0; continue
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, to - d / dist * 0.8, Layers.WORLD)
		tag.visible = space.intersect_ray(q).is_empty()

func _sync_downed() -> void:
	var list: Array = _ls.downed
	while _down.get_child_count() > list.size(): var c := _down.get_child(0); _down.remove_child(c); c.queue_free()
	while _down.get_child_count() < list.size():
		var n := Node3D.new(); _down.add_child(n)
		var ring := TorusMesh.new(); ring.inner_radius = 0.7; ring.outer_radius = 0.9
		var mi := MeshInstance3D.new(); mi.mesh = ring; var m := StandardMaterial3D.new(); m.albedo_color = Color(1, 0.8, 0.2); m.emission_enabled = true; m.emission = Color(1, 0.8, 0.2); mi.material_override = m
		mi.position = Vector3(0, 0.1, 0); n.add_child(mi)
		var lab := _label("", Color(1.0, 0.85, 0.3)); lab.name = "L"; lab.position = Vector3(0, 1.4, 0); lab.no_depth_test = true; n.add_child(lab)
		var chev := Sprite3D.new(); chev.texture = Marks.texture(Marks.Kind.TEAMMATE); chev.billboard = BaseMaterial3D.BILLBOARD_ENABLED   # on your side: help
		chev.pixel_size = 0.006; chev.position = Vector3(0, 2.0, 0); chev.no_depth_test = true; chev.render_priority = 6; n.add_child(chev)
	for i in list.size():
		var n := _down.get_child(i) as Node3D
		n.position = list[i][1]
		var p: PlayerInfo = Game.players.get(list[i][0])
		(n.get_node("L") as Label3D).text = "%s  hold %s" % [p.name if p != null else "Teammate", KeyNames.action("use")]

const SAFE_TOP := 130.0      ## px: under the objective banner and its rule card (the real panels are read as well, see GameScreen.hud_rects)
const SAFE_BOTTOM := 200.0   ## px: over the hotbar, its hints and the use prompt
const GOAL_BOX := Vector2(150.0, 114.0)   ## px round the diamond of the power switch and its word (the word hangs below the diamond)
const MAX_LIFT := 3.0        ## m: a tag never floats more than this over (or under) its door
var _sides := {}             ## tag id -> the side (up 1, down -1) its lift took last, kept until the other is clearly nearer (ZLsLayout)

## The box of one whole tag in metres: width and the extent above and below its anchor (the word is centred on it; the gun picture and the ring stand above).
func _tag_extent(tag: Node3D) -> Dictionary:
	var l := tag.get_node("L") as Label3D
	var fnt: Font = l.font if l.font != null else ThemeDB.fallback_font
	var word := (fnt.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, l.font_size) + Vector2.ONE * l.outline_size) * l.pixel_size   # Label3D.get_aabb is a cube here
	var half_w := maxf(word.x, 0.3) * 0.5; var top := maxf(word.y, 0.2) * 0.5; var bottom := top
	for c: Node in tag.get_children():
		var sp := c as Sprite3D
		if sp == null or sp.name == "G" or sp.texture == null: continue
		var base := float(sp.get_meta("by", sp.position.y))
		var s := sp.texture.get_size() * sp.pixel_size * 0.5
		half_w = maxf(half_w, s.x); top = maxf(top, base + s.y)
	return {"half_w": half_w, "top": top, "bottom": bottom}

## Price tags keep clear of the HUD and of one another: a tag (word, gun picture and ring as one box) is lifted in the world, straight up, by exactly what it takes to stand clear of every HUD panel
## (read from the real controls), the banner and hotbar bands, the power switch diamond and every nearer tag. The lift is continuous while the camera turns and follows its target in about 0.15 s
## (at once with reduced motion); the side a tag chose is kept until the other one is clearly nearer. A tag that is not placed (word not drawn, behind the camera, out of reach) goes back to its door.
func _declutter(dt: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or _tags.is_empty(): return
	var vp := get_viewport().get_visible_rect().size
	var focal := vp.y * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)
	var blocks: Array[Rect2] = [Rect2(0, -2000, vp.x, 2000 + SAFE_TOP), Rect2(0, vp.y - SAFE_BOTTOM, vp.x, 2000)]
	if GameScreen.current != null: blocks.append_array(GameScreen.current.hud_rects())
	var order: Array = []
	var target := {}   # id -> lift in metres
	for id: String in _tags:
		var tag: Node3D = _tags[id]
		target[id] = 0.0
		if not tag.visible: continue
		if bool(tag.get_meta("goal", false)):
			var gp := tag.global_position + Vector3(0, 0.5, 0)
			if not cam.is_position_behind(gp):
				var a := cam.unproject_position(gp)
				blocks.append(Rect2(a - Vector2(GOAL_BOX.x * 0.5, 24.0), GOAL_BOX))
			continue
		var l := tag.get_node("L") as Label3D
		if not l.visible or cam.is_position_behind(tag.global_position): continue
		var home := tag.global_position   # its door: the children move, the tag node stays
		var a0 := cam.unproject_position(home)
		var ppm := focal / maxf(cam.global_position.distance_to(home), 0.5)
		var ppm_up := a0.y - cam.unproject_position(home + Vector3.UP).y   # px per metre straight up on this screen (small when looking down or up steeply)
		if absf(ppm_up) < 8.0 or cam.is_position_behind(home + Vector3.UP): continue
		var ex := _tag_extent(tag)
		var box := Rect2(Vector2(a0.x - float(ex.half_w) * ppm, a0.y - float(ex.top) * ppm), Vector2(float(ex.half_w) * 2.0 * ppm, (float(ex.top) + float(ex.bottom)) * ppm))
		order.append({"id": id, "box": box, "reach": MAX_LIFT * absf(ppm_up), "d": cam.global_position.distance_to(home), "ppm_up": ppm_up})
	order.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.d) < float(y.d))
	var lifts := ZLsLayout.solve(order, blocks, _sides)
	for e: Dictionary in order: target[e.id] = float(lifts[e.id]) / float(e.ppm_up)
	var k := 1.0 if Comfort.reduced_motion() else 1.0 - exp(-dt / ZLsLayout.EASE_TIME)
	for id: String in _tags:
		var tag: Node3D = _tags[id]
		var cur := float(tag.get_meta("lift", 0.0))
		var nxt := lerpf(cur, float(target[id]), k)
		if absf(nxt - float(target[id])) < 0.002: nxt = float(target[id])
		if is_equal_approx(nxt, cur): continue
		for c: Node in tag.get_children():   # the whole tag moves, its word and its ring and picture above it (the goal diamond stays where the switch is)
			var n3 := c as Node3D
			if n3 == null or n3.name == "G": continue
			if not n3.has_meta("by"): n3.set_meta("by", n3.position.y)
			n3.position.y = float(n3.get_meta("by")) + nxt
		tag.set_meta("lift", nxt)
