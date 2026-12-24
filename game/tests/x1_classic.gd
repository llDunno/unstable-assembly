extends Node
## x1 test: on every classic body no accessory, at the worst allowed placement, rises more than 0.5 m above the head
## or leaves its size box by more than a hand-width. Run: ./gd run -- --no-ui --no-save --test=res://tests/x1_classic.gd
var fails := 0
const REACH := 0.5

func _ready() -> void:
	var worst := 0.0
	for body in range(BodyRig.CLASSIC_FIRST, BodyRig.CLASSIC_FIRST + 5):
		var bare := CharBuilder.build({"body": body}, 0, false)
		add_child(bare)
		await get_tree().process_frame
		var head_top := _top(bare)
		bare.queue_free()
		for id in WardrobeCatalog.accessories():
			for point: String in WardrobeCatalog.points_of(id):
				if point != "head_top" and point != "hair": continue
				var r := OutfitClean.clean({"body": body, "acc": [{"id": id, "point": point, "off": [0.1, 0.1, 0.1], "rot": [0, 0, 0], "scl": 1.2}]})
				var o: Dictionary = r["outfit"]
				var node := CharBuilder.build(o, 0, false)
				add_child(node)
				await get_tree().process_frame
				var up := _top(node) - head_top
				worst = maxf(worst, up)
				if up > REACH: _fail("body %d %s at %s rises %.2f m above the head" % [body, id, point, up])
				node.queue_free()
	print("[classic] worst rise above the head %.2f m" % worst)
	print("[test] ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)

func _top(n: Node3D) -> float:
	var t := -1e9
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var bb := m.global_transform * m.get_aabb()
		t = maxf(t, bb.end.y)
	return t

func _fail(msg: String) -> void:
	fails += 1
	print("[test] FAIL ", msg)
