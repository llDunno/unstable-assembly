extends Node
## Wave 5, item 5: the AI notes and the "Chip running" labels of the zoo never overlap, stay on the screen (clear of the banner and the hotbar) and
## shorten with distance (ui/world_labels.gd).
## ./gd run -- --host --map=machine_zoo --mode=sandbox --port=34274 --no-ui --no-save --test=res://tests/w5_labels.gd
const T := preload("res://tests/b_util.gd")
var w: World

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "w5_labels"))
	await get_tree().process_frame
	w = Game.world
	_rules()
	_rules_boards()
	await _zoo()
	T.finish(get_tree(), "w5_labels")

func _rules() -> void:
	var screen := Vector2(1920, 1080)
	var safe := Rect2(Vector2(WorldLabels.SAFE_SIDE, WorldLabels.SAFE_TOP), screen - Vector2(WorldLabels.SAFE_SIDE * 2.0, WorldLabels.SAFE_TOP + WorldLabels.SAFE_BOTTOM))
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	var overlaps := 0; var outside := 0; var placed := 0; var total := 0
	for round in 60:
		var items: Array = []
		var cluster := Vector2(rng.randf_range(0, screen.x), rng.randf_range(0, screen.y))   # neighbours: most anchors within a few dozen pixels
		for i in rng.randi_range(2, 9):
			items.append({"anchor": cluster + Vector2(rng.randf_range(-40, 40), rng.randf_range(-30, 30)), "size": Vector2(rng.randf_range(110, 380), rng.randf_range(30, 90)), "dist": rng.randf_range(2, 30)})
		var rects := WorldLabels.layout(items, screen)
		for i in rects.size():
			total += 1
			if rects[i].size == Vector2.ZERO: continue
			placed += 1
			if not safe.encloses(rects[i]): outside += 1
			for j in range(i + 1, rects.size()): if rects[j].size != Vector2.ZERO and rects[i].intersects(rects[j]): overlaps += 1
	T.ok(overlaps == 0, "no two labels overlap (%d clashes in %d labels)" % [overlaps, total])
	T.ok(outside == 0, "every label is inside the safe part of the screen, clear of the banner and the hotbar (%d outside)" % outside)
	T.ok(placed > total * 0.85, "and nearly all find a place (%d of %d)" % [placed, total])
	var near := WorldLabels.text_at("AI: the chip counts presses and draws the number on the screen", WorldLabels.NOTE, 4.0)
	var mid := WorldLabels.text_at("AI: the chip counts presses and draws the number on the screen", WorldLabels.NOTE, 14.0)
	var far := WorldLabels.text_at("AI: the chip counts presses and draws the number on the screen", WorldLabels.NOTE, 25.0)
	T.ok(near.length() > mid.length() and mid.length() > far.length() and far.length() <= 14, "a note shortens with distance (%d, %d, %d characters)" % [near.length(), mid.length(), far.length()])
	T.ok(WorldLabels.text_at("Chip Ada\nrunning", WorldLabels.CHIP, 3.0) == "Chip Ada\nrunning" and WorldLabels.text_at("Chip Ada\nrunning", WorldLabels.CHIP, 14.0) == "Chip running" and WorldLabels.text_at("Chip Ada\nrunning", WorldLabels.CHIP, 22.0) == "running", "and the chip label goes from its two lines to one word")

func _rules_boards() -> void:
	var screen := Vector2(1920, 1080)
	var board: Array[Rect2] = [Rect2(300, 300, 900, 300)]
	var items := [{"anchor": Vector2(700, 450), "size": Vector2(200, 40), "dist": 4.0}, {"anchor": Vector2(720, 460), "size": Vector2(260, 60), "dist": 6.0}]
	var rects := WorldLabels.layout(items, screen, board)
	T.ok(rects[0].size != Vector2.ZERO and not rects[0].intersects(board[0]) and not rects[1].intersects(board[0]) and not rects[0].intersects(rects[1]), "labels over a sign board are put clear of it and of each other")
	var wide: Array[Rect2] = [Rect2(0, 0, 1920, 1080)]   # a board that fills the screen: a label still shows (over it) rather than vanishing
	var rects2 := WorldLabels.layout(items, screen, wide)
	T.ok(rects2[0].size != Vector2.ZERO, "and when a board fills the screen a label still finds a place")

func _zoo() -> void:
	var zoo: ZooWorld = w.get_meta("zoo", null)
	T.ok(zoo != null, "the zoo is there")
	var lc: LocalController = w.players.local
	var me: PlayerInfo = Game.players[1]
	var notes := AiNotes.new(); w.add_child(notes)
	var texts := ["the switch sends 1 to the chip", "the chip counts presses and draws the number", "this lamp shows the count is odd", "this wire carries the pulse"]
	var mid := Vector3.ZERO
	var pids: Array = zoo.plots["counter"].pids
	for pid: int in pids: mid += w.props.get_prop(pid).global_position
	mid /= pids.size()
	for i in mini(pids.size(), 4): notes.pin(pids[i], texts[i])
	var cam := w.players.camera()
	cam.current = true
	var vp := get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2(WorldLabels.SAFE_SIDE, WorldLabels.SAFE_TOP), vp - Vector2(WorldLabels.SAFE_SIDE * 2.0, WorldLabels.SAFE_TOP + WorldLabels.SAFE_BOTTOM))
	var lens := []
	for dist: float in [4.5, 13.0, 24.0]:   # walking away along the aisle in front of the plot (a line straight back would run into the row wall and the plinths of the row before)
		var spot := Vector3(mid.x - dist, zoo.floor_y + 0.05, float(ZooWorld.ROW_F[1]) + 2.5)
		w.players.teleport(me, Transform3D(Basis(), spot))
		var d := mid - (spot + Vector3(0, 1.6, 0))
		lc.bot = {"yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length())}
		await wait(1.0)
		var wl := w.get_node("WorldLabels") as WorldLabels
		var rects := wl.rects()
		var clash := 0; var out := 0
		for i in rects.size():
			if not safe.encloses(rects[i]): out += 1
			for j in range(i + 1, rects.size()): if rects[i].intersects(rects[j]): clash += 1
		var chars := 0
		for e: Dictionary in wl._placed: chars += (e.text as String).length()
		lens.append(chars)
		var n_notes := wl._placed.filter(func(e: Dictionary) -> bool: return e.kind == WorldLabels.NOTE).size()
		if dist < 6.0: T.ok(n_notes == 4, "close up all four notes are on the screen (%d)" % n_notes)
		var boards := wl._boards(cam, vp)
		var on_board := 0
		for r: Rect2 in rects: for b: Rect2 in boards: if r.intersects(b): on_board += 1
		T.ok(not boards.is_empty() and on_board == 0, "at %.0f m none of the %d labels stands on the text of one of the %d signs in view (%d do)" % [dist, rects.size(), boards.size(), on_board])
		T.ok(rects.size() >= 4 and clash == 0 and out == 0, "at %.0f m: %d labels on the screen (notes and the chip), %d overlap, %d outside the safe area, %d characters" % [dist, rects.size(), clash, out, chars])
	T.ok(lens[0] > lens[1] and lens[1] > lens[2], "and the text gets shorter as you walk away (%s)" % str(lens))
	T.ok(not w.props.get_prop(pids[0]).find_children("AiNote", "Label3D", true, false).is_empty() and not (w.props.get_prop(pids[0]).find_children("AiNote", "Label3D", true, false)[0] as Label3D).visible, "the 3D copies of the labels are switched off")
	notes.clear()
	await wait(0.3)
	T.ok((w.get_node("WorldLabels") as WorldLabels)._placed.filter(func(e: Dictionary) -> bool: return e.kind == WorldLabels.NOTE).is_empty(), "when the notes are cleared their labels are gone from the screen")
