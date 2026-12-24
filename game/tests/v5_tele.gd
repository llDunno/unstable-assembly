extends Node
## Team V5: Build Telephone through the real mode on a listen host with three more players: the chains rotate so that nobody holds one twice, builds are
## captured and shown on the stage, typed names are cleaned and kept private until the reveal, a typing-off server offers ready-made names, a leaver does not
## stop the round, a late joiner only watches, and the end has a result with awards.
## ./gd run -- --host --map=whisper_hall --mode=telephone --port=33722 --no-ui --no-save --test=res://tests/v5_tele.gd
const T := preload("res://tests/b_util.gd")
var w: World
var m: TelephoneMode
var ps: Array[PlayerInfo] = []

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "v5_tele"))
	await get_tree().process_frame
	w = Game.world; m = w.mode as TelephoneMode
	ps.append(Game.players[1])
	for i in 3:
		var p := PlayerInfo.new(); p.id = 41 + i; p.name = "Mate%d" % (i + 1); p.alias = "mate%d" % (i + 1); p.ready = true; p.alive = true; Game.players[p.id] = p; ps.append(p)
		m.joined(p)
	T.ok(m.min_players() == 3 and not m.supports_solo(), "Build Telephone needs three players")
	T.ok(TelePrompts.draw(8).size() == 8 and TelePrompts.all().size() >= 40, "the prompt list is its own and long enough (%d)" % TelePrompts.all().size())
	m.force_phase(GameMode.Phase.PLAY)
	await get_tree().process_frame
	T.ok(m.stage == "build" and m.order.size() == 4 and m.steps_total == 4 and m.chains.size() == 4, "four players: four chains, four steps")
	_rotation()
	await _round()
	T.finish(get_tree(), "v5_tele")

func _rotation() -> void:
	T.ok(m.kind_of(m.steps_total - 1) == "name" and m.steps_total % 2 == 0, "every chain ends on a name (%d steps)" % m.steps_total)
	for c in 4:
		var seen := {}
		for s in m.steps_total: seen[m.holder(c, s)] = true
		T.ok(seen.size() == 4, "chain %d passes through four different hands" % c)
	for s in 4:
		var held := {}
		for c in 4: held[m.holder(c, s)] = true
		T.ok(held.size() == 4, "step %d: every player holds exactly one chain" % s)
	var prompts := m.chains.map(func(c: Dictionary): return c.prompt)
	T.ok(prompts.size() == 4 and prompts.duplicate().size() == 4 and _unique(prompts), "the four prompts are different")

func _unique(a: Array) -> bool:
	var d := {}
	for x in a: d[x] = true
	return d.size() == a.size()

func _build(p: PlayerInfo, tag: int) -> void:
	var i := m.plot_of(p.id)
	var o := TeleLayout.plot_min(i)
	T.ok(m.rule_can_edit_block(p, o + Vector3i(2, 0, 2), 3) and not m.rule_can_edit_block(p, TeleLayout.plot_min((i + 1) % 4) + Vector3i(2, 0, 2), 3), "%s may build in plot %d only" % [p.name, i])
	T.ok(m.rule_can_spawn_prop(p, "proto_box_a", Vector3(o.x + 4, 5.5, o.z + 4)) and not m.rule_can_spawn_prop(p, "proto_box_a", Vector3(64, 5.5, 64)), "%s may spawn props in the plot only" % p.name)
	for k in 3 + tag: w.voxels.set_block(o + Vector3i(2 + k, 0, 2), Registry.block_id("planks"))
	w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(o.x + 8.5, 5.6, o.z + 8.5)), p.id, false)

func _round() -> void:
	var step0_prompts := {}
	for p: PlayerInfo in ps: step0_prompts[p.id] = m._text_for(p.id, 0)
	T.ok(ps.all(func(p: PlayerInfo): return step0_prompts[p.id] == m.chains[m.chain_of(p.id, 0)].prompt), "step 0: every builder is told the prompt of their own chain")
	T.ok(not m.rule_loadout(ps[0]).is_empty() and m.rule_can_use_weapon(ps[0]) == false, "builders get tools and no weapon")
	for k in ps.size(): _build(ps[k], k)
	m._sv_done(ps[0].id, [w.session])
	T.ok(m.stage == "build" and m._done.size() == 1, "one builder done is not enough")
	for p: PlayerInfo in ps: m._sv_done(p.id, [w.session])
	T.ok(m.stage == "name" and m.step == 1, "everybody done: the naming step begins")
	T.ok(ps.all(func(p: PlayerInfo): return m.chains[m.chain_of(p.id, 1)].steps.size() == 1 and int(m.chains[m.chain_of(p.id, 1)].steps[0].blocks) >= 3), "every build was captured with its blocks")
	T.ok(m.chains[0].steps[0].props >= 1, "props are in the capture too (%d)" % m.chains[0].steps[0].props)
	T.ok(not m.rule_can_edit_block(ps[0], TeleLayout.plot_min(0) + Vector3i(2, 0, 2), 3), "nobody builds while naming")
	# names: one tries brackets, one is too short, one sends a pick (typing off for him), one does not answer
	var s1 := m.step
	var st0 := m.state()
	m._sv_submit(ps[0].id, [w.session, s1, "[b]a  nice  rocket[/b]", -1])
	T.ok(m._texts.get(ps[0].id, "") == "bnice  rocketb" or str(m._texts.get(ps[0].id, "")).find("[") < 0, "typed names go through the chat clean-up (%s)" % m._texts.get(ps[0].id, ""))
	m._sv_submit(ps[1].id, [w.session, s1, "x", -1])
	T.ok(not m._done.has(ps[1].id), "a name of one letter is refused")
	m._sv_submit(ps[1].id, [w.session, s1 + 5, "a long bridge", -1])
	T.ok(not m._done.has(ps[1].id), "a name for the wrong step is refused")
	m._sv_submit(ps[1].id, [w.session, s1, "a long bridge", -1])
	var json := JSON.stringify(m.state())
	T.ok(m._done.has(ps[1].id) and json.find("long bridge") < 0 and json.find("rocket") < 0, "names stay out of the mode state until the reveal")
	T.ok(st0.tele.stage == "name" and st0.tele.done >= 0, "the state tells how many are done")
	Config.args["telephone_typing"] = "false"
	m._sv_submit(ps[2].id, [w.session, s1, "typed anyway", -1])
	T.ok(not m._done.has(ps[2].id), "with typing off a typed name is refused")
	m._choices[ps[2].id] = ["a ferris wheel", "a duck"]
	m._sv_submit(ps[2].id, [w.session, s1, "", 9])
	T.ok(not m._done.has(ps[2].id), "a pick outside the offer is refused")
	m._sv_submit(ps[2].id, [w.session, s1, "", 1])
	T.ok(str(m._texts.get(ps[2].id)) == "a duck", "a ready-made name can be picked")
	Config.args.erase("telephone_typing")
	# a player leaves in the middle of the naming step: the others finish it
	var leaver := ps[3]
	Game.players.erase(leaver.id)
	m.on_player_leave(leaver)
	T.ok(m.stage == "build" and m.step == 2, "the leaver does not stop the round: the next build begins (stage %s step %d)" % [m.stage, m.step])
	var named := m.chains.map(func(c: Dictionary): return str(c.steps[1].text))
	T.ok(named.has("a long bridge") and named.has("a duck") and named.has("(left the game)"), "names: %s" % str(named))
	# step 2: every builder is told the name of their chain
	for p: PlayerInfo in ps.slice(0, 3):
		var c := m.chain_of(p.id, 2)
		T.ok(m._text_for(p.id, 2) == str(m.chains[c].steps[1].text), "%s is told the name from chain %d, not the prompt" % [p.name, c])
	# a late joiner only watches
	var late := PlayerInfo.new(); late.id = 50; late.name = "Late"; late.ready = true; late.alive = true; Game.players[50] = late
	m.joined(late); m.on_player_spawned(late)
	T.ok(not m.rule_can_edit_block(late, Vector3i(10, 5, 10), 3) and m.rule_loadout(late).is_empty() and not m.is_player(50), "a late joiner has no plot and builds nothing")
	for p: PlayerInfo in ps.slice(0, 3): _build(p, 1)
	for p: PlayerInfo in ps.slice(0, 3): m._sv_done(p.id, [w.session])
	T.ok(m.stage == "name" and m.step == 3, "step 3: naming again")
	for p: PlayerInfo in ps.slice(0, 3): m._sv_submit(p.id, [w.session, 3, "version %d of it" % p.id, -1])
	T.ok(m.stage == "reveal" and m._items.size() == 4 * (1 + 4), "the reveal lists the prompt, four steps for each of four chains (%d items)" % m._items.size())
	var shown_builds := 0
	var blocks_seen := false
	for n in m._items.size():
		var it: Dictionary = m._items[m._item]
		if it.kind == "build":
			shown_builds += 1
			var o := TeleLayout.stage_min()
			var any := false
			for z in range(o.z, o.z + 16): for x in range(o.x, o.x + 16): if w.voxels.get_block(Vector3i(x, 5, z)) != 0: any = true
			blocks_seen = blocks_seen or any
		var s := m.state()
		T.ok(s.tele.has("reveal") and s.tele.reveal.i == m._item, "reveal item %d is in the state" % m._item) if n < 3 else null
		m.time_up()
	T.ok(shown_builds == 8 and blocks_seen, "the builds appear on the stage when they are shown (%d builds)" % shown_builds)
	T.ok(m.phase == GameMode.Phase.END, "the reveal ends the round")
	T.ok(str(m.result.get("text", "")).find("Biggest chain") >= 0 and str(m.result.title) != "", "the result has awards: %s | %s" % [m.result.title, m.result.text])
	T.ok(ps[0].score > 0, "players score for their chains (%d)" % ps[0].score)
	T.ok(TelephoneMode.similarity("a rocket", "a rocket") == 1.0 and TelephoneMode.similarity("a rocket", "sad giraffe") < 0.3, "similarity: same line 1.0, other line low")
