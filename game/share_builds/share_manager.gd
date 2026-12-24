class_name ShareManager
extends Node
## OWNER L2. Sharing builds and modes: the server half of blueprints (select, copy, paste, hand to a player), cartridge
## commands, "take the world home" and the signal x-ray stream. (The HUD text and timer that chips can show moved to the script panels, scriptui/.) The client half is
## BuildShareClient. Messages 420-439. Every message that carries a file goes in chunks of CHUNK bytes (a payload may not exceed 4096).
const SEL_REQ := 420     ## C->S [pid] select the whole contraption this prop belongs to
const SEL_RES := 421     ## S->C [pids as u16 bytes]
const CAP_REQ := 422     ## C->S [token, pids as u16 bytes, box min, box max, absolute] copy; answer is DATA "capture" or RESULT
const DATA := 423        ## S->C [kind, id, idx, count, bytes] a file in chunks: "capture", "offer", "world"
const UP := 424          ## C->S [kind "bp" | "cart", token, idx, count, bytes] upload a file to paste or hand over
const PASTE := 425       ## C->S [token, position, yaw, frozen]
const RESULT := 426      ## S->C [token, ok, text, chips] chips = [[pid, prop id, lines]]; token -1 opens the panel, -2 toggles x-ray, 0 only a message
const SHARE := 427       ## C->S [token, target peer, kind, name] offer an uploaded file to a player
const OFFER := 428       ## S->C [offer, from, kind, name, bytes, summary]
const ANSWER := 429      ## C->S [offer, accept]
const WH_REQ := 430      ## C->S [] a guest asks for a copy of the world
const WH_ASK := 431      ## S->C [peer, name] to the host (or the admins of a dedicated server)
const WH_ANSWER := 432   ## C->S [peer, allow]
const WH_INFO := 433     ## S->C [ok, text] to the guest
const CHIP_OK := 434     ## C->S [pids as u16 bytes, run] start or leave stopped the chips of a paste
const XRAY_SUB := 435    ## C->S [on]
const XRAY := 436        ## S->C [[kind, pid, name, text]] kind 0 = value on a wire's output, 1 = chip
const CHUNK := 3500
const MAX_KEPT := 5
const OFFER_SECONDS := 120.0
const WORLD_PARTS_PER_FRAME := 8

class Upload extends RefCounted:
	var kind := ""
	var count := 0
	var size := 0
	var parts := {}

var world: World
var client: BuildShareClient
var _sv := false
var _uploads := {}     ## peer -> {token: Upload}
var _kept := {}        ## peer -> {token: {kind, bytes, bp, cart, summary}}
var _offers := {}      ## id -> {from, to, kind, name, bytes, at}
var _next_offer := 1
var _buckets := {}
var _wh := {}          ## requester peer -> msec asked
var _sendq: Array = []  ## {peer, kind, id, parts, next}
var _xray := {}        ## peer -> {key: sent text}
var _xray_t := 0.0

func setup(w: World) -> void:
	world = w
	_sv = Net.is_server()
	Net.on_server(SEL_REQ, _sv_sel, [Proto.I], 10.0)
	Net.on_server(CAP_REQ, _sv_cap, [Proto.I, Proto.BYTES, Proto.V3I, Proto.V3I, Proto.B], 4.0)
	Net.on_server(UP, _sv_up, [Proto.S, Proto.I, Proto.I, Proto.I, Proto.BYTES], 80.0)
	Net.on_server(PASTE, _sv_paste, [Proto.I, Proto.V3, Proto.F, Proto.B], 4.0)
	Net.on_server(SHARE, _sv_share, [Proto.I, Proto.I, Proto.S, Proto.S], 3.0)
	Net.on_server(ANSWER, _sv_answer, [Proto.I, Proto.B], 4.0)
	Net.on_server(WH_REQ, _sv_wh_req, [], 1.0)
	Net.on_server(WH_ANSWER, _sv_wh_answer, [Proto.I, Proto.B], 2.0)
	Net.on_server(CHIP_OK, _sv_chip_ok, [Proto.BYTES, Proto.B], 3.0)
	Net.on_server(XRAY_SUB, _sv_xray_sub, [Proto.B], 2.0)
	if _sv: Net.peer_left.connect(_peer_left)
	if Net.is_client():
		client = BuildShareClient.new(); client.name = "BuildShareClient"; add_child(client); client.setup(self)
	var bridge := AiBuildBridge.new(); bridge.name = "AiBridge"; add_child(bridge); bridge.setup(w, client)   # blueprints and the Game Master for AI access

func _peer_left(peer: int) -> void:
	_uploads.erase(peer); _kept.erase(peer); _buckets.erase(peer); _xray.erase(peer)
	_wh.erase(peer)
	for id in _offers.keys():
		if _offers[id].from == peer or _offers[id].to == peer: _offers.erase(id)
	_sendq = _sendq.filter(func(q: Dictionary): return q.peer != peer)

func _bucket(peer: int, name: String, rate: float, burst: float) -> bool:
	return PropNet.take(_buckets.get_or_add(name, {}), peer, rate, burst)

func _tell(peer: int, text: String, ok := true, token := 0, chips: Array = []) -> void:
	Net.send(peer, RESULT, [token, ok, text, chips])

func _player(peer: int) -> PlayerInfo:
	var p: PlayerInfo = Game.players.get(peer)
	return p if p != null and p.ready else null

func _is_host(p: PlayerInfo) -> bool: return p != null and (p.admin or (p.id == 1 and not Net.is_dedicated()))

# --- selecting a contraption -------------------------------------------------------------------------------------------
## Every prop joined to `pid` by a weld, rope, hinge or wire (at most Blueprint.MAX_PROPS).
func contraption_of(pid: int) -> Array[int]:
	var adj := {}
	for c: ConstraintManager.Con in world.constraints.cons.values():
		if c.b == 0: continue
		(adj.get_or_add(c.a, []) as Array).append(c.b); (adj.get_or_add(c.b, []) as Array).append(c.a)
	for w: Array in world.logic.wires:
		(adj.get_or_add(w[0], []) as Array).append(w[2]); (adj.get_or_add(w[2], []) as Array).append(w[0])
	var seen := {pid: true}
	var queue: Array[int] = [pid]
	var i := 0
	while i < queue.size() and queue.size() < Blueprint.MAX_PROPS:
		for n: int in adj.get(queue[i], []):
			if not seen.has(n) and world.props.props.has(n): seen[n] = true; queue.append(n)
		i += 1
	return queue

func _pack(pids: Array) -> PackedByteArray:
	var b := PackedByteArray()
	for pid in pids:
		b.append(int(pid) & 0xff); b.append((int(pid) >> 8) & 0xff)
	return b

static func unpack_pids(b: PackedByteArray) -> Array[int]:
	var out: Array[int] = []
	for i in range(0, mini(b.size(), Blueprint.MAX_PROPS * 2) - 1, 2): out.append(b[i] | (b[i + 1] << 8))
	return out

func _sv_sel(peer: int, d: Array) -> void:
	if _player(peer) == null or not world.props.props.has(d[0]): return
	Net.send(peer, SEL_RES, [_pack(contraption_of(d[0]))])

# --- copying --------------------------------------------------------------------------------------------------------------
func _sv_cap(peer: int, d: Array) -> void:
	var p := _player(peer)
	if p == null: return
	if not _bucket(peer, "cap", 0.5, 2.0): _tell(peer, "Slow down a little.", false, d[0]); return
	var absolute: bool = d[4]
	if absolute and not _is_host(p): _tell(peer, "Only the host or an admin can make a cartridge.", false, d[0]); return
	var r := Blueprint.capture(world, unpack_pids(d[1]), d[2], d[3], peer, absolute)
	if not r.ok: _tell(peer, r.text, false, d[0]); return
	r.bp["author"] = p.name
	var bytes := Blueprint.encode(r.bp)
	if bytes.size() > Blueprint.MAX_BYTES: _tell(peer, "That is too big to copy (%d KB)." % (bytes.size() / 1024), false, d[0]); return
	_tell(peer, r.text, true, d[0])
	_stream(peer, "capture", d[0], bytes)

func _stream(peer: int, kind: String, id: int, bytes: PackedByteArray) -> void:
	var parts: Array = []
	for i in range(0, maxi(bytes.size(), 1), CHUNK): parts.append(bytes.slice(i, i + CHUNK))
	_sendq.append({"peer": peer, "kind": kind, "id": id, "parts": parts, "next": 0})

func _process(dt: float) -> void:
	if not _sv: return
	_pump_stream()
	_xray_t += dt
	if _xray_t >= 0.1:
		_xray_t = 0.0
		if not _xray.is_empty(): _send_xray()
	if not _offers.is_empty(): _expire_offers()

func _pump_stream() -> void:
	if _sendq.is_empty(): return
	var q: Dictionary = _sendq[0]
	var n := 0
	while q.next < q.parts.size() and n < (WORLD_PARTS_PER_FRAME if q.kind == "world" else 40):
		Net.send(q.peer, DATA, [q.kind, q.id, q.next, q.parts.size(), q.parts[q.next]], Proto.CH_WORLD)
		q.next += 1; n += 1
	if q.next >= q.parts.size(): _sendq.pop_front()

# --- uploads, paste -----------------------------------------------------------------------------------------------------
func _sv_up(peer: int, d: Array) -> void:
	if _player(peer) == null: return
	var kind: String = d[0]; var token: int = d[1]; var idx: int = d[2]; var count: int = d[3]
	if kind not in ["bp", "cart"] or count < 1 or count > Blueprint.MAX_BYTES / CHUNK + 2 or idx < 0 or idx >= count: return
	var m: Dictionary = _uploads.get_or_add(peer, {})
	if not m.has(token):
		if m.size() >= 4: m.erase(m.keys()[0])
		var u := Upload.new(); u.kind = kind; u.count = count; m[token] = u
	var up: Upload = m[token]
	if up.count != count or up.parts.has(idx): return
	up.parts[idx] = d[4]; up.size += (d[4] as PackedByteArray).size()
	if up.size > Blueprint.MAX_BYTES: m.erase(token); _tell(peer, "That file is too big.", false, token); return
	if up.parts.size() < count: return
	m.erase(token)
	var bytes := PackedByteArray()
	for i in count: bytes.append_array(up.parts[i])
	_accept_upload(peer, kind, token, bytes)

func _accept_upload(peer: int, kind: String, token: int, bytes: PackedByteArray) -> void:
	var entry := {"kind": kind, "bytes": bytes}
	if kind == "bp":
		var r := Blueprint.parse(bytes)
		if not r.ok: _tell(peer, r.error, false, token); return
		entry["bp"] = r.bp; entry["summary"] = Blueprint.summary(r.bp)
	else:
		var r := Cartridge.parse(bytes)
		if not r.ok: _tell(peer, r.error, false, token); return
		entry["cart"] = r.cart; entry["summary"] = "%s: %s" % [(r.cart as Cartridge).title, (r.cart as Cartridge).summary()]
	var k: Dictionary = _kept.get_or_add(peer, {})
	k[token] = entry
	while k.size() > MAX_KEPT: k.erase(k.keys()[0])
	_tell(peer, "Ready: %s." % entry.summary, true, token)

func _sv_paste(peer: int, d: Array) -> void:
	var p := _player(peer)
	if p == null: return
	var token: int = d[0]
	var e: Variant = _kept.get(peer, {}).get(token)
	if e == null or e.kind != "bp": _tell(peer, "That blueprint is no longer on the server. Pick it again.", false, token); return
	if not _bucket(peer, "paste", 0.7, 2.0): _tell(peer, "Slow down a little.", false, token); return
	var pos: Vector3 = d[1]
	if world.players.eye(p).distance_to(pos) > 40.0: _tell(peer, "Too far away.", false, token); return
	var r := Blueprint.paste(world, e.bp, peer, pos, d[2], d[3], false)
	if not r.ok: world.props.fx("error", p.position, Color.WHITE, peer); _tell(peer, r.text, false, token); return
	world.props.push_undo(peer, {"k": "bp", "pids": r.pids, "cells": r.cells})
	world.props.fx("spawn", pos)
	var chips := []
	for pid: int in r.chips:
		var g: Gadget = world.logic.gadgets.get(pid)
		if g != null: chips.append([pid, g.kind, g.code.count("\n") + 1])
	_tell(peer, r.text, true, token, chips)

## Undo of a paste (called by PropManager's undo): the props go, and so do the blocks that are still there.
func undo_paste(e: Dictionary) -> bool:
	var done := false
	for pid: int in e.pids:
		if world.props.props.has(pid): world.props.remove(pid); done = true
	for c: Array in e.cells:
		if world.voxels.get_block(c[0]) == c[1] and world.voxels.set_block_hand(c[0], 0, 0): done = true
	return done

func _sv_chip_ok(peer: int, d: Array) -> void:
	if _player(peer) == null: return
	var lm := world.logic
	for pid in unpack_pids(d[0]):
		var g: Gadget = lm.gadgets.get(pid)
		if g == null or not g.pending_approval or g.owner != peer: continue
		if d[1]: lm.approve_chips(pid)
		else: g.pending_approval = false; lm.pending_chips.erase(pid); lm._publish_status(g)

# --- handing a file to another player ------------------------------------------------------------------------------------
func _sv_share(peer: int, d: Array) -> void:
	var p := _player(peer)
	if p == null: return
	var target := _player(d[1])
	var e: Variant = _kept.get(peer, {}).get(d[0])
	if e == null or e.kind != d[2]: _tell(peer, "Pick it again first.", false, d[0]); return
	if target == null or target.id == peer: _tell(peer, "That player is not here.", false, d[0]); return
	var waiting := 0
	for o: Dictionary in _offers.values():
		if o.from == peer and o.to == target.id: _tell(peer, "You already offered something to %s." % target.name, false, d[0]); return
		if o.to == target.id: waiting += 1
	if waiting >= 3: _tell(peer, "%s has enough offers waiting." % target.name, false, d[0]); return
	var id := _next_offer; _next_offer += 1
	_offers[id] = {"from": peer, "to": target.id, "kind": e.kind, "name": (d[3] as String).substr(0, 32), "bytes": e.bytes, "at": Time.get_ticks_msec()}
	Net.send(target.id, OFFER, [id, p.name, e.kind, (d[3] as String).substr(0, 32), (e.bytes as PackedByteArray).size(), e.summary])
	_tell(peer, "Offered '%s' to %s. They have to accept." % [d[3], target.name], true, d[0])

func _sv_answer(peer: int, d: Array) -> void:
	var o: Variant = _offers.get(d[0])
	if o == null:
		if _player(peer) != null: _tell(peer, "That offer ran out.", false)
		return
	if o.to != peer: return
	_offers.erase(d[0])
	var giver := _player(o.from)
	if not d[1]:
		if giver != null: _tell(o.from, "%s declined '%s'." % [_player(peer).name, o.name], false)
		return
	_stream(peer, "offer", d[0], o.bytes)
	if giver != null: _tell(o.from, "%s accepted '%s'." % [_player(peer).name, o.name], true)

func _expire_offers() -> void:
	var now := Time.get_ticks_msec()
	for id in _offers.keys():
		if now - int(_offers[id].at) > OFFER_SECONDS * 1000.0: _offers.erase(id)

# --- take the world home -------------------------------------------------------------------------------------------------------
func _approvers() -> Array[PlayerInfo]:
	var out: Array[PlayerInfo] = []
	for p: PlayerInfo in Game.players.values():
		if p.ready and _is_host(p): out.append(p)
	return out

func _sv_wh_req(peer: int, _d: Array) -> void:
	var p := _player(peer)
	if p == null: return
	if _is_host(p) and peer == 1: Net.send(peer, WH_INFO, [false, "This is your own world: use Saves to keep it."]); return
	if world.voxels.streaming: Net.send(peer, WH_INFO, [false, "This is a large streamed world: it is too big to hand over as a copy."]); return
	var asked: Array = _approvers()
	if asked.is_empty(): Net.send(peer, WH_INFO, [false, "Nobody here can approve a copy right now."]); return
	if _wh.has(peer) and Time.get_ticks_msec() - int(_wh[peer]) < 60000: Net.send(peer, WH_INFO, [false, "You already asked. Give the host a minute."]); return
	_wh[peer] = Time.get_ticks_msec()
	asked = asked.filter(func(a: PlayerInfo): return a.id != peer)
	if asked.is_empty(): Net.send(peer, WH_INFO, [false, "Nobody else here can approve a copy right now."]); _wh.erase(peer); return
	for a in asked: Net.send(a.id, WH_ASK, [peer, p.name])
	Net.send(peer, WH_INFO, [true, "Asked the host. If they agree the world is sent to you."])

func _sv_wh_answer(peer: int, d: Array) -> void:
	if not _is_host(_player(peer)) or not _wh.has(d[0]): return
	var guest := _player(d[0])
	_wh.erase(d[0])
	if guest == null: return
	if not d[1]: Net.send(guest.id, WH_INFO, [false, "The host did not allow a copy of the world."]); return
	if world.voxels.streaming:
		Net.send(guest.id, WH_INFO, [false, "This is a large streamed world: it is too big to hand over as a copy."]); return
	var bytes := world_package()
	if bytes.is_empty(): Net.send(guest.id, WH_INFO, [false, "The host could not pack the world."]); return
	Net.send(guest.id, WH_INFO, [true, "Receiving the world (%d KB)..." % (bytes.size() / 1024)])
	_stream(guest.id, "world", 0, bytes)

## The whole running world as one file for a guest. Chips keep their code but never their author: a copy is foreign.
func world_package() -> PackedByteArray:
	var tmp := "user://wh_%d.blocks" % Time.get_ticks_msec()
	if world.voxels.save_to(tmp) != OK: return PackedByteArray()
	var blocks := FileAccess.get_file_as_bytes(tmp)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	var props: Array = world.props.save_data()
	for e: Variant in props:
		if e is Dictionary and e.get("logic") is Dictionary: (e.logic as Dictionary).erase("author")
	var meta := {"map": Game.map_id, "mode": Game.mode_id, "server": Game.server_name, "time": int(Time.get_unix_time_from_system()), "props": props.size()}
	return Blueprint.pack(var_to_bytes({"meta": meta, "blocks": blocks, "props": var_to_bytes(props)}))

# --- x-ray ---------------------------------------------------------------------------------------------------------------------------
func _sv_xray_sub(peer: int, d: Array) -> void:
	if _player(peer) == null: return
	if d[0]: _xray[peer] = {}
	else: _xray.erase(peer)

static func fmt_value(v: Variant) -> String:
	match typeof(v):
		TYPE_FLOAT, TYPE_INT:
			var f := float(v)
			return str(int(f)) if f == floorf(f) and absf(f) < 1.0e9 else "%.2f" % f
		TYPE_STRING: return "\"%s\"" % (v as String).substr(0, 14)
		TYPE_VECTOR3: return "(%.1f %.1f %.1f)" % [v.x, v.y, v.z]
	return str(v).substr(0, 14)

func _send_xray() -> void:
	var lm := world.logic
	var now: Dictionary = {}
	for w: Array in lm.wires:
		var g: Gadget = lm.gadgets.get(w[0])
		if g != null and g.outs.has(w[1]): now["0|%d|%s" % [w[0], w[1]]] = [0, w[0], str(w[1]), fmt_value(g.outs[w[1]])]
	var n := 0
	for g: Gadget in lm.gadgets.values():
		if g.kind != "chip" or n >= 40: continue
		n += 1
		var ev: Array = g.scratch.get("last_ev", [])
		var text := "no event yet" if ev.is_empty() else str(ev[0])
		var st := g.state_name() + ("" if g.state != Gadget.S_RUN else " %d ops" % g.ops_last)
		now["1|%d" % g.pid] = [1, g.pid, st, text]
	for peer in _xray.keys():
		var sent: Dictionary = _xray[peer]
		var batch: Array = []
		for k: String in now:
			var e: Array = now[k]
			var sig := "%s|%s" % [e[2], e[3]]
			if sent.get(k, "") == sig: continue
			sent[k] = sig; batch.append(e)
		for i in range(0, batch.size(), 24): Net.send(peer, XRAY, [batch.slice(i, i + 24)])

# --- chat commands -------------------------------------------------------------------------------------------------------------------------
## Called by the chat before ordinary commands. Returns true when the text was one of ours.
func chat_command(p: PlayerInfo, text: String) -> bool:
	if not _sv or not text.begins_with("/"): return false
	var args := text.substr(1).split(" ", false)
	if args.is_empty(): return false
	var cmd := args[0].to_lower()
	args.remove_at(0)
	match cmd:
		"share", "blueprints":
			Net.send(p.id, RESULT, [-1, true, args[0].to_lower() if not args.is_empty() else "blueprints", []]); return true
		"xray":
			Net.send(p.id, RESULT, [-2, true, args[0].to_lower() if not args.is_empty() else "", []]); return true
		"worldcopy": _sv_wh_req(p.id, []); return true
		"cartridges": _tell(p.id, CartCommands.list_text(), true); return true
		"cartridge":
			_tell(p.id, CartCommands.run(self, p, args), true); return true
	return false
