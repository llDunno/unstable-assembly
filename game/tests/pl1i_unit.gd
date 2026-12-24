extends Node
## Review fixes, pure checks (no world needed): the lit gate pane of the race modes fades near the camera (the whole screen turned green behind it).
##   ./gd run -- --host --map=void --port=34439 --no-ui --no-save --test=res://tests/pl1i_unit.gd
func _ready() -> void:
	var fails := 0
	var size := Vector2(12.0, 5.2)
	var far := RaceClient.pane_fade(Vector3(0, 2.6, 20.0), size)
	var behind := RaceClient.pane_fade(Vector3(0, 2.6, -2.0), size)
	var inside := RaceClient.pane_fade(Vector3(1, 1.0, 0.3), size)
	var beside := RaceClient.pane_fade(Vector3(9.0, 2.6, 0.5), size)    # 3 m past the edge of the sheet: a car going by next to the gate
	var mid := RaceClient.pane_fade(Vector3(0, 2.6, 4.0), size)
	for c: Array in [[far == 1.0, "far in front: whole (%.2f)" % far], [behind < 0.2, "2 m behind the sheet: nearly gone (%.2f)" % behind], [inside == 0.0, "in the sheet: gone (%.2f)" % inside],
			[beside > 0.2 and beside < 0.5, "3 m beside the edge: partly there (%.2f)" % beside], [mid > 0.4 and mid < 0.6, "4 m in front: half (%.2f)" % mid]]:
		print("[pl1i_unit] ", "ok   " if c[0] else "FAIL ", c[1])
		if not c[0]: fails += 1
	print("[pl1i_unit] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(0 if fails == 0 else 1)
