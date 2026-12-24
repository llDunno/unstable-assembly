class_name AiServer
extends Node
## Server side of AI access (runs on a dedicated server and on a listen host). It never speaks MCP and never sees a
## token: it receives AI-flagged requests from a player's own client (AiNet.ACT), checks the server policy, the area
## the player ticked, the call rate and the player's ordinary rights, applies the change through the same server code
## a click would reach, and journals it so the whole AI session can be undone. server.cfg [server]:
##   allow_ai = off | trusted | all        (default off; /ai off|trusted|all changes it while running)
##   allow_ai_trusted_scripts = false      AI-written chip code runs with the `game` API only when this is true AND the player is trusted
## The flag is set by the client: a modified client could act without it, exactly like a macro tool. The policy binds
## the official client and makes AI use visible. It is not anti-cheat.
static var instance: AiServer
const JOURNAL_MAX := 2000
const LOG_MAX := 50
const MAX_CELLS := 256
const MAX_VOLUME := 4096
const MAX_IDS := 64
const BUILD_OPS := ["block_set", "prop_spawn", "prop_move", "prop_remove", "prop_paint", "constraint_add", "constraint_remove", "wire_add", "wire_remove", "gadget_config"]
const CHIP_OPS := ["chip_read", "chip_write", "chip_control"]

var mode := "off"
var trusted_scripts := false
var allow := {}            ## uid -> true: may use AI even in "trusted" mode
var deny := {}             ## uid -> true: may not
var providers := {}        ## id -> object with ai_server_call(peer, tool, args) -> Dictionary
var _want := {}            ## peer -> area mask the player asked for (AI access switched on in their settings)
var _active := {}          ## peer -> area mask while that player has AI access switched on AND the server allows it
var _bucket := {}          ## peer -> {tokens, last, minute: Array of times}
var _journal := {}         ## peer -> Array of undo entries
var _log := {}             ## peer -> Array of {t, op, ok, text}
var _objs := {}            ## pid -> peer: props AI calls created or changed
var _uploads := {}
var _marks_dirty := false
var _marks_t := 0.0
var _init_done := false
var _world: World

func _enter_tree() -> void: instance = self
func _exit_tree() -> void: if instance == self: instance = null

func _ready() -> void:
	Net.on_server(AiNet.STATE, _sv_state, [Proto.B, Proto.I], 4, false)
	Net.on_server(AiNet.ACT, _sv_act, [Proto.I, Proto.S, Proto.I, Proto.I, Proto.BYTES], 60)
	Net.on_server(AiNet.UNDO, _sv_undo, [Proto.I, Proto.I], 2)
	Net.peer_left.connect(_peer_left)
	Game.session_started.connect(_on_session)

static func scripts_trusted() -> bool: return instance != null and instance.trusted_scripts

func _on_session() -> void:
	if not Net.is_server() or Game.world == null: return
	if not _init_done:
		_init_done = true
		var fallback: Variant = "off" if Net.is_dedicated() else Config.setting("ai_server_mode", "off")
		mode = str(Config.sv("allow_ai", fallback)).to_lower()
		if mode not in ["off", "trusted", "all"]: mode = "off"
		trusted_scripts = bool(Config.sv("allow_ai_trusted_scripts", false))
		if mode != "off": print("[ai] AI access is %s on this server" % mode)
	_world = Game.world
	_journal.clear(); _objs.clear(); _marks_dirty = true
	_world.props.prop_removed.connect(func(p: Prop) -> void: if _objs.erase(p.pid): _marks_dirty = true)

# --- policy ---------------------------------------------------------------------------------------------------------
## "" when this player may use AI access here, else the sentence the player is shown.
func why_not(p: PlayerInfo) -> String:
	if mode == "off": return "This server does not allow AI access (allow_ai = off in server.cfg; the host of a game you started yourself switches it under This server in the AI settings)."
	if deny.has(p.uid): return "An admin withdrew AI access for you on this server."
	if mode == "trusted" and not allow.has(p.uid) and not (Game.world != null and Game.world.logic.perm.is_trusted(p.uid, p)):
		return "This server allows AI access for trusted players only."
	return ""

func set_mode(m: String) -> void:
	mode = m
	print("[ai] AI access is now %s" % m)
	for p: PlayerInfo in Game.players.values():
		_recompute(p)
	_marks_dirty = true

func _send_policy(p: PlayerInfo) -> void:
	var why := why_not(p)
	Net.send(p.id, AiNet.POLICY, [mode, why == "", trusted_scripts and Game.world != null and Game.world.logic.perm.is_trusted(p.uid, p), why])

func is_active(peer: int) -> bool: return _active.has(peer)

func _sv_state(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null: return
	if d[0]: _want[peer] = d[1] & ((1 << AiNet.AREAS.size()) - 1)
	else: _want.erase(peer)
	_recompute(p)
	Net.send(peer, AiNet.MARKS, [_active.keys(), _objs.keys()])

## Active = wanted by the player and allowed by the server. Called whenever either changes.
func _recompute(p: PlayerInfo) -> void:
	var was := _active.has(p.id)
	if _want.has(p.id) and why_not(p) == "": _active[p.id] = _want[p.id]
	else: _active.erase(p.id)
	if was != _active.has(p.id):
		_note(p.id, "state", true, "AI access switched %s" % ("on" if _active.has(p.id) else "off"))
		print("[ai] %s: AI access %s" % [p.name, "on" if _active.has(p.id) else "off"])
	_marks_dirty = true
	if p.ready: _send_policy(p)

func _peer_left(peer: int) -> void:
	_want.erase(peer); _active.erase(peer); _bucket.erase(peer); _uploads.erase(peer); _journal.erase(peer)
	for pid in _objs.keys(): if _objs[pid] == peer: _objs.erase(pid)
	_marks_dirty = true

func _process(dt: float) -> void:
	if not _marks_dirty or not Net.is_server(): return
	_marks_t += dt
	if _marks_t < 0.25: return
	_marks_t = 0.0; _marks_dirty = false
	Net.broadcast(AiNet.MARKS, [_active.keys(), _objs.keys()])

# --- chat commands (/ai ...) ----------------------------------------------------------------------------------------
func command(peer: int, p: PlayerInfo, rest: String) -> void:
	var a := rest.split(" ", false)
	var sub := a[0].to_lower() if not a.is_empty() else "status"
	var admin := Game.world != null and Game.world.logic.perm.is_admin(p)
	if sub != "status" and not admin: _tell(peer, "Only admins can use /ai %s." % sub, Services.ERROR); return
	match sub:
		"status":
			var who := _active.keys().map(func(i: int) -> String: return Game.players[i].name if Game.players.has(i) else "?")
			_tell(peer, "AI access: %s. Scripts with the game API: %s. Using it now: %s." % [mode, "allowed for trusted players" if trusted_scripts else "never", ", ".join(who) if not who.is_empty() else "nobody"])
		"off", "trusted", "all":
			set_mode(sub); Game.services.system_message("%s set AI access to %s." % [p.name, sub])
		"allow", "deny":
			var t := Game.services._find_player(" ".join(a.slice(1)))
			if t == null: _tell(peer, "No such player.", Services.ERROR); return
			if sub == "allow": allow[t.uid] = true; deny.erase(t.uid)
			else:
				deny[t.uid] = true; allow.erase(t.uid)
			_recompute(t)
			_tell(peer, "%s may%s use AI access on this server." % [t.name, "" if sub == "allow" else " not"], Services.GOOD)
		"log":
			var t := Game.services._find_player(" ".join(a.slice(1)))
			if t == null: _tell(peer, "Usage: /ai log <player>", Services.ERROR); return
			var lines: Array = _log.get(t.id, [])
			_tell(peer, "Last %d AI calls of %s:" % [lines.size(), t.name])
			for l in lines: _tell(peer, "  %s %s %s %s" % [l.t, l.op, "ok" if l.ok else "refused", McpText.clean(str(l.text), 80)])
		_: _tell(peer, "Usage: /ai status | off | trusted | all | allow <player> | deny <player> | log <player>", Services.ERROR)

func _tell(peer: int, text: String, color := Services.SYSTEM) -> void: Game.services._tell(peer, text, color)

func _note(peer: int, op: String, ok: bool, text: String) -> void:
	var l: Array = _log.get_or_add(peer, [])
	l.append({"t": Time.get_time_string_from_system(), "op": op, "ok": ok, "text": text})
	if l.size() > LOG_MAX: l.pop_front()

# --- requests ---------------------------------------------------------------------------------------------------------
func _sv_act(peer: int, d: Array) -> void:
	var up: Dictionary = _uploads.get(peer, {})
	if d[2] == 0 or up.get("call", -1) != d[0]: up = {"call": d[0], "op": d[1], "parts": [], "count": d[3]}
	if d[2] != up.parts.size() or d[3] != up.count or d[3] < 1 or d[3] > 100: _uploads.erase(peer); return
	up.parts.append(d[4])
	_uploads[peer] = up
	if up.parts.size() < up.count: return
	_uploads.erase(peer)
	var bytes := PackedByteArray()
	for part: PackedByteArray in up.parts: bytes.append_array(part)
	if bytes.size() > AiNet.MAX_REQUEST: _reply(peer, d[0], _fail("request too large")); return
	var args: Variant = McpJson.parse(bytes.get_string_from_utf8())
	if not args is Dictionary: _reply(peer, d[0], _fail("request is not a JSON object")); return
	var res := _exec(peer, d[1], args)
	_reply(peer, d[0], res)

func _fail(msg: String, extra := {}) -> Dictionary:
	var r := {"ok": false, "message": msg}
	r.merge(extra); return r

func _reply(peer: int, call: int, res: Dictionary) -> void:
	var parts := AiNet.parts_of(res)
	for i in parts.size(): Net.send(peer, AiNet.RESULT, [call, i, parts.size(), parts[i]])

func _area_of(op: String) -> String:
	if op in CHIP_OPS: return "chips"
	if op in BUILD_OPS or op.begins_with("blueprint"): return "build"
	if op == "gm_action": return "gm"
	if op.begins_with("forge"): return "modeler"
	return "read"

func _exec(peer: int, op: String, a: Dictionary) -> Dictionary:
	var p: PlayerInfo = Game.players.get(peer)
	var w := Game.world
	if p == null or w == null or not p.ready: return _fail("you are not in the game yet")
	var why := why_not(p)
	if why != "": _note(peer, op, false, why); return _fail(why)
	if not _active.has(peer): return _fail("AI access is not switched on for this player")
	var area := ("gm" if str(a.get("provider", "")) == "gm" else "build") if op == "provider" else _area_of(op)
	if not AiNet.has_area(_active[peer], area): return _fail("the player has not allowed the %s area" % area)
	if not _take(peer): _note(peer, op, false, "rate limit"); return _fail("too many AI calls: at most %d per second and %d per minute" % [AiNet.CALLS_PER_SECOND, AiNet.CALLS_PER_MINUTE])
	var res: Dictionary
	if op == "permit": res = {"ok": true, "message": "allowed"}   # a tool that runs in the client (modeler, blueprints) asks first
	elif op in CHIP_OPS: res = _chip(p, op, a)
	elif op in BUILD_OPS: res = _build(p, op, a)
	elif op == "provider":
		var pv: Object = providers.get(str(a.get("provider", "")))
		res = pv.ai_server_call(peer, str(a.get("tool", "")), a.get("args", {})) if pv != null else _fail("that feature is not on this server")
	else: res = _fail("unknown operation")
	_note(peer, op, bool(res.get("ok", false)), str(res.get("message", "")))
	return res

func _take(peer: int) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	var b: Dictionary = _bucket.get_or_add(peer, {"tokens": AiNet.CALLS_PER_SECOND, "last": now, "minute": []})
	b.tokens = minf(AiNet.CALLS_PER_SECOND, b.tokens + (now - b.last) * AiNet.CALLS_PER_SECOND); b.last = now
	b.minute = b.minute.filter(func(t: float) -> bool: return now - t < 60.0)
	if b.tokens < 1.0 or b.minute.size() >= AiNet.CALLS_PER_MINUTE: return false
	b.tokens -= 1.0; b.minute.append(now)
	return true

# --- helpers shared by the executors ----------------------------------------------------------------------------------
func _vec(v: Variant) -> Variant:
	if v is Dictionary and v.has("x") and v.has("y") and v.has("z"):
		var o := Vector3(float(v.x), float(v.y), float(v.z))
		if o.is_finite(): return o
	return null

func _prop_for(p: PlayerInfo, pid: Variant, tool: String) -> Variant:
	var prop: Prop = _world_props().get_prop(int(pid)) if pid is float or pid is int else null
	if prop == null: return "there is no object %s" % str(pid)
	var w := Game.world
	if not w.props.may_modify(p, prop): return "object %d belongs to another player: you may not change it" % prop.pid
	if not w.mode.can_use_tool(p, tool, prop): return "this game mode does not allow that here"
	if w.players.eye(p).distance_to(prop.global_position) > PropNet.TOOL_RANGE + prop.radius() + 2.0:
		return "object %d is %.0f m away: tools reach %d m" % [prop.pid, w.players.eye(p).distance_to(prop.global_position), int(PropNet.TOOL_RANGE)]
	return prop

func _world_props() -> PropManager: return Game.world.props

func _push(peer: int, entry: Dictionary) -> void:
	var j: Array = _journal.get_or_add(peer, [])
	j.append(entry)
	if j.size() > JOURNAL_MAX: j.pop_front()

func _tag(peer: int, pid: int) -> void:
	_objs[pid] = peer; _marks_dirty = true

func _dirty_pose(prop: Prop) -> void:
	prop.sleeping = false
	Game.world.props._awake[prop.pid] = true   # the next snapshot tick sends the pose, also for frozen props

# --- building ---------------------------------------------------------------------------------------------------------------
func _build(p: PlayerInfo, op: String, a: Dictionary) -> Dictionary:
	var w := Game.world
	var peer := p.id
	match op:
		"block_set":
			var cells: Variant = a.get("cells")
			if not cells is Array or cells.size() > MAX_VOLUME: return _fail("cells must be a list of at most %d" % MAX_VOLUME)
			var done := 0; var refused := 0; var first_refusal := ""
			var changes: Array = []
			for c in cells:
				if not c is Array or c.size() != 4: return _fail("each cell is [x, y, z, block id]")
				var cell := Vector3i(int(c[0]), int(c[1]), int(c[2])); var id := int(c[3])
				if not w.voxels.in_bounds(cell) or not BlockTable.valid(id): refused += 1; first_refusal = first_refusal if first_refusal != "" else "outside the world or unknown block"; continue
				var cur := w.voxels.get_block(cell)
				if not w.voxels.has_method("_may_edit") or not w.voxels._may_edit(p, cell, id, cur):
					refused += 1
					if first_refusal == "": first_refusal = _why_block(p, cell, id, cur)
					continue
				if w.voxels.set_block_hand(cell, id, peer): done += 1; changes.append([cell, cur, id])
			if not changes.is_empty(): _push(peer, {"k": "blocks", "cells": changes})
			return {"ok": done > 0 or cells.is_empty(), "message": "%d changed, %d refused%s" % [done, refused, (" (" + first_refusal + ")") if refused > 0 else ""], "changed": done, "refused": refused}
		"prop_spawn":
			var pos: Variant = _vec(a.get("pos"))
			var def_id := str(a.get("def", ""))
			if pos == null: return _fail("pos must be {x, y, z}")
			if not Registry.has_prop(def_id) or Registry.prop(def_id).get("vehicle", false): return _fail("unknown prop '%s' (search the catalogue); vehicles are not spawned by AI calls" % McpText.clean(def_id, 60))
			if not w.voxels.near_world(pos): return _fail("position is outside the world")
			var size := Registry.prop_size(def_id)
			var eye := w.players.eye(p)
			if eye.distance_to(pos) > PropNet.REACH + size.length() * 0.5 + 1.0: return _fail("that is %.0f m from the player: props can be placed up to %d m away" % [eye.distance_to(pos), int(PropNet.REACH + size.length() * 0.5 + 1.0)])
			if w.props.count_for(peer) >= w.mode.max_props() or w.props.props.size() >= int(Config.sv("max_props_total", 400)): return _fail("prop limit reached")
			if not w.mode.can_spawn_prop(p, def_id, pos): return _fail("this game mode does not allow spawning that here")
			var yaw := deg_to_rad(float(a.get("yaw", 0.0)))
			var b := Basis(Vector3.UP, yaw)
			var e := size * 0.5
			var half := Vector3(absf(b.x.x) * e.x + absf(b.y.x) * e.y + absf(b.z.x) * e.z, absf(b.x.y) * e.x + absf(b.y.y) * e.y + absf(b.z.y) * e.z, absf(b.x.z) * e.x + absf(b.y.z) * e.y + absf(b.z.z) * e.z)
			if w.players.overlaps_player(AABB(pos - half, half * 2.0)): return _fail("a player stands there")
			var prop := w.props.spawn(def_id, Transform3D(b, pos), peer, bool(a.get("frozen", false)))
			if prop == null: return _fail("could not spawn (prop limit of the server)")
			w.props.push_undo(peer, {"k": "spawn", "ids": [prop.pid]})
			w.props.fx("spawn", pos)
			_tag(peer, prop.pid); _push(peer, {"k": "spawn", "pid": prop.pid})
			return {"ok": true, "message": "spawned %s as object %d" % [def_id, prop.pid], "ids": [prop.pid]}
		"prop_move":
			var r: Variant = _prop_for(p, a.get("id"), "physgun")
			if r is String: return _fail(r)
			var prop: Prop = r
			if prop.held_by != 0: return _fail("someone is holding that object")
			var old := prop.global_transform
			var pos2: Variant = _vec(a.get("pos")) if a.has("pos") else old.origin
			if pos2 == null: return _fail("pos must be {x, y, z}")
			if absf(pos2.x) > 400.0 or absf(pos2.z) > 400.0 or pos2.y < -10.0 or pos2.y > 200.0: return _fail("position is outside the world")
			if w.players.eye(p).distance_to(pos2) > PropNet.TOOL_RANGE: return _fail("that position is more than %d m from the player" % int(PropNet.TOOL_RANGE))
			var basis: Basis = Basis(Vector3.UP, deg_to_rad(float(a.get("yaw", 0.0)))) if a.has("yaw") else old.basis
			prop.global_transform = Transform3D(basis, pos2)
			prop.linear_velocity = Vector3.ZERO; prop.angular_velocity = Vector3.ZERO
			_dirty_pose(prop)
			_tag(peer, prop.pid); _push(peer, {"k": "move", "pid": prop.pid, "xf": old, "now": prop.global_transform})
			return {"ok": true, "message": "moved object %d" % prop.pid, "ids": [prop.pid]}
		"prop_remove":
			var ids: Variant = a.get("ids")
			if not ids is Array or ids.size() > MAX_IDS: return _fail("ids must be a list of at most %d" % MAX_IDS)
			var removed: Array = []; var skipped: Array = []
			for id in ids:
				var r: Variant = _prop_for(p, id, "remover")
				if r is String: skipped.append(r); continue
				var prop: Prop = r
				var snap := {"k": "unspawn", "def": prop.def_id, "xf": prop.global_transform, "frozen": prop.user_frozen, "tint": prop.tint, "pid": prop.pid}
				w.props.remove(prop.pid)
				w.props.fx("remove", snap.xf.origin)
				removed.append(prop.pid); _push(peer, snap)
			return {"ok": not removed.is_empty() or ids.is_empty(), "message": "removed %d, refused %d%s" % [removed.size(), skipped.size(), (" (" + skipped[0] + ")") if not skipped.is_empty() else ""], "ids": removed}
		"prop_paint":
			var r: Variant = _prop_for(p, a.get("id"), "paint")
			if r is String: return _fail(r)
			var prop: Prop = r
			var to := clampi(int(a.get("color", 0)), 0, Prop.PALETTE.size())
			if to == prop.tint: return {"ok": true, "message": "already that colour", "ids": [prop.pid]}
			_push(peer, {"k": "tint", "pid": prop.pid, "old": prop.tint, "now": to})
			w.props.push_undo(peer, {"k": "tint", "pid": prop.pid, "old": prop.tint})
			w.props.set_tint(prop, to); _tag(peer, prop.pid)
			return {"ok": true, "message": "painted object %d" % prop.pid, "ids": [prop.pid]}
		"constraint_add":
			var kind := str(a.get("kind", ""))
			if kind not in ["weld", "axis", "rope"]: return _fail("kind must be weld, axis or rope")
			var ra: Variant = _prop_for(p, a.get("a"), kind)
			if ra is String: return _fail(ra)
			var pa: Prop = ra
			var pb: Prop = null
			if a.get("b", 0) != 0 and a.get("b") != null:
				var rb: Variant = _prop_for(p, a.get("b"), kind)
				if rb is String: return _fail(rb)
				pb = rb
			var prm: Dictionary = a.get("params", {}) if a.get("params") is Dictionary else {}
			var params := {}
			match kind:
				"weld": params.pos = (pa.global_position + pb.global_position) * 0.5 if pb else pa.global_position
				"axis":
					params.pos = _vec(prm.get("pos")) if prm.has("pos") and _vec(prm.get("pos")) != null else pa.global_position
					params.axis = _vec(prm.get("axis")) if prm.has("axis") and _vec(prm.get("axis")) != null else Vector3.UP
				"rope":
					params.la = Vector3.ZERO; params.lb = Vector3.ZERO if pb else pa.global_position + Vector3.DOWN * 2.0
					if prm.has("length"): params.len = clampf(float(prm.length), 0.3, 60.0)
			var cid := w.constraints.add(kind, pa.pid, pb.pid if pb else 0, params, peer)
			if cid == 0: return _fail("refused: constraint limit reached, or a weld between two frozen objects")
			w.props.push_undo(peer, {"k": "cons", "ids": [cid]})
			w.props.fx("rope" if kind == "rope" else "weld", pa.global_position)
			_push(peer, {"k": "con_add", "cid": cid}); _tag(peer, pa.pid)
			return {"ok": true, "message": "added %s %d" % [kind, cid], "ids": [cid]}
		"constraint_remove":
			var cid := int(a.get("id", 0))
			var con: ConstraintManager.Con = w.constraints.cons.get(cid)
			if con == null: return _fail("there is no constraint %d" % cid)
			if con.owner != p.id and not w.logic.perm.is_admin(p) and not w.mode.shared_props(): return _fail("that constraint belongs to another player")
			_push(peer, {"k": "con_del", "kind": con.kind, "a": con.a, "b": con.b, "params": con.params.duplicate(), "owner": con.owner})
			w.constraints.remove(cid)
			return {"ok": true, "message": "removed constraint %d" % cid}
		"wire_add":
			var lm := w.logic
			var replaced: Array = []
			for wr: Array in lm.wires: if wr[2] == int(a.get("dst", -1)) and wr[3] == str(a.get("in", "")): replaced = wr.duplicate()
			var e := lm.add_wire(int(a.get("src", -1)), str(a.get("out", "")), int(a.get("dst", -1)), str(a.get("in", "")), peer)
			if e != "": return _fail(e)
			_push(peer, {"k": "wire_add", "w": [int(a.src), str(a.out), int(a.dst), str(a.get("in"))], "replaced": replaced})
			return {"ok": true, "message": "wired %s of %d to %s of %d" % [a.out, int(a.src), a.get("in"), int(a.dst)]}
		"wire_remove":
			var lm2 := w.logic
			var wire: Array = [int(a.get("src", -1)), str(a.get("out", "")), int(a.get("dst", -1)), str(a.get("in", ""))]
			if wire not in lm2.wires: return _fail("there is no such wire")
			var g: Gadget = lm2.gadgets.get(wire[2])
			if g == null or not lm2._may_modify(peer, g): return _fail("you can only change your own gadgets")
			lm2._remove_wire(wire[0], wire[1], wire[2], wire[3])
			_push(peer, {"k": "wire_del", "w": wire})
			return {"ok": true, "message": "wire removed"}
		"gadget_config":
			var g: Gadget = w.logic.gadgets.get(int(a.get("id", -1)))
			if g == null: return _fail("there is no gadget %s" % str(a.get("id")))
			if not w.logic._may_modify(peer, g): return _fail("you can only configure your own gadgets")
			var key := str(a.get("key", ""))
			var field: Array = []
			for f in GadgetDefs.cfg_of(g.kind): if f[0] == key: field = f
			if field.is_empty(): return _fail("%s has no setting '%s'" % [GadgetDefs.kind_name(g.kind), key])
			var text := str(a.get("value", ""))
			if field[1] == "number" and BLVm.str_to_num(text) == null: return _fail("'%s' needs a number" % key)
			var old: Variant = g.cfg.get(key)
			w.logic._sv_cfg_set(peer, [g.pid, key, text])
			_push(peer, {"k": "cfg", "pid": g.pid, "key": key, "old": old})
			return {"ok": true, "message": "%s set to %s" % [key, str(g.cfg.get(key))]}
	return _fail("unknown operation")

func _why_block(p: PlayerInfo, cell: Vector3i, id: int, cur: int) -> String:
	if id == cur: return "already that block"
	if id == 0 and (BlockTable.protected_[cur] == 1 or BlockTable.hidden[cur] == 1): return "that block cannot be removed"
	if id != 0 and cur != 0: return "the cell is not empty"
	var eye := Game.world.players.eye(p)
	if eye.distance_to(eye.clamp(Vector3(cell), Vector3(cell) + Vector3.ONE)) > VoxelWorld.REACH: return "too far from the player (reach %.1f m)" % VoxelWorld.REACH
	if id != 0 and Game.world.players.overlaps_player(AABB(Vector3(cell), Vector3.ONE)): return "a player stands there"
	return "this game mode does not allow editing there"

# --- chips -------------------------------------------------------------------------------------------------------------------
func _chip(p: PlayerInfo, op: String, a: Dictionary) -> Dictionary:
	var lm := Game.world.logic
	var g: Gadget = lm.gadgets.get(int(a.get("id", -1)))
	if g == null or g.kind != "chip": return _fail("there is no chip %s" % str(a.get("id")))
	match op:
		"chip_read":
			var lines: Array = []
			for l in g.console.slice(-30): lines.append(McpText.untrusted(l, 200))
			return {"ok": true, "message": "chip %d is %s" % [g.pid, g.state_name()], "state": g.state_name(), "ports": GadgetDefs.ports_string(g.in_ports, g.out_ports),
				"owner": McpText.untrusted(g.owner_name, 40), "trusted": g.trusted, "written_by_ai": g.ai_authored, "ops": g.ops_last,
				"error": McpText.untrusted(g.err, 300) if g.err != "" else "", "code": McpText.untrusted(g.code, 60000), "console": lines}
		"chip_write":
			if not lm._may_modify(p.id, g): return _fail("only the owner or an admin can change this chip")
			var code := str(a.get("code", ""))
			var will_trust := trusted_scripts and lm.perm.is_trusted(p.uid, p)
			if (g.trusted or will_trust) and a.get("confirmed", false) != true:
				return {"ok": false, "confirm": "Write code to a chip that %s?" % ("has the trusted game API" if g.trusted else "would run with the trusted game API (this server and you allow it)")}
			var old := {"code": g.code, "author": g.author_uid, "ai": g.ai_authored}
			g.ai_authored = true; g.author_uid = p.uid
			var err := lm.upload_code(g, code)
			if err != "":
				g.ai_authored = old.ai; g.author_uid = old.author
				return _fail("compile error: " + err, {"error": err})
			_push(p.id, {"k": "chip", "pid": g.pid, "old": old, "now": code}); _tag(p.id, g.pid)
			var lines2: Array = []
			for l in g.console.slice(-12): lines2.append(McpText.untrusted(l, 200))
			return {"ok": true, "message": "compiled and running (%d ops, trusted API: %s)" % [g.ops_last, "yes" if lm.chip_trusted(g) else "no"], "ports": GadgetDefs.ports_string(g.in_ports, g.out_ports), "console": lines2}
		"chip_control":
			if not lm._may_modify(p.id, g): return _fail("only the owner or an admin can control this chip")
			match str(a.get("action", "")):
				"stop": lm.stop_chip(g)
				"start", "restart":
					if g.pending_approval: return _fail("this chip came from another computer's save: the host must approve it")
					if g.code == "": return _fail("the chip has no code yet")
					var e := lm.upload_code(g, g.code)
					if e != "": return _fail("compile error: " + e)
				_: return _fail("action must be stop, start or restart")
			return {"ok": true, "message": "chip %d is now %s" % [g.pid, g.state_name()]}
	return _fail("unknown operation")

# --- undo --------------------------------------------------------------------------------------------------------------------
func _sv_undo(peer: int, d: Array) -> void:
	var j: Array = _journal.get(peer, [])
	var steps: int = d[1] if d[1] > 0 else j.size()
	var done := 0; var skipped := 0
	var remap := {}
	while steps > 0 and not j.is_empty():
		steps -= 1
		if _revert(peer, j.pop_back(), remap): done += 1
		else: skipped += 1
	_note(peer, "undo", true, "%d reverted, %d skipped" % [done, skipped])
	_reply(peer, d[0], {"ok": true, "message": "reverted %d change(s); %d could not be reverted because the object is gone or was changed by someone else" % [done, skipped], "reverted": done, "skipped": skipped})

func _revert(peer: int, e: Dictionary, remap: Dictionary) -> bool:
	var w := Game.world
	if w == null: return false
	match e.k:
		"blocks":
			var any := false
			for i in range(e.cells.size() - 1, -1, -1):
				var c: Array = e.cells[i]
				if w.voxels.get_block(c[0]) == c[2] and w.voxels.set_block_hand(c[0], c[1], peer): any = true
			return any
		"spawn":
			var pid: int = remap.get(e.pid, e.pid)
			if not w.props.props.has(pid): return false
			w.props.remove(pid); return true
		"unspawn":
			var pr := w.props.spawn(e.def, e.xf, peer, e.frozen)
			if pr == null: return false
			remap[e.pid] = pr.pid
			if e.tint > 0: w.props.set_tint(pr, e.tint)
			_tag(peer, pr.pid)
			return true
		"move":
			var prop := w.props.get_prop(remap.get(e.pid, e.pid))
			if prop == null or prop.global_transform.origin.distance_to(e.now.origin) > 0.5: return false
			prop.global_transform = e.xf; prop.linear_velocity = Vector3.ZERO; _dirty_pose(prop); return true
		"tint":
			var pr2 := w.props.get_prop(remap.get(e.pid, e.pid))
			if pr2 == null or pr2.tint != e.now: return false
			w.props.set_tint(pr2, e.old); return true
		"con_add":
			if not w.constraints.has(e.cid): return false
			w.constraints.remove(e.cid); return true
		"con_del":
			var a: int = remap.get(e.a, e.a); var b: int = remap.get(e.b, e.b)
			return w.constraints.add(e.kind, a, b, e.params, e.owner) != 0
		"wire_add":
			if e.w not in w.logic.wires: return false
			w.logic._remove_wire(e.w[0], e.w[1], e.w[2], e.w[3])
			if not e.replaced.is_empty(): w.logic.add_wire(e.replaced[0], e.replaced[1], e.replaced[2], e.replaced[3], -1)
			return true
		"wire_del":
			return w.logic.add_wire(remap.get(e.w[0], e.w[0]), e.w[1], remap.get(e.w[2], e.w[2]), e.w[3], -1) == ""
		"cfg":
			var g: Gadget = w.logic.gadgets.get(remap.get(e.pid, e.pid))
			if g == null: return false
			g.cfg[e.key] = e.old; return true
		"chip":
			var gc: Gadget = w.logic.gadgets.get(remap.get(e.pid, e.pid))
			if gc == null or gc.code != e.now: return false
			if e.old.code == "": w.logic.stop_chip(gc); gc.code = ""
			else: w.logic.upload_code(gc, e.old.code)
			gc.ai_authored = e.old.ai; gc.author_uid = e.old.author
			return true
	return false

func journal_size(peer: int) -> int: return _journal.get(peer, []).size()
func log_of(peer: int) -> Array: return _log.get(peer, [])
func is_ai_object(pid: int) -> bool: return _objs.has(pid)
