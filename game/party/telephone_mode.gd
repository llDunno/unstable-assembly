class_name TelephoneMode
extends RoundMode
## Team V5, mode 28 Build Telephone. Everybody has a plot. Step 0: build the prompt you were given (90 s). Step 1: the next player stands in front of
## that build and names what they see (30 s). Step 2: the next builds that name, and so on; every chain passes through different hands, nobody sees the
## original prompt but the first builder. After the last step the audience line watches every chain on the stage: the prompt, each build, each name.
## Chain c at step s is held by order[(c + s) % N]. Steps: 4 (6 from six players), always ending on a name; at least three players. Late joiners watch and play the next round.
## Typed names go through the server's chat clean-up and its chat switch (a host who turned chat off, or `telephone_typing=false`, gets ready-made names
## to pick from instead); a name only travels to the next player and the reveal, never to the chat, and a player muted by a viewer shows as "(muted)".
## The phases are the usual ones; PLAY is cut into steps (time_up() moves on), so the round clock on the HUD always shows the step.
const NAME_SECONDS := 30.0
const REVEAL_SECONDS := 8.0
const MAX_NAME := 40
const CHOICES := 6

var order: Array[int] = []             ## the players of the round, plot i belongs to order[i]
var chains: Array[Dictionary] = []     ## {prompt, steps: [{kind, by, author, text, bp, blocks}]}
var steps_total := 0
var step := -1                         ## index of the step running
var stage := ""                        ## "build" | "name" | "reveal" | ""
var _done := {}                        ## peer -> true: finished this step
var _texts := {}                       ## peer -> the name sent
var _choices := {}                     ## peer -> the ready-made names offered this step
var _gone := {}                        ## peer -> true: left during the round
var _items: Array[Dictionary] = []     ## the reveal, in order
var _item := -1
var _skip := {}                        ## peer -> true: wants the next item of the reveal
# client copy of the state
var cs := {}
var cs_at := 0.0
var note := {}                         ## client: what to do now {step, kind, text, choices}

func title() -> String: return "Build Telephone"
func description() -> String: return "Build a prompt, the next player names what they see, the next builds that name. Watch what is left of the message."
func min_players() -> int: return 3
func build_seconds() -> float: return 0.0
func start_text() -> String: return ""   # the first step announces itself ("Build!")
func play_seconds() -> float: return build_len()
func rule_max_props() -> int: return 40
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return false
func rule_can_damage(_a: PlayerInfo, _v: PlayerInfo) -> bool: return false
func rule_respawn_delay(_p: PlayerInfo) -> float: return 1.0

static func build_len() -> float: return float(Config.sv("telephone_build_seconds", 90))
static func typing_on() -> bool: return bool(Config.sv("telephone_typing", true))

func setup_client() -> void:
	Net.on_server(PartyMsg.BT_SUBMIT, _sv_submit, [Proto.I, Proto.I, Proto.S, Proto.I], 3.0)
	Net.on_server(PartyMsg.BT_DONE, _sv_done, [Proto.I], 3.0)
	TeleClient.attach(self)

# --- who holds what ------------------------------------------------------------------------------------------
func plot_of(peer: int) -> int: return order.find(peer)
func holder(c: int, s: int) -> int: return order[(c + s) % order.size()] if not order.is_empty() else 0
func chain_of(peer: int, s: int) -> int:
	if order.is_empty(): return -1
	var i := order.find(peer)
	return -1 if i < 0 else posmod(i - s, order.size())
func is_player(peer: int) -> bool: return order.has(peer) and not _gone.has(peer)
func kind_of(s: int) -> String: return "build" if s % 2 == 0 else "name"

# --- rules --------------------------------------------------------------------------------------------------
func rule_can_edit_block(p: PlayerInfo, cell: Vector3i, _id: int) -> bool:
	return stage == "build" and is_player(p.id) and TeleLayout.cell_in_plot(plot_of(p.id), cell)

func rule_can_spawn_prop(p: PlayerInfo, _id: String, pos: Vector3) -> bool:
	return stage == "build" and is_player(p.id) and TeleLayout.in_plot(plot_of(p.id), pos)

func rule_can_use_tool(p: PlayerInfo, _tool: String, prop: Node) -> bool:
	if stage != "build" or not is_player(p.id): return false
	if prop is Prop: return (prop as Prop).owner_peer == p.id
	return true

func rule_loadout(p: PlayerInfo) -> Array:
	if stage != "build" or not is_player(p.id): return []
	return ["block:planks", "block:stone", "block:brick", "block:glass", "block:white", "tool:physgun", "tool:weld", "tool:remover", "tool:paint"]   # blocks first: the first slot is what a builder does

func pick_spawn(p: PlayerInfo) -> Transform3D:
	var i := plot_of(p.id)
	if stage == "build" and i >= 0: return TeleLayout.home_xf(i)
	if stage == "name" and i >= 0:
		var c := chain_of(p.id, step)
		var prev := plot_of(holder(c, step - 1))
		if prev >= 0: return TeleLayout.view_xf(prev)
	return TeleLayout.audience_xf(maxi(0, members().find(p)))

# --- joining and leaving -----------------------------------------------------------------------------------------
func spawned(p: PlayerInfo) -> void:
	Game.set_loadout(p, get_loadout(p))
	if is_player(p.id) and stage in ["build", "name"]: _send_note(p.id)

func left(p: PlayerInfo) -> void:
	if not order.has(p.id) or phase != Phase.PLAY or stage == "": return
	_gone[p.id] = true
	if order.filter(func(o: int): return not _gone.has(o)).size() < 2:
		end_round({"title": "Not enough players", "text": "The telephone line went quiet.", "winners": []}); return
	_check_done()

# --- the round -------------------------------------------------------------------------------------------------
func play_started() -> void:
	order.clear(); chains.clear(); _gone.clear(); _items.clear(); _item = -1
	var ms := members()
	ms.shuffle()
	for p: PlayerInfo in ms.slice(0, TeleLayout.MAX_PLOTS): order.append(p.id)
	steps_total = 6 if order.size() >= 6 else 4   # always even: every chain ends on a name
	var prompts := TelePrompts.draw(order.size())
	for c in order.size(): chains.append({"prompt": prompts[c], "steps": []})
	objective = "Build, name, build, name: pass it on"
	_begin_step(0)

## Where the work of every player ends up: blocks, props, welds are cut out of the plot as a blueprint.
func _capture(plot: int) -> Dictionary:
	var pids := []
	for pr: Prop in world.props.props.values():
		if is_instance_valid(pr) and TeleLayout.in_plot(plot, pr.global_position): pids.append(pr.pid)
	var r := Blueprint.capture(world, pids, TeleLayout.plot_min(plot), TeleLayout.plot_max(plot), 0)
	if not r.ok: return {}
	return r.bp

func _clear_area(lo: Vector3i, hi: Vector3i) -> void:
	for pr: Prop in world.props.props.values().duplicate():
		if is_instance_valid(pr) and pr.global_position.x >= lo.x and pr.global_position.x < hi.x + 1 and pr.global_position.y >= lo.y - 0.5 \
				and pr.global_position.y < hi.y + 1 and pr.global_position.z >= lo.z and pr.global_position.z < hi.z + 1:
			world.props.remove(pr.pid)
	for y in range(lo.y, hi.y + 1):
		for z in range(lo.z, hi.z + 1):
			for x in range(lo.x, hi.x + 1):
				var c := Vector3i(x, y, z)
				if world.voxels.get_block(c) != 0: world.voxels.set_block(c, 0)
	var rs := world.get_node_or_null("ReplayServer")   # clearing a plot is not "a big explosion": forget the count the replay server just made (its "allow" stays the server's setting)
	if rs != null: rs._removed = 0; rs._removed_sum = Vector3.ZERO

func _begin_step(s: int) -> void:
	step = s; stage = kind_of(s); _done.clear(); _texts.clear(); _choices.clear()
	if stage == "build":
		for i in order.size(): _clear_area(TeleLayout.plot_min(i), TeleLayout.plot_max(i))
		objective = "Build what you are told (step %d of %d)" % [s + 1, steps_total]
	else:
		objective = "Name what you see (step %d of %d)" % [s + 1, steps_total]
	for peer: int in order:
		var p: PlayerInfo = Game.players.get(peer)
		if p == null or _gone.has(peer): _done[peer] = true; continue
		var i := plot_of(peer)
		var c := chain_of(peer, s)
		if stage == "build": world.players.teleport(p, TeleLayout.home_xf(i))
		else:
			var prev := plot_of(holder(c, s - 1))
			world.players.teleport(p, TeleLayout.view_xf(prev))
			_choices[peer] = _offer(c)
		Game.set_loadout(p, get_loadout(p))
		_send_note(peer)
	for p: PlayerInfo in members(): if not order.has(p.id): world.players.teleport(p, TeleLayout.audience_xf(members().find(p)))
	set_phase(Phase.PLAY, build_len() if stage == "build" else NAME_SECONDS)
	Game.announce("Build!" if stage == "build" else "Name it!", Color(1, 0.8, 0.4), 1.5)
	_sfx("round_start")

## Ready-made names for a player who may not type: other prompts, never the real one of the chain.
func _offer(c: int) -> Array:
	var pool: Array = TelePrompts.all().duplicate()
	pool.erase(chains[c].prompt)
	pool.shuffle()
	return pool.slice(0, CHOICES)

func _text_for(peer: int, s: int) -> String:
	var c := chain_of(peer, s)
	if s == 0: return str(chains[c].prompt)
	var prev: Dictionary = chains[c].steps[s - 1]
	return str(prev.text)

func _send_note(peer: int) -> void:
	var text := ""
	var choices := []
	if stage == "build": text = _text_for(peer, step)
	elif stage == "name": choices = _choices.get(peer, []) if not _typing_ok(peer) else []
	Net.send(peer, PartyMsg.BT_NOTE, [world.session, step, stage, text, choices, _done.has(peer)])

func _typing_ok(peer: int) -> bool:
	if not typing_on(): return false
	var svc: Services = Game.services
	var p: PlayerInfo = Game.players.get(peer)
	return svc == null or svc.mod == null or svc.mod.chat_on or (p != null and (p.admin or peer == 1))

func _end_step() -> void:
	if stage == "build":
		for c in order.size():
			var peer := holder(c, step)
			var plot := plot_of(peer)
			var bp := _capture(plot)
			var p: PlayerInfo = Game.players.get(peer)
			chains[c].steps.append({"kind": "build", "by": peer, "author": p.name if p != null else "Player", "alias": p.alias if p != null else "", "text": "",
				"bp": bp, "blocks": int((bp.get("box", {}) as Dictionary).get("n", 0)), "props": (bp.get("props", []) as Array).size()})
		for pr: Prop in world.props.props.values():
			if is_instance_valid(pr) and pr.owner_peer > 0 and not pr.user_frozen: world.props.set_user_frozen(pr, true)
	else:
		for c in order.size():
			var peer := holder(c, step)
			var p: PlayerInfo = Game.players.get(peer)
			var t := str(_texts.get(peer, ""))
			if t == "": t = "(no answer)" if not _gone.has(peer) else "(left the game)"
			chains[c].steps.append({"kind": "name", "by": peer, "author": p.name if p != null else "Player", "alias": p.alias if p != null else "", "text": t, "bp": {}, "blocks": 0, "props": 0})

func time_up() -> void:
	match stage:
		"build", "name":
			_end_step()
			if step + 1 < steps_total: _begin_step(step + 1)
			else: _begin_reveal()
		"reveal":
			_item += 1
			if _item >= _items.size(): _finish()
			else: _show_item()
		_: super()

func _check_done() -> void:
	if stage not in ["build", "name"]: return
	for peer: int in order: if not _done.has(peer) and not _gone.has(peer): return
	time_up()

## "I am done": the builder closes the step early (the others still have their time; when everybody is done the step ends).
func _sv_done(peer: int, d: Array) -> void:
	if d[0] != world.session or phase != Phase.PLAY or not Game.is_ready(peer): return
	if stage == "reveal":
		_skip[peer] = true
		if members().all(func(p: PlayerInfo): return _skip.has(p.id)): _skip.clear(); time_up()
		else: push_state()
		return
	if stage != "build" or not is_player(peer): return
	_done[peer] = true
	push_state(); _check_done()

## A name for the build in front of the player. `pick` >= 0 chooses one of the ready-made names; otherwise `text` is typed.
func _sv_submit(peer: int, d: Array) -> void:
	if d[0] != world.session or phase != Phase.PLAY or stage != "name" or d[1] != step or not is_player(peer) or _done.has(peer): return
	var t := ""
	if int(d[3]) >= 0:
		var ch: Array = _choices.get(peer, [])
		if int(d[3]) >= ch.size(): return
		t = str(ch[int(d[3])])
	else:
		if not _typing_ok(peer): Game.announce("Typing is off here: pick a name", Color(1, 0.6, 0.4), 2.0, peer); return
		t = clean_text(str(d[2]))
		if t.length() < 2: Game.announce("Write a few words", Color(1, 0.6, 0.4), 2.0, peer); return
	_texts[peer] = t; _done[peer] = true
	_send_note(peer)
	push_state(); _check_done()

## The server's own chat clean-up (control characters and brackets out), cut to a name's length.
static func clean_text(s: String) -> String:
	var svc: Services = Game.services
	var t := svc.clean_text(s) if svc != null else s.strip_edges()
	return " ".join(t.split(" ", false)).substr(0, MAX_NAME).strip_edges()

# --- the reveal ----------------------------------------------------------------------------------------------------
func _begin_reveal() -> void:
	stage = "reveal"; _items.clear(); _item = -1; _skip.clear()
	for c in chains.size():
		_items.append({"chain": c, "kind": "prompt", "text": chains[c].prompt, "by": "", "alias": "", "step": -1})
		for s in chains[c].steps.size():
			var e: Dictionary = chains[c].steps[s]
			_items.append({"chain": c, "kind": e.kind, "text": e.text if e.kind == "name" else "",
				"by": e.author, "alias": e.alias, "step": s})
	objective = "The reveal: what is left of the message?"
	var ms := members()
	for i in ms.size(): world.players.teleport(ms[i], TeleLayout.audience_xf(i))
	for p: PlayerInfo in ms: Game.set_loadout(p, [])
	_clear_area(TeleLayout.stage_min(), TeleLayout.stage_max())
	Game.announce("The reveal", Color(1, 0.8, 0.4), 2.0)
	_item = 0
	_show_item()

func _show_item() -> void:
	var it: Dictionary = _items[_item]
	if it.kind == "prompt":
		_clear_area(TeleLayout.stage_min(), TeleLayout.stage_max())
	elif it.kind == "build":
		_clear_area(TeleLayout.stage_min(), TeleLayout.stage_max())
		var e: Dictionary = chains[it.chain].steps[it.step]
		if not (e.bp as Dictionary).is_empty():
			var o := TeleLayout.stage_origin()
			Blueprint.paste(world, e.bp, 0, Vector3(o.x + 0.5, o.y, o.z + 0.5), 0.0, true)
		_sfx("hit", 0, TeleLayout.stage_origin())
	_skip.clear()
	set_phase(Phase.PLAY, REVEAL_SECONDS * (1.5 if it.kind == "build" else 1.0))

## Dice coefficient of the letter pairs of two lines: 1.0 the same, 0.0 nothing in common.
static func similarity(a: String, b: String) -> float:
	var x := a.to_lower().strip_edges(); var y := b.to_lower().strip_edges()
	if x == y: return 1.0
	if x.length() < 2 or y.length() < 2: return 0.0
	var bg := {}
	for i in x.length() - 1: bg[x.substr(i, 2)] = int(bg.get(x.substr(i, 2), 0)) + 1
	var hits := 0
	for i in y.length() - 1:
		var k := y.substr(i, 2)
		if int(bg.get(k, 0)) > 0: bg[k] -= 1; hits += 1
	return 2.0 * float(hits) / float(x.length() + y.length() - 2)

func chain_report(c: int) -> Dictionary:
	var ch: Dictionary = chains[c]
	var last := ""
	var people := []
	var cells := 0
	for e: Dictionary in ch.steps:
		if e.kind == "name": last = e.text
		if not people.has(e.by): people.append(e.by)
		cells += int(e.blocks) + int(e.props)
	return {"chain": c, "prompt": ch.prompt, "final": last, "keep": similarity(ch.prompt, last), "people": people, "size": cells}

func _finish() -> void:
	stage = ""
	var reports: Array = []
	for c in chains.size(): reports.append(chain_report(c))
	var best: Dictionary = reports[0]
	var worst: Dictionary = reports[0]
	var big: Dictionary = reports[0]
	for r: Dictionary in reports:
		if r.keep > best.keep: best = r
		if r.keep < worst.keep: worst = r
		if r.size > big.size: big = r
		for peer: int in r.people:
			var p: PlayerInfo = Game.players.get(peer)
			if p != null: add_score(p, 10 + roundi(float(r.keep) * 20.0))
	var lines := []
	var winners := []
	if best.keep >= 0.5:
		lines.append("Best kept: '%s' stayed '%s' (%d%%)" % [best.prompt, best.final, roundi(best.keep * 100.0)])
		winners = best.people
		var who: Array = best.people.map(func(i: int): return Game.players.get(i)).filter(func(p): return p != null)
		if not who.is_empty(): Game.services.submit_record("telephone_keep", who, float(roundi(best.keep * 100.0)))
	else: lines.append("Nothing survived the line")
	if worst != best: lines.append("Furthest off: '%s' became '%s'" % [worst.prompt, worst.final])
	lines.append("Biggest chain: %d blocks and props" % big.size)
	end_round({"title": "The line is closed" if not winners.is_empty() else "Lost in transmission", "text": "\n".join(lines), "winners": winners}, 14.0)

# --- state -------------------------------------------------------------------------------------------------------
func state() -> Dictionary:
	var s := super()
	if not Net.is_server() or world == null: return s
	var t := {"stage": stage, "step": step, "steps": steps_total, "players": order.size(), "done": _done.keys().size(), "typing": typing_on(),
		"plots": order.map(func(p: int): return plot_of(p)), "order": order.duplicate(), "colors": TeleLayout.COLOR_NAMES}
	if stage == "reveal" and _item >= 0 and _item < _items.size():
		var it: Dictionary = _items[_item]
		t["reveal"] = {"i": _item, "n": _items.size(), "chain": it.chain, "chains": chains.size(), "kind": it.kind, "text": it.text, "by": it.by, "alias": it.alias, "step": it.step,
			"skip": _skip.size(), "need": members().size()}
	s["tele"] = t
	return s

func client_state(s: Dictionary) -> void:
	cs = s.get("tele", {}); cs_at = Time.get_ticks_msec() / 1000.0

func client_done() -> void: Net.to_server(PartyMsg.BT_DONE, [world.session])
func client_submit(text: String, pick: int) -> void: Net.to_server(PartyMsg.BT_SUBMIT, [world.session, int(note.get("step", -1)), text, pick])
