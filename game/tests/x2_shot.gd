extends Node
## Screenshots of the wardrobe. ./gd shot 90 -- --no-save --wardrobe-dir=user://x2_shot --test=res://tests/x2_shot.gd --shots=body,accessories,...
## Writes shot_x2_<name>.png next to the work folder.
const C := preload("res://tests/x2_util.gd")
var ui: CanvasLayer

func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("[x2] shot timeout"); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	for _i in 10: await get_tree().process_frame
	if Config.args.has("host"):
		while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
		for _i in 60: await get_tree().process_frame
	_sample_data()
	for n in str(Config.args.get("shots", "body")).split(","): await call("_s_" + n)
	print("[x2] shots done")
	get_tree().quit(0)

func _snap(name: String, frames := 12) -> void:
	for _i in frames: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://../shot_x2_%s.png" % name)
	print("[x2] saved ", name)

func _sample_data() -> void:
	WardrobeStore.reset()
	Wardrobe.keep(C.sample_item("Courier cap"))
	var pack := C.sample_item("Bike lamp", "face")
	pack.recipe.features[0].p.size = [0.12, 0.1, 0.12]
	Wardrobe.keep(pack)
	Wardrobe.set_baker(Callable())

func _wear(names: Array) -> Outfit:
	var o := Outfit.new()
	o.body = 3
	o.colours = [3, 12, 22, 41, 5, 0]
	for id in WardrobeSource.accessory_ids():
		var it := WardrobeSource.item(id)
		if str(it.name) in names:
			var a := Outfit.Acc.new(); a.id = id; a.point = Wardrobe.point_index(str(it.point)); o.acc.append(a)
	return o

func _open(tab: String, o: Outfit) -> void:
	WardrobeHub.my_bytes = o.to_bytes()
	ui.wardrobe.visible = false
	ui.wardrobe.open(tab)
	await get_tree().process_frame

func _s_body() -> void:
	await _open("Body", _wear([]))
	await _snap("body", 20)

func _s_accessories() -> void:
	await _open("Accessories", _wear(["Hard hat", "Backpack", "Goggles", "Tool belt", "Scarf"]))
	ui.wardrobe._pages["Accessories"]._selected = 1
	ui.wardrobe.changed()
	await _snap("accessories", 40)

func _s_head() -> void:
	ui.wardrobe.preview.set_close_up(true)
	await _snap("head", 40)
	ui.wardrobe.preview.set_close_up(false)

func _s_colours() -> void:
	await _open("Colours", _wear(["Beanie", "Backpack", "Shoulder plate", "Scarf"]))
	ui.wardrobe._pages["Colours"]._role = 2
	ui.wardrobe.draft.colours[2] = 49
	ui.wardrobe.changed()
	await _snap("colours", 30)

func _s_outfits() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	WardrobeStore.save_outfit("Work day", _wear(["Hard hat", "Tool belt"]))
	WardrobeStore.save_outfit("Evening", _wear(["Wide brim", "Scarf", "Glasses"]))
	await _open("Outfits", _wear(["Cap", "Antenna", "Radio"]))
	await _snap("outfits", 30)

func _s_store() -> void:
	await _open("Store", _wear(["Cap"]))
	await _snap("store", 60)

func _s_wear() -> void:
	await _open("Accessories", _wear(["Scarf"]))
	var recipe := {"v": 1, "vars": {}, "mat": 2, "nid": 6, "features": [
		{"id": 1, "type": "cylinder", "name": "Crown", "p": {"pos": [0, 0.02, 0], "size": [0.34, 0.2, 0.34], "c": 1}, "sup": false},
		{"id": 2, "type": "cylinder", "name": "Brim", "p": {"pos": [0, -0.08, 0], "size": [0.62, 0.03, 0.62], "c": 2}, "sup": false},
		{"id": 3, "type": "sphere", "name": "Button", "p": {"pos": [0, 0.14, 0], "size": [0.06, 0.06, 0.06], "c": 3}, "sup": false}]}
	ui.wardrobe.wear_recipe(recipe, "Tilted bowler", "head_top")
	await _snap("wear", 40)
	ui.wardrobe.wear_panel._move("rot", 0, -15.0)
	ui.wardrobe.wear_panel._move("pos", 0, 0.02)
	await _snap("wear2", 30)

# ---------------------------------------------------------------- in the world (needs --host)
func _fake_player(id: int, pname: String, team: int, pos: Vector3, o: Outfit) -> void:
	var p := PlayerInfo.new()
	p.id = id; p.name = pname; p.team = team; p.alive = true; p.ready = true; p.alias = "alias%d" % id
	Game.players[id] = p
	WardrobeHub.looks[id] = {"bytes": o.to_bytes(), "outfit": o}
	var rp := RemotePlayer.new(id)
	Game.world.players.add_child(rp)
	rp.reset(pos, PI * 0.9)

func _lineup(team_mode: bool) -> void:
	ui.hud.visible = false
	var base := Game.me().position
	var presets := WardrobeSource.presets()
	var names := ["Ada", "Bolt", "Cleo", "Dax", "Eve", "Finn"]
	var uniform := "trim" if team_mode else "none"
	Looks.set_remote(["open", 2000, 12000, 10, uniform])
	for i in 6:
		var o: Outfit = (presets[i % presets.size()].outfit as Outfit).copy()
		o.body = [0, 1, 2, 3, 4, 1][i]
		_fake_player(200 + i, names[i], (1 + i % 2) if team_mode else 0, base + Vector3(-2.5 + i * 1.0, 0, -4.0), o)
	var cam := Camera3D.new(); Game.world.add_child(cam)
	cam.global_position = base + Vector3(0, 1.7, 1.2)
	cam.look_at(base + Vector3(0, 1.1, -4.0))
	cam.fov = 42.0; cam.current = true

func _s_lineup() -> void:
	_lineup(false)
	await _snap("lineup_sandbox", 90)

func _s_teams() -> void:
	for id in range(200, 206):
		Game.players.erase(id)
		var n := Game.world.players.get_node_or_null("Remote%d" % id)
		if n: n.queue_free()
	for i in 6: WardrobeHub.looks.erase(200 + i)
	await get_tree().process_frame
	_lineup(true)
	await _snap("lineup_teams", 90)

func _s_inspect() -> void:
	ui.wardrobe.visible = false
	var o := _wear(["Hard hat", "Backpack", "Goggles", "Tool belt"])
	o.acc.append(C.custom_acc(Wardrobe.keep(C.sample_item("Courier cap")), "head_top"))
	WardrobeHub.looks[202] = {"bytes": o.to_bytes(), "outfit": o}
	WardrobeStore.baked(Wardrobe.hex(o.acc[4].key))
	ui.wardrobe.open("Store")
	ui.wardrobe.inspect(202)
	await _snap("inspect", 60)

func _s_menu() -> void:
	ui.wardrobe.visible = false
	await _snap("menu", 30)

func _s_third() -> void:
	ui.hud.visible = true
	ui.wardrobe.visible = false
	var o := _wear(["Hard hat", "Backpack", "Goggles", "Tool belt", "Shoulder plate"])
	o.body = 0; o.colours[2] = 28; o.colours[5] = 0
	WardrobeHub.wear(o)
	await get_tree().create_timer(0.5).timeout
	var local: LocalController = Game.world.players.local
	local.third = true
	local.yaw = PI * 0.8
	await _snap("third", 60)

func _s_sliders() -> void:
	await _open("Body", _wear(["Cap"]))
	ui.wardrobe.draft.sliders.assign([15, 15, 15, 15, 15])
	ui.wardrobe.changed()
	await _snap("sliders_max", 40)
	ui.wardrobe.draft.sliders.assign([0, 0, 0, 0, 0])
	ui.wardrobe.changed()
	await _snap("sliders_min", 40)
	ui.wardrobe.draft.sliders.assign([8, 8, 8, 8, 15])
	ui.wardrobe.changed()
	await _snap("sliders_legs", 40)

## The man and the woman in the wardrobe (body, clothing, accessories, outfits): --shots=humans
func _human(body: int, hat := true) -> Outfit:
	var o := _wear(["Hard hat", "Backpack", "Goggles"] if hat else [])
	o.set_body(body)
	o.colours = [5, 22, 30, 28, 14, 0]
	return o

func _s_humans() -> void:
	await _open("Body", _human(7))
	await _snap("human_man_body", 60)
	await _open("Clothing", _human(8))
	await _snap("human_woman_clothing", 60)
	await _open("Outfits", _human(7, false))
	await _snap("human_man_outfits", 60)
