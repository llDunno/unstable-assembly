extends Node
## Smoke (DEPTH 222): from a fire in a closed room it rises, pools under the ceiling, spreads over the room and thickens downward; with
## a hole in the ceiling it leaves and the room holds much less; under open sky it makes no pool. The cell model, then the drawn view.
## ./gd run -- --host --map=void --port=32908 --no-ui --no-save --test=res://tests/g1_smoke.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "g1_smoke"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels
	var stone := Registry.block_id("stone")
	for x in range(0, 70): for z in range(0, 70): v.set_block(Vector3i(x, 0, z), stone)
	_room(Vector3i(10, 1, 10), true)
	_room(Vector3i(30, 1, 10), false)
	for i in 200:
		if v.is_idle(): break
		await get_tree().process_frame
	var closed := _run(Vector3i(14, 1, 14))
	var holed := _run(Vector3i(34, 1, 14))
	T.ok(closed.cells > 30, "in a closed room the smoke fills %d cells" % closed.cells)
	T.ok(closed.top_share > 0.5, "most of it under the ceiling (%d%% of the cells at the top)" % roundi(closed.top_share * 100))
	T.ok(closed.columns >= 40, "spread over %d of the 49 columns of the floor plan" % closed.columns)
	T.ok(closed.low > 0, "a full layer thickens downward (%d cells below the top row)" % closed.low)
	T.ok(holed.total < closed.total * 0.8, "a hole in the ceiling lets it out: %.1f of smoke against %.1f" % [holed.total, closed.total])
	T.ok(holed.near_hole < holed.far_from_hole * 1.0 + 0.001, "and it is thinnest by the hole")
	var open := _run(Vector3i(50, 1, 50))
	T.ok(open.cells == 0, "under open sky there is no pool (%d cells)" % open.cells)
	T.ok(SmokePool.new().cells.is_empty(), "a new pool is empty")
	# the drawn view: a fire in the room on the listen host
	var me := T.player(1, Vector3(14, 1.05, 22))
	w.players.local.place(me.position, 0.0, w.players.local.corr_echo)   # the view smokes only what is within 60 m of the camera
	var fire: FireView = w.sim.view.fire
	var view: SmokeView = fire.get_node("Smoke")
	fire.apply(PackedInt32Array([14, 1, 14, 0, 15, 1, 14, 0, 14, 1, 15, 0, 13, 1, 13, 0]), PackedInt32Array())
	await get_tree().create_timer(3.0).timeout
	T.ok(view.pool.cells.size() > 4 and view._mm.visible_instance_count == view.pool.cells.size(), "the view draws the pool (%d billboards)" % view._mm.visible_instance_count)
	var peak := view.pool.total()
	fire.apply(PackedInt32Array(), PackedInt32Array([14, 1, 14, 0, 15, 1, 14, 0, 14, 1, 15, 0, 13, 1, 13, 0]))
	await get_tree().create_timer(14.0).timeout
	T.ok(view.pool.total() < peak * 0.5, "and it thins out once the fire is out (%.1f of %.1f left)" % [view.pool.total(), peak])
	T.finish(get_tree(), "g1_smoke")

## A room: walls round a 7 x 7 floor, three blocks high, a ceiling at y + 3 (or, `closed` false, with one block of it missing in a corner).
func _room(at: Vector3i, closed: bool) -> void:
	var stone := Registry.block_id("stone")
	for x in range(0, 9): for z in range(0, 9):
		var edge := x == 0 or z == 0 or x == 8 or z == 8
		for y in range(0, 3):
			if edge: v.set_block(at + Vector3i(x, y, z), stone)
		if not edge: v.set_block(at + Vector3i(x, 3, z), stone)
	if not closed:
		for x in range(5, 8): for z in range(5, 8): v.set_block(at + Vector3i(x, 3, z), 0)

func _run(src: Vector3i) -> Dictionary:
	var pool := SmokePool.new()
	var base := Vector3i(src.x - 4, 1, src.z - 4)
	for i in 120:
		pool.step([src, src + Vector3i(1, 0, 0), src + Vector3i(0, 0, 1)], v)
	var top := 0; var low := 0; var cols := {}
	var near := 0.0; var far := 0.0; var nn := 0; var nf := 0
	for c: Vector3i in pool.cells:
		if c.y == base.y + 2: top += 1
		else: low += 1
		cols[Vector2i(c.x, c.z)] = true
		var dist := Vector2(c.x - (base.x + 6), c.z - (base.z + 6)).length()
		if dist < 2.5: near += pool.cells[c]; nn += 1
		elif dist > 3.5: far += pool.cells[c]; nf += 1
	return {"cells": pool.cells.size(), "top_share": float(top) / maxf(float(pool.cells.size()), 1.0), "low": low, "columns": cols.size(), "total": pool.total(),
		"near_hole": near / maxf(nn, 1), "far_from_hole": far / maxf(nf, 1)}
