extends Node
## Polish wave 1 (ui) repair: the panels of Barricade and Flood sit in the slots of the GameScreen, so they cannot lie over the banner, the
## announcements or the end panel, and the lower row (hotbar, health) stays on the screen. Two runs, with the real interface:
##   APPDATA=<fresh folder> ./gd run -- --host --map=town --mode=barricade --port=34204 --no-save --no-first-run --test=res://tests/pl1u_modes.gd
##   APPDATA=<fresh folder> ./gd run -- --host --map=tidewater --mode=flood --port=34205 --no-save --no-first-run --test=res://tests/pl1u_modes.gd
## (headless windows are 1600 px high: the checks compare slots with each other and with the screen, not with a fixed resolution)
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl1u_modes] ", "ok   " if ok else "FAIL ", what)

func _find(root: Node, cls: String) -> Node:
	for n in root.find_children("*", "", true, false): if n.get_script() != null and (n.get_script() as Script).get_global_name() == cls: return n
	return null

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): print("[pl1u_modes] FAIL timeout"); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[pl1u_modes] FAIL not an isolated data folder"); get_tree().quit(1); return
	var mode := str(Config.args.get("mode", ""))
	await get_tree().create_timer(10.0).timeout
	var s := GameScreen.current
	check(s != null, "the screen exists")
	if s == null: get_tree().quit(1); return
	if mode == "barricade":
		var z := _find(get_tree().root, "ZUi")
		check(z != null, "the Barricade screen is up")
		if z != null:
			check(s.is_ancestor_of(z._beacon_box) and s.is_ancestor_of(z._team) and s.is_ancestor_of(z._coins), "Beacon bar, team and wallet are in slots of the screen")   # the wave itself is a card of the screen (m1's version)
			check(not z._root.is_ancestor_of(z._beacon_box), "and no longer anchored in the layer of their own")
	elif mode == "flood":
		var f := _find(get_tree().root, "FloodHud")
		check(f != null, "the Flood screen is up")
		if f != null:
			check(f._top != null and s.is_ancestor_of(f._top) and s.is_ancestor_of(f._crews) and s.is_ancestor_of(f._gauge_c), "stage line, crews and sea gauge are in slots of the screen")
	var r := Rect2(Vector2.ZERO, s.size)
	check(s._frame.size.y <= s.size.y + 0.5 and s._frame.size.x <= s.size.x + 0.5, "the frame is no bigger than the screen (%s on %s)" % [str(s._frame.size), str(s.size)])
	var hb: Control = s.slot("hotbar")
	if hb.is_visible_in_tree() and hb.get_child_count() > 0: check(r.grow(1.0).encloses(hb.get_global_rect()), "the hotbar is on the screen: %s" % str(hb.get_global_rect()))
	# no two filled slots overlap
	var names := ["banner", "score", "card", "announce", "warn", "left", "right", "hint", "hotbar", "feed"]
	var rects := {}
	for n: String in names:
		var c: Control = s.slot(n)
		if c.is_visible_in_tree() and c.size.x > 1.0 and c.size.y > 1.0 and c.get_children().any(func(k: Node) -> bool: return k is Control and (k as Control).visible): rects[n] = c.get_global_rect()
	var bad := []
	var keys := rects.keys()
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var inter: Rect2 = (rects[keys[i]] as Rect2).intersection(rects[keys[j]])
			if inter.size.x > 1.0 and inter.size.y > 1.0: bad.append("%s/%s" % [keys[i], keys[j]])
	check(bad.is_empty(), "no two slots overlap %s" % str(bad))
	# an announcement and a toast while the panels are up still leave the frame alone
	s.say("Wave 2 is coming and it is bigger than the last one", Color.WHITE, 3.0, 2)
	for i in 20: await get_tree().process_frame
	check(s._frame.size.y <= s.size.y + 0.5, "an announcement does not stretch the frame")
	print("[pl1u_modes] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(0 if fails == 0 else 1)
