extends Node
## Probe: a wired toggle+lamp exists before any client is live (like a map's initial gadgets); a client that is
## already connected must still see wires and lamp value after a session change.
const SNAP := 136
var t := 0.0
var _snap := {}
var _sent := false
var _changed := false
var _end := false

func _ready() -> void:
	Net.on_client(SNAP, func(d: Array) -> void: _snap = d[0])
	if Config.is_dedicated():
		if not Config.args.has("map2"):
			Game.session_started.connect(_build)
			_build()

func _build() -> void:
	var w := Game.world
	var a := w.props.spawn("gadget_toggle", Transform3D(Basis(), Vector3(60, 25, 60)), 0, true)
	var b := w.props.spawn("gadget_lamp", Transform3D(Basis(), Vector3(62, 25, 60)), 0, true)
	if Config.args.has("selfwire"):
		var tm := w.props.spawn("gadget_timer", Transform3D(Basis(), Vector3(64, 25, 60)), 0, true)
		print("[gad] selfwire err=", w.logic.add_wire(tm.pid, "Out", tm.pid, "Enable"))
	print("[gad] built ", a.pid, " ", b.pid, " err=", w.logic.add_wire(a.pid, "Out", b.pid, "On"))
	w.logic.set_out(w.logic.gadgets[a.pid], "Out", 1.0)

func _state(w: World) -> Dictionary:
	var vis := {}
	for pid in w.logic.vis: vis[pid] = str(w.logic.vis[pid])
	return {"wires": str(w.logic.wires), "vis": vis, "gadgets": w.logic.gadgets.size(), "stat": str(w.logic.statuses.keys()), "sess": Game.session_number()}

func _physics_process(dt: float) -> void:
	if Game.players.is_empty() or Game.world == null: return
	t += dt
	if Config.is_dedicated():
		if t > float(Config.args.get("at", 14)) and not _changed:
			_changed = true
			if Config.args.has("nochange"): return
			print("[gad] change_session")
			Game.change_session.call_deferred(str(Config.args.get("map2", "meadow")), "sandbox")
		if t > float(Config.args.get("at", 14)) + 12.0 and not _sent:
			_sent = true
			for id in Net.peers(): Net.send(id, SNAP, [_state(Game.world)])
			await get_tree().create_timer(6.0).timeout
			get_tree().quit(0)
	elif t > 2.0 and not _snap.is_empty() and not _end:
		_end = true
		var c := _state(Game.world)
		var ok: bool = c.wires == _snap.wires and c.vis == _snap.vis and c.stat == _snap.stat
		print("[gad] server wires=", str(_snap.wires).substr(0, 200), " nvis=", _snap.vis.size(), " stat=", _snap.stat, " gadgets=", _snap.gadgets, " map=", Game.map_id)
		print("[gad] client wires=", str(c.wires).substr(0, 200), " nvis=", c.vis.size(), " stat=", c.stat)
		print("[soak] ", "PASS" if ok else "FAIL", " gadget state after session change")
		get_tree().quit(0 if ok else 1)
