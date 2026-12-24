class_name GateHub
extends Node
## Team V6. Linked Server Gates, as a child of the LogicManager (`world.logic.gates`). Server: finds players who walk into a gate or
## press E on it and sends them an offer; checks and stores a new destination. Client: shows the gate names, asks with a
## GateDialog and, only after the player agreed, leaves through GateTravel. A "back" bar and key (gate_back) lead to the
## server the player came from. A dedicated server has no dialog at all; a listen host may look but cannot leave (that would
## close the game for everybody).
const HZ := 5.0
const NAME_LEN := 24
const OPEN_HALF := Vector3(1.25, 1.6, 0.7)   ## the walk-through zone, in the gate's own space

var world: World
var lm: LogicManager
var dialog: GateDialog
var back_bar: Control
var _sv := false
var _acc := 0.0
var _inside := {}            ## peer -> {pid: true}
var _cool := {}              ## "peer:pid" -> time of the last offer
var _labels := {}            ## client: pid -> label; server: nothing (the label lives in the gadget)
var _tags := {}              ## client: pid -> Label3D
var _synced := {}
var _sent := {}              ## server: pid -> the label the clients were told last
var _label_t := 0.0
var _open_pid := 0           ## the gate the open dialog belongs to
var _closed_at := -99.0
var offers_seen := 0         ## tests read these two
var offers_sent := 0

func setup(manager: LogicManager) -> void:
	lm = manager; world = manager.world
	_sv = Net.is_server()
	Net.on_server(GateMsg.SET, _sv_set, [Proto.I, Proto.S, Proto.S], 3.0)
	Net.on_client(GateMsg.OFFER, _cl_offer)
	Net.on_client(GateMsg.LABELS, _cl_labels)
	Net.on_client(GateMsg.REFUSED, _cl_refused)
	if _sv: Game.player_changed.connect(_on_player)
	if Net.is_client() and not Net.is_dedicated(): _make_client()
	world.props.prop_removed.connect(func(p: Prop) -> void: _labels.erase(p.pid); _tags.erase(p.pid))
	world.props.prop_added.connect(_prop_added)
	for p: Prop in world.props.props.values(): _prop_added(p)

func _is_gate(p: Prop) -> bool: return str(p.def.get("gadget", "")) == GateKinds.GATE

# --- server -----------------------------------------------------------------------------------------
func gates() -> Array[Gadget]:
	var out: Array[Gadget] = []
	for g: Gadget in lm.gadgets.values(): if g.kind == GateKinds.GATE: out.append(g)
	return out

func _physics_process(dt: float) -> void:
	if not _sv: return
	_acc += dt
	if _acc < 1.0 / HZ: return
	_acc = 0.0
	var now := Time.get_ticks_msec() / 1000.0
	var gl := gates()
	_label_t += 1.0 / HZ
	if _label_t >= 1.0: _label_t = 0.0; _sync_labels(gl)
	for peer: int in Game.players:
		var pl: PlayerInfo = Game.players[peer]
		if not pl.ready or not pl.alive or pl.vehicle != 0: _inside.erase(peer); continue
		var here: Dictionary = _inside.get_or_add(peer, {})
		for g: Gadget in gl:
			var pr := _prop(g.pid)
			if pr == null: continue
			var local := pr.global_transform.affine_inverse() * (pl.position + Vector3(0, 0.9, 0))
			var inside := absf(local.x) <= OPEN_HALF.x and absf(local.y) <= OPEN_HALF.y and absf(local.z) <= OPEN_HALF.z
			if not inside: here.erase(g.pid); continue
			if here.has(g.pid): continue
			here[g.pid] = true
			offer(peer, g, now)
	for k: String in _cool.keys(): if now - float(_cool[k]) > 60.0: _cool.erase(k)

## Tells every client the names over the gates that changed (a gate that was placed, loaded from a save or renamed).
func _sync_labels(gl: Array[Gadget]) -> void:
	var rows := []
	var live := {}
	for g in gl:
		var l := str(g.cfg.get("label", ""))
		live[g.pid] = true
		if _sent.get(g.pid) != l: _sent[g.pid] = l; rows.append([g.pid, l])
	for pid: int in _sent.keys(): if not live.has(pid): _sent.erase(pid)
	if not rows.is_empty(): Net.broadcast(GateMsg.LABELS, [world.session, rows])

func _prop(pid: int) -> Prop: return world.props.get_prop(pid)

## Sends the question to `peer` (not more often than COOLDOWN per gate and player). Returns whether it was sent.
func offer(peer: int, g: Gadget, now := -1.0) -> bool:
	if now < 0.0: now = Time.get_ticks_msec() / 1000.0
	var key := "%d:%d" % [peer, g.pid]
	if now - float(_cool.get(key, -99.0)) < GateMsg.COOLDOWN: return false
	_cool[key] = now
	offers_sent += 1
	Net.send(peer, GateMsg.OFFER, [world.session, g.pid, str(g.cfg.get("code", "")), str(g.cfg.get("label", "")), lm._may_modify(peer, g)])
	return true

## LogicManager.on_use: E on a gate.
func on_use(p: PlayerInfo, g: Gadget) -> bool:
	offer(p.id, g)
	return true

func clean_label(s: String) -> String:
	var out := ""
	for c in s:
		var u := c.unicode_at(0)
		if u < 32 or c in "[]<>\"" or Game._lookalike_mark(u): continue
		out += c
	return out.strip_edges().substr(0, NAME_LEN).strip_edges()

func _sv_set(peer: int, d: Array) -> void:
	var g: Gadget = lm.gadgets.get(d[0])
	if g == null or g.kind != GateKinds.GATE or not lm._may_modify(peer, g): return
	var pr := _prop(g.pid)
	var pl: PlayerInfo = Game.players.get(peer)
	if pr == null or pl == null or pr.global_position.distance_to(pl.position + Vector3.UP) > GateMsg.RANGE: return
	var text := str(d[1]).strip_edges()
	if text != "":
		var t := GateTarget.parse(text)
		if t.is_empty():
			Net.send(peer, GateMsg.REFUSED, [world.session, g.pid, "That is not a join code or address this game can use. Try something like K7Q-M4D or 203.0.113.5:24565."]); return
		text = t.text
	g.cfg["code"] = text
	g.cfg["label"] = clean_label(str(d[2]))
	_sent[g.pid] = g.cfg.label
	Net.broadcast(GateMsg.LABELS, [world.session, [[g.pid, g.cfg.label]]])
	Net.send(peer, GateMsg.OFFER, [world.session, g.pid, text, g.cfg.label, true])

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _synced.has(p.id): return
	_synced[p.id] = true
	var rows := []
	for g: Gadget in gates(): rows.append([g.pid, str(g.cfg.get("label", ""))]); _sent[g.pid] = rows.back()[1]
	if not rows.is_empty(): Net.send(p.id, GateMsg.LABELS, [world.session, rows])

func player_left(peer: int) -> void:
	_inside.erase(peer); _synced.erase(peer)

# --- client -------------------------------------------------------------------------------------------
func _make_client() -> void:
	dialog = GateDialog.new(); dialog.name = "GateDialog"; add_child(dialog)
	dialog.go.connect(_go)
	dialog.stay.connect(func() -> void: _closed_at = Time.get_ticks_msec() / 1000.0)
	dialog.save.connect(_save)
	InputSetup.bind_key("gate_back", int(Config.setting("bind_gate_back", ExtraInput.KEYS.gate_back)))
	if not Game.session_ended.is_connected(GateTravel.clear): Game.session_ended.connect(GateTravel.clear)
	_make_back_bar()

func _cl_offer(d: Array) -> void:
	if int(d[0]) != world.session or dialog == null: return
	offers_seen += 1
	if dialog.is_open() and _open_pid != int(d[1]): return
	if Engine.get_meta("ui_modal", false) and not dialog.is_open(): return   # another window has the player's attention
	_open_pid = int(d[1])
	dialog.open_gate(str(d[2]), str(d[3]), bool(d[4]), Net.is_server() and not Net.is_dedicated())
	if str(d[3]) != "": _labels[_open_pid] = str(d[3])

func _cl_labels(d: Array) -> void:
	if int(d[0]) != world.session: return
	for row: Array in d[1]:
		_labels[int(row[0])] = str(row[1])
		_tag(int(row[0]))

func _cl_refused(d: Array) -> void:
	if int(d[0]) == world.session and dialog != null and dialog.is_open(): dialog.show_error(str(d[2]))

func _save(code: String, label: String) -> void:
	Net.to_server(GateMsg.SET, [_open_pid, code.strip_edges(), label])

## The player pressed "Go there" (this is the only way a gate leads anywhere).
func _go(target: Dictionary) -> void:
	if Net.is_server(): return
	GateTravel.go(get_tree(), target, _here_entry())

func _here_entry() -> Dictionary:
	var t := GateTravel.here_text()
	return {"text": t, "name": Game.server_name} if t != "" else {}

func _prop_added(p: Prop) -> void:
	if _is_gate(p) and not Net.is_dedicated(): _tag.call_deferred(p.pid)

func _tag(pid: int) -> void:
	var p := world.props.get_prop(pid) if world != null and world.props != null else null
	if p == null or not is_instance_valid(p) or Net.is_dedicated(): return
	var l: Label3D = _tags.get(pid)
	if l == null or not is_instance_valid(l):
		l = Label3D.new(); l.name = "GateName"; l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y; l.no_depth_test = false
		l.font_size = 64; l.pixel_size = 0.0045; l.outline_size = 14; l.modulate = BYTheme.AMBER; l.outline_modulate = Color(0.05, 0.05, 0.06)
		l.position = Vector3(0, float(p.def.get("size", [1, 3.2, 1])[1]) * 0.5 + 0.35, 0)
		p.add_child(l); _tags[pid] = l
	var txt: String = _labels.get(pid, "")
	l.text = txt if txt != "" else "Server gate"
	l.modulate = BYTheme.AMBER if txt != "" else BYTheme.MUTED

# --- the way back --------------------------------------------------------------------------------------
func _make_back_bar() -> void:
	var layer := CanvasLayer.new(); layer.layer = 21; add_child(layer)
	back_bar = PanelContainer.new()
	var box := UIKit.hbox(10); back_bar.add_child(box)
	box.add_child(UIKit.label("", 18, BYTheme.TEXT))
	box.add_child(UIKit.button("Back", "Primary", ask_back))
	back_bar.position = Vector2(20, 20); back_bar.theme = BYTheme.build(); back_bar.visible = false
	layer.add_child(back_bar)

func _process(_dt: float) -> void:
	if back_bar == null: return
	var show := not GateTravel.came_from.is_empty() and Net.is_remote_client() and not (dialog != null and dialog.is_open())
	back_bar.visible = show
	if show: ((back_bar.get_child(0) as HBoxContainer).get_child(0) as Label).text = "You came through a gate from %s." % str(GateTravel.came_from.get("name", "another server"))

func _unhandled_input(e: InputEvent) -> void:
	if InputMap.has_action("gate_back") and e.is_action_pressed("gate_back") and not Engine.get_meta("ui_modal", false): ask_back()

## Asks (never just goes) whether to return to the server the player came from.
func ask_back() -> void:
	var t := GateTravel.way_back()
	if t.is_empty() or dialog == null or Net.is_server(): return
	_open_pid = 0
	dialog.open_gate(str(t.text), "", false, false, true)
