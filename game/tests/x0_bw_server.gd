extends Node
## Bandwidth with sixteen differently dressed players (x0_bw.sh). The server counts what it sends per message id (--net-stats).
const WM := [380, 381, 382, 383, 384, 385, 386, 387, 389, 395]
var _seen_max := 0
var _t_dressed := -1.0
var _mark := {}
var _mark_t := 0.0

func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func(): print("[bw] FAIL server timeout"); get_tree().quit(1))
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD; floor_body.collision_mask = 0; floor_body.set_meta("kind", "decor")
	var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = Vector3(200, 2, 200); cs.shape = sh; cs.position = Vector3(0, -1, 0)
	floor_body.add_child(cs); Game.world.add_child(floor_body)
	var expect := int(Config.args.get("expect", 16))
	var t := 0.0
	var steady_from := -1.0
	var base := {}
	while true:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
		for p: PlayerInfo in Game.players.values(): p.alive = true; p.position = Vector3(float(p.id % 8) * 1.5, 0.1, float(p.id % 3) * 2.0)
		_seen_max = maxi(_seen_max, Game.players.size())
		if _seen_max >= expect and Game.players.is_empty(): break
		if Game.players.size() >= expect and WardrobeHub.looks.size() >= expect and steady_from < 0.0:
			var dressed := 0
			for peer: int in WardrobeHub.looks: if (WardrobeHub.looks[peer].outfit as Outfit).acc.size() > 0: dressed += 1
			if dressed >= expect:
				steady_from = t
				base = Net.tx_bytes.duplicate()
				_mark_t = t
				print("[bw] all %d looks are published after %.1f s" % [expect, t])
	var total := 0
	for k: int in Net.tx_bytes: total += int(Net.tx_bytes[k])
	var ward := 0
	for k in WM: ward += int(Net.tx_bytes.get(k, 0))
	print("[bw] server sent %d KB in all; wardrobe and item messages %d KB" % [total / 1024, ward / 1024])
	for k in WM:
		if Net.tx_bytes.has(k): print("[bw]   message %d: %d messages, %d KB" % [k, Net.tx_count.get(k, 0), int(Net.tx_bytes[k]) / 1024.0])
	var steady := 0
	for k in WM: steady += int(Net.tx_bytes.get(k, 0)) - int(base.get(k, 0))
	var seconds := maxf(t - _mark_t, 1.0)
	print("[bw] wardrobe traffic after everyone was dressed: %d bytes in %.0f s" % [steady, seconds])
	print("[bw] PASS x0_bw server")
	get_tree().quit(0)
