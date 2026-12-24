extends Node
## A hostile server sends looks that never went through the server's checks: every field out of range, items that do not exist.
## The client must still draw them (or draw something plain) without a script error.
##   ./gd run -- --no-ui --no-save --test=res://tests/x4_hostile_view.gd | grep "SCRIPT ERROR"   (there must be none)
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _junk(rng: RandomNumberGenerator, body: int, accs: int) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(1); b.put_u8(body)
	for _i in 3: b.put_u8(255)
	for _i in 6: b.put_u8(rng.randi() & 255)
	b.put_u8(rng.randi() & 255)
	for _s in 7:
		b.put_u16(rng.randi() & 65535)
		for _i in 4: b.put_u8(rng.randi() & 255)
	b.put_u8(accs)
	for _i in accs:
		if rng.randi() % 2 == 0: b.put_u8(0); b.put_u16(rng.randi() & 65535)
		else:
			b.put_u8(1)
			var k := PackedByteArray(); k.resize(32); for j in 32: k[j] = rng.randi() & 255
			b.put_data(k)
		b.put_u8(rng.randi() & 255)
		for _j in 3: b.put_8(rng.randi_range(-128, 127))
		for _j in 3: b.put_u8(rng.randi() & 255)
	return b.data_array

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	var rng := RandomNumberGenerator.new(); rng.seed = 77
	var built := 0
	for i in 40:
		var bytes := _junk(rng, [0, 1, 2, 3, 4, 5, 6, 7, 200, 255][i % 10], [0, 3, 6, 12, 15][i % 5])
		var o := Outfit.from_bytes(bytes)
		if o == null: continue
		var peer := 200 + i
		WardrobeHub._cl_outfit([peer, bytes])
		var av := Avatar.new()
		add_child(av)
		av.set_view(WardrobeHub.view(peer), i % 3)
		await get_tree().process_frame
		await get_tree().process_frame
		built += 1
		av.queue_free()
	_check(built >= 30, "%d hostile looks were read and drawn without a script error" % built)
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " x4_hostile_view")
	get_tree().quit(1 if _fails else 0)
