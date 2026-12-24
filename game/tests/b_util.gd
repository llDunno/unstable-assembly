extends RefCounted
## OWNER B. Helpers shared by the b_* tests (load with preload).
static var fails := 0
static var checks := 0

## Pictures at an exact size: SHOT_SIZE=1920x1080 in the environment makes the window borderless and that big (a window with a title bar is 19 px short of the screen).
static func shot_window(win: Window) -> void:
	var sz := OS.get_environment("SHOT_SIZE").split("x")
	if sz.size() != 2: return
	win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO; win.size = Vector2i(int(sz[0]), int(sz[1]))

static func ok(cond: bool, msg: String) -> void:
	checks += 1
	print("[b] ", "ok   " if cond else "FAIL ", msg)
	if not cond: fails += 1

## A static floor at y = 0 on the world layer, large enough for every test.
static func add_floor(world: World) -> StaticBody3D:
	var f := StaticBody3D.new()
	f.collision_layer = Layers.WORLD; f.collision_mask = 0
	f.set_meta("kind", "decor")
	var cs := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = Vector3(300, 2, 300); cs.shape = s
	cs.position = Vector3(0, -1, 0)
	f.add_child(cs)
	world.add_child(f)
	return f

static func finish(tree: SceneTree, label: String) -> void:
	print("[b] ", label, " RESULT ", "PASS" if fails == 0 else "FAIL", " (", checks, " checks, ", fails, " failed)")
	tree.quit(0 if fails == 0 else 1)

static func player(peer: int, pos := Vector3.ZERO) -> PlayerInfo:
	var p: PlayerInfo = Game.players.get(peer)
	if p:
		p.alive = true; p.position = pos
	return p

static func sleeping_count(world: World) -> int:
	var n := 0
	for p: Prop in world.props.props.values(): if p.sleeping or p.freeze: n += 1
	return n

## Share of the picture the own body covers: the screen rectangle around everything of the avatar that is drawn (an over-estimate of the pixels, a fair one for "fills the view").
static func avatar_cover(l: LocalController) -> float:
	if l == null or not l.avatar.visible: return 0.0
	var vs := l.get_viewport().get_visible_rect().size
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	var stack: Array = [l.avatar]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or not mi.is_visible_in_tree() or mi.mesh == null: continue
		var bb := mi.mesh.get_aabb()
		for i in 8:
			var q := mi.global_transform * bb.get_endpoint(i)
			if l.cam.is_position_behind(q): return 1.0   # a corner behind the lens: the body is around the camera
			var u := l.cam.unproject_position(q)
			lo = lo.min(u); hi = hi.max(u)
	if lo.x == INF: return 0.0
	var r := Rect2(lo, hi - lo).intersection(Rect2(Vector2.ZERO, vs))
	return r.get_area() / (vs.x * vs.y)
