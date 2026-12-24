extends Node
## Regression: zombies, loot and projectiles are recorded and show up on the replay stage.
## ./gd run -- --host --no-ui --map=arena --mode=sandbox --no-save --port=28306 --test=res://tests/x_replay_extras.gd
var fails := 0
func _check(ok: bool, what: String) -> void:
	print("[x] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: print("[x] FAIL timeout"); get_tree().quit(1))
	_run()

func _run() -> void:
	while Game.world == null or Game.world.mode == null or not Game.players.has(1) or not Game.players[1].alive: await get_tree().create_timer(0.2).timeout
	await get_tree().create_timer(3.0).timeout
	var w := Game.world
	var base: Vector3 = w.players.local.global_position
	var rec := ReplayRecorder.new(); add_child(rec); rec.start(w)
	await get_tree().create_timer(1.0).timeout
	for k in ["walker", "runner", "brute"]: w.npcs.spawn(k, base + Vector3(6, 1, 0), {"idle": true})
	w.items.drop("ammo:light", 5, base + Vector3(2, 2, 2))
	var wid := 0
	for k: String in Registry.weapons: if Registry.weapons[k].get("type", "") == "projectile": wid = int(Registry.weapons[k].id); break
	var me := Net.my_id()
	if wid != 0: w.combat.weapons.fire(me, base + Vector3(0, 1.6, 0), Vector3(0, 0.3, 1).normalized(), wid)
	await get_tree().create_timer(2.5).timeout
	var kinds := {}
	for e: Array in rec._events: kinds[e[1]] = int(kinds.get(e[1], 0)) + 1
	print("[x] events ", kinds)
	_check(int(kinds.get("zadd", 0)) >= 3 and int(kinds.get("zsnap", 0)) > 0, "zombie spawn and snapshot events are recorded")
	_check(int(kinds.get("ladd", 0)) >= 1, "loot is recorded")
	if wid != 0: _check(int(kinds.get("jadd", 0)) >= 1, "the projectile is recorded")
	var d := rec.extract(8.0)
	_check(d != null, "a clip can be extracted")
	var st := ReplayStage.new(); add_child(st); st.setup(d, "none")
	st.seek(d.t_end())
	await get_tree().process_frame; await get_tree().process_frame
	var z := 0; var loot := 0
	for c in st.get_children():
		if c is NpcView: z += 1
		elif String(c.name).begins_with("Loot"): loot += 1
	_check(z >= 3, "the stage shows the zombies (%d)" % z)
	_check(loot >= 1, "the stage shows the loot (%d)" % loot)
	# a clip that starts after the spawns still holds them (keyframe extras)
	rec._make_key(rec.now())
	await get_tree().create_timer(0.5).timeout
	var d2 := rec.extract(0.2)
	_check(d2.key.get("extra", {}).get("npcs", []).size() >= 3, "the new keyframe carries the live zombies")
	var st2 := ReplayStage.new(); add_child(st2); st2.setup(d2, "none"); st2.seek(d2.t_end())
	var z2 := 0
	for c in st2.get_children(): if c is NpcView: z2 += 1
	_check(z2 >= 3, "a clip from a later keyframe still has the zombies (%d)" % z2)
	print("[x] ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit(fails)
