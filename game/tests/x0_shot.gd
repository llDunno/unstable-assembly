extends Node
## Pictures of the whole wardrobe and store with the real parts: ./gd shot 100 -- --host --port=27946 --no-save --wardrobe-dir=user://x0_shot
##   --test=res://tests/x0_shot.gd --shots=body,clothing,accessories,wear,store,lineup,inspect
## Writes shot_x0_<name>.png in the work folder.
const U := preload("res://tests/x0_util.gd")
const C := preload("res://tests/x2_util.gd")
var ui: CanvasLayer
var _made_hex := ""

func _ready() -> void:
	get_tree().create_timer(95.0).timeout.connect(func(): print("[x0] shot timeout"); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	for _i in 10: await get_tree().process_frame
	while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
	for _i in 60: await get_tree().process_frame
	MakerKey.create()
	var cap := MakerKey.sign_item(WardrobeItem.sanitize(C.sample_item("Courier cap")), "Ada Works")
	_made_hex = Wardrobe.hex(Wardrobe.keep(cap))
	var lamp := C.sample_item("Bike lamp", "face")
	lamp.recipe.features[0].p.size = [0.12, 0.1, 0.12]
	Wardrobe.keep(lamp)
	for n in str(Config.args.get("shots", "body")).split(","): await call("_s_" + n)
	print("[x0] shots done")
	get_tree().quit(0)

func _snap(shot_name: String, frames := 12) -> void:
	for _i in frames: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://../shot_x0_%s.png" % shot_name)
	print("[x0] saved ", shot_name)

func _open(tab: String, o: Outfit) -> void:
	WardrobeHub.my_bytes = o.to_bytes()
	ui.wardrobe.visible = false
	ui.wardrobe.open(tab)
	await get_tree().process_frame

func _look_a() -> Outfit:
	var o := Outfit.default_for(Wardrobe.CLASSIC)
	o.colours = [4, 14, 49, 24, 26, 56]
	for pair in [["top", "top_hoodie"], ["bottom", "bot_cargo"], ["shoes", "shoe_boots"], ["hair", "hair_ponytail"], ["face", "face_grin"], ["outerwear", "out_bomber"]]:
		o.parts[Wardrobe.SLOTS.find(pair[0])].id = WardrobeSource.number_of(pair[1])
	o.sliders = [10, 8, 8, 11, 9]
	o.parts[Wardrobe.SLOTS.find("top")].c = [40, 255, 255]
	o.parts[Wardrobe.SLOTS.find("bottom")].c = [27, 255, 255]
	o.parts[Wardrobe.SLOTS.find("shoes")].c = [33, 255, 255]
	o.parts[Wardrobe.SLOTS.find("outerwear")].id = 0
	return o

func _acc(o: Outfit, key: String, point: String) -> void:
	var a := Outfit.Acc.new(); a.id = WardrobeSource.number_of(key); a.point = Wardrobe.point_index(point); o.acc.append(a)

func _s_body() -> void:
	var o := _look_a()
	await _open("Body", o)
	await _snap("body", 40)

func _s_clothing() -> void:
	var o := _look_a()
	o.set_body(Wardrobe.CLASSIC + 1)
	o.colours = [8, 17, 56, 28, 44, 56]
	o.parts[Wardrobe.SLOTS.find("top")].id = WardrobeSource.number_of("top_jumper")
	o.parts[Wardrobe.SLOTS.find("bottom")].id = WardrobeSource.number_of("bot_jeans")
	o.parts[Wardrobe.SLOTS.find("hair")].id = WardrobeSource.number_of("hair_braids")
	await _open("Clothing", o)
	await _snap("clothing", 50)

func _s_accessories() -> void:
	var o := _look_a()
	_acc(o, "head_hardhat", "head_top"); _acc(o, "back_pack", "back"); _acc(o, "face_goggles", "face"); _acc(o, "waist_belt", "waist_front")
	var cap := Outfit.Acc.new(); cap.key = _made_hex.hex_decode(); cap.point = Wardrobe.point_index("head_top"); cap.sc = 160
	o.acc.append(cap)
	await _open("Accessories", o)
	ui.wardrobe.changed()
	await _snap("accessories", 50)

func _s_wear() -> void:
	var o := _look_a()
	await _open("Accessories", o)
	var recipe := {"v": 1, "vars": {}, "mat": 2, "nid": 6, "features": [
		{"id": 1, "type": "cylinder", "name": "Crown", "p": {"pos": [0, 0.02, 0], "size": [0.34, 0.2, 0.34], "c": 1}, "sup": false},
		{"id": 2, "type": "cylinder", "name": "Brim", "p": {"pos": [0, -0.08, 0], "size": [0.62, 0.03, 0.62], "c": 2}, "sup": false},
		{"id": 3, "type": "sphere", "name": "Button", "p": {"pos": [0, 0.14, 0], "size": [0.06, 0.06, 0.06], "c": 3}, "sup": false}]}
	ui.wardrobe.wear_recipe(recipe, "Tilted bowler", "head_top")
	await _snap("wear", 50)

func _s_store() -> void:
	ui.wardrobe.visible = false
	ui.store.open("mine")
	ui.store.selected = _made_hex
	ui.store._mark()
	await _snap("store_item", 80)
	ui.store.open("builtin")
	ui.store.selected = ""
	ui.store._mark()
	await _snap("store_starter", 80)
	ui.store.close_screen()

func _fake(id: int, pname: String, pos: Vector3, o: Outfit) -> void:
	var p := PlayerInfo.new()
	p.id = id; p.name = pname; p.team = 0; p.alive = true; p.ready = true; p.alias = "alias%d" % id
	Game.players[id] = p
	WardrobeHub.looks[id] = {"bytes": o.to_bytes(), "outfit": o}
	var rp := RemotePlayer.new(id)
	Game.world.players.add_child(rp)
	rp.reset(pos, PI * 0.95)

func _s_lineup() -> void:
	ui.wardrobe.visible = false
	ui.hud.visible = false
	var base := Game.me().position
	for i in 16:
		var o := U.look(i)
		var cap_key := Wardrobe.keep(C.sample_item("Lineup cap %d" % i)) if i % 4 == 0 else PackedByteArray()
		if cap_key.size() == 32 and o.acc_at(Wardrobe.point_index("head_top")).size() < 3 and not o.custom_keys().has(Wardrobe.hex(cap_key)):
			var a := Outfit.Acc.new(); a.key = cap_key; a.point = Wardrobe.point_index("head_top"); o.acc.append(a)
		_fake(300 + i, "Player%d" % i, base + Vector3(-5.0 + (i % 8) * 1.4, 0, -3.5 - 2.4 * (i / 8)), o)
	var cam := Camera3D.new(); Game.world.add_child(cam)
	cam.global_position = base + Vector3(0, 2.4, 2.5)
	cam.look_at(base + Vector3(0, 1.0, -5.0))
	cam.fov = 55.0; cam.current = true
	await _snap("lineup16", 240)

func _s_inspect() -> void:
	var o := _look_a()
	var cap := Outfit.Acc.new(); cap.key = _made_hex.hex_decode(); cap.point = Wardrobe.point_index("head_top"); o.acc.append(cap)
	_acc(o, "back_cape", "back")
	WardrobeHub.looks[300] = {"bytes": o.to_bytes(), "outfit": o}
	ui.wardrobe.visible = false
	ui.wardrobe.open("Store")
	ui.wardrobe.inspect(300)
	await _snap("inspect", 80)
