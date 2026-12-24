extends Node
## Column generation speed of a map (see docs/LARGE_WORLDS.md): ./gd run -- --no-save --test=res://tests/w_gen.gd
func _ready() -> void:
	var m: MapDef = Registry.new_map(str(Config.args.get("map", "frontier")))
	var sz := WorldSize.parse(str(Config.args.get("world-size", "1024x128x1024")))
	m.size = sz; m.seed_value = 4242
	var t0 := Time.get_ticks_usec()
	var n := 0; var solid := 0
	for cz in range(30, 38):
		for cx in range(30, 38):
			var c := m.column(cx, cz, sz, 4242); n += 1
			for d: PackedByteArray in c: solid += VoxelCodec.solid_count(d)
	print("[w_gen] ", n, " columns, ", (Time.get_ticks_usec() - t0) / 1000.0 / n, " ms each, ", solid / n, " solid cells avg")
	var sp := m.spawns(0)
	print("[w_gen] spawn ", sp[0].origin, " sea ", m.sea_level())
	get_tree().quit()
