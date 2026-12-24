extends Node
## Q nit: the main menu scene must not contain intersecting props (the old one had two barrels inside each other).
## ./gd run -- --no-ui --no-save --test=res://tests/q_menu_layout.gd
func _ready() -> void:
	var bad := 0
	var ps: Array = MenuScene.PIECES
	for i in ps.size():
		for j in range(i + 1, ps.size()):
			var a: Array = ps[i]; var b: Array = ps[j]
			if is_equal_approx(a[1], b[1]) and is_equal_approx(a[2], b[2]): continue   # a stack
			var ra: Vector3 = Registry.prop_size(a[0]); var rb: Vector3 = Registry.prop_size(b[0])
			var d := Vector2(a[1] - b[1], a[2] - b[2]).length()
			var need := _radius(a[0], ra) + _radius(b[0], rb)
			if a[4] > 0.0 or b[4] > 0.0: continue
			if d < need - 0.05: bad += 1; print("[test] overlap ", a[0], " ", b[0], " d=", d, " need=", need)
	print("[test] ", "PASS" if bad == 0 else "FAIL", " menu layout (", ps.size(), " pieces)")
	get_tree().quit(1 if bad else 0)

func _radius(id: String, size: Vector3) -> float:
	return size.x * 0.5 if "barrel" in id else 0.5 * Vector2(size.x, size.z).length()
