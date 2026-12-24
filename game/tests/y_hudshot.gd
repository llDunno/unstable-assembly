extends Node
## Screenshots from the local player's own camera: the HUD, loot, the night, a horde, the zone wall, the spectator view.
## ./gd shot 80 -- --no-ui --host --no-save --port=26460 --map=wasteland --mode=deadlands --rule-scale=0.1 --test=res://tests/y_hudshot.gd
var w: World
var mode
var dir := ""

func _ready() -> void:
	get_tree().create_timer(75.0).timeout.connect(func(): print("[y_hudshot] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _snap(name_: String) -> void:
	await _frames(12)
	get_viewport().get_texture().get_image().save_png("%s/y_%s.png" % [dir, name_])
	print("[y_hudshot] saved ", name_)

func _look(l: LocalController, pos: Vector3, at: Vector3) -> void:
	w.players.teleport(Game.me(), Transform3D(Basis(), pos))
	var d := at - (pos + Vector3(0, 1.6, 0))
	l.bot = {"yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "move": Vector2.ZERO}

func _run() -> void:
	dir = ProjectSettings.globalize_path("res://../shots"); DirAccess.make_dir_recursive_absolute(dir)
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null: await get_tree().process_frame
	w = Game.world; mode = w.mode
	var l: LocalController = w.players.local
	while mode.phase != GameMode.Phase.PLAY or not mode.started: await get_tree().process_frame
	await _frames(90)
	if str(Config.args.get("mode", "")) == "deadlands": await _dead(l)
	else: await _zone(l)
	print("[y_hudshot] PASS")
	get_tree().quit(0)

func _dead(l: LocalController) -> void:
	await _snap("dl_camp_day")
	var sp: Vector3 = Vector3(47, 19, 74)
	for i in 6: w.items.drop(["food:can", "drink:bottle", "heal:bandage", "mat:plank", "weapon:bat", "ammo:light"][i], 1, sp + Vector3(i * 0.8 - 2.0, 0.5, 0.0))
	w.items.drop("weapon:shotgun", 1, sp + Vector3(-1.5, 0.5, 1.4)); w.items.drop("armor:plate", 1, sp + Vector3(0, 0.5, 1.4)); w.items.drop("heal:medkit", 1, sp + Vector3(1.5, 0.5, 1.4))
	_look(l, sp + Vector3(0.5, 0.1, 3.5), sp + Vector3(0.5, 0.3, 0.0))
	await _frames(40)
	await _snap("dl_loot")
	_look(l, Vector3(78, 20.5, 63.5), Vector3(104, 21, 64))
	await _snap("dl_street_day")
	mode.surv[Game.me().id].bleed = 20.0; mode.surv[Game.me().id].food = 20.0
	mode.clock = 725.0
	await _frames(30)
	var at := Vector3(96, 19.2, 66)
	mode.burst_at(at + Vector3(14, 0, 0), 22)
	mode.make_fire(Vector3(90, 19.1, 64.5))
	_look(l, Vector3(84, 20.5, 63.5), at + Vector3(14, 1.2, 0))
	await _frames(100)
	await _snap("dl_night_horde")
	mode.hud.open_craft()
	await _snap("dl_craft")
	mode.hud.close_craft()
	_look(l, Vector3(64, 30, 20), Vector3(64, 15, 70))
	await _snap("dl_night_above")

func _zone(l: LocalController) -> void:
	await _snap("lz_glide")
	await _frames(40)
	mode.clock = 90.0
	await _frames(20)
	var c: Vector2 = mode.zone_c
	_look(l, Vector3(c.x + mode.zone_r - 6.0, 28.0, c.y), Vector3(c.x + mode.zone_r + 4.0, 22.0, c.y + 3.0))
	await _frames(60)
	await _snap("lz_wall")
	_look(l, Vector3(64, 42, 30), Vector3(64, 18, 80))
	await _snap("lz_overview")
	world_kill()
	await _frames(60)
	await _snap("lz_spectate")

func world_kill() -> void:
	var me := Game.me()
	var other := PlayerInfo.new(); other.id = 4001; other.name = "Rival"; Game.players[other.id] = other
	mode.squad_of[other.id] = 99; mode.squads[99] = [other.id]; Game._enter(other)
	other.position = Vector3(60, 20, 60)
	var third := PlayerInfo.new(); third.id = 4002; third.name = "Third"; Game.players[third.id] = third
	mode.squad_of[third.id] = 98; mode.squads[98] = [third.id]; Game._enter(third)
	third.position = Vector3(50, 20, 50)
	w.players.kill(me, other, "test")
	mode.hud.set_spectate(other.id)
