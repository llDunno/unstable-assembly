extends Node
## Checks of the release join (next_rel). Run: ./gd run -- --no-ui --no-save --test=res://tests/nx_rel.gd
##  1  Vault Row (night and day are one map): the plaza floor has no chessboard. The old floor was concrete and stone in 8 x 8 squares; by day the shader holds every albedo
##     to a luma of 0.66 (day_cap, gfx/block_atlas.gd) and the two squares came out close, by night nothing is held and the squares were far apart. The zones of the art pass
##     (concrete, thin joints every 16 blocks, avenue, roads) must not bring a chessboard back: the share of concrete in the even and the odd 8 x 8 squares is the same.
const T := preload("res://tests/b_util.gd")

func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "nx_rel"))
	_run.call_deferred()

func _run() -> void:
	for id: String in ["vault_row", "vault_row_day"]:
		var m := Registry.new_map(id)
		var v := VoxelWorld.new(); add_child(v); v.setup(null)
		m.generate(v, 1234); v.finish_generation()
		var f := HeistLayout.FLOOR_Y
		var conc := Registry.block_id("concrete")
		var share := [0, 0]; var total := [0, 0]
		for sz in 16:
			for sx in 16:
				var par := (sx + sz) % 2
				for z in range(sz * 8, sz * 8 + 8):
					for x in range(sx * 8, sx * 8 + 8):
						if z < 56 and x > 14 and x < 113: continue   # the vault compounds: their floors are not the plaza
						total[par] += 1
						if v.get_block(Vector3i(x, f, z)) == conc: share[par] += 1
		var a := float(share[0]) / maxf(1.0, total[0]); var b := float(share[1]) / maxf(1.0, total[1])
		T.ok(total[0] > 2000 and total[1] > 2000, "%s: the plaza was sampled (%d, %d cells)" % [id, total[0], total[1]])
		T.ok(absf(a - b) < 0.06 and a > 0.55 and b > 0.55, "%s: the plaza floor is no chessboard: concrete share %.2f on even squares, %.2f on odd" % [id, a, b])
		v.queue_free()
	T.finish(get_tree(), "nx_rel")
