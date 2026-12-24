class_name ExhibitHub
extends Node
## Team V1, idea 101 "Exhibit Stand". Everything a World needs for exhibit stands, as a child of the LogicManager (`world.logic.exhibit`).
## A stand is a gadget (kind `exhibit`) with a `Link` input: wire any output of a chip to it and E on the stand opens a panel built from that chip's
## declared input ports, so a visitor can operate the machine without touching its wiring. The server owns the values: every change of a visitor
## goes through SET, which is rate limited per visitor and per panel, clamped, and only accepted from someone who has the panel open and is in reach.
## Messages 560-563. Every server message carries world.session.
const OPEN := 560      ## S->C [session, pid, title, chip name, state, ins [[name, type, value]], outs [[name, type, value]]]
const VALS := 561      ## S->C [session, pid, in values, out values]   (4 times a second while the panel is open)
const SET := 562       ## C->S [pid, port, text, pulse 0 or 1]
const CLOSE := 563     ## C->S [pid]
const REACH := 9.0
const PEER_RATE := 8.0        ## changes per second one visitor may make (bucket of 12)
const PANEL_RATE := 14.0      ## changes per second one stand accepts from everybody (bucket of 20)
const PULSE := 0.4            ## seconds the Press button holds a number input at 1
const VALS_HZ := 4.0
const NUM_LIMIT := 1000000.0
const MAX_TEXT := 64
const MAX_PORTS := 16

var world: World
var lm: LogicManager
var panel: ExhibitPanel
var _sv := false
var _viewers := {}      ## stand pid -> {peer: true}
var _bucket := {}       ## "p<peer>" or "s<pid>" -> [tokens, last time]
var _pulses: Array = [] ## [{chip, port, at}]
var _acc := 0.0
var refused := 0        ## server: changes refused (rate, reach, not viewing), for tests

func setup(manager: LogicManager) -> void:
	lm = manager; world = manager.world
	_sv = Net.is_server()
	Net.on_server(SET, _sv_set, [Proto.I, Proto.S, Proto.S, Proto.I], 12.0)
	Net.on_server(CLOSE, _sv_close, [Proto.I], 6.0)
	Net.on_client(OPEN, _cl_open)
	Net.on_client(VALS, _cl_vals)
	if Net.is_client() and not Net.is_dedicated():
		panel = ExhibitPanel.new(); panel.name = "ExhibitPanel"; add_child(panel); panel.setup(self)

## The chip a stand shows: the first chip with an output wired to the stand's Link.
func chip_of(stand_pid: int) -> Gadget:
	for w: Array in lm.wires:
		if w[2] == stand_pid and str(w[3]) == "Link":
			var g: Gadget = lm.gadgets.get(w[0])
			if g != null and g.kind == "chip": return g
	return null

## Server: E on a stand.
func open_for(p: PlayerInfo, stand: Gadget) -> bool:
	var chip := chip_of(stand.pid)
	if chip == null:
		world.ping.notify(p.id, "This stand shows nothing yet: wire an output of a chip to its Link input.")
		return true
	var v: Dictionary = _viewers.get_or_add(stand.pid, {})
	v[p.id] = true
	Net.send(p.id, OPEN, [world.session, stand.pid, str(stand.cfg.get("title", "")).substr(0, 40), _chip_name(chip), chip.state_name(), _port_rows(chip, true), _port_rows(chip, false)])
	return true

func _chip_name(chip: Gadget) -> String:
	var st := str(chip.cfg.get("name", ""))
	return st.substr(0, 32) if st != "" else "Machine"

func _port_rows(chip: Gadget, ins: bool) -> Array:
	var rows: Array = []
	var ports: Array = chip.in_ports if ins else chip.out_ports
	var vals: Dictionary = chip.ins if ins else chip.outs
	for pt: Array in ports.slice(0, MAX_PORTS):
		var v: Variant = vals.get(pt[0], GadgetDefs.default_for(pt[1]))
		if v is Vector3: v = "%.2f, %.2f, %.2f" % [v.x, v.y, v.z]
		rows.append([pt[0], pt[1], v])
	return rows

func _take(key: String, rate: float, burst: float) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	var b: Array = _bucket.get(key, [burst, now])
	b[0] = minf(burst, float(b[0]) + (now - float(b[1])) * rate); b[1] = now
	_bucket[key] = b
	if float(b[0]) < 1.0: return false
	b[0] = float(b[0]) - 1.0
	return true

func _sv_set(peer: int, d: Array) -> void:
	var stand_pid: int = d[0]
	var stand: Gadget = lm.gadgets.get(stand_pid)
	var pl: PlayerInfo = Game.players.get(peer)
	var pr := lm._prop(stand_pid)
	if stand == null or stand.kind != PartKinds.EXHIBIT or pl == null or pr == null or not pl.alive: refused += 1; return
	if not (_viewers.get(stand_pid, {}) as Dictionary).has(peer) or pr.global_position.distance_to(pl.position + Vector3.UP) > REACH: refused += 1; return
	if not _take("p%d" % peer, PEER_RATE, 12.0) or not _take("s%d" % stand_pid, PANEL_RATE, 20.0): refused += 1; return
	var chip := chip_of(stand_pid)
	if chip == null: return
	var port: String = d[1]
	var type := chip.in_type(port)
	if type == "": refused += 1; return
	var value: Variant
	if type == "number":
		var n: Variant = BLVm.str_to_num(str(d[2]).strip_edges())
		value = clampf(float(n), -NUM_LIMIT, NUM_LIMIT) if n != null else 0.0
	elif type == "string": value = str(d[2]).substr(0, MAX_TEXT)
	else: refused += 1; return   # vectors have no control
	lm.deliver(chip, port, value, type, 0)
	if int(d[3]) == 1 and type == "number" and float(value) != 0.0:
		_pulses.append({"chip": chip.pid, "port": port, "at": lm.clock + PULSE})
		if _pulses.size() > 64: _pulses.pop_front()

func _sv_close(peer: int, d: Array) -> void:
	var v: Dictionary = _viewers.get(d[0], {})
	v.erase(peer)
	if v.is_empty(): _viewers.erase(d[0])

func player_left(peer: int) -> void:
	for pid: int in _viewers.keys(): _sv_close(peer, [pid])
	_bucket.erase("p%d" % peer)

func _physics_process(dt: float) -> void:
	if not _sv: return
	for e: Dictionary in _pulses.duplicate():
		if lm.clock < float(e.at): continue
		_pulses.erase(e)
		var chip: Gadget = lm.gadgets.get(e.chip)
		if chip != null and chip.in_type(e.port) == "number": lm.deliver(chip, e.port, 0.0, "number", 0)
	_acc += dt
	if _acc < 1.0 / VALS_HZ: return
	_acc = 0.0
	for pid: int in _viewers.keys():
		var stand: Gadget = lm.gadgets.get(pid)
		var chip := chip_of(pid)
		var pr := lm._prop(pid)
		if stand == null or chip == null or pr == null:
			for peer: int in (_viewers[pid] as Dictionary).keys(): Net.send(peer, OPEN, [world.session, -pid, "", "", "", [], []])   # the machine is gone: close the panels
			_viewers.erase(pid); continue
		var row: Array = [world.session, pid, _port_rows(chip, true).map(func(r: Array) -> Variant: return r[2]), _port_rows(chip, false).map(func(r: Array) -> Variant: return r[2])]
		for peer: int in (_viewers[pid] as Dictionary).keys():
			var pl: PlayerInfo = Game.players.get(peer)
			if pl == null or not pl.alive or pr.global_position.distance_to(pl.position + Vector3.UP) > REACH + 3.0:
				_sv_close(peer, [pid]); Net.send(peer, OPEN, [world.session, -pid, "", "", "", [], []])   # a negative pid closes the panel
				continue
			Net.send(peer, VALS, row)

# --- client ---------------------------------------------------------------------------------------------------------
func _cl_open(d: Array) -> void:
	if Net.is_server() and Net.is_dedicated(): return
	if d[0] != world.session or panel == null: return
	if int(d[1]) < 0: panel.close_for(-int(d[1])); return
	panel.show_stand(int(d[1]), d[2], d[3], d[4], d[5], d[6])

func _cl_vals(d: Array) -> void:
	if d[0] != world.session or panel == null: return
	panel.update_values(int(d[1]), d[2], d[3])

func send_set(pid: int, port: String, text: String, pulse: bool) -> void:
	Net.to_server(SET, [pid, port, text, 1 if pulse else 0])

func send_close(pid: int) -> void:
	Net.to_server(CLOSE, [pid])
