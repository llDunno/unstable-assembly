extends Node
## Polish wave 1 (m2): no two panels of a mode's screen overlap and none is off the screen, in the real interface with the real mode running.
##   APPDATA=<fresh folder> ./gd run -- --host --map=<map> --mode=<mode> --port=<p> --no-save --no-first-run --out=<dir> --test=res://tests/pl1m_layout.gd
## (tests/pl1m_layout.sh runs the modes of this team). The window is made 1280x720 (interface 75, 100 and 150 %) and 1024x768 (150 %); at each size the
## panels in the slots of the screen (banner, score, cards, the big message, warnings, hint, hotbar, toasts, left and right rails, kill feed) are
## measured while the mode is in its build phase (if it has one) and in play, with the rule card and the start words up. Writes values.layout.<mode>.json:
## layout.<mode>.overlaps = the number of overlapping or outside rectangles over all sizes and stages (0 is the aim).
## Panels that stack never overlap, so the top of the screen is also measured: never two cards at once (a mode's step card replaces the rule card),
## and banner, score and cards (not the big message) end above TOP_STACK of the screen height (TOP_STACK_BIG at interface size 150 %, where the
## same stack is 1.5 times as tall): layout.<mode>.top_stack = the lowest such edge as a fraction of the height.
const SLOTS := ["banner", "score", "card", "announce", "warn", "hint", "hotbar", "toast", "left", "left_low", "right", "right_low", "feed"]
var mode: RoundMode
var values := {}
var fails := 0
var seen: Array = []
const TOP_STACK := 0.45       # heist build start was 50 % of a 720p picture
const TOP_STACK_BIG := 0.60
var top_worst := 0.0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl1m] ", "ok   " if ok else "FAIL ", what)

func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func() -> void: print("[pl1m] FAIL timeout"); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[pl1m] FAIL not an isolated data folder, refusing to go on"); get_tree().quit(1); return
	_run()

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _fake_players(n: int) -> void:
	for i in n:
		var p := PlayerInfo.new()
		p.id = 3001 + i; p.name = ["Ada", "Bolt", "Cleo", "Dax"][i % 4]; p.uid = "m2lay%d" % i; p.alias = "m2layalias%d" % i; p.ping = 20
		Game.players[p.id] = p
		Game._enter(p)

## Every visible panel in the slots of the screen, as name -> global rectangle.
func _rects() -> Dictionary:
	var s := GameScreen.current
	var r := {}
	for slot_name: String in SLOTS:
		var i := 0
		for c in s.slot(slot_name).get_children():
			if not (c is Control) or not (c as Control).is_visible_in_tree(): continue
			var rc := (c as Control).get_global_rect()
			if rc.size.x >= 1.0 and rc.size.y >= 1.0: r["%s%d" % [slot_name, i]] = rc
			i += 1
	return r

func _measure(tag: String, bounds: Rect2, scale: float) -> Array:
	var rects := _rects()
	var bad := []
	var keys := rects.keys()
	for k in keys: if not bounds.grow(1.0).encloses(rects[k]): bad.append("%s outside %s" % [k, str(rects[k])])
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var ra: Rect2 = rects[keys[i]]; var rb: Rect2 = rects[keys[j]]
			if ra.intersects(rb) and ra.intersection(rb).get_area() > 1.0: bad.append("%s overlaps %s" % [keys[i], keys[j]])
	var low := 0.0   # the lowest bottom edge of the stack under the banner
	var cards := 0
	for k in keys:
		if str(k).begins_with("banner") or str(k).begins_with("score") or str(k).begins_with("card"): low = maxf(low, (rects[k] as Rect2).end.y)
		if str(k).begins_with("card"): cards += 1
	if cards > 1: bad.append("%d cards at once" % cards)
	var frac := low / maxf(1.0, bounds.size.y)
	top_worst = maxf(top_worst, frac)
	if frac > (TOP_STACK_BIG if scale > 1.0 else TOP_STACK): bad.append("the banner, score and cards reach %.0f %% of the height" % (frac * 100.0))
	print("[pl1m] %s: %d panels %s, top stack to %.0f %%" % [tag, keys.size(), str(keys), frac * 100.0])
	return bad

func _sizes(stage: String) -> int:
	var total := 0
	var win := get_window()
	for spec in [[Vector2i(1280, 720), 1.0], [Vector2i(1280, 720), 1.5], [Vector2i(1280, 720), 0.75], [Vector2i(1024, 768), 1.5]]:   # the game stretches to 1600 x 900 logical pixels (16:9), the interface size scales that
		win.size = spec[0]; win.content_scale_factor = spec[1]
		for n in 8: await get_tree().process_frame
		var bounds := Rect2(Vector2.ZERO, GameScreen.current.size)   # what the screen really is after the window change
		print("[pl1m] window asked %s at %.2f: window %s, viewport %s, screen %s" % [str(spec[0]), spec[1], str(win.size), str(get_viewport().get_visible_rect().size), str(bounds.size)])
		var tag := "%s %dx%d at %d %%" % [stage, spec[0].x, spec[0].y, int(spec[1] * 100)]
		var bad := _measure(tag, bounds, spec[1])
		check(bad.is_empty(), "%s: nothing overlaps, nothing off the screen %s" % [tag, str(bad.slice(0, 3)) if not bad.is_empty() else ""])
		total += bad.size()
		var under := _marks_under_hud()
		check(under.is_empty(), "%s: no 3D mark shows through the top stack %s" % [tag, str(under)])
		total += under.size()
	win.size = Vector2i(1920, 1080); win.content_scale_factor = 1.0
	return total

## World marks that are visible although their screen point lies under the banner, a card, the message or the result (group "beacon_marks": the Beacon's name and diamond).
func _marks_under_hud() -> Array:
	var bad := []
	var cam := get_viewport().get_camera_3d()
	if cam == null: return bad
	for m in get_tree().get_nodes_in_group("beacon_marks"):
		var n := m as Node3D
		if n.is_visible_in_tree() and not cam.is_position_behind(n.global_position) and GameScreen.current.top_stack_covers(cam.unproject_position(n.global_position)): bad.append(str(n.name))
	return bad

## Runners that share the start pad stand at the camera: their heads must not fill the view (the Slipstream start picture), and show again when the camera is away.
func _heads(key: String) -> void:
	var c: SClient = mode.get("client")
	var cam: Camera3D = c.local().cam
	await get_tree().process_frame
	var seen_n := 0; var near_hidden := true
	for id: int in Game.players:
		var r := mode.world.players.node_of(id) as RemotePlayer
		if r != null and r.avatar != null: seen_n += 1; near_hidden = near_hidden and not r.avatar.visible
	check(seen_n > 0 and near_hidden, "%d runner(s) on the pad: heads at the camera are not drawn" % seen_n)
	var was: Vector3 = cam.global_position
	cam.global_position = was + Vector3(0, 6, 0); c._clear_heads()
	var far_shown := true
	for id: int in Game.players:
		var r := mode.world.players.node_of(id) as RemotePlayer
		if r != null and r.avatar != null: far_shown = far_shown and r.avatar.visible
	cam.global_position = was; c._clear_heads()
	check(far_shown, "runners away from the camera are drawn")
	values[key + "heads_clear"] = 1 if seen_n > 0 and near_hidden and far_shown else 0

func _run() -> void:
	await _until(func() -> bool: return Game.world != null and Game.world.mode != null and Game.me() != null and Game.me().ready and GameScreen.current != null, 40.0)
	mode = Game.world.mode as RoundMode
	var key := "layout.%s." % mode.id
	_fake_players(maxi(2, mode.min_players()) - Game.players.size() + 1)
	var total := 0
	if mode.has_rounds():
		if await _until(func() -> bool: return mode.phase == GameMode.Phase.BUILD, 40.0 if mode.build_seconds() > 0.0 else 0.1):
			await get_tree().create_timer(1.2).timeout
			total += await _sizes("build")
		check(await _until(func() -> bool: return mode.phase == GameMode.Phase.PLAY, 60.0), "play phase reached")
	await get_tree().create_timer(1.0).timeout
	total += await _sizes("play")
	values[key + "overlaps"] = total
	if mode.id == "slipstream": await _heads(key)
	values[key + "top_stack"] = snappedf(top_worst, 0.01)
	var out := str(Config.args.get("out", ""))
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		var f := FileAccess.open(out.path_join("values.layout.%s.json" % mode.id), FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(values, " "))
	print("[pl1m] ", "PASS" if fails == 0 else "FAIL (%d)" % fails, " layout ", mode.id)
	get_tree().quit(1 if fails else 0)
