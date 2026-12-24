extends Node
## Polish wave 8, team hold (Barricade and Flood): spawns keep apart, a name tag that is near fades out, the first wave of Barricade is announced while building
## (a card, gate marks on the screen and in the world), Flood teaches the raft and warns about the sea. Two runs with the real interface:
##   APPDATA=<fresh folder> ./gd run -- --host --map=town --mode=barricade --port=P --no-save --no-first-run --test=res://tests/pl2h_hold.gd
##   APPDATA=<fresh folder> ./gd run -- --host --map=tidewater --mode=flood --port=P --no-save --no-first-run --test=res://tests/pl2h_hold.gd
var fails := 0
var mode: RoundMode
var s: GameScreen

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl2h_hold] ", "ok   " if ok else "FAIL ", what)

func _find(root: Node, cls: String) -> Node:
	for n in root.find_children("*", "", true, false): if n.get_script() != null and (n.get_script() as Script).get_global_name() == cls: return n
	return null

func _fake(i: int) -> PlayerInfo:
	var p := PlayerInfo.new()
	p.id = 3101 + i; p.name = ["Ada", "Bolt", "Cleo", "Dax", "Eli"][i % 5]; p.uid = "pl2hbot%d" % i; p.alias = "pl2halias%d" % i
	Game.players[p.id] = p
	Game._enter(p)
	return p

func _ready() -> void:
	get_tree().create_timer(110.0).timeout.connect(func(): print("[pl2h_hold] FAIL timeout"); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[pl2h_hold] FAIL not an isolated data folder"); get_tree().quit(1); return
	await get_tree().create_timer(10.0).timeout
	mode = Game.world.mode as RoundMode
	s = GameScreen.current
	check(s != null and mode != null, "the screen and the mode exist (%s)" % mode.id)
	var bots: Array[PlayerInfo] = []
	for i in 4: bots.append(_fake(i))
	var tries := 0
	while mode.phase != GameMode.Phase.BUILD and tries < 600: tries += 1; await get_tree().create_timer(0.1).timeout   # the round start moves everybody: measure after it
	check(mode.phase == GameMode.Phase.BUILD, "the build phase begins")
	await get_tree().create_timer(1.5).timeout
	_spawns(bots)
	await _tags(bots)
	if mode.id == "barricade": await _barricade()
	else: await _flood()
	print("[pl2h_hold] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(0 if fails == 0 else 1)

## Five players spawned one after the other: none inside another, none within sight at arm's length (3 m apart at least, over many draws).
func _spawns(bots: Array[PlayerInfo]) -> void:
	var all: Array[PlayerInfo] = [Game.me()]
	all.append_array(bots)
	var worst := 99.0
	var off := 0
	var keep: Dictionary = {}
	for p: PlayerInfo in all: keep[p.id] = p.position
	for round_i in 60:
		for p: PlayerInfo in all: p.alive = false; p.position = Vector3(500, 0, 500)
		var pts: Array[Vector3] = []
		for p: PlayerInfo in all:
			var xf := mode.pick_spawn(p)
			p.position = xf.origin; p.alive = true
			pts.append(xf.origin)
			if mode.id == "barricade" and absf(xf.origin.y - mode.beacon.y) > 1.2: off += 1
		for i in pts.size(): for j in range(i + 1, pts.size()): worst = minf(worst, Vector2(pts[i].x - pts[j].x, pts[i].z - pts[j].z).length())
	var want := 3.0 if mode.id == "barricade" else 1.4   # Flood: crew mates stand side by side on their boatyard, 1.5 m apart, facing the sea
	check(worst >= want, "five players spawn at least %.1f m apart (closest pair over 60 draws: %.1f m)" % [want, worst])
	if mode.id == "barricade": check(off == 0, "nobody spawns on a lamp pillar or a roof, 1.2 m off the Beacon's level (%d of 300)" % off)
	for p: PlayerInfo in all: p.position = keep[p.id]; p.alive = true

## A tag beside the camera fills the screen with its outline: within 2.2 m it fades out, farther it stays.
func _tags(bots: Array[PlayerInfo]) -> void:
	var w: World = Game.world
	var cam := w.players.camera()
	check(cam != null, "there is a camera")
	if cam == null: return
	var p := bots[0]
	var fwd := -cam.global_transform.basis.z; fwd.y = 0.0
	var far: Vector3 = cam.global_position + Vector3(0, -1.6, 0) + fwd.normalized() * 8.0   # the way the camera looks: open ground, nothing in between
	var rp := w.players.node_of(p.id) as RemotePlayer   # a fake player gets no snapshots: the node is moved by hand
	check(rp != null, "the other player is drawn")
	if rp == null: return
	p.position = far; rp.reset(far, 0.0)
	await get_tree().create_timer(1.2).timeout
	var tg := _find(get_tree().root, "TagCover")
	check(rp.avatar.tag_alpha > 0.9, "a name tag 8 m away is shown (alpha %.2f, goal %.1f, covered %s, %.1f m)" % [rp.avatar.tag_alpha, rp.avatar.tag_goal, str(tg.covered.get(p.id)) if tg != null else "no TagCover", cam.global_position.distance_to(rp.global_position)])
	var near := cam.global_position + Vector3(0.4, -1.6, 0.2)
	p.position = near; rp.reset(near, 0.0)
	await get_tree().create_timer(1.2).timeout
	check(rp.avatar.tag_alpha < 0.1, "a name tag at 0.4 m is gone (%.2f)" % rp.avatar.tag_alpha)
	p.position = Vector3(500, 20, 500); rp.reset(p.position, 0.0)

func _barricade() -> void:
	var m: Node = mode
	check(m._layout_done, "the layout is done")
	for g: Vector3 in m.gates: check(Game.world.npcs.path_exists(g, m.beacon), "a way from gate %s to the Beacon" % str(g))
	# the first wave is announced while building: its gates are picked, the card says so, the marks are drawn
	var tries := 0
	check(not m.next_gates.is_empty(), "the gates of wave 1 are picked while building: %s" % str(m.next_gates))
	check(s.has_card("barricade"), "a card of the screen tells the first wave's gates")
	check(s.card_says("Wave 1 comes from gate"), "and it names them")
	var z := _find(get_tree().root, "ZUi")
	check(z != null and z._marks != null, "the gate marks exist on the screen")
	# no card of a lone head before the gates are picked (the warm-up), and the marks stay in the free middle of the view
	var bar_keep: Dictionary = z._bar.duplicate(true)
	z._bar.next = []; z._bar.sub = "setup"; z._refresh_card()
	check(not s.has_card("barricade"), "no BUILD card while the gates are not picked")
	z._bar = bar_keep; z._refresh_card()
	check(s.has_card("barricade"), "and the card is back when they are")
	var sz := Vector2(1920, 1080)
	var inside := true
	for pt in [Vector2(960, 20), Vector2(960, 1070), Vector2(5, 540), Vector2(1900, 300), Vector2(960, 540), Vector2(10, 10)]:
		for behind in [false, true]:
			var q: Vector2 = ZUi.GateMarks.place(pt, behind, sz)
			if q.y < sz.y * 0.37 or q.y > sz.y * 0.79 or q.x < sz.x * 0.24 or q.x > sz.x * 0.76: inside = false; print("[pl2h_hold] mark ", pt, " behind ", behind, " -> ", q)
	check(inside, "a gate mark is kept between 38 and 78 percent of the height (under the announcements, over the hint line)")
	var first_next: Array = m.next_gates.duplicate()
	mode.time_left = 0.2; mode.push_state()
	tries = 0
	while mode.phase != GameMode.Phase.PLAY and tries < 100: tries += 1; await get_tree().create_timer(0.1).timeout
	await get_tree().create_timer(0.5).timeout
	check(m.wave == 1 and m.active_gates.size() == first_next.size() and m.active_gates.all(func(g: int): return g in first_next), "wave 1 comes from the gates that were announced: %s" % str(m.active_gates))
	# the end of a wave with the Beacon low: the tick and the line
	m.beacon_hp = m.beacon_max * 0.2
	m._low_t = 0.0
	var before: int = m.sfx_log.count("countdown")
	await get_tree().create_timer(0.6).timeout
	check(m.sfx_log.count("countdown") > before and m._said.has("low1"), "a Beacon under a quarter ticks and says so")

func _flood() -> void:
	var tries := 0
	check(s.has_card("flood"), "a card of the screen says how to build a raft")
	mode.time_left = 0.2; mode.push_state()
	tries = 0
	while mode.phase != GameMode.Phase.PLAY and tries < 100: tries += 1; await get_tree().create_timer(0.1).timeout
	check(mode.phase == GameMode.Phase.PLAY, "play begins")
	check(not s.has_card("flood"), "the build card is gone in play")
	# the countdown before a rise: a number and a tick for each of the last three seconds
	var ticks: int = mode.sfx_log.count("countdown")
	mode.round_stage_t = 3.2
	await get_tree().create_timer(3.6).timeout
	check(mode.sfx_log.count("countdown") - ticks >= 3, "three ticks before the sea rises (%d)" % (mode.sfx_log.count("countdown") - ticks))
	check(mode.stage == 1, "and then it rises (stage %d)" % mode.stage)
