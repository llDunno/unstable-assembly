extends Node
## Yard, first launch then Continue (wave 8, team yard). Always run with an isolated data folder, one process per stage:
##   APPDATA=<fresh folder> ./gd run -- --no-vsync --first-launch --beacon=false --play-port=34516 --test=res://tests/p2y_continue.gd --stage=first
##   (same APPDATA, no --first-launch)  ... --stage=again
## first: the first Play puts the physgun in hand; the player picks the planks block (slot 2); the Yard board is built (guide clock moved);
##        a prop is added so the quick world is saved.
## again: Continue: the item in hand is the planks block (not grass); the Yard board is the same single board (not built twice) after the
##        guide's clock has passed minute 6 again; the first-launch line does not show.
var ui: Node
var fails := 0

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 80))).timeout.connect(func() -> void: print("[p2y-c] FAIL timeout"); get_tree().quit(1))
	ui = get_tree().get_first_node_in_group("ui_root")
	print("[p2y-c] data folder: ", OS.get_user_data_dir())
	if not "scratch" in OS.get_user_data_dir(): print("[p2y-c] FAIL not an isolated data folder"); get_tree().quit(1); return
	if str(Config.args.get("stage", "first")) == "first": await _first()
	else: await _again()
	print("[p2y-c] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[p2y-c] ", "ok   " if ok else "FAIL ", what)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _in_game(t := 60.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while (ui.state != "game" or Game.world == null or Game.world.players.local == null) and Time.get_ticks_msec() - t0 < t * 1000.0: await get_tree().process_frame
	return ui.state == "game"

func _boards(w: World) -> int:
	var n := 0
	for p: Prop in w.props.props.values():
		if p.def_id == "gadget_screen" and Vector2(p.global_position.x - 57.5, p.global_position.z - 63.0).length() < 0.6: n += 1
	return n

func _first() -> void:
	check(await _in_game(), "the Yard loaded")
	await _wait(2.0)
	var w: World = Game.world
	check(Game.item() == "tool:physgun", "first launch: physgun in hand (%s)" % Game.item())
	Game.select(1)   # a newcomer picks the second block
	await _wait(2.0)   # the choice rests, then it is written
	check(Config.setting("last_item", "") == "block:planks", "the choice is remembered (%s)" % str(Config.setting("last_item", "")))
	var g: YardGuide = w.get_node("YardGuide")
	g._t = YardGuide.TIP_SKYSTACK + 1.0
	await _wait(1.0)
	check(_boards(w) == 1, "the offer at minute 6 built one board (%d)" % _boards(w))
	w.props.spawn("kitchen_crate", Transform3D(Basis(), w.players.local.global_position + Vector3(0, 1.0, -2.0)), 1)
	await _wait(0.3)
	Game.services._quick_t = Services.QUICK_EVERY - 0.2
	await _wait(1.8)
	var last: Variant = Config.setting("last_world", {})
	check(last is Dictionary and not (last as Dictionary).is_empty(), "the quick world is noted")

func _again() -> void:
	await _wait(2.0)
	check(ui.state == "menu", "second launch shows the menu (%s)" % ui.state)
	ui._continue()
	check(await _in_game(), "Continue loaded the world")
	await _wait(2.0)
	var w: World = Game.world
	check(Game.item() == "block:planks", "the item in hand is the one chosen last time (%s)" % Game.item())
	check(not ui.first_hint.is_live(), "no first-launch line on a returning visit")
	check(_boards(w) == 1, "the board of the earlier visit is there once (%d)" % _boards(w))
	var g: YardGuide = w.get_node("YardGuide")
	g._t = YardGuide.TIP_SKYSTACK + 1.0
	await _wait(1.5)
	check(_boards(w) == 1, "after minute 6 again it is still one board (%d)" % _boards(w))
	Config.set_setting("last_item", "tool:nothing")   # an item that is gone: the physgun comes
	Game.select(0)
	ui._to_menu(); await _wait(0.5)
	ui._continue()
	check(await _in_game(), "Continue again")
	await _wait(2.0)
	check(Game.item() == "tool:physgun", "an item that no longer exists gives the physgun (%s)" % Game.item())
