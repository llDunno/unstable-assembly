extends Node
## Wave 5, item 4: the Machines tab. Every zoo machine has a name, a line saying what to change first and a picture; a machine asked for through the tab's
## path (client request, server paste for the player, chips started) works at once; the first change of each machine can be made and the chip still runs.
## ./gd run -- --host --map=void --port=34270 --no-ui --no-save --test=res://tests/w5_machines.gd            (the tab, the pictures, the edits and the request path)
## ./gd run -- --host --map=void --port=34270 --no-ui --no-save --part=1 --test=res://tests/w5_machines.gd   (parts 1 to 3: ten machines each, spawned like the tab does, then run)
## ./gd run -- --host --map=millrace --mode=millrace --port=34270 --no-ui --no-save --refuse=1 --test=res://tests/w5_machines.gd   (a mode that refuses: the reason is the mode's own)
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo
var spawner: MachineSpawn

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	get_tree().create_timer(175.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "w5_machines"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	w.players.process_mode = Node.PROCESS_MODE_DISABLED
	if w.players.get("local") is Node: w.players.local.process_mode = Node.PROCESS_MODE_DISABLED
	me = T.player(1, Vector3(0, 0.05, 12))
	me.admin = true
	spawner = w.vehicles.machines
	var part := int(Config.args.get("part", 0))
	if int(Config.args.get("refuse", 0)) == 1:
		me = T.player(1, Vector3(64, 12.0, 70))
		await _refused_by_mode()
	elif part == 0:
		_data()
		await _tab()
		await _edits()
		await _request()
	else:
		for id: String in ZooMachines.IDS.slice((part - 1) * 10, part * 10): await _run_spawned(id)
	T.finish(get_tree(), "w5_machines")

func _data() -> void:
	var missing: Array[String] = []; var long_lines: Array[String] = []; var no_pic: Array[String] = []
	for id: String in ZooMachines.IDS:
		var line := ZooMachines.first(id)
		if line == "": missing.append(id)
		elif line.length() > 96: long_lines.append(id)
		if MachinesTab.picture(id) == null: no_pic.append(id)
	T.ok(missing.is_empty() and ZooMachines.FIRST.size() == ZooMachines.IDS.size(), "every machine says what to change first %s" % [missing])
	T.ok(long_lines.is_empty(), "and in one line (96 characters at most) %s" % [long_lines])
	T.ok(no_pic.is_empty(), "every machine has a picture %s" % [no_pic])

## The tab in the spawn menu: thirty tiles, each with the name and the line.
func _tab() -> void:
	var sm := SpawnMenu.new()
	add_child(sm)
	sm.visible = true
	sm._select("machines")
	for i in 12: await get_tree().process_frame
	var tiles: Array[Node] = sm._grid.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())
	T.ok(sm._chips.has("machines") and tiles.size() == ZooMachines.IDS.size(), "the Machines tab shows %d tiles" % tiles.size())
	var bad := 0; var no_tex := 0
	for i in tiles.size():
		var b := tiles[i] as Button
		var id: String = ZooMachines.IDS[i]
		var line := KeyNames.apply(ZooMachines.first(id))   # the tile shows the line with this player's keys, not the {token}
		if not b.tooltip_text.contains(line) or not b.tooltip_text.contains(ZooMachines.name_of(id)): bad += 1
		var texts: Array[String] = []
		_texts(b, texts)
		if not texts.has(line) or not texts.has(ZooMachines.name_of(id)): bad += 1
		if _pic_of(b) == null: no_tex += 1
	T.ok(bad == 0, "each tile carries its name and its line (%d wrong)" % bad)
	T.ok(no_tex == 0, "and its picture (%d without)" % no_tex)
	T.ok(sm._grid.columns >= 2 and sm._grid.columns <= 4, "three or so tiles to a row (%d)" % sm._grid.columns)
	sm.queue_free()

func _texts(n: Node, out: Array[String]) -> void:
	if n is Label: out.append((n as Label).text)
	for c in n.get_children(): _texts(c, out)

func _pic_of(n: Node) -> Texture2D:
	if n is TextureRect and (n as TextureRect).texture != null: return (n as TextureRect).texture
	for c in n.get_children():
		var t := _pic_of(c)
		if t != null: return t
	return null

## The first change of each machine's chip: the text it names is in the code, the changed machine pastes and its chips run.
func _edits() -> void:
	var n := 0
	for id: String in ZooMachines.EDITS:
		var bp := ZooMachines.blueprint(id)
		var changed := 0
		for e: Dictionary in bp.props:
			if e.has("l") and str(e.l.get("code", "")) != "":
				var code := str(e.l.code)
				var nc := code.replace(ZooMachines.EDITS[id][0], ZooMachines.EDITS[id][1])
				if nc != code: e.l.code = nc; changed += 1
		T.ok(changed > 0, "%s: the text the line talks about is in the chip's code" % id)
		var r := spawner.spawn(1, id, Vector3(0, 0.02, 0), 0.0, bp)
		T.ok(r.ok, "%s: the changed machine can be made (%s)" % [id, r.text])
		await wait(0.5)
		var bad: Array[String] = []
		for pid: int in r.get("chips", []):
			var g: Gadget = w.logic.gadgets.get(pid)
			if g == null or g.state != Gadget.S_RUN: bad.append("%d %s %s" % [pid, g.state_name() if g else "?", g.err if g else ""])
		T.ok(bad.is_empty(), "%s: and its chips run after the change %s" % [id, bad])
		for pid: int in r.get("pids", []): w.props.remove(pid)
		n += 1
		await wait(0.1)

## The whole path of a click: the request a client sends, the server's paste for that player, the chips running, and undo.
func _request() -> void:
	var before := w.props.props.size()
	me.position = Vector3(0, 0.05, 12)
	Net.to_server(MachineSpawn.SPAWN, ["counter", Vector3(0, 0.02, 4), 0.0], Proto.CH_CTRL)
	await wait(0.6)
	var made := w.props.props.size() - before
	T.ok(made >= 4, "a request for the counter makes its props (%d)" % made)
	var chips := w.logic.gadgets.values().filter(func(g: Gadget) -> bool: return g.kind == "chip")
	T.ok(not chips.is_empty() and chips.all(func(g: Gadget) -> bool: return g.state == Gadget.S_RUN), "and starts its chip (%d chips)" % chips.size())
	var mine := w.props.props.values().filter(func(p: Prop) -> bool: return p.owner_peer == 1)
	T.ok(mine.size() >= made, "the machine belongs to the player who asked (%d props)" % mine.size())
	# a request from too far, for a machine that does not exist, and too many at once are refused
	var n0 := w.props.props.size()
	Net.to_server(MachineSpawn.SPAWN, ["counter", Vector3(0, 0.02, 400), 0.0], Proto.CH_CTRL)
	Net.to_server(MachineSpawn.SPAWN, ["nothing", Vector3(0, 0.02, 4), 0.0], Proto.CH_CTRL)
	await wait(0.4)
	T.ok(w.props.props.size() == n0, "a machine from far away or one that does not exist is refused")
	await wait(2.0)   # the bucket fills again
	for i in 6: Net.to_server(MachineSpawn.SPAWN, ["switch_lamp", Vector3(i * 2.0 - 5.0, 0.02, 4), 0.0], Proto.CH_CTRL)
	await wait(0.4)
	var after := w.props.props.size() - n0
	T.ok(after > 0 and after <= 3 * 4, "a burst of requests is slowed down (%d props from six requests, at most three machines of four props)" % after)
	# undo takes the machine away again
	w.props._sv_undo(1, [])
	await wait(0.3)
	T.ok(w.props.props.size() < n0 + after, "Z undoes a machine")
	await _walls()

## A machine asked for while looking at a wall close by is refused, with words, and makes nothing (it used to be pasted into the wall and the server said "done").
func _walls() -> void:
	var stone := Registry.block_id("stone")
	for x in range(0, 17): for y in range(0, 5): for z in [1, 2]: w.voxels.set_block(Vector3i(x, y, z), stone)   # two thick, in front of a player who looks towards -z
	var told := {"text": "", "kind": -1}
	Net.on_client(UseVerbs.MSG, func(d: Array) -> void: told.text = str(d[0]); told.kind = int(d[1]))
	var n0 := w.props.props.size()
	me.position = Vector3(8, 0.05, 4.5)
	var r := spawner.spawn(1, "switch_lamp", Vector3(8, 0.02, 2.0), 0.0)   # the point the client sends when the wall is nearer than NEAREST: inside it
	T.ok(not r.ok and w.props.props.size() == n0, "a machine into a wall is refused and nothing is made (%s)" % str(r.text))
	T.ok(str(r.text).contains("No room"), "and the words say why: %s" % str(r.text))
	await wait(0.3)
	T.ok(told.kind == 1 and str(told.text).contains("No room"), "the player is told as a refusal (kind %d)" % int(told.kind))
	me.position = Vector3(8, 0.05, 12.0)
	r = spawner.spawn(1, "switch_lamp", Vector3(8, 0.02, 10.0), 0.0)
	T.ok(r.ok, "the same machine in the open is made (%s)" % str(r.text))
	for pid: int in r.get("pids", []): w.props.remove(pid)

## In Millrace the Machines tab asks for things the depot has not paid for: the answer is the mode's reason, not a general sentence.
func _refused_by_mode() -> void:
	await wait(1.0)
	var spot := Vector3(64, 12.0, 70)   # an open piece of ground: the first one of a few where the machines fit
	for c: Vector2 in [Vector2(64, 70), Vector2(40, 90), Vector2(90, 90), Vector2(64, 100), Vector2(30, 60)]:
		var gy := 1.0
		for y in range(60, 0, -1): if w.voxels.is_solid(Vector3i(int(c.x), y, int(c.y))): gy = float(y + 1); break
		if spawner._fits(ZooMachines.blueprint("pallet_cart"), Vector3(c.x, gy, c.y), 0.0): spot = Vector3(c.x, gy, c.y); break
	me.position = spot + Vector3(0, 0.05, 5.0)
	var n0 := w.props.props.size()
	var said: Array[String] = []
	for id: String in ["pallet_cart", "motor_fan", "tank"]:
		var r := spawner.spawn(1, id, spot, 0.0)
		var text := str(r.text)
		said.append(text)
		if r.ok: for pid: int in r.get("pids", []): w.props.remove(pid)
	T.ok(said.all(func(t: String) -> bool: return not t.contains("No room")), "the spot is free (%s)" % [said])
	var general := said.filter(func(t: String) -> bool: return t.contains("does not allow spawning here"))
	T.ok(general.is_empty(), "no refusal is the general sentence about spawning (%s)" % [said])
	T.ok(said.any(func(t: String) -> bool: return t.contains("Locked") or t.contains("depot") or t.contains("does not allow that prop")), "the reason is the mode's own (%s)" % [said])

## One machine through the tab's server path (spawned for the player, not by the zoo), then its steps as a visitor.
func _run_spawned(id: String) -> void:
	me.position = Vector3(0, 0.05, 14)
	var r := spawner.spawn(1, id, Vector3(0, 0.02, 0), 0.0)
	if not r.ok: T.ok(false, "%s: could not be spawned (%s)" % [id, r.text]); return
	var placed := {"ok": true, "pids": ZooCheck.tags_of(id, r.pids), "all": r.pids}
	var res: Dictionary = await ZooCheck.run_placed(w, id, Vector3(0, 0.02, 0), me, placed)
	T.ok(res.ok, "%s: spawned like the tab does, it works (%s, %d steps)" % [id, "yes" if res.ok else "; ".join(res.fails), res.steps])
