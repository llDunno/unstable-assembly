extends Node
## V2 pictures from a listen host with the full interface:
##   ./gd shot 90 -- --host --no-save --port=33650 --map=flatgrass --mode=sandbox --scene=blocks --test=res://tests/v2_shots.gd
## scenes: blocks (signal blocks, lit and dark), plan (a ghost plan half built), impact (a crate through a plank wall, concrete holds). Pictures go to deliver/v2_*.png.
const G := 16
var ui: CanvasLayer
var w: World
var dir := ""

func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("[v2shot] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _snap(name_: String, frames := 20) -> void:
	await _frames(frames)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/v2_%s.png" % [dir, name_])
	print("[v2shot] saved ", name_)

func _look(pos: Vector3, at: Vector3) -> void:
	var l: LocalController = w.players.local
	w.players.teleport(Game.me(), Transform3D(Basis(), pos))
	var d := at - (pos + Vector3(0, 1.6, 0))
	l.bot = {"yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "move": Vector2.ZERO}

func b(key: String) -> int: return Registry.block_id(key)
func put(c: Vector3i, kind: int, f := 0, on := false) -> void: w.voxels.set_block(c, LbDefs.id_for(kind, f, on), 0)

func _run() -> void:
	dir = ProjectSettings.globalize_path("res://../deliver"); DirAccess.make_dir_recursive_absolute(dir)
	for c in get_parent().get_children(): if c is CanvasLayer and "state" in c: ui = c
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null or ui.state != "game": await get_tree().process_frame
	w = Game.world
	await get_tree().create_timer(2.0).timeout
	match str(Config.args.get("scene", "blocks")):
		"blocks": await _blocks()
		"plan": await _plan()
		"impact": await _impact()
		"ui": await _ui()
	print("[v2shot] PASS")
	get_tree().quit(0)

func _blocks() -> void:
	var o := Vector3i(88, G, 88)
	# two switches into an AND, a NOT of the result, a delay, and lamps at the ends
	put(o, LbDefs.SWITCH); put(o + Vector3i(0, 0, 4), LbDefs.SWITCH)
	for x in range(1, 3): w.voxels.set_block(o + Vector3i(x, 0, 0), LbDefs.id_for(LbDefs.WIRE), 0); w.voxels.set_block(o + Vector3i(x, 0, 4), LbDefs.id_for(LbDefs.WIRE), 0)
	for z in range(1, 4): w.voxels.set_block(o + Vector3i(3, 0, z), LbDefs.id_for(LbDefs.WIRE), 0)
	w.voxels.set_block(o + Vector3i(3, 0, 0), LbDefs.id_for(LbDefs.WIRE), 0); w.voxels.set_block(o + Vector3i(3, 0, 4), LbDefs.id_for(LbDefs.WIRE), 0)
	put(o + Vector3i(4, 0, 2), LbDefs.AND, 1)
	w.voxels.set_block(o + Vector3i(5, 0, 2), LbDefs.id_for(LbDefs.WIRE), 0)
	put(o + Vector3i(6, 0, 2), LbDefs.NOT, 1)
	put(o + Vector3i(7, 0, 2), LbDefs.LAMP)
	put(o + Vector3i(5, 0, 3), LbDefs.DELAY, 2); put(o + Vector3i(5, 0, 4), LbDefs.LAMP)
	put(o + Vector3i(4, 0, 4), LbDefs.OR, 1)
	put(o + Vector3i(4, 0, 0), LbDefs.XOR, 1); put(o + Vector3i(5, 0, 0), LbDefs.LAMP)
	_look(Vector3(93, G + 3.2, 95.5), Vector3(92, G, 90.5))
	await _snap("blocks_dark", 90)
	var lb := w.lblocks
	var me := Game.me()
	for c: Vector3i in [o, o + Vector3i(0, 0, 4)]:
		me.position = Vector3(c) + Vector3(0.5, 0, 2.5)
		lb.on_use(me, {"kind": "block", "cell": c})
	_look(Vector3(93, G + 3.2, 95.5), Vector3(92, G, 90.5))
	await get_tree().create_timer(2.5).timeout
	await _snap("blocks_lit", 30)
	_look(Vector3(92.5, G + 7.0, 92.6), Vector3(92.5, G, 90.5))
	await _snap("blocks_top", 40)

func _plan() -> void:
	var o := Vector3i(88, G, 88)
	# a little house made by blocks, captured, removed and laid as a plan
	for x in 7: for y in 3: for z in 5:
		var edge := x == 0 or x == 6 or z == 0 or z == 4
		if edge and not (z == 0 and x == 3 and y < 2) and not (y == 1 and (z == 0 or z == 4) and x in [1, 5]): w.voxels.set_block(o + Vector3i(x, y, z), b("planks") if y < 2 else b("brick"), 0)
	for x in 7: for z in 5: w.voxels.set_block(o + Vector3i(x, 3, z), b("log"), 0)
	var cap := Blueprint.capture(w, [], o, o + Vector3i(6, 3, 4), 1)
	for x in 7: for y in 4: for z in 5: w.voxels.set_block(o + Vector3i(x, y, z), 0, 0)
	await get_tree().create_timer(0.5).timeout
	w.plans.create(1, cap.bp, Vector3(91.5, G, 90.5), 0.0, "Cabin")
	var pl: PlanManager.Plan = w.plans.plans.values()[0]
	_look(Vector3(93, G + 2.5, 101), Vector3(91.5, G + 1.5, 90.5))
	await _snap("plan_empty", 70)
	# two builders fill it: the floor row and one wall by hand
	var lo := Vector3i(1000, 1000, 1000)
	for c: Array in pl.cells: lo = lo.min(c[0])
	for c: Array in pl.cells:
		var cell: Vector3i = c[0]
		if cell.y == lo.y or (cell.x == lo.x and cell.y <= lo.y + 2): w.voxels.set_block(cell, int(c[1]), 1)
	await get_tree().create_timer(1.5).timeout
	await _snap("plan_half", 40)
	_look(Vector3(82, G + 2.5, 98), Vector3(91.5, G + 1.5, 90.5))
	await _snap("plan_side", 30)

func _impact() -> void:
	Config.args["impact_blocks"] = "2"
	var base := Vector3i(88, G, 80)
	for dz in 6: for y in 3:
		w.voxels.set_block(base + Vector3i(0, y, dz), b("planks"), 0)
		w.voxels.set_block(base + Vector3i(4, y, dz), b("concrete"), 0)
	await get_tree().create_timer(1.0).timeout
	_look(Vector3(82, G + 4, 74), Vector3(90, G + 1, 82.5))
	await _snap("impact_before", 40)
	var crate := w.props.spawn("city_box_a", Transform3D(Basis(), Vector3(82.5, G + 1.5, 82.5)), 1, false)
	await get_tree().create_timer(0.6).timeout
	crate.sleeping = false; crate.linear_velocity = Vector3(14, 0, 0)
	await get_tree().create_timer(0.5).timeout
	await _snap("impact_during", 1)
	await get_tree().create_timer(1.2).timeout
	var c2 := w.props.spawn("city_box_a", Transform3D(Basis(), Vector3(91.0, G + 1.5, 82.5)), 1, false)
	await get_tree().create_timer(0.6).timeout
	c2.sleeping = false; c2.linear_velocity = Vector3(11, 0, 0)
	await get_tree().create_timer(1.5).timeout
	await _snap("impact_after", 10)

func _ui() -> void:
	var o := Vector3i(88, G, 88)
	put(o, LbDefs.SWITCH); put(o + Vector3i(1, 0, 0), LbDefs.WIRE); put(o + Vector3i(2, 0, 0), LbDefs.WIRE); put(o + Vector3i(3, 0, 0), LbDefs.NOT, 1); put(o + Vector3i(4, 0, 0), LbDefs.LAMP)
	for x in 3: for y in 2: w.voxels.set_block(Vector3i(92, G, 96) + Vector3i(x, y, 0), b("planks"), 0)
	var cap := Blueprint.capture(w, [], Vector3i(92, G, 96), Vector3i(94, G + 1, 96), 1)
	for x in 3: for y in 2: w.voxels.set_block(Vector3i(92, G, 96) + Vector3i(x, y, 0), 0, 0)
	cap.bp["name"] = "Garden wall"
	w.plans.create(1, cap.bp, Vector3(97.5, G, 96.5), 0.0, "Garden wall")
	_look(Vector3(88.5, G, 91.0), Vector3(88.5, G + 0.5, 88.5))
	await get_tree().create_timer(1.5).timeout
	await _snap("prompt_switch", 30)
	var sc: BuildShareClient = w.share.client
	sc.panel.open_tab("plans")
	await _snap("workshop_plans", 30)
