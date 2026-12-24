class_name LogicManager
extends Node
## OWNER F. In-game scripting (chips), logic gadgets and wiring. The server runs all scripts; clients only draw.
## Messages 140-159. See docs in logic/README section of the final report: save with prop_save / wires_save.
const CODE_PART := 140   ## C->S [pid, idx, count, bytes] upload of a chip's code in <= 3000 byte parts
const CODE_REQ := 141    ## C->S [pid] open a chip: code, status and console come back; the sender watches the chip
const WIRE_ADD := 142    ## C->S [src, out, dst, in]
const WIRE_CLEAR := 143  ## C->S [pid] remove every wire touching the gadget
const INPUT := 144       ## C->S [pid, name, text] keypad entry
const SYNC_REQ := 145    ## C->S [] after loading: wires, values and chip status
const ADMIN := 146       ## C->S [cmd, arg] admin only: trust, untrust, list, mode, stop
const CFG_SET := 147     ## C->S [pid, key, text]
const CHIP_CTL := 148    ## C->S [pid, cmd] stop, start, restart, unwatch
const CODE_DATA := 150   ## S->C [pid, idx, count, bytes]
const WIRES := 151       ## S->C [[src, out, dst, in], ...]
const WIRE_DELTA := 152  ## S->C [add, src, out, dst, in]
const RESULT := 153      ## S->C [pid, ok, text] upload result
const STATUS := 154      ## S->C [pid, state, text, ops, entries, ports]
const NOTIFY := 155      ## S->C [text, is_error]
const SFX := 156         ## S->C [pid, name, volume]
const VALUES := 157      ## S->C [[pid, [values]], ...]
const OPEN_UI := 158     ## S->C [pid, mode, data]
const CONSOLE := 159     ## S->C [pid, [lines]]
const STEP := 0.05       ## logic step, 20 Hz
const MAX_DEPTH := 40    ## wire hops without an external cause before a loop is cut
const PART := 3000

signal vis_changed(pid: int)
signal status_changed(pid: int)
signal wires_changed

var world: World
var perm := LogicPerm.new()
var gadgets := {}          ## server: pid -> Gadget
var wires: Array = []      ## [[src, out, dst, in], ...] on server and clients
var vis := {}              ## pid -> Array of replicated port values (server and clients)
var statuses := {}         ## pid -> {state, text, ops, entries, ports} for chips (server and clients)
var clock := 0.0
var client: LogicClient
var arcade: ArcadeHub      ## P3: pixel screens and control seats (arcade/)
var exhibit: ExhibitHub    ## V1: exhibit stands (parts/)
var gates: GateHub         ## V6: linked server gates (gate/)
var holo: HoloHub          ## V6: replay tables (holo/)
var sui: ScriptUiHub       ## script panels (scriptui/): what chips put on the screen
var _sv := false
var _acc := 0.0
var _sec := 0.0
var _stats_t := 0.0
var _out_wires := {}       ## src pid -> Array of wires
var _dirty := {}           ## pid -> Gadget with changed outputs to propagate
var _pend := {}            ## pid -> Gadget with changed inputs to dispatch
var _vis_dirty := {}
var _phys: Array = []
var _owner_ops := {}
var _uploads := {}
var _watchers := {}        ## chip pid -> {peer: true}
var _rule_pids := {}
var _game_q: Array = []
var _chip_cursor := 0
var _slow_phase := 0
var _log_q: Array[String] = []
var foreign_load := false   ## set by the loader while applying a save that was not made on this computer
var pending_chips: Array = []  ## pids of chips waiting for approval

func setup(w: World) -> void:
	world = w
	_sv = Net.is_server()
	perm.load_config()
	Net.on_server(CODE_PART, _sv_code_part, [Proto.I, Proto.I, Proto.I, Proto.BYTES], 40)
	Net.on_server(CODE_REQ, _sv_code_req, [Proto.I], 8)
	Net.on_server(WIRE_ADD, _sv_wire_add, [Proto.I, Proto.S, Proto.I, Proto.S], 10)
	Net.on_server(WIRE_CLEAR, _sv_wire_clear, [Proto.I], 10)
	Net.on_server(INPUT, _sv_input, [Proto.I, Proto.S, Proto.S], 10)
	Net.on_server(SYNC_REQ, _sv_sync_req, [], 1)
	Net.on_server(ADMIN, _sv_admin, [Proto.S, Proto.S], 4)
	Net.on_server(CFG_SET, _sv_cfg_set, [Proto.I, Proto.S, Proto.S], 10)
	Net.on_server(CHIP_CTL, _sv_chip_ctl, [Proto.I, Proto.S], 6)
	if Net.is_client():
		client = LogicClient.new(); client.name = "LogicClient"; add_child(client); client.setup(self)
	arcade = ArcadeHub.new(); arcade.name = "Arcade"; add_child(arcade); arcade.setup(self)
	exhibit = ExhibitHub.new(); exhibit.name = "Exhibit"; add_child(exhibit); exhibit.setup(self)
	gates = GateHub.new(); gates.name = "Gates"; add_child(gates); gates.setup(self)
	holo = HoloHub.new(); holo.name = "Holo"; add_child(holo); holo.setup(self)
	sui = ScriptUiHub.new(); sui.name = "ScriptUi"; add_child(sui); sui.setup(self)
	w.props.prop_added.connect(_on_prop_added)
	w.props.prop_removed.connect(_on_prop_removed)
	for p: Prop in w.props.props.values(): _on_prop_added(p)
	if _sv:
		Game.player_added.connect(func(p: PlayerInfo): game_event("player_joined", {"id": p.id, "name": p.name}))
		Game.player_removed.connect(func(p: PlayerInfo): game_event("player_left", {"id": p.id, "name": p.name}))

func _apply_wires(list: Array) -> void:
	wires = list.duplicate(true)
	_index_wires()
	wires_changed.emit()

func _index_wires() -> void:
	_out_wires.clear()
	for w in wires:
		if not _out_wires.has(w[0]): _out_wires[w[0]] = []
		_out_wires[w[0]].append(w)

# --- contract with the rest of the game ---
## server: E pressed on something. Returns true when a gadget handled it.
func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if not _sv: return false
	if hit.get("kind", "") == "block": return world.lblocks.on_use(p, hit) or world.factory.farm.on_use(p, hit)   # signal blocks first (blocklogic/), then a crop   # E on a crop (the ray hits the soil under it)
	if hit.get("kind", "") != "prop": return false
	if world.factory.on_use(p, hit): return true
	var g: Gadget = gadgets.get(int(hit.get("ref", 0)))
	if g == null: return false
	var pr := _prop(g.pid)
	if pr == null or pr.global_position.distance_to(p.position + Vector3.UP) > 9.0: return false
	match g.kind:
		"button":
			press(g, float(g.cfg.get("duration", 0.5))); return true
		"toggle":
			set_out(g, "Out", 0.0 if float(g.outs.get("Out", 0.0)) != 0.0 else 1.0); return true
		"keypad":
			Net.send(p.id, OPEN_UI, [g.pid, "keypad", {"title": "Keypad"}]); return true
		"lever":
			MachineParts.throw_lever(self, g); return true
		"exhibit":
			return exhibit.open_for(p, g)
		"gate": return gates.on_use(p, g)
		"holotable": return holo.on_use(p, g)
		"chip":
			var shows := g.state == Gadget.S_RUN and sui.note_use(g, p.id)   # E on a chip with panels links the player to them (a panel for "users" shows for them)
			if g.state == Gadget.S_RUN and g.vm.has_function("on_use"):
				run_event(g, "on_use", [LogicApi.player_table(g.vm, p)], 0)
				return true
			return shows
	return false

func player_left(peer: int) -> void:
	arcade.player_left(peer)
	exhibit.player_left(peer)
	gates.player_left(peer)
	holo.player_left(peer)
	sui.player_left(peer)
	_uploads.erase(peer)
	for pid in _watchers: _watchers[pid].erase(peer)
	_owner_ops.erase(peer)

## server: a trusted script may override a gamemode permission hook. null = no script decides.
func rule(name: String, args: Array) -> Variant:
	if not _sv: return null
	for pid in _rule_pids.keys():
		var g: Gadget = gadgets.get(pid)
		if g == null or g.state != Gadget.S_RUN or g.busy or not g.rules.has(name) or not chip_trusted(g): continue
		var fn: Variant = g.rules[name]
		if not (fn is BLFunc): continue
		var largs: Array = []
		for a in args: largs.append(LogicApi.to_lua(g.vm, a))
		var r := run_fn(g, fn, largs, 0)
		if r.is_empty() or r[0] == null: continue
		return _rule_result(name, LogicApi.from_lua(r[0]))
	return null

func _rule_result(name: String, v: Variant) -> Variant:
	match name:
		"pick_spawn":
			if v is Dictionary and v.has("x") and v.has("z"): return Transform3D(Basis(), Vector3(v.x, v.get("y", 0.0), v.z))
			return null
		"get_loadout":
			return v if v is Array else null
		"respawn_delay": return float(v) if typeof(v) in [TYPE_FLOAT, TYPE_INT] else null
	return bool(v) if typeof(v) in [TYPE_BOOL, TYPE_FLOAT, TYPE_INT] else null

## server: gamemodes report events here; trusted chips get on_game(name, data).
func game_event(name: String, data: Dictionary) -> void:
	if not _sv or _game_q.size() > 64: return
	_game_q.append([name, data])

func note_rules(g: Gadget) -> void:
	if g.rules.is_empty(): _rule_pids.erase(g.pid)
	else: _rule_pids[g.pid] = true

func find_player(name: String) -> PlayerInfo:
	var lo := name.to_lower()
	for p: PlayerInfo in Game.players.values():
		if p.name.to_lower() == lo: return p
	for p: PlayerInfo in Game.players.values():
		if p.name.to_lower().begins_with(lo): return p
	return null

func chip_trusted(g: Gadget) -> bool:
	if g.scratch.get("league", false): return false   # a robot in the league never gets the game API, whatever the server's trust mode
	if g.scratch.get("cart_trust", false): return perm.mode != "none"   # a cartridge the host approved
	if g.ai_authored and not AiServer.scripts_trusted(): return false
	for p: PlayerInfo in Game.players.values():
		if p.uid != "" and p.uid == g.author_uid: return perm.is_trusted(g.author_uid, p)
	return perm.is_trusted(g.author_uid, null)

func gadget_pos(g: Gadget) -> Vector3:
	var p := _prop(g.pid)
	return p.global_position if p != null else Vector3.ZERO

func _prop(pid: int) -> Prop:
	return world.props.get_prop(pid) if world and world.props else null

## Ports of a gadget as [[name, type]]; works on clients too (chip ports come with their status).
func ports_of(pid: int, outputs: bool) -> Array:
	var g: Gadget = gadgets.get(pid)
	if g != null: return g.out_ports if outputs else g.in_ports
	var kind := kind_of_prop(_prop(pid))
	if kind == "chip":
		var st: Dictionary = statuses.get(pid, {})
		return GadgetDefs.parse_ports_string(st.get("ports", ";"))[1 if outputs else 0]
	return GadgetDefs.outs_of(kind) if outputs else GadgetDefs.ins_of(kind)

func is_gadget(pid: int) -> bool:
	return kind_of_prop(_prop(pid)) != ""

func kind_of_prop(p: Prop) -> String:
	return str(p.def.get("gadget", "")) if p != null else ""

# --- props appear and disappear ---
func _on_prop_added(p: Prop) -> void:
	var kind := kind_of_prop(p)
	if kind == "" or not GadgetDefs.has_kind(kind): return
	if client: client.prop_added(p, kind)
	if not _sv: return
	var g := Gadget.new()
	g.pid = p.pid; g.kind = kind; g.owner = p.owner_peer
	g.owner_name = _name_of(p.owner_peer); g.author_uid = _uid_of(p.owner_peer)
	g.cfg = GadgetDefs.default_cfg(kind)
	g.in_ports = GadgetDefs.ins_of(kind).duplicate(true)
	g.out_ports = GadgetDefs.outs_of(kind).duplicate(true)
	for pt in g.in_ports: g.ins[pt[0]] = GadgetDefs.default_for(pt[1])
	for pt in g.out_ports: g.outs[pt[0]] = GadgetDefs.default_for(pt[1])
	if kind == "lamp": g.ins["Color"] = Vector3(1.0, 0.85, 0.45)
	if kind == "speaker": g.ins["Volume"] = 1.0
	if kind == "timer" or kind == "spark": g.ins["Enable"] = 1.0
	if kind == "breaker": g.ins["Closed"] = 1.0
	g.started = clock
	gadgets[g.pid] = g
	if kind in ["thruster", "motor", "door", "piston", "wheel", "lever"]:
		_phys.append(g)
		if _sv: RobotParts.prepare(g, p); MachineParts.prepare(g, p)
		if kind == "door" or kind == "piston":
			p.gravity_scale = 0.0
			p.axis_lock_angular_x = true; p.axis_lock_angular_y = true; p.axis_lock_angular_z = true
	_mark_vis(g)
	if kind == "chip": _publish_status(g)

func _uid_of(peer: int) -> String:
	var pl: PlayerInfo = Game.players.get(peer)
	return pl.uid if pl and pl.bound else ""   # code from an unverified address never counts as its owner's

func _name_of(peer: int) -> String:
	var pl: PlayerInfo = Game.players.get(peer)
	return pl.name if pl else ("server" if peer == 0 else "player")

func _on_prop_removed(p: Prop) -> void:
	if client: client.prop_removed(p)
	if not _sv: return
	sui.forget_chip(p.pid)
	var g: Gadget = gadgets.get(p.pid)
	if g == null: return
	remove_wires_of(p.pid, true)
	_dispose_chip(g)
	gadgets.erase(p.pid); _dirty.erase(p.pid); _pend.erase(p.pid); _vis_dirty.erase(p.pid); _rule_pids.erase(p.pid)
	_phys.erase(g); _watchers.erase(p.pid); vis.erase(p.pid); statuses.erase(p.pid)
	if g.kind == "chip": Net.broadcast(STATUS, [p.pid, -1, "", 0, 0, ""])

func _dispose_chip(g: Gadget) -> void:
	if g.vm: g.vm.dispose()
	g.vm = null; g.state = Gadget.S_EMPTY

# --- the logic step ---
func _physics_process(dt: float) -> void:
	if not _sv: return
	clock += dt
	_acc += dt
	var n := 0
	while _acc >= STEP and n < 3:
		_acc -= STEP; n += 1
		_step()
	if n == 3: _acc = 0.0
	for g: Gadget in _phys: _sim_physics(g, dt)

func _step() -> void:
	_sec += STEP
	if _sec >= 1.0:
		_sec = 0.0; _owner_ops.clear(); _refresh_trust(); _log_flush()
	_deliver_game_events()
	_propagate()
	_dispatch_inputs()
	_run_timers()
	_sim_sensors()
	_chip_ticks()
	_vis_flush()
	_stats_t += STEP
	if _stats_t >= 0.5:
		_stats_t = 0.0; _stats_flush()

func _deliver_game_events() -> void:
	if _game_q.is_empty(): return
	var q := _game_q
	_game_q = []
	for ev in q:
		for g: Gadget in gadgets.values():
			if g.kind == "chip" and g.state == Gadget.S_RUN and not g.busy and chip_trusted(g) and g.vm.has_function("on_game"):
				run_event(g, "on_game", [ev[0], LogicApi.to_lua(g.vm, ev[1])], 0)

func _propagate() -> void:
	if _dirty.is_empty(): return
	var list := _dirty.values()
	_dirty.clear()
	for g: Gadget in list:
		g.out_dirty = false
		var ws: Array = _out_wires.get(g.pid, [])
		for w in ws.duplicate():
			var dst: Gadget = gadgets.get(w[2])
			if dst == null or not g.outs.has(w[1]): continue
			if g.out_depth >= MAX_DEPTH:
				_cut_loop(w, g); continue
			deliver(dst, w[3], g.outs[w[1]], g.out_type(w[1]), g.out_depth)

func _cut_loop(w: Array, src: Gadget) -> void:
	_remove_wire(w[0], w[1], w[2], w[3])
	var msg := "Wire loop detected: %s -> %s was removed" % [w[1], w[3]]
	_notify_owner(src.owner, msg)
	_log("%s (gadget %d)" % [msg, src.pid])

## Writes a value to a gadget input (from a wire, or directly in tests) and queues its handler.
func deliver(dst: Gadget, name: String, value: Variant, from_type: String, depth: int) -> void:
	var t := dst.in_type(name)
	if t == "" or not GadgetDefs.compatible(from_type, t): return
	var v: Variant = GadgetDefs.coerce(value, t)
	if GadgetDefs.same(dst.ins.get(name), v): return
	dst.ins[name] = v
	dst.pending[name] = true
	dst.in_depth = maxi(dst.in_depth, depth)
	_pend[dst.pid] = dst
	if GadgetDefs.vis_of(dst.kind) == "in": _mark_vis(dst)

func set_out(g: Gadget, name: String, value: Variant, depth := 0) -> void:
	var v: Variant = GadgetDefs.coerce(value, g.out_type(name))
	if GadgetDefs.same(g.outs.get(name), v): return
	g.outs[name] = v
	g.out_depth = depth
	if not g.out_dirty: g.out_dirty = true; _dirty[g.pid] = g
	if GadgetDefs.vis_of(g.kind) == "out": _mark_vis(g)

func press(g: Gadget, duration: float) -> void:
	g.scratch["release"] = clock + clampf(duration, 0.05, 30.0)
	set_out(g, "Out", 1.0)

func _dispatch_inputs() -> void:
	if _pend.is_empty(): return
	var list := _pend.values()
	_pend.clear()
	for g: Gadget in list:
		var names := g.pending.keys()
		var depth := g.in_depth
		g.pending.clear(); g.in_depth = 0
		if g.kind == "chip":
			for nm in names: _push_input(g, nm)
			for nm in names:
				if g.state != Gadget.S_RUN: break
				if g.vm.has_function("on_input"):
					run_event(g, "on_input", [nm, LogicApi.to_lua(g.vm, g.ins.get(nm))], depth + 1)
		else:
			for nm in names: _gadget_input(g, nm, depth)

func _gadget_input(g: Gadget, name: String, _depth: int) -> void:
	match g.kind:
		"speaker":
			if name == "Play" and float(g.ins.Play) != 0.0:
				var snd: String = str(g.ins.Sound) if str(g.ins.Sound) != "" else str(g.cfg.get("sound", "click"))
				var pr := _prop(g.pid)
				if pr != null and world.ping.limits.take("speaker", g.pid): world.ping.send_near("speaker", pr.global_position, SFX, [g.pid, snd.substr(0, 40), clampf(float(g.ins.Volume), 0.0, 2.0)])
		"blockport": world.lblocks.port_drive(g)
		"blockwriter":
			if name == "Place" or (name == "Block" and float(g.ins.Place) != 0.0): _write_block(g)

func _write_block(g: Gadget) -> void:
	var pr := _prop(g.pid)
	if pr == null or world.voxels == null: return
	var cell := Vector3i(pr.global_position.floor()) + Vector3i(int(g.cfg.get("ox", 0)), int(g.cfg.get("oy", 1)), int(g.cfg.get("oz", 0)))
	if not world.voxels.in_bounds(cell): return
	var key := str(g.ins.Block) if str(g.ins.Block) != "" else str(g.cfg.get("block", "stone"))
	var id := 0
	if float(g.ins.Place) != 0.0:
		if not Registry.block_ids.has(key): return
		id = Registry.block_id(key)
	var owner: PlayerInfo = Game.players.get(g.owner)
	if not chip_trusted(g) and (owner == null or not world.mode.can_edit_block(owner, cell, id)): return
	if id == world.voxels.get_block(cell): return
	world.voxels.set_block_hand(cell, id, g.owner)

func _run_timers() -> void:
	for g: Gadget in gadgets.values():
		match g.kind:
			"chip":
				if g.state != Gadget.S_RUN or g.timers.is_empty(): continue
				for t in g.timers.duplicate():
					if g.state != Gadget.S_RUN: break
					if clock < t.at: continue
					if t.repeat: t.at = maxf(t.at + t.interval, clock + 0.001)
					else: g.timers.erase(t)
					if t.fn is BLFunc: run_fn(g, t.fn, [t.name], 0)
					elif g.vm.has_function("on_timer"): run_event(g, "on_timer", [t.name], 0)
			"button", "keypad":
				if g.scratch.has("release") and clock >= g.scratch.release:
					g.scratch.erase("release"); set_out(g, "Out", 0.0)
			"timer":
				if g.scratch.has("pulse_off"):
					g.scratch.erase("pulse_off"); set_out(g, "Out", 0.0)
				if float(g.ins.Enable) != 0.0:
					g.scratch["acc"] = float(g.scratch.get("acc", 0.0)) + STEP
					if g.scratch.acc >= maxf(0.05, float(g.cfg.get("interval", 1.0))):
						g.scratch.acc = 0.0
						g.scratch["pulse_off"] = true
						g.scratch["n"] = float(g.scratch.get("n", 0.0)) + 1.0
						set_out(g, "Count", g.scratch.n)
						set_out(g, "Out", 1.0)

func _sim_sensors() -> void:
	for g: Gadget in gadgets.values():
		match g.kind:
			"ranger":
				var pr := _prop(g.pid)
				if pr == null: continue
				var range := clampf(float(g.cfg.get("range", 20.0)), 0.5, 100.0)
				var dir := -pr.global_basis.z
				var ex: Array[RID] = RobotParts.own_rids(self, g, pr)   # a ranger does not see the machine it is bolted to
				var hit := world.aim(pr.global_position, dir, range, Layers.ALL_SOLID, ex)
				set_out(g, "Distance", float(hit.dist) if not hit.is_empty() else range)
				set_out(g, "Hit", 0.0 if hit.is_empty() else 1.0)
			"proximity":
				var pos := gadget_pos(g)
				var best := 1.0e9
				for p: PlayerInfo in Game.players.values():
					if p.ready and p.alive: best = minf(best, p.position.distance_to(pos))
				set_out(g, "Distance", minf(best, 9999.0))
				set_out(g, "Near", 1.0 if best <= float(g.cfg.get("radius", 5.0)) else 0.0)
			"plate":
				var pr := _prop(g.pid)
				if pr == null: continue
				var half := Registry.prop_size(pr.def_id) * 0.5
				var top := pr.global_position.y + half.y
				var n := 0
				for p: PlayerInfo in Game.players.values():
					if not p.ready or not p.alive: continue
					var d := p.position - pr.global_position
					if absf(d.x) <= half.x + 0.2 and absf(d.z) <= half.z + 0.2 and p.position.y - top > -0.3 and p.position.y - top < 0.7: n += 1
				set_out(g, "Count", float(n))
				set_out(g, "Pressed", 1.0 if n > 0 else 0.0)
			"gyro", "radar": RobotParts.sense(self, g)
			"wheel", "lever":
				var wp := _prop(g.pid)
				if wp == null: continue
				if g.kind == "wheel": MachineParts.sense_wheel(self, g, wp)
				else: MachineParts.sense_lever(self, g, wp)
			"blockreader":
				var pr := _prop(g.pid)
				if pr == null: continue
				var cell := Vector3i(pr.global_position.floor()) + Vector3i(int(g.cfg.get("ox", 0)), int(g.cfg.get("oy", 1)), int(g.cfg.get("oz", 0)))
				var id := world.voxels.get_block(cell) if world.voxels.in_bounds(cell) else 0
				set_out(g, "Block", str(Registry.block(id).get("key", "air")))
				set_out(g, "Solid", 1.0 if BlockTable.solid[id] == 1 else 0.0)

func _sim_physics(g: Gadget, dt: float) -> void:
	var pr := _prop(g.pid)
	if pr == null or pr.freeze: return
	if g.kind in ["thruster", "motor", "wheel"] and not world.factory.runs_at(pr.global_position): return   # unwatched thrusters and motors push nothing
	match g.kind:
		"wheel": MachineParts.drive_wheel(self, g, pr)
		"lever": MachineParts.drive_lever(self, g, pr)
		"thruster":
			var f := clampf(float(g.ins.Force), -1000.0, 1000.0) * 10.0
			if f != 0.0:
				pr.sleeping = false
				pr.apply_central_force(pr.global_basis.y * f)
		"motor":
			var sp := clampf(float(g.ins.Speed), -30.0, 30.0)
			var axis := pr.global_basis.y
			var cur := pr.angular_velocity.dot(axis)
			if sp != 0.0 or absf(cur) > 0.01 and g.scratch.get("spun", false):
				g.scratch["spun"] = sp != 0.0
				pr.sleeping = false
				pr.angular_velocity += axis * (sp - cur) * minf(1.0, dt * 8.0)
		"door", "piston":
			var dir := pr.global_basis.x if g.kind == "door" else pr.global_basis.y
			var open := clampf(float(g.ins.Open if g.kind == "door" else g.ins.Extend), 0.0, 1.0)
			var dist := clampf(float(g.cfg.get("distance", 2.0)), 0.0, 20.0)
			if not g.scratch.has("home"): g.scratch["home"] = pr.global_position; g.scratch["ext"] = 0.0
			var home: Vector3 = g.scratch.home
			if pr.held_by != 0:
				g.scratch["home"] = pr.global_position - dir * float(g.scratch.ext)
				return
			var target := home + dir * dist * open
			var delta := target - pr.global_position
			g.scratch["ext"] = clampf((pr.global_position - home).dot(dir), 0.0, dist)
			if delta.length() > 0.01:
				pr.sleeping = false
				pr.linear_velocity = delta.limit_length(float(g.cfg.get("speed", 3.0)) * 0.5) * 2.0
			elif pr.linear_velocity.length() > 0.01:
				pr.linear_velocity = Vector3.ZERO

## A slowed chip (g.scratch.slow = n, set by the tick watchdog) runs one tick in n.
func _tick_due(g: Gadget) -> bool:
	var n: int = int(g.scratch.get("slow", 1))
	return n <= 1 or (_slow_phase + g.pid) % n == 0

func _chip_ticks() -> void:
	_slow_phase += 1
	var t0 := Time.get_ticks_usec()
	var list: Array = []
	for g: Gadget in gadgets.values():
		if g.kind == "chip" and g.state == Gadget.S_RUN and g.vm.has_function("on_tick") and _tick_due(g): list.append(g)
	if list.is_empty(): return
	var n := list.size()
	for i in n:
		var g: Gadget = list[(i + _chip_cursor) % n]
		if g.state != Gadget.S_RUN: continue
		if Time.get_ticks_usec() - t0 > 8000: _chip_cursor = (_chip_cursor + i) % n; return
		if not world.factory.anchors.chip_may_run(g): continue   # nobody near: it sleeps, or runs at 2 Hz inside an Anchor area
		run_event(g, "on_tick", [STEP], 0)
	_chip_cursor = 0

# --- running chip code ---
func run_event(g: Gadget, fn_name: String, args: Array, depth: int) -> Array:
	if fn_name != "on_tick": g.scratch["last_ev"] = ["%s(%s)" % [fn_name, ", ".join(args.slice(0, 2).map(func(a: Variant) -> String: return ShareManager.fmt_value(a)))], clock]   # the signal x-ray shows it
	if g.state != Gadget.S_RUN or g.vm == null or not g.vm.has_function(fn_name): return BLVm.EMPTY
	return run_fn(g, g.vm.globals[fn_name], args, depth)

func run_fn(g: Gadget, fn: BLFunc, args: Array, depth: int) -> Array:
	if g.state != Gadget.S_RUN or g.vm == null: return BLVm.EMPTY
	if g.busy:
		if g.queued.size() < 16: g.queued.append([fn, args, depth])
		return BLVm.EMPTY
	var lim := perm.limits(g.trusted)
	var budget_key: int = int(g.scratch.get("budget_key", g.owner))   # robots of the league are budgeted one by one
	if g.scratch.has("cap_ops"): lim = _capped(lim, g)
	if int(lim.ops_second) > 0 and int(_owner_ops.get(budget_key, 0)) > int(lim.ops_second):
		halt(g, "line 0: owner instruction budget exceeded (%d ops per second)" % int(lim.ops_second)); return BLVm.EMPTY
	g.busy = true
	g.event_prints = 0
	_refresh_chip_table(g)
	var vm := g.vm
	vm.c.begin_event(int(lim.ops), int(lim.time_us))
	var t_start := Time.get_ticks_usec()
	var res := vm.call_fn(fn, args, 0)
	g.cost_us += Time.get_ticks_usec() - t_start
	g.busy = false
	var ops := vm.c.ops
	g.ops_last = ops; g.ops_total += ops
	_owner_ops[budget_key] = int(_owner_ops.get(budget_key, 0)) + ops
	g.stats_dirty = true
	if vm.c.failed:
		halt(g, vm.c.err); return BLVm.EMPTY
	_read_outputs(g, depth)
	g.alloc_acc += vm.c.entries - vm.c.live_entries
	if vm.since_gc >= 256 or g.alloc_acc >= 200:
		g.alloc_acc = 0
		var live := vm.gc()
		g.mem_entries = live[0]
		var emax := int(lim.entries)
		if emax > 0 and live[0] > emax:
			halt(g, "line 0: memory limit exceeded (%d table entries, limit %d)" % [live[0], emax]); return BLVm.EMPTY
	while not g.queued.is_empty():   # in place: g.queued is a VM root, so the tables of events that still wait survive the collections between them
		var e: Array = g.queued.pop_front()
		run_fn(g, e[0], e[1], e[2])
	return res

## The limits of a chip that something (the robot league, the tick watchdog) holds to a smaller budget.
func _capped(lim: Dictionary, g: Gadget) -> Dictionary:
	var l := lim.duplicate()
	l["ops"] = mini(int(lim.ops), int(g.scratch.cap_ops)) if int(lim.ops) > 0 else int(g.scratch.cap_ops)
	if g.scratch.has("cap_ops_second"): l["ops_second"] = mini(int(lim.ops_second), int(g.scratch.cap_ops_second)) if int(lim.ops_second) > 0 else int(g.scratch.cap_ops_second)
	return l

func _refresh_chip_table(g: Gadget) -> void:
	var ct: Variant = g.vm.globals.get("chip")
	if ct is BLTable:
		var p := gadget_pos(g)
		ct.hash["x"] = p.x; ct.hash["y"] = p.y; ct.hash["z"] = p.z

func _read_outputs(g: Gadget, depth: int) -> void:
	for pt in g.out_ports:
		var v: Variant = g.outputs_t.hash.get(pt[0])
		var cv: Variant
		match pt[1]:
			"vector":
				var vv: Variant = LogicApi.vec3(v)
				cv = vv if vv != null else Vector3.ZERO
			"string": cv = GadgetDefs.coerce(v, "string") if v != null else ""
			_: cv = GadgetDefs.coerce(v, "number")
		set_out(g, pt[0], cv, depth)

func halt(g: Gadget, msg: String) -> void:
	g.busy = false
	g.state = Gadget.S_ERROR
	g.err = msg
	g.timers.clear()
	g.queued.clear()
	sui.drop_chip(g.pid)
	_console(g, "ERROR: " + msg)
	_publish_status(g)
	_notify_owner(g.owner, "Chip halted: " + msg, true)
	_log("chip %d (%s) halted: %s" % [g.pid, g.owner_name, msg])

## Server log lines are queued and printed at most a few per second: console output can cost milliseconds.
func _log(text: String) -> void:
	if _log_q.size() < 20: _log_q.append(text)

func _log_flush() -> void:
	if _log_q.is_empty(): return
	var text := "[logic] " + "\n[logic] ".join(_log_q.slice(0, 4))
	if _log_q.size() > 4: text += "\n[logic] ... %d more" % (_log_q.size() - 4)
	_log_q.clear()
	WorkerThreadPool.add_task(func(): print(text))   # console output can block for 15 ms, never do it in the tick

func _notify_owner(peer: int, text: String, is_error := true) -> void:
	if peer > 0: Net.send(peer, NOTIFY, [text.substr(0, 200), is_error])

func _console(g: Gadget, text: String) -> void:
	var line := text.substr(0, 200)
	g.console.append(line)
	if g.console.size() > 60: g.console.remove_at(0)
	g.console_new.append(line)
	if g.console_new.size() > 40: g.console_new.remove_at(0)

func _refresh_trust() -> void:
	for g: Gadget in gadgets.values():
		if g.kind != "chip" or g.vm == null: continue
		var t := chip_trusted(g)
		if t == g.trusted: continue
		g.trusted = t
		_apply_limits(g)
		var ct: Variant = g.vm.globals.get("chip")
		if ct is BLTable: ct.hash["trusted"] = t
		if t and not g.vm.globals.has("game"): LogicGameApi.attach(self, g, g.vm)
		if not g.vm.globals.has("ui"): LogicUiApi.attach(self, g, g.vm)
		if not t:
			g.vm.globals.erase("game"); g.rules.clear(); note_rules(g)
			sui.untrusted(g)

func trust_changed() -> void:
	_refresh_trust()

## Trusting needs the player to be online (exact name); untrusting also works later. False = nobody matched.
func set_trusted(name: String, on: bool) -> bool:
	var ok := false
	var hits: Array[PlayerInfo] = []
	for p: PlayerInfo in Game.players.values():
		if p.name == name and p.uid != "": hits = [p]; break      # an exact match wins
		if p.name.to_lower() == name.to_lower() and p.uid != "": hits.append(p)
	if on and hits.size() > 1: return false                       # ambiguous: never trust two people at once
	for p: PlayerInfo in hits:
		if on: ok = perm.trust(p)
		else: ok = perm.untrust(p.uid) > 0
	if not on: ok = perm.untrust(name) > 0 or ok
	_refresh_trust()
	return ok

func _apply_limits(g: Gadget) -> void:
	var lim := perm.limits(g.trusted)
	var c := g.vm.c
	c.depth_max = mini(int(lim.depth), 90)
	c.entries_max = int(lim.entries); c.str_len_max = int(lim.str_len); c.str_max = int(lim.str_event); c.objs_max = int(lim.objs)

func _new_vm(g: Gadget) -> BLVm:
	var vm := BLVm.new()
	vm.rng.seed = g.pid * 7919 + 17
	vm.out = func(text: String):
		g.event_prints += 1
		if g.event_prints <= 12: _console(g, text)
		elif g.event_prints == 13: _console(g, "(print output limited to 12 lines per event)")
	return vm

## Compiles and installs code on a chip: hot swap. Returns "" or the error; the running version is kept on any error.
func upload_code(g: Gadget, text: String, restore_state: Variant = null) -> String:
	_sync_owner(g)
	var trusted_now := chip_trusted(g)
	var lim := perm.limits(trusted_now)
	if text.length() > int(lim.code): return "code is too long (%d characters, limit %d)" % [text.length(), int(lim.code)]
	var hdr := GadgetDefs.parse_header(text)
	if hdr.error != "": return "line 1: " + hdr.error
	var owned := 0
	for o: Gadget in gadgets.values():
		if o.kind == "chip" and o.owner == g.owner and o != g and o.state == Gadget.S_RUN: owned += 1
	if g.owner != 0 and owned >= int(lim.chips): return "chip limit reached (%d running chips per player)" % int(lim.chips)
	var nvm := _new_vm(g)
	var e := nvm.load_source(text)
	if e != "":
		nvm.dispose(); return e
	var snap := {"vm": g.vm, "timers": g.timers, "rules": g.rules, "trusted": g.trusted, "ins": g.in_ports, "outs": g.out_ports,
		"inputs": g.inputs_t, "outputs": g.outputs_t, "state": g.state_t}
	var old_state: Variant = g.vm.export_val(g.state_t) if g.vm != null and g.state_t != null else restore_state
	g.trusted = trusted_now
	g.timers = []; g.rules = {}
	g.in_ports = hdr.ins; g.out_ports = hdr.outs
	g.vm = nvm
	g.inputs_t = nvm.new_table(); g.outputs_t = nvm.new_table()
	g.state_t = nvm.import_val(old_state) if old_state != null else nvm.new_table()
	sui.stage_begin(g)   # what the new code declares with `ui` goes to a staging set until its main has run
	nvm.roots = [g.inputs_t, g.outputs_t, g.state_t, g.timers, g.rules, g.queued, g.ui_roots]
	_apply_limits(g)
	for pt in g.in_ports:
		if typeof(g.ins.get(pt[0])) != typeof(GadgetDefs.default_for(pt[1])): g.ins[pt[0]] = GadgetDefs.default_for(pt[1])
		_push_input(g, pt[0])
	LogicApi.attach(self, g, nvm)
	g.busy = true
	_refresh_chip_table(g)
	nvm.c.begin_event(int(lim.ops), int(lim.time_us))
	nvm.run_main()
	g.busy = false
	if nvm.c.failed:
		var msg := nvm.c.err
		nvm.dispose()
		sui.stage_discard(g)   # the old panels and their callbacks stay
		g.vm = snap.vm; g.timers = snap.timers; g.rules = snap.rules; g.trusted = snap.trusted
		g.in_ports = snap.ins; g.out_ports = snap.outs
		g.inputs_t = snap.inputs; g.outputs_t = snap.outputs; g.state_t = snap.state
		return msg
	sui.stage_commit(g)
	if snap.vm != null: (snap.vm as BLVm).dispose()
	g.pending_approval = false; pending_chips.erase(g.pid)
	g.scratch.erase("held_state"); g.scratch.erase("held_running")
	g.code = text
	g.state = Gadget.S_RUN; g.err = ""
	g.ops_last = nvm.c.ops
	g.queued.clear()
	_read_outputs(g, 0)
	var live := nvm.gc()
	g.mem_entries = live[0]
	note_rules(g)
	_console(g, "-- uploaded (%d chars)" % text.length())
	_publish_status(g)
	return ""

func _push_input(g: Gadget, name: String) -> void:
	if g.vm == null or g.inputs_t == null: return
	var v: Variant = g.ins.get(name)
	g.inputs_t.set_v(name, LogicApi.to_lua(g.vm, v))

func _sync_owner(g: Gadget) -> void:
	var pr := _prop(g.pid)
	if pr != null and pr.owner_peer != g.owner:
		g.owner = pr.owner_peer; g.owner_name = _name_of(g.owner)

func stop_chip(g: Gadget) -> void:
	if g.kind != "chip" or g.vm == null: return
	g.state = Gadget.S_STOPPED; g.timers.clear(); g.queued.clear()
	sui.drop_chip(g.pid)
	_publish_status(g)

# --- status and values ---
func _publish_status(g: Gadget) -> void:
	var text := ""
	if g.state == Gadget.S_ERROR: text = g.err
	elif g.state == Gadget.S_STOPPED: text = "waiting for the host to approve it" if g.pending_approval else "stopped"
	var ports := GadgetDefs.ports_string(g.in_ports, g.out_ports)
	statuses[g.pid] = {"state": g.state, "text": text, "ops": g.ops_last, "entries": g.mem_entries, "ports": ports}
	Net.broadcast(STATUS, [g.pid, g.state, text, g.ops_last, g.mem_entries, ports])
	status_changed.emit(g.pid)

func _stats_flush() -> void:
	for pid in _watchers.keys():
		var g: Gadget = gadgets.get(pid)
		var peers: Dictionary = _watchers[pid]
		if g == null or peers.is_empty(): continue
		var text := g.err if g.state == Gadget.S_ERROR else (("waiting for the host to approve it" if g.pending_approval else "stopped") if g.state == Gadget.S_STOPPED else "")
		var ports := GadgetDefs.ports_string(g.in_ports, g.out_ports)
		var new_lines := g.console_new.duplicate()
		for peer in peers.keys():
			Net.send(peer, STATUS, [pid, g.state, text, g.ops_last, g.mem_entries, ports])
			if not new_lines.is_empty(): Net.send(peer, CONSOLE, [pid, new_lines])
		g.console_new.clear()

func _vis_values(g: Gadget) -> Array:
	var out: Array = []
	match GadgetDefs.vis_of(g.kind):
		"in": for pt in g.in_ports: out.append(g.ins.get(pt[0]))
		"out": for pt in g.out_ports: out.append(g.outs.get(pt[0]))
	return out

func _mark_vis(g: Gadget) -> void:
	if GadgetDefs.vis_of(g.kind) != "none": _vis_dirty[g.pid] = g

func _vis_flush() -> void:
	if _vis_dirty.is_empty(): return
	var batch: Array = []
	for pid in _vis_dirty.keys():
		var g: Gadget = _vis_dirty[pid]
		if clock < g.vis_next: continue
		_vis_dirty.erase(pid)
		var arr := _vis_values(g)
		if vis.has(pid) and vis[pid] == arr: continue
		vis[pid] = arr
		g.vis_next = clock + 0.1
		batch.append([pid, arr])
		vis_changed.emit(pid)
	for i in range(0, batch.size(), 24):
		Net.broadcast(VALUES, [batch.slice(i, i + 24)])

# --- wires ---
func _may_modify(peer: int, g: Gadget) -> bool:
	if peer < 0 or peer == g.owner: return true
	return perm.is_admin(Game.players.get(peer)) or (world.mode != null and world.mode.shared_props())

func add_wire(src_pid: int, out: String, dst_pid: int, inn: String, peer := -1) -> String:
	var a: Gadget = gadgets.get(src_pid)
	var b: Gadget = gadgets.get(dst_pid)
	if a == null or b == null: return "that gadget is gone"
	if src_pid == dst_pid: return "a gadget cannot be wired to itself"
	var ot := a.out_type(out)
	var it := b.in_type(inn)
	if ot == "": return "no output called '%s'" % out
	if it == "": return "no input called '%s'" % inn
	if not GadgetDefs.compatible(ot, it): return "cannot wire a %s output to a %s input" % [ot, it]
	if not _may_modify(peer, a) or not _may_modify(peer, b): return "you can only wire your own gadgets"
	var lim := perm.limits(chip_trusted(b))
	var mine := 0
	for w in wires:
		var d: Gadget = gadgets.get(w[2])
		if d != null and d.owner == b.owner: mine += 1
	if b.owner != 0 and mine >= int(lim.wires): return "wire limit reached (%d)" % int(lim.wires)
	for w in wires.duplicate():
		if w[2] == dst_pid and w[3] == inn: _remove_wire(w[0], w[1], w[2], w[3], false)
	var nw: Array = [src_pid, out, dst_pid, inn]
	wires.append(nw)
	if not _out_wires.has(src_pid): _out_wires[src_pid] = []
	_out_wires[src_pid].append(nw)
	Net.broadcast(WIRE_DELTA, [true, src_pid, out, dst_pid, inn])
	wires_changed.emit()
	a.out_depth = 0
	if not a.out_dirty: a.out_dirty = true; _dirty[src_pid] = a
	return ""

func _remove_wire(src_pid: int, out: String, dst_pid: int, inn: String, reset := true) -> void:
	for i in wires.size():
		var w: Array = wires[i]
		if w[0] == src_pid and w[1] == out and w[2] == dst_pid and w[3] == inn:
			wires.remove_at(i)
			if _out_wires.has(src_pid): _out_wires[src_pid].erase(w)
			Net.broadcast(WIRE_DELTA, [false, src_pid, out, dst_pid, inn])
			wires_changed.emit()
			var d: Gadget = gadgets.get(dst_pid)
			if reset and d != null: deliver(d, inn, GadgetDefs.default_for(d.in_type(inn)), d.in_type(inn), 0)
			return

## Removes every wire touching a gadget; the inputs of the gadgets they fed fall back to 0 unless `reset` is false.
func remove_wires_of(pid: int, reset := true) -> void:
	for w in wires.duplicate():
		if w[0] == pid or w[2] == pid: _remove_wire(w[0], w[1], w[2], w[3], reset)

func wires_of(pid: int) -> Array:
	return wires.filter(func(w): return w[0] == pid or w[2] == pid)

# --- network handlers (server) ---
func _sv_code_part(peer: int, d: Array) -> void:
	var pid: int = d[0]
	var up: Dictionary = _uploads.get(peer, {})
	if d[1] == 0 or up.is_empty() or up.pid != pid: up = {"pid": pid, "count": d[2], "parts": []}
	if d[1] != up.parts.size() or d[2] != up.count or d[2] < 1 or d[2] > 100: _uploads.erase(peer); return
	up.parts.append(d[3])
	_uploads[peer] = up
	var total := 0
	for part: PackedByteArray in up.parts: total += part.size()
	if total > 300000: _uploads.erase(peer); Net.send(peer, RESULT, [pid, false, "code is too long"]); return
	if up.parts.size() < up.count: return
	_uploads.erase(peer)
	var bytes := PackedByteArray()
	for part: PackedByteArray in up.parts: bytes.append_array(part)
	var g: Gadget = gadgets.get(pid)
	if g == null or g.kind != "chip":
		Net.send(peer, RESULT, [pid, false, "that chip is gone"]); return
	if not _may_modify(peer, g):
		Net.send(peer, RESULT, [pid, false, "only the owner or an admin can change this chip"]); return
	var author := g.author_uid
	var author_name := g.author_name
	g.author_uid = _uid_of(peer)   # code runs with its uploader's trust, never with the chip owner's
	g.author_name = _name_of(peer)
	var was_ai := g.ai_authored
	g.ai_authored = false
	var err_text := upload_code(g, bytes.get_string_from_utf8())
	if err_text != "": g.author_uid = author; g.author_name = author_name; g.ai_authored = was_ai
	Net.send(peer, RESULT, [pid, err_text == "", err_text if err_text != "" else "Uploaded: %d ops, running" % g.ops_last])

func _sv_code_req(peer: int, d: Array) -> void:
	var g: Gadget = gadgets.get(d[0])
	if g == null: return
	if g.kind != "chip":
		send_config(peer, g.pid); return
	if not _watchers.has(g.pid): _watchers[g.pid] = {}
	_watchers[g.pid][peer] = true
	var bytes := g.code.to_utf8_buffer()
	var count := maxi(1, ceili(float(bytes.size()) / PART))
	for i in count:
		Net.send(peer, CODE_DATA, [g.pid, i, count, bytes.slice(i * PART, (i + 1) * PART)])
	var text := g.err if g.state == Gadget.S_ERROR else ("stopped" if g.state == Gadget.S_STOPPED else "")
	Net.send(peer, STATUS, [g.pid, g.state, text, g.ops_last, g.mem_entries, GadgetDefs.ports_string(g.in_ports, g.out_ports)])
	Net.send(peer, CONSOLE, [g.pid, g.console.duplicate()])
	g.console_new.clear()

func _sv_wire_add(peer: int, d: Array) -> void:
	var e := add_wire(d[0], d[1], d[2], d[3], peer)
	if e != "": Net.send(peer, NOTIFY, [e, true])

func _sv_wire_clear(peer: int, d: Array) -> void:
	var g: Gadget = gadgets.get(d[0])
	if g == null or not _may_modify(peer, g): return
	remove_wires_of(g.pid)

func _sv_input(peer: int, d: Array) -> void:
	var g: Gadget = gadgets.get(d[0])
	var pl: PlayerInfo = Game.players.get(peer)
	var pr := _prop(d[0])
	if g == null or g.kind != "keypad" or pl == null or pr == null: return
	if pr.global_position.distance_to(pl.position + Vector3.UP) > 10.0: return
	var entry: String = d[2].substr(0, 12)
	var n: Variant = BLVm.str_to_num(entry)
	set_out(g, "Code", n if n != null else 0.0)
	if entry == str(g.cfg.get("code", "")):
		press(g, float(g.cfg.get("duration", 0.5)))
		Net.send(peer, NOTIFY, ["Access granted", false])
	else:
		Net.send(peer, NOTIFY, ["Wrong code", true])

func _sv_sync_req(peer: int, _d: Array) -> void:
	arcade.sync_to(peer)
	Net.send(peer, WIRES, [wires.duplicate(true)])
	var batch: Array = []
	for pid in vis: batch.append([pid, vis[pid]])
	for i in range(0, batch.size(), 24): Net.send(peer, VALUES, [batch.slice(i, i + 24)])
	for pid in statuses:
		var s: Dictionary = statuses[pid]
		Net.send(peer, STATUS, [pid, s.state, s.text, s.ops, s.entries, s.ports])

func _sv_cfg_set(peer: int, d: Array) -> void:
	var g: Gadget = gadgets.get(d[0])
	if g == null or not _may_modify(peer, g): return
	for f in GadgetDefs.cfg_of(g.kind):
		if f[0] != d[1]: continue
		if f[1] == "number":
			var n: Variant = BLVm.str_to_num(d[2])
			if n == null: return
			g.cfg[f[0]] = clampf(n, -1.0e6, 1.0e6)
		else: g.cfg[f[0]] = (d[2] as String).substr(0, 40)
		return

func _sv_chip_ctl(peer: int, d: Array) -> void:
	var g: Gadget = gadgets.get(d[0])
	if g == null or g.kind != "chip": return
	if d[1] == "unwatch":
		if _watchers.has(g.pid): _watchers[g.pid].erase(peer)
		return
	if not _may_modify(peer, g): return
	match d[1]:
		"stop": stop_chip(g)
		"start", "restart":
			if g.pending_approval:
				if perm.is_admin(Game.players.get(peer)): approve_chips(g.pid)
				else: Net.send(peer, NOTIFY, ["This chip came from another computer's save: the host must approve it first.", true])
			elif g.code != "":
				var e := upload_code(g, g.code)
				if e != "": Net.send(peer, NOTIFY, [e, true])

## Returns the config of a gadget to its owner (for the config panel).
func send_config(peer: int, pid: int) -> void:
	var g: Gadget = gadgets.get(pid)
	if g != null: Net.send(peer, OPEN_UI, [pid, "config", g.cfg.duplicate()])

# --- admin ---
func _sv_admin(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if not perm.is_admin(p): Net.send(peer, NOTIFY, ["Only admins can do that", true]); return
	Net.send(peer, NOTIFY, [admin_command(d[0], d[1]), false])

## Admin API (also behind /trust etc.): cmd = trust | untrust | list | mode | stop | chips. Returns the reply text.
func admin_command(cmd: String, arg: String) -> String:
	match cmd:
		"trust":
			if arg.strip_edges() == "": return "Usage: /trust <player name>"
			if not set_trusted(arg.strip_edges(), true): return "No single player called %s is online (names must match exactly when two differ only by case)" % arg
			return "%s can now run trusted scripts (script_trust is %s)" % [arg, perm.mode]
		"untrust":
			if not set_trusted(arg.strip_edges(), false): return "%s was not trusted" % arg
			return "%s is no longer trusted" % arg
		"list":
			return "script_trust=%s%s, trusted players: %s" % [perm.mode, " (unlimited)" if perm.unlimited else "", ", ".join(perm.names.values()) if not perm.names.is_empty() else "none"]
		"mode":
			if arg not in ["none", "admins", "all"]: return "Usage: /scriptmode none|admins|all"
			perm.mode = arg; _refresh_trust(); return "script_trust is now %s (until restart)" % arg
		"stop":
			var n := 0
			for g: Gadget in gadgets.values():
				if g.kind == "chip" and g.state == Gadget.S_RUN and (arg == "" or g.owner_name.to_lower() == arg.to_lower()): stop_chip(g); n += 1
			return "Stopped %d chip(s)" % n
		"approve":
			var n := approve_chips()
			return "Started %d chip(s) from the loaded world" % n if n > 0 else "No chips are waiting for approval"
		"chips":
			var by := {}
			var owner_of := {}
			for g: Gadget in gadgets.values():
				if g.kind == "chip" and g.state != Gadget.S_EMPTY:
					by[g.owner_name] = by.get(g.owner_name, 0) + 1
					owner_of[g.owner_name] = g.owner
			var names: Array = by.keys()
			var ui := {}
			for k: String in names: ui[k] = sui.stats_of(int(owner_of[k]))
			names.sort_custom(func(a: String, b: String) -> bool: return int(ui[a].bps) > int(ui[b].bps) or (int(ui[a].bps) == int(ui[b].bps) and int(by[a]) > int(by[b])))   # the busiest panels first
			return "Chips: " + (", ".join(names.map(func(k: String) -> String: return "%s=%d%s" % [k, by[k], " (%d panels, %d B/s)" % [ui[k].panels, ui[k].bps] if int(ui[k].panels) > 0 else ""])) if not names.is_empty() else "none")
	return "Unknown logic command"

## For D's chat: returns true when `text` was one of the script admin commands (the reply goes to the player).
## /trust <name>  /untrust <name>  /trustlist  /scriptmode none|admins|all  /chipstop [name]  /chips
func chat_command(p: PlayerInfo, text: String) -> bool:
	if not text.begins_with("/"): return false
	var sp := text.find(" ")
	var cmd := (text.substr(1, sp - 1) if sp > 0 else text.substr(1)).to_lower()
	var arg := text.substr(sp + 1).strip_edges() if sp > 0 else ""
	var map := {"trust": "trust", "untrust": "untrust", "trustlist": "list", "scriptmode": "mode", "chipstop": "stop", "chips": "chips", "approvechips": "approve"}
	if cmd == "watchdog":
		if not perm.is_admin(p): _notify_owner(p.id, "Only admins can use /watchdog", true)
		else: _notify_owner(p.id, world.watchdog.admin_command(arg), false)
		return true
	if not map.has(cmd): return false
	if not perm.is_admin(p):
		_notify_owner(p.id, "Only admins can use /" + cmd, true)
	else:
		_notify_owner(p.id, admin_command(map[cmd], arg), false)
	return true

# --- saving ---
## For B's world save: per prop, {"cfg", "code", "state", "owner"} of a gadget prop, {} for others.
func prop_save(pid: int) -> Dictionary:
	var g: Gadget = gadgets.get(pid)
	if g == null: return {}
	var d := {"cfg": g.cfg.duplicate(), "owner_name": g.owner_name, "author": g.author_uid, "author_name": g.author_name, "ai": g.ai_authored}
	if g.kind == "chip":
		d["code"] = g.code
		d["running"] = g.state == Gadget.S_RUN or bool(g.scratch.get("wd_stopped", false))   # a chip the watchdog holds is saved as running
		if g.vm != null and g.state_t != null: d["state"] = g.vm.export_val(g.state_t)
		elif g.scratch.has("held_running"):   # a chip that did not start when the world loaded (or waits for approval) keeps what it was saved with, so the next save does not write the loss to disk
			d["running"] = bool(g.scratch.held_running)
			if g.scratch.get("held_state") != null: d["state"] = g.scratch.held_state
	return d

## For B's world load, after the prop exists. Chips start again when they were running.
func prop_load(pid: int, d: Dictionary) -> void:
	var g: Gadget = gadgets.get(pid)
	if g == null or d.is_empty(): return
	g.author_uid = "" if foreign_load else str(d.get("author", ""))   # an author id from another computer proves nothing
	g.author_name = "" if foreign_load else str(d.get("author_name", ""))
	g.ai_authored = bool(d.get("ai", false))
	for k in d.get("cfg", {}): if g.cfg.has(k): g.cfg[k] = d.cfg[k]
	if g.kind == "chip" and str(d.get("code", "")) != "":
		if d.get("owner_name", "") != "": g.owner_name = d.owner_name
		g.code = d.code
		if foreign_load:
			_hold_for_approval(g, d)
			return
		g.scratch["loading"] = true   # its main part may use the game API although nobody is in the world yet (AnchorManager.unwatched_chip)
		var e := upload_code(g, d.code, d.get("state"))
		g.scratch.erase("loading")
		if e != "" or not d.get("running", true):
			if e != "":
				halt(g, e)
				g.scratch["held_state"] = d.get("state"); g.scratch["held_running"] = bool(d.get("running", true))
			else: stop_chip(g)

## A chip from a save made elsewhere does not run: it keeps its code, ports and saved state and waits for approval.
func _hold_for_approval(g: Gadget, d: Dictionary) -> void:
	var hdr := GadgetDefs.parse_header(g.code)
	if hdr.error == "":
		g.in_ports = hdr.ins; g.out_ports = hdr.outs
		for pt in g.in_ports: g.ins[pt[0]] = GadgetDefs.default_for(pt[1])
		for pt in g.out_ports: g.outs[pt[0]] = GadgetDefs.default_for(pt[1])
	g.state = Gadget.S_STOPPED; g.pending_approval = true
	g.scratch["held_state"] = d.get("state"); g.scratch["held_running"] = bool(d.get("running", true))
	if g.pid not in pending_chips: pending_chips.append(g.pid)
	_publish_status(g)

## Text lines for the approval prompt: who wrote what.
func pending_lines() -> Array:
	var out := []
	for pid in pending_chips:
		var g: Gadget = gadgets.get(pid)
		if g != null and g.pending_approval:
			out.append("%s's chip (%d lines)" % [g.owner_name if g.owner_name != "" else "someone", g.code.count("\n") + 1])
	return out

## Admin action: run every waiting chip (or only `only_pid`). Returns how many started. A chip never gains script
## trust this way: its author is unknown, so it runs as an ordinary chip.
func approve_chips(only_pid := 0) -> int:
	var n := 0
	for pid in pending_chips.duplicate():
		var g: Gadget = gadgets.get(pid)
		if g == null or not g.pending_approval or (only_pid != 0 and pid != only_pid): continue
		g.pending_approval = false
		pending_chips.erase(pid)
		var e := upload_code(g, g.code, g.scratch.get("held_state"))
		if e != "": halt(g, e)
		elif not bool(g.scratch.get("held_running", true)): stop_chip(g)
		n += 1
	return n

## Drops the approval flag without running anything (the chips stay stopped and can be started by hand).
func decline_chips() -> void:
	for pid in pending_chips:
		var g: Gadget = gadgets.get(pid)
		if g != null: g.pending_approval = false
	pending_chips.clear()

func wires_save() -> Array: return wires.duplicate(true)

## pid_map: saved pid -> current pid (empty = same ids).
func wires_load(list: Array, pid_map := {}) -> void:
	for w in list:
		if not (w is Array) or w.size() != 4: continue
		add_wire(int(pid_map.get(w[0], w[0])), str(w[1]), int(pid_map.get(w[2], w[2])), str(w[3]))
