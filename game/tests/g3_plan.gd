extends Node
## The Deadlands plan of the Frontier for several world sizes and seeds: enough sheds, radio and exit inside the world and apart, the same
## answer twice (server and client build it independently), columns with structures are made without errors.
## ./gd run -- --no-ui --no-save --test=res://tests/g3_plan.gd
var fails := 0

func _ok(c: bool, m: String) -> void:
	print("[g3p] ", "ok   " if c else "FAIL ", m)
	if not c: fails += 1

func _ready() -> void:
	for sz in [Vector3i(512, 128, 512), Vector3i(1024, 128, 1024), Vector3i(2048, 256, 2048)]:
		for sd in [4242, 7, 31337]:
			var a: MapDef = load("res://maps/frontier.gd").new(); a.seed_value = sd; a.size = sz
			var b: MapDef = load("res://maps/frontier.gd").new(); b.seed_value = sd; b.size = sz
			var pa: Dictionary = a.plan(); var pb: Dictionary = b.plan()
			var tag := "%dx%d seed %d" % [sz.x, sz.z, sd]
			_ok(pa.sheds.size() >= 4, "%s: %d sheds" % [tag, pa.sheds.size()])
			_ok(not pa.radio.is_empty() and not pa.exit.is_empty(), "%s: radio and exit found" % tag)
			if pa.radio.is_empty() or pa.exit.is_empty(): continue
			var inside := true
			for p: Vector3 in [a.points("truck")[0], a.points("radio")[0], a.points("exit")[0]]:
				if p.x < 24 or p.z < 24 or p.x > sz.x - 24 or p.z > sz.z - 24: inside = false
			_ok(inside, "%s: truck, radio and exit lie inside" % tag)
			var d := Vector2(pa.radio.x - pa.exit.x, pa.radio.z - pa.exit.z).length()
			_ok(d > float(sz.x) * 0.2, "%s: radio and exit %.0f m apart" % [tag, d])
			_ok(JSON.stringify(pa) == JSON.stringify(pb), "%s: two instances agree" % tag)
			var kinds := true
			for k: String in YLoot.KINDS: if a.points("loot:" + k).is_empty(): kinds = false
			_ok(kinds, "%s: every loot kind has points" % tag)
			# the column of the radio tower is generated with the structure in it
			var col: Array = a.column(pa.radio.x >> 4, pa.radio.z >> 4, sz, sd)
			var found := false
			var lamp := Registry.block_id("lamp")
			for chunk: PackedByteArray in col: if not chunk.is_empty() and lamp in chunk: found = true
			_ok(found, "%s: the tower column contains lamp blocks" % tag)
	print("[g3p] ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit(fails)
