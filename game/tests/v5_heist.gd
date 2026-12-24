extends Node
## Team V5: Heist Night through the real mode on a listen host with three more players (two teams of two): team balance, who may build where (reserved
## ways, bedrock, other vault), the sealing rule (a tomb of obsidian is opened by a breach, an open vault is left alone), gadgets frozen, the ready count, the
## attack rules (dig scale, planks and ladders only), touching the core ends the break-in and swaps the roles, a vault that holds beats one that was cracked,
## a late joiner and a team that leaves.
## ./gd run -- --host --map=vault_row --mode=heist --port=33724 --no-ui --no-save --test=res://tests/v5_heist.gd
const T := preload("res://tests/b_util.gd")
var w: World
var m: HeistMode
var ps: Array[PlayerInfo] = []

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "v5_heist"))
	await get_tree().process_frame
	w = Game.world; m = w.mode as HeistMode
	ps.append(Game.players[1])
	for i in 3:
		var p := PlayerInfo.new(); p.id = 41 + i; p.name = "Mate%d" % (i + 1); p.alias = "mate%d" % (i + 1); p.ready = true; p.alive = true; Game.players[p.id] = p; ps.append(p)
		m.joined(p)
	T.ok(m.min_players() == 2 and m.uses_teams() and m.build_seconds() == 480.0, "two teams, eight minutes to build")
	T.ok(m.members(1).size() == 2 and m.members(2).size() == 2, "four players: two and two (%d, %d)" % [m.members(1).size(), m.members(2).size()])
	m.force_phase(GameMode.Phase.BUILD)
	await get_tree().process_frame
	T.ok(m.stage == "build" and ps.all(func(p: PlayerInfo): return HeistLayout.point_inside(p.team, p.position)), "everybody starts inside the vault of their own team")
	_build_rules()
	await _flow()
	T.finish(get_tree(), "v5_heist")

func _build_rules() -> void:
	var red := m.members(1)[0] as PlayerInfo
	var v := HeistLayout.interior_min(1)
	var blue_cell := HeistLayout.interior_min(2) + Vector3i(4, 2, 4)
	T.ok(m.rule_can_edit_block(red, v + Vector3i(5, 1, 5), Registry.block_id("metal")), "a defender builds inside the own vault")
	T.ok(not m.rule_can_edit_block(red, blue_cell, Registry.block_id("metal")), "not in the other vault")
	T.ok(not m.rule_can_edit_block(red, HeistLayout.core_min(1) + Vector3i(-1, 0, 2), Registry.block_id("metal")), "not in the shell around the core")
	T.ok(not m.rule_can_edit_block(red, Vector3i(HeistLayout.gate_x(1), 5, HeistLayout.vault_min(1).z + 29), Registry.block_id("metal")), "not on the way from the gate")
	T.ok(not m.rule_can_edit_block(red, v + Vector3i(5, 1, 5), Registry.block_id("bedrock")) and not m.rule_can_edit_block(red, v + Vector3i(5, 1, 5), Registry.block_id("core_red")), "no bedrock and no cores to place")
	T.ok(not m.rule_can_edit_block(red, Vector3i(v.x + 3, HeistLayout.FLOOR_Y, v.z + 3), 0) and not m.rule_can_edit_block(red, Vector3i(v.x + 3, HeistLayout.WALL_TOP, v.z - 1), 0), "the floor and the wall stay")
	T.ok(m.rule_can_spawn_prop(red, "proto_box_a", Vector3(v.x + 6, 6, v.z + 10)) and not m.rule_can_spawn_prop(red, "proto_box_a", Vector3(HeistLayout.interior_min(2).x + 5, 6, v.z + 10)), "props only inside the own vault")
	var gx := HeistLayout.gate_x(1)
	T.ok(not m.rule_can_spawn_prop(red, "city_base", Vector3(gx + 4.5, 8, v.z + 29)) and m.rule_can_spawn_prop(red, "proto_box_a", Vector3(gx + 4.5, 8, v.z + 29)), "a big prop may not overlap the reserved way, a small one beside it may")
	T.ok(m.get_loadout(red).has("tool:wire") and not m.get_loadout(red).has("weapon:blaster") and not m.rule_can_use_weapon(red), "defenders get tools, wires and blocks, no weapon")
	T.ok(m.dig_scale() == 0.0, "building is instant (no dig delay)")

func _tomb(team: int) -> void:
	var a := HeistLayout.interior_min(team); var b := HeistLayout.interior_max(team)
	for y in range(a.y, b.y + 1):
		for z in range(a.z, b.z + 1):
			for x in range(a.x, b.x + 1):
				var c := Vector3i(x, y, z)
				if not HeistLayout.reserved(team, c): w.voxels.set_block(c, Registry.block_id("obsidian"))

func _flow() -> void:
	# the red team fills its vault with obsidian, the blue team leaves its vault empty and wires a door
	_tomb(1)
	var door := w.props.spawn("gadget_door", Transform3D(Basis(), Vector3(HeistLayout.interior_min(2).x + 8, 7, HeistLayout.interior_min(2).z + 12)), m.members(2)[0].id, false)
	T.ok(door != null and not door.user_frozen, "a gadget door stands in the blue vault")
	# Integration (V0): logic blocks, a drive wheel and a control seat in the vault
	var vb := HeistLayout.interior_min(2)
	var lbcell := vb + Vector3i(10, 1, 10)
	T.ok(m.rule_can_edit_block(m.members(2)[0], lbcell, LbDefs.id_for(LbDefs.SWITCH)) and m.rule_can_edit_block(m.members(2)[0], lbcell, LbDefs.id_for(LbDefs.AND, 2)), "signal blocks can be built in the own vault")
	w.voxels.set_block(lbcell, LbDefs.id_for(LbDefs.SWITCH), 0)
	var wheel := w.props.spawn("gadget_wheel", Transform3D(Basis(), Vector3(vb.x + 12, 7, vb.z + 12)), m.members(2)[0].id, false)
	var seat := w.props.spawn("gadget_controlseat", Transform3D(Basis(), Vector3(vb.x + 14, 7, vb.z + 12)), m.members(2)[0].id, false)
	T.ok(wheel != null and seat != null and not wheel.user_frozen, "a wheel and a control seat stand in the blue vault")
	var before := HeistRules.assess(w, 1, HeistMode.DIG_SCALE)
	var empty := HeistRules.assess(w, 2, HeistMode.DIG_SCALE)
	T.ok(before.found and before.cost > attack_limit(), "the tomb needs %.0f s of digging, more than the %.0f s allowed" % [before.cost, attack_limit()])
	T.ok(empty.found and empty.cost < 12.0 and empty.blocks == 0, "an empty vault is a walk of %.1f s" % empty.cost)
	m.force_phase(GameMode.Phase.PLAY)
	T.ok(m.stage == "sealing", "the inspector comes first, one vault per tick")
	var ticks := 0; var worst := 0.0
	while m.stage == "sealing" and ticks < 400:
		var t0 := Time.get_ticks_usec(); m.tick(0.05); worst = maxf(worst, float(Time.get_ticks_usec() - t0) / 1000.0); ticks += 1
	T.ok(m.stage == "ready" and ticks > 2, "the inspector worked in %d slices" % ticks)
	T.ok(worst < 40.0, "no inspector slice stalls the server (worst %.1f ms, the full check took about 100 ms)" % worst)
	T.ok(m.sealed[1].breached and m.sealed[1].removed > 10, "the sealing rule cut a breach into the tomb (%d blocks)" % int(m.sealed[1].removed))
	T.ok(not m.sealed[2].breached, "and left the open vault alone")
	var after := HeistRules.assess(w, 1, HeistMode.DIG_SCALE)
	T.ok(after.cost <= attack_limit(), "after the breach the way costs %.1f s" % after.cost)
	T.ok(door.user_frozen, "gadgets are frozen in place for the break-in")
	T.ok(not wheel.user_frozen and not seat.user_frozen, "wheels and control seats stay free to move (a defender's machine can run)")
	T.ok(LbDefs.kind(w.voxels.get_block(lbcell)) == LbDefs.SWITCH, "the signal block of the vault is still there")
	T.ok(m.stage == "ready" and m.attackers == 1 and m.target() == 2 and m.phase == GameMode.Phase.PLAY, "the first break-in: red attacks the blue vault")
	var reds := m.members(1); var blues := m.members(2)
	T.ok(reds.all(func(p: PlayerInfo): return p.position.z > HeistLayout.vault_min(2).z + HeistLayout.SIZE and absf(p.position.x - HeistLayout.gate_x(2)) < 6.0), "the attackers wait in the yard in front of the gate")
	T.ok(blues.all(func(p: PlayerInfo): return p.position.y >= HeistLayout.DECK_Y + 0.9 and HeistLayout.point_inside(2, Vector3(p.position.x, 10, p.position.z))), "the defenders watch from the balcony over the vault")
	var att := reds[0] as PlayerInfo
	T.ok(not m.rule_can_edit_block(att, HeistLayout.interior_min(2) + Vector3i(3, 1, 3), 0), "no digging while the count runs")
	for n in 110: m.tick(0.05)
	T.ok(m.stage == "attack", "after five seconds the break-in starts")
	var wall := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(HeistLayout.interior_min(2).x + 12, 7, HeistLayout.interior_min(2).z + 12)), blues[0].id, false)
	w.props.set_user_frozen(wall, true)
	T.ok(m.rule_can_use_tool(att, "physgun", wall), "a frozen prop wall can be grabbed (and is freed by the grab)")
	T.ok(not m.rule_can_use_tool(att, "physgun", wheel) and not m.rule_can_use_tool(att, "physgun", seat), "attackers cannot grab a wheel or a seat")
	T.ok(not m.rule_can_use_tool(att, "physgun", door) and not m.rule_can_use_tool(att, "gravgun", wall), "frozen gadgets stay where the owners put them, and only the physgun works")
	var cell := HeistLayout.interior_min(2) + Vector3i(3, 1, 3)
	w.voxels.set_block(cell, Registry.block_id("brick"))
	T.ok(m.dig_scale() == HeistMode.DIG_SCALE and Dig.seconds(w, Registry.block_id("obsidian")) > 4.0, "digging takes time (obsidian %.1f s)" % Dig.seconds(w, Registry.block_id("obsidian")))
	T.ok(m.rule_can_edit_block(att, cell, 0) and m.rule_can_edit_block(att, cell + Vector3i(1, 0, 0), Registry.block_id("planks")) and m.rule_can_edit_block(att, cell + Vector3i(1, 0, 0), Registry.block_id("ladder")), "attackers dig and place planks and ladders")
	T.ok(not m.rule_can_edit_block(att, cell + Vector3i(1, 0, 0), Registry.block_id("tnt")) and not m.rule_can_edit_block(att, HeistLayout.interior_min(1) + Vector3i(3, 1, 3), 0), "no other blocks, and not in their own vault")
	T.ok(not m.rule_can_edit_block(blues[0], cell, 0) and not m.rule_can_use_tool(blues[0], "physgun", null), "defenders can do nothing now")
	var on_sw := LbDefs.id_for(LbDefs.SWITCH, 0, true)
	T.ok(m.can_flip_switch(att, lbcell, on_sw) and m.can_flip_switch(blues[0], lbcell, on_sw), "break-in: a switch in the vault may be used by both teams (not an edit: %s)" % str(m.rule_can_edit_block(blues[0], lbcell, on_sw)))
	T.ok(not m.can_flip_switch(att, HeistLayout.interior_min(1) + Vector3i(10, 1, 10), on_sw), "but not a switch in the attackers' own vault")
	var sp := w.players.server_player(att.id)
	T.ok(not m.can_edit_block(att, lbcell, on_sw) and not m.can_edit_block(blues[0], lbcell, 0), "and the block rules are unchanged (a switch is no block to place, defenders do not dig)")
	var hit := {"kind": "block", "cell": lbcell}
	var keep_pos := att.position
	att.position = Vector3(lbcell) + Vector3(0.5, 0.2, 2.5)
	var used := w.lblocks.on_use(att, hit)
	T.ok(used and LbDefs.is_on(w.voxels.get_block(lbcell)), "E on the switch during the break-in flips it on the server (sp %s)" % str(sp != null))
	att.position = keep_pos
	T.ok(m.get_loadout(att) == ["tool:physgun", "block:planks", "block:ladder"] and not m.rule_can_damage(att, blues[0]) and m.rule_can_damage(null, att), "attackers carry planks, ladders and a physgun and cannot hurt anybody; falls hurt")
	var late := PlayerInfo.new(); late.id = 50; late.name = "Late"; late.ready = true; late.alive = true; Game.players[50] = late
	m.joined(late); m.on_player_spawned(late)
	T.ok(late.team in [1, 2] and m.members(late.team).size() == 3 or m.members(1).size() + m.members(2).size() == 5, "a late joiner is given a team")
	Game.players.erase(50)
	# red walks to the core: the time is taken, the roles swap
	att.position = HeistLayout.core_center(2) + Vector3(0, -0.9, 1.6)
	m.tick(0.05)
	T.ok(float(m.times[1]) >= 0.0 and m.stage == "ready" and m.attackers == 2, "touching the core ends the break-in (%.1f s) and blue attacks next" % float(m.times[1]))
	T.ok(m.team_scores[1] >= 100, "the thieves score for the crack (%d)" % m.team_scores[1])
	for n in 110: m.tick(0.05)
	T.ok(m.stage == "attack", "second break-in running")
	m.time_up()
	T.ok(m.phase == GameMode.Phase.END, "the second time runs out: the round is over")
	T.ok(m.result.title == "Red team wins" and m.result.winners.size() == 2 and m.result.winners.all(func(i: int): return Game.players[i].team == 1), "red cracked it and blue did not: red wins (%s)" % str(m.result.title))
	T.ok(str(m.result.text).find("never got into") >= 0 and str(m.result.text).find("Vault architects") >= 0, "the result names the vault that held: %s" % m.result.text)
	T.ok(float(m.state().heist.times[0]) >= 0.0 and m.state().heist.has("core"), "the state carries the times and the core")
	# a second round: both vaults hold = dead heat; and a team that leaves
	m.phase = GameMode.Phase.PLAY; m.stage = "ready"; m.attackers = 1; m.times = {1: -1.0, 2: -1.0}
	m._finish()
	T.ok(m.result.title == "Dead heat" and m.result.winners.is_empty(), "two vaults that held: a dead heat")
	m.phase = GameMode.Phase.PLAY; m.stage = "attack"
	for p: PlayerInfo in m.members(2): Game.players.erase(p.id)
	m._check_t = 0.0
	m.tick(0.05)
	T.ok(m.phase == GameMode.Phase.END and m.result.title == "Red team wins", "a team that leaves loses: %s" % str(m.result.title))

func attack_limit() -> float: return m.attack_seconds() * HeistRules.LIMIT
