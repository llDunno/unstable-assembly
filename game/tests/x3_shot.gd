extends Node
## X3 screenshots of the store. Needs a rendering run on the hidden desktop:
##   ./gd shot 100 -- --host --map=void --port=27821 --no-save --test=res://tests/x3_shot.gd [--shots=a,b]
## Writes shot_x3_<name>.png next to the work folder.
const U := preload("res://tests/x3_util.gd")
var ui: CanvasLayer
var _ids := {}

func _ready() -> void:
	get_tree().create_timer(95.0).timeout.connect(func(): print("[shot] timeout"); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	for _i in 8: await get_tree().process_frame
	while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
	await _setup()
	var names: PackedStringArray = str(Config.args.get("shots", "builtin,mine,server,added,bad,report,reports,settings,pause,menu")).split(",")
	for n in names: await call("_s_" + n)
	print("[shot] done")
	get_tree().quit(0)

func _snap(shot_name: String, frames := 10) -> void:
	for _i in frames: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://../shot_x3_%s.png" % shot_name)
	print("[shot] saved ", shot_shot(shot_name))

func shot_shot(n: String) -> String: return n

func _wait_thumbs(frames := 150) -> void:
	for _i in frames: await get_tree().process_frame

func _setup() -> void:
	MakerKey.create()
	Config.set_setting("maker_name", "Ada Works")
	var store: ItemStore = Game.share.store
	var hat := ItemCodec.from_variant(MakerKey.sign_item(U.hat1(), "Ada Works"))
	store.keep(hat, "made")
	_ids["hat"] = hat.id
	var plain := ItemCodec.from_variant(U.plain(3))
	_ids["plain"] = plain.id
	store.keep(plain, "made")
	var cone := ItemCodec.from_variant(MakerKey.sign_item(U.item("Party Cone", "head_top", [U.prim(1, "cone", [0, 0.08, 0], [0.34, 0.4, 0.34], 3), U.prim(2, "sphere", [0, 0.26, 0], [0.08, 0.08, 0.08], 24)]), "Ada Works"))
	store.keep(cone, "made")
	var third := ItemCodec.from_variant(U.item("Tall Pipe", "back", [U.prim(1, "cylinder", [0.2, 0, -0.1], [0.1, 0.9, 0.1], 49), U.prim(2, "cylinder", [-0.2, 0, -0.1], [0.1, 0.9, 0.1], 49), U.prim(3, "box", [0, 0.2, -0.1], [0.5, 0.06, 0.06], 52)]))
	store.keep(third, "made")
	_ids["third"] = third.id
	# two other players, so the server lists have something to show
	for i in 2:
		var p := PlayerInfo.new()
		p.id = 100 + i; p.name = ["Bolt", "Cleo"][i]; p.ready = true; p.alias = "x%d" % i
		Game.players[p.id] = p
	Game.me().name = "Robin"
	# the host shares and pins items
	var cl: ShareClient = Game.share.client
	for r in [hat, cone, third, plain]:
		cl.offer(r.id)
	for _i in 60: await get_tree().process_frame
	cl.pin(hat.id, true)
	cl.pin(cone.id, true)
	for _i in 30: await get_tree().process_frame
	Game.share.set_worn(third.id, true)
	for _i in 30: await get_tree().process_frame

func _first_builtin(item_name: String) -> String:
	for id in Game.share.store.builtin_ids(): if Game.share.store.info(id).item.name == item_name: return id
	return ""

func _s_builtin() -> void:
	ui.store.slot_filter = ""
	ui.store.open("builtin")
	ui.store.selected = _first_builtin("Hard Hat")
	ui.store._mark()
	await _wait_thumbs()
	await _snap("builtin", 20)
	ui.store.selected = _first_builtin("Backpack")
	ui.store._mark()
	await _snap("builtin_back", 30)

func _s_mine() -> void:
	ui.store.open("mine")
	ui.store.selected = _ids.hat
	ui.store._mark()
	await _wait_thumbs(90)
	await _snap("mine", 20)

func _s_server() -> void:
	ui.store.server_filter = 0
	ui.store.open("server")
	ui.store.selected = _ids.hat
	ui.store._mark()
	await _wait_thumbs(60)
	await _snap("server", 20)
	ui.store.server_filter = 1
	ui.store.selected = ""
	ui.store.open("server")
	await _wait_thumbs(40)
	await _snap("server_worn", 20)

func _s_added() -> void:
	ui.store.open("added")
	var code := ItemCodec.to_code(ItemCodec.from_variant(MakerKey.sign_item(U.item("Mystery Visor", "face", [U.prim(1, "box", [0, 0, 0.05], [0.34, 0.1, 0.06], 40), U.prim(2, "box", [0, 0, 0.0], [0.38, 0.03, 0.14], 56)]), "Dana Parts")).item)
	ui.store._stage(ItemCodec.from_code(code), "added")
	await _wait_thumbs(60)
	await get_tree().process_frame
	ui.store._code_edit.text = code
	await _snap("added", 20)

func _s_bad() -> void:
	ui.store.open("added")
	var d := U.hat1()
	d.recipe.features[0].p.size = [1.9, 0.2, 0.4]
	var r := ItemCodec.from_variant(d)
	ui.store._stage(r, "added")
	ui.store._code_edit.text = "W1:" + "Zm9v".repeat(12)
	await _snap("added_refused", 20)

func _s_report() -> void:
	ui.store.server_filter = 0
	ui.store.open("server")
	ui.store.selected = _ids.hat
	ui.store._reporting = true
	ui.store._mark()
	await _snap("report", 20)
	ui.store._reporting = false

func _s_reports() -> void:
	var rows: Array = [[_ids.plain.hex_decode(), "Plain 3", "K7QM", 2, 0b100100, false, false, "Bolt"], [_ids.third.hex_decode() if _ids.has("third") else _ids.hat.hex_decode(), "Tall Pipe", "", 1, 0b10000, false, false, "Cleo"]]
	ui.store.open("reports")
	for _i in 20: await get_tree().process_frame
	Game.share.client._cl_queue([rows])
	await _snap("reports", 20)

func _s_settings() -> void:
	ui.store.open("settings")
	await _snap("settings", 20)

func _s_menu() -> void:
	ui.store.close_screen()
	Game.leave("")
	await get_tree().process_frame
	await _snap("menu", 30)

func _s_pause() -> void:
	ui.store.close_screen()
	ui.pause.visible = true
	ui.pause.refresh()
	await _snap("pause", 20)
	ui.pause.visible = false
