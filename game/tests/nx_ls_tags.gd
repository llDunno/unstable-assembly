extends Node
## Last Stand price tags (review round 2): no jumps while the camera turns, nothing stays lifted when the word is hidden, tags keep clear of one another and of the HUD blocks.
##   APPDATA=<scratch folder> ./gd run --rule-scale=0.2 -- --host --map=bunker --mode=laststand --port=35081 --no-ui --no-save --test=res://tests/nx_ls_tags.gd
## 1  the layout function: a box swept through a HUD panel is lifted continuously (no step bigger than the sweep), changes side only when the other side is clearly nearer, and ends clear
## 2  a slow camera turn on the spot (pitch in 0.25 degree steps) never moves a tag more than a few pixels beyond the camera's own movement
## 3  walking up to a lifted tag: when its word goes (nearer than 2 m) the lift goes back to zero
const T := preload("res://tests/b_util.gd")
var cam: Camera3D

func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "nx_ls_tags"))
	_layout()
	_world.call_deferred()

func _layout() -> void:
	# a tag box 60 x 40 px drifting down through a panel that starts at y 300
	var panel: Array[Rect2] = [Rect2(0, 300, 400, 200)]
	var prev := 0.0; var worst := 0.0; var sides := {}
	for y in range(100, 340, 1):
		var box := Rect2(100, y, 60, 40)
		var out := ZLsLayout.solve([{"id": "a", "box": box, "reach": 400.0}], panel, sides)
		var lift: float = out.a
		worst = maxf(worst, absf(lift - prev) - 1.0)   # per px of sweep, the lift may change by 1 px
		prev = lift
		var moved := Rect2(box.position - Vector2(0, lift), box.size)
		if y == 339: T.ok(not moved.grow(ZLsLayout.PAD - 0.01).intersects(panel[0]), "the swept tag ends clear of the panel (lift %.0f px)" % lift)
	T.ok(worst < 1.0, "sweeping a tag through a panel changes its lift by at most 2 px per px (worst excess %.2f)" % worst)
	# a block above and one below: the tag keeps the side it took until the other is clearly nearer
	var both: Array[Rect2] = [Rect2(0, 100, 400, 90), Rect2(0, 215, 400, 90)]   # a 25 px gap for a 40 px tag: it must leave
	sides = {}
	var up := ZLsLayout.pick(Rect2(100, 180, 60, 40), both, 400.0, 0)
	T.ok(absf(up) > 0.0, "a tag in a gap too small for it leaves it (%.0f px)" % up)
	var one: Array[Rect2] = [Rect2(0, 200, 400, 20)]
	var l1 := ZLsLayout.pick(Rect2(100, 195, 60, 40), one, 400.0, 1)    # nearer to go down, but it chose up last: it stays up
	var l2 := ZLsLayout.pick(Rect2(100, 195, 60, 40), one, 400.0, -1)
	T.ok(l1 > 0.0 and l2 < 0.0, "the side of the last choice is kept when both ways are about as near (%.0f / %.0f)" % [l1, l2])
	var l3 := ZLsLayout.pick(Rect2(100, 195, 60, 40), [Rect2(0, 200, 400, 300)] as Array[Rect2], 400.0, 1)   # going up is 45 px, going down 300 px: clearly up
	T.ok(l3 > 0.0 and l3 < 80.0, "a panel below pushes the tag up by just what it needs (%.0f px)" % l3)
	# two tags one over the other: the nearer keeps its place, the other is moved off it
	var pair := ZLsLayout.solve([{"id": "n", "box": Rect2(100, 200, 80, 40), "reach": 300.0}, {"id": "f", "box": Rect2(110, 205, 80, 40), "reach": 300.0}], [] as Array[Rect2], {})
	T.ok(float(pair.n) == 0.0 and absf(float(pair.f)) >= 35.0, "of two overlapping tags the nearer stays and the other moves (%.0f, %.0f)" % [pair.n, pair.f])

func _by(t: Node3D) -> float:
	var l := t.get_node("L") as Node3D
	return l.position.y - float(l.get_meta("by", l.position.y))

func _world() -> void:
	while Game.world == null or Game.world.players.local == null or Game.world.find_children("*", "ZLsView", true, false).is_empty(): await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	var win := get_window(); win.borderless = true; win.mode = Window.MODE_WINDOWED; win.size = Vector2i(1600, 900)
	var v: Node = Game.world.find_children("*", "ZLsView", true, false)[0]
	cam = Camera3D.new(); cam.fov = 75; Game.world.add_child(cam); cam.current = true
	var g: Node3D = v._tags["wall:w_repeater_56"]
	cam.global_position = g.global_position + Vector3(4.0, 0.2, 0)
	cam.look_at(g.global_position)
	await get_tree().create_timer(0.6).timeout
	# 2: the tag from 4 m, the camera pitching up in 0.25 degree steps: the tag's lift in px from step to step, and the camera's own step
	var prev_lift := 0.0; var prev_home := 0.0; var worst := 0.0; var worst_at := 0.0; var lifted := false
	for i in 160:
		cam.look_at(g.global_position); cam.rotation.x += deg_to_rad(i * 0.25 - 10.0)
		await get_tree().process_frame; await get_tree().process_frame; await get_tree().process_frame
		var home := cam.unproject_position(g.global_position).y
		var shown := cam.unproject_position(g.global_position + Vector3(0, _by(g), 0)).y
		var lift_px := shown - home
		if i > 0:
			var excess := absf(lift_px - prev_lift)   # the lift alone: how far the tag moved on the screen beyond the camera's own movement
			if excess > worst: worst = excess; worst_at = i * 0.25 - 10.0
		if absf(_by(g)) > 0.2: lifted = true
		prev_lift = lift_px; prev_home = home
	T.ok(lifted, "the Repeater tag was lifted at some pitch of the sweep (the test is meaningful)")
	T.ok(worst <= 8.0, "pitching 0.25 degrees at a time never moves the tag more than 8 px beyond the camera (worst %.1f px at %.2f degrees)" % [worst, worst_at])
	# 3: walk up to the tag looking up over it: the lift goes when the word does
	for look in [22.0, 26.0]:
		for k in 70:
			cam.global_position = g.global_position + Vector3(3.2 - k * 0.03, 0.2, 0); cam.look_at(g.global_position); cam.rotation.x += deg_to_rad(look)
			await get_tree().create_timer(0.02).timeout
		var kept := _by(g)
		await get_tree().create_timer(1.0).timeout
		var word := (g.get_node("L") as Label3D).visible
		T.ok(not word and absf(_by(g)) < 0.02, "looking %.0f degrees up, nearer than 2 m: the word is hidden and the lift is back at 0 (was %.2f, now %.2f)" % [look, kept, _by(g)])
	T.finish(get_tree(), "nx_ls_tags")
