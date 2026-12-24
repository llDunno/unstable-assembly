extends Node
## OWNER N. Screenshot run: a horde in town, each npc kind next to the player, every weapon in first person, loot with labels
## and the inventory panel. ./gd shot 150 -- --host --no-ui --no-save --port=25830 --map=town --seed=7 --test=res://tests/n_shot.gd
## The PNGs land next to game/ as shot_n_*.png (weapons also as one contact sheet by tools_dev/n_sheet.py).
func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_n_%s.png" % name)
	print("[shot] ", name)

func _ready() -> void:
	get_tree().create_timer(140.0).timeout.connect(func(): print("[shot] timeout"); get_tree().quit(1))
	_run()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _run() -> void:
	var w: World
	while true:
		await _wait(0.5)
		w = Game.world
		if w != null and w.players.local != null and Game.me() != null and Game.me().alive: break
	await _wait(3.0)
	var me := Game.me()
	var c := w.players.local
	var home := Vector3(64.5, 16.0, 70.5)
	w.players.teleport(me, Transform3D(Basis(), home))
	c.bot = {"yaw": 0.0, "pitch": 0.0}
	await _wait(1.0)
	# --- the horde
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	var kinds := ["walker", "walker", "walker", "runner", "crawler", "brute", "climber", "walker"]
	for i in 36:
		var a := rng.randf_range(-0.9, 0.9)
		var d := rng.randf_range(10.0, 26.0)
		w.npcs.spawn(kinds[i % kinds.size()], Vector3(home.x + sin(a) * d, 16.0, home.z - cos(a) * d), {"idle": true})
	c.bot = {"yaw": 0.0, "pitch": 0.02}
	await _wait(1.2)
	await _snap("horde")
	for n in w.npcs.list(): n.idle = false
	await _wait(3.0)
	await _snap("horde_chase")
	# --- each kind next to the player
	w.npcs.clear()
	await _wait(0.3)
	var row := ["walker", "runner", "crawler", "brute", "climber"]
	for i in row.size():
		w.npcs.spawn(row[i], Vector3(home.x - 3.0 + i * 2.5, 16.0, home.z - 6.0), {"idle": true})
	c.third = true
	c.bot = {"yaw": 0.0, "pitch": -0.12}
	await _wait(1.2)
	await _snap("kinds")
	c.third = false
	w.npcs.clear()
	if Config.args.get("only", "") == "kinds": get_tree().quit(0)
	# --- weapons in first person
	var ids: Array = Registry.weapons.keys()
	for k: String in ids:
		Game.hotbar[0] = "weapon:" + k; Game.select(0)
		c.bot = {"yaw": 0.0, "pitch": -0.05}
		await _wait(0.5)
		await _snap("weapon_" + k)
	# --- loot with labels
	Game.hotbar[0] = ""; Game.select(0)
	var items := ["weapon:rifle", "ammo:light", "heal:medkit", "armor:plate", "food:can", "mat:plank", "weapon:launcher", "key:red", "drink:bottle"]
	for i in items.size():
		w.items.drop(items[i], 3 if not items[i].begins_with("weapon") and not items[i].begins_with("key") else 1,
			Vector3(home.x - 2.4 + (i % 5) * 1.2, 17.0, home.z - 3.0 - (i / 5) * 1.6), -1, Vector3(0.01, 0, 0))
	await _wait(1.5)
	c.bot = {"yaw": 0.0, "pitch": -0.28}
	await _wait(0.8)
	await _snap("loot")
	# --- inventory panel
	for it in ["weapon:rifle", "weapon:knife", "ammo:heavy", "ammo:light", "heal:bandage", "heal:medkit", "armor:plate", "food:can", "mat:plank"]:
		w.items.give(me, it, 5 if it.begins_with("ammo") or it.begins_with("mat") else 1)
	w.items.add_armor(me, 40)
	await _wait(0.5)
	w.items.toggle_inventory()
	await _wait(0.5)
	await _snap("inventory")
	print("[shot] done")
	get_tree().quit(0)
