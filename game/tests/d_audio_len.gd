extends Node
## Prints the length of every mapped sound and checks that each name resolves to a stream.
func _ready() -> void:
	var bad := 0
	for n in Sfx.MAP:
		for f in Sfx.MAP[n]:
			var s: AudioStream = load(Sfx.DIR + f) if ResourceLoader.exists(Sfx.DIR + f) else null
			if s == null: bad += 1; print("[test] missing ", f)
			else: print("[test] %s %s %.2fs" % [n, f, s.get_length()])
	Sfx.play("click"); Sfx.play("explode", Vector3.ZERO); Sfx.start_loop("h", "physgun_hum"); Sfx.stop_loop("h")
	print("[test] ", "PASS" if bad == 0 else "FAIL", " audio names")
	get_tree().quit(0 if bad == 0 else 1)
