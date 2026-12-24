class_name Blueprint
extends RefCounted
## A blueprint is a copy of a contraption: props, welds, ropes, hinges, thrusters, wires, gadgets, chips (code and
## settings, never state) and an optional box of blocks. Positions are relative to an anchor so it can be pasted
## anywhere, turned in steps; an "absolute" blueprint (cartridges) keeps world positions instead.
## It travels as gzip-compressed JSON (.byb files, the "BYB1:" text code, network chunks). Everything that comes from
## outside goes through parse(), which rebuilds a clean dictionary and refuses anything out of range.
## capture() and paste() run on the server and respect ownership, prop caps, mode rules and block rules.
const FORMAT := 1
const PREFIX := "BYB1:"
const MAX_PROPS := 200
const MAX_CONS := 400
const MAX_WIRES := 400
const MAX_CHIPS := 16
const MAX_CELLS := 12000        ## blocks (not air) in one blueprint
const MAX_PEER_CELLS := 6000   ## blocks one player may paste in one go
const PASTE_REACH := 48.0
const MAX_BOX := 40             ## blocks per side of the box
const MAX_RAW := 3000000        ## bytes after decompression
const MAX_BYTES := 400000       ## compressed
const MAX_CODE := 16384         ## characters of one chip
const NO_BOX := [Vector3i.ZERO, Vector3i(-1, -1, -1)]
const CON_KEYS := ["pos", "axis", "la", "lb", "len", "dir", "power", "limit"]

# --- building the dictionary -------------------------------------------------------------------------------
static func v3(v: Vector3) -> Array: return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]

static func to_v3(a: Variant) -> Vector3:
	if a is Array and (a as Array).size() == 3: return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO

static func has_box(bmin: Vector3i, bmax: Vector3i) -> bool:
	return bmax.x >= bmin.x and bmax.y >= bmin.y and bmax.z >= bmin.z

## Server. pids: props to copy (those the peer may not modify are skipped). bmin / bmax: inclusive block box, or NO_BOX.
## Returns {ok, bp, text}; text lists what was left out.
static func capture(world: World, pids: Array, bmin: Vector3i, bmax: Vector3i, peer: int, absolute := false) -> Dictionary:
	var props: Array[Prop] = []
	var left_out := []
	var viewer: PlayerInfo = Game.players.get(peer)
	var vehicles := 0
	var foreign := 0
	for pid in pids:
		var p: Prop = world.props.get_prop(int(pid))
		if p == null: continue
		if p.def.get("vehicle", false): vehicles += 1; continue
		if viewer != null and not world.props.may_modify(viewer, p): foreign += 1; continue
		if props.size() >= MAX_PROPS: left_out.append("more than %d props" % MAX_PROPS); break
		props.append(p)
	if vehicles > 0: left_out.append("%d vehicle(s)" % vehicles)
	if foreign > 0: left_out.append("%d prop(s) that belong to other players" % foreign)
	var boxed := has_box(bmin, bmax)
	if props.is_empty() and not boxed: return {"ok": false, "text": "Nothing selected."}
	var lo := Vector3(INF, INF, INF); var hi := Vector3(-INF, -INF, -INF)
	for p in props:
		var e := p.size * 0.5
		lo = lo.min(p.global_position - e); hi = hi.max(p.global_position + e)
	if boxed:
		lo = lo.min(Vector3(bmin)); hi = hi.max(Vector3(bmax + Vector3i.ONE))
	var anchor := Vector3.ZERO
	if not absolute:
		var c := (lo + hi) * 0.5
		anchor = Vector3(floorf(c.x) + 0.5, floorf(lo.y), floorf(c.z) + 0.5) if boxed else Vector3(c.x, lo.y, c.z)
	var bp := {"v": FORMAT, "name": "", "author": "", "abs": absolute, "props": [], "cons": [], "wires": []}
	var index := {}
	var chips := 0
	for p in props:
		index[p.pid] = (bp.props as Array).size()
		var q := p.global_transform.basis.get_rotation_quaternion()
		var o := p.global_position - anchor
		var e := {"d": p.def_id, "x": [snappedf(o.x, 0.0001), snappedf(o.y, 0.0001), snappedf(o.z, 0.0001), snappedf(q.x, 0.0001),
			snappedf(q.y, 0.0001), snappedf(q.z, 0.0001), snappedf(q.w, 0.0001)], "f": 1 if p.user_frozen else 0, "t": p.tint}
		var lg: Dictionary = world.logic.prop_save(p.pid)
		if not lg.is_empty():
			var l := {"cfg": lg.get("cfg", {})}
			if lg.has("code"):
				l["code"] = lg.code; l["running"] = bool(lg.get("running", true)); chips += 1
			e["l"] = l
		(bp.props as Array).append(e)
	if chips > MAX_CHIPS: return {"ok": false, "text": "Too many chips (%d, the limit is %d)." % [chips, MAX_CHIPS]}
	var skipped_cons := 0
	for c: ConstraintManager.Con in world.constraints.cons.values():
		if not index.has(c.a) or (c.b != 0 and not index.has(c.b)): continue
		if c.b == 0 and not absolute and c.kind != "rope" and c.kind != "thruster": skipped_cons += 1; continue
		if (bp.cons as Array).size() >= MAX_CONS: left_out.append("more than %d welds, ropes and hinges" % MAX_CONS); break
		var prm := {}
		for k in c.params:
			if k not in CON_KEYS: continue
			var v: Variant = c.params[k]
			if v is Vector3:
				var w: Vector3 = v
				if (k == "pos" and c.kind != "thruster") or (k == "lb" and c.b == 0): w -= anchor
				prm[k] = v3(w)
			elif typeof(v) in [TYPE_FLOAT, TYPE_INT]: prm[k] = snappedf(float(v), 0.0001)
		(bp.cons as Array).append({"k": c.kind, "a": index[c.a], "b": index[c.b] if c.b != 0 else -1, "p": prm})
	if skipped_cons > 0: left_out.append("%d weld(s) or hinge(s) fixed to the ground" % skipped_cons)
	for w: Array in world.logic.wires:
		if index.has(w[0]) and index.has(w[2]) and (bp.wires as Array).size() < MAX_WIRES:
			(bp.wires as Array).append([index[w[0]], str(w[1]), index[w[2]], str(w[3])])
	if boxed:
		var r := _capture_box(world, bmin, bmax, anchor, absolute)
		if not r.ok: return r
		bp["box"] = r.box
	var text := "Copied %s." % summary(bp)
	if not left_out.is_empty(): text += " Left out: %s." % ", ".join(left_out)
	return {"ok": true, "bp": bp, "text": text}

static func _anchor_cell(anchor: Vector3) -> Vector3i:
	return Vector3i(floori(anchor.x), floori(anchor.y), floori(anchor.z))

static func _capture_box(world: World, bmin: Vector3i, bmax: Vector3i, anchor: Vector3, _absolute: bool) -> Dictionary:
	var size := bmax - bmin + Vector3i.ONE
	if size.x > MAX_BOX or size.y > MAX_BOX or size.z > MAX_BOX:
		return {"ok": false, "text": "The block box is too big (%dx%dx%d, the limit is %d on each side)." % [size.x, size.y, size.z, MAX_BOX]}
	var palette: Array = []
	var pal_index := {}
	var data := PackedByteArray()
	data.resize(size.x * size.y * size.z)
	var n := 0
	var i := 0
	var unloaded := 0
	for y in size.y:
		for z in size.z:
			for x in size.x:
				var c := bmin + Vector3i(x, y, z)
				if world.voxels.in_bounds(c) and not world.voxels.is_loaded(c): unloaded += 1
				var id := world.voxels.get_block(c) if world.voxels.in_bounds(c) else 0
				var v := 0
				if id != 0 and BlockTable.protected_[id] == 0 and BlockTable.hidden[id] == 0:
					var key: String = Registry.block(id).key
					if not pal_index.has(key):
						pal_index[key] = palette.size() + 1; palette.append(key)
					v = pal_index[key]; n += 1
				data[i] = v; i += 1
	if unloaded > 0: return {"ok": false, "text": "Part of that box is in a part of the world that is not loaded here. Move closer."}
	if n > MAX_CELLS: return {"ok": false, "text": "Too many blocks (%d, the limit is %d)." % [n, MAX_CELLS]}
	if palette.size() > 250: return {"ok": false, "text": "Too many kinds of block."}
	var off := bmin - _anchor_cell(anchor)
	return {"ok": true, "box": {"o": [off.x, off.y, off.z], "s": [size.x, size.y, size.z], "pal": palette,
		"d": Marshalls.raw_to_base64(data.compress(FileAccess.COMPRESSION_GZIP)), "n": n}}

# --- text and bytes ---------------------------------------------------------------------------------------------
static func encode(bp: Dictionary) -> PackedByteArray: return pack(JSON.stringify(bp).to_utf8_buffer())

## "BYB" 1, four bytes of checksum, then the gzip of the JSON: a damaged file is recognised before anything is unpacked.
static func pack(json: PackedByteArray) -> PackedByteArray:
	var z := json.compress(FileAccess.COMPRESSION_GZIP)
	var out := PackedByteArray([0x42, 0x59, 0x42, FORMAT])
	out.append_array(_sum(z)); out.append_array(z)
	return out

## The inside of pack(); empty when the header or the checksum is wrong or the data is bigger than max_raw.
static func unpack_raw(bytes: PackedByteArray, max_raw: int) -> PackedByteArray:
	if bytes.size() < 10 or bytes[0] != 0x42 or bytes[1] != 0x59 or bytes[2] != 0x42 or bytes[3] != FORMAT: return PackedByteArray()
	var z := bytes.slice(8)
	if _sum(z) != bytes.slice(4, 8): return PackedByteArray()
	return z.decompress_dynamic(max_raw, FileAccess.COMPRESSION_GZIP)

static func _sum(b: PackedByteArray) -> PackedByteArray:
	var h := HashingContext.new(); h.start(HashingContext.HASH_MD5); h.update(b)
	return h.finish().slice(0, 4)

## A code reads "BYB1:<base64>~". The end mark lets it sit inside a longer message; line breaks in the middle are ignored.
static func to_code(bytes: PackedByteArray) -> String: return PREFIX + Marshalls.raw_to_base64(bytes) + "~"

## The bytes inside a pasted text code; empty when the text holds no code.
static func from_code(text: String) -> PackedByteArray:
	var i := text.find(PREFIX)
	if i < 0: return PackedByteArray()
	var rest := text.substr(i + PREFIX.length())
	var end := rest.find("~")
	var b := ""
	for ch in (rest.substr(0, end) if end >= 0 else rest):
		if ch in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=": b += ch
		elif end >= 0 and ch in " \t\r\n": continue
		else: break
	if b == "" or b.length() % 4 != 0: return PackedByteArray()
	return Marshalls.base64_to_raw(b)

static func _f(v: Variant, lo: float, hi: float, def := 0.0) -> float:
	if typeof(v) not in [TYPE_FLOAT, TYPE_INT]: return def
	var f := float(v)
	return clampf(f, lo, hi) if is_finite(f) else def

static func _vec(a: Variant, lim: float) -> Variant:
	if not (a is Array) or (a as Array).size() != 3: return null
	var o: Array = []
	for x in a:
		if typeof(x) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(x)) or absf(float(x)) > lim: return null
		o.append(float(x))
	return o

## Unpacks gzip or plain JSON text into a dictionary; null when it is neither.
static func unpack(bytes: PackedByteArray) -> Variant:
	if bytes.size() < 4 or bytes.size() > MAX_BYTES: return null
	var raw := bytes if bytes[0] == 0x7b else unpack_raw(bytes, MAX_RAW)
	if raw.is_empty(): return null
	var j: Variant = JSON.parse_string(raw.get_string_from_utf8())
	return j if j is Dictionary else null

## Rebuilds a blueprint from bytes. Returns {ok, bp} or {ok: false, error}. Nothing from the input is passed through.
static func parse(bytes: PackedByteArray) -> Dictionary:
	var j: Variant = unpack(bytes)
	if j == null: return {"ok": false, "error": "This is not a blueprint (it cannot be unpacked)."}
	return normalize(j)

static func normalize(src: Dictionary) -> Dictionary:
	if int(src.get("v", 0)) != FORMAT: return {"ok": false, "error": "This blueprint is from a different version."}
	var bp := {"v": FORMAT, "name": str(src.get("name", "")).substr(0, 32), "author": str(src.get("author", "")).substr(0, 24),
		"abs": bool(src.get("abs", false)), "props": [], "cons": [], "wires": []}
	if not (src.get("props", []) is Array) or (src.props as Array).size() > MAX_PROPS: return {"ok": false, "error": "Too many props."}
	var chips := 0
	for e: Variant in src.get("props", []):
		if not (e is Dictionary) or not Registry.has_prop(str(e.get("d", ""))): return {"ok": false, "error": "It contains an item this version of the game does not have (%s)." % str((e as Dictionary).get("d", "?") if e is Dictionary else "?")}
		if Registry.prop(str(e.d)).get("vehicle", false): return {"ok": false, "error": "Vehicles cannot be shared in a blueprint."}
		var x: Variant = e.get("x", [])
		if not (x is Array) or (x as Array).size() != 7: return {"ok": false, "error": "A prop has a bad position."}
		var xs: Array = []
		for k in 7:
			var f := _f(x[k], -2000.0, 2000.0, NAN)
			if is_nan(f) or absf(float(x[k])) > 2000.0: return {"ok": false, "error": "A prop has a bad position."}
			xs.append(f)
		var out := {"d": str(e.d), "x": xs, "f": 1 if int(_f(e.get("f", 0), 0, 1)) == 1 else 0, "t": int(_f(e.get("t", 0), 0, 16))}
		var l: Variant = e.get("l")
		if l is Dictionary:
			var lo := {"cfg": {}}
			var cfg: Variant = l.get("cfg", {})
			if cfg is Dictionary and (cfg as Dictionary).size() <= 16:
				for k in cfg:
					var cv: Variant = cfg[k]
					if typeof(cv) in [TYPE_FLOAT, TYPE_INT]: (lo.cfg as Dictionary)[str(k).substr(0, 24)] = float(cv)
					elif typeof(cv) == TYPE_STRING: (lo.cfg as Dictionary)[str(k).substr(0, 24)] = str(cv).substr(0, 64)
					elif typeof(cv) == TYPE_BOOL: (lo.cfg as Dictionary)[str(k).substr(0, 24)] = cv
			if l.has("code"):
				var code := str(l.code)
				if code.length() > MAX_CODE: return {"ok": false, "error": "A chip's code is too long (%d characters)." % code.length()}
				lo["code"] = code; lo["running"] = bool(l.get("running", true)); chips += 1
			out["l"] = lo
		(bp.props as Array).append(out)
	if chips > MAX_CHIPS: return {"ok": false, "error": "Too many chips."}
	var np: int = (bp.props as Array).size()
	var cons: Variant = src.get("cons", [])
	if not (cons is Array) or (cons as Array).size() > MAX_CONS: return {"ok": false, "error": "Too many welds, ropes and hinges."}
	for e: Variant in cons:
		if not (e is Dictionary) or str(e.get("k", "")) not in ConstraintManager.KINDS: return {"ok": false, "error": "A joint has an unknown kind."}
		var a := int(_f(e.get("a", -1), -1, 100000, -1)); var b := int(_f(e.get("b", -1), -1, 100000, -1))
		if a < 0 or a >= np or b >= np or a == b: return {"ok": false, "error": "A joint points at a prop that is not there."}
		var prm := {}
		var pin: Variant = e.get("p", {})
		if pin is Dictionary:
			for k in CON_KEYS:
				if not (pin as Dictionary).has(k): continue
				var pv: Variant = pin[k]
				if pv is Array:
					var vv: Variant = _vec(pv, 2000.0)
					if vv == null: return {"ok": false, "error": "A joint has a bad value."}
					prm[k] = vv
				else: prm[k] = _f(pv, 0.0, 1000.0, 1.0)
		(bp.cons as Array).append({"k": str(e.k), "a": a, "b": b, "p": prm})
	var wires: Variant = src.get("wires", [])
	if not (wires is Array) or (wires as Array).size() > MAX_WIRES: return {"ok": false, "error": "Too many wires."}
	for w: Variant in wires:
		if not (w is Array) or (w as Array).size() != 4: return {"ok": false, "error": "A wire is malformed."}
		var a := int(_f(w[0], -1, 100000, -1)); var b := int(_f(w[2], -1, 100000, -1))
		if a < 0 or a >= np or b < 0 or b >= np: return {"ok": false, "error": "A wire points at a prop that is not there."}
		(bp.wires as Array).append([a, str(w[1]).substr(0, 24), b, str(w[3]).substr(0, 24)])
	var box: Variant = src.get("box")
	if box is Dictionary:
		var r := _parse_box(box)
		if not r.ok: return r
		bp["box"] = r.box
	return {"ok": true, "bp": bp}

static func _parse_box(box: Dictionary) -> Dictionary:
	var o: Variant = _vec(box.get("o", []), 4000.0); var s: Variant = _vec(box.get("s", []), float(MAX_BOX))
	if o == null or s == null: return {"ok": false, "error": "The block box is malformed."}
	var size := Vector3i(int(s[0]), int(s[1]), int(s[2]))
	if size.x < 1 or size.y < 1 or size.z < 1: return {"ok": false, "error": "The block box is empty."}
	var pal: Array = []
	var raw_pal: Variant = box.get("pal", [])
	if not (raw_pal is Array) or (raw_pal as Array).size() > 250: return {"ok": false, "error": "The block list is malformed."}
	for k in raw_pal:
		if not Registry.block_ids.has(str(k)): return {"ok": false, "error": "It uses a block this version does not have (%s)." % str(k)}
		pal.append(str(k))
	var data := Marshalls.base64_to_raw(str(box.get("d", ""))).decompress_dynamic(size.x * size.y * size.z + 16, FileAccess.COMPRESSION_GZIP)
	if data.size() != size.x * size.y * size.z: return {"ok": false, "error": "The blocks are damaged."}
	var n := 0
	for v in data:
		if v > pal.size(): return {"ok": false, "error": "The blocks are damaged."}
		if v != 0: n += 1
	if n > MAX_CELLS: return {"ok": false, "error": "Too many blocks."}
	return {"ok": true, "box": {"o": [int(o[0]), int(o[1]), int(o[2])], "s": [size.x, size.y, size.z], "pal": pal,
		"d": Marshalls.raw_to_base64(data.compress(FileAccess.COMPRESSION_GZIP)), "n": n}}

# --- reading ---------------------------------------------------------------------------------------------------------
static func summary(bp: Dictionary) -> String:
	var parts: Array[String] = []
	var np: int = (bp.props as Array).size()
	var chips := 0
	var gadgets := 0
	for e: Dictionary in bp.props:
		if e.has("l"):
			if (e.l as Dictionary).has("code"): chips += 1
			else: gadgets += 1
	if np > 0: parts.append("%d prop%s" % [np, "" if np == 1 else "s"])
	var kinds := {}
	for c: Dictionary in bp.cons: kinds[c.k] = int(kinds.get(c.k, 0)) + 1
	for k in kinds: parts.append("%d %s%s" % [kinds[k], k, "" if kinds[k] == 1 else "s"])
	if not (bp.wires as Array).is_empty(): parts.append("%d wire%s" % [(bp.wires as Array).size(), "" if (bp.wires as Array).size() == 1 else "s"])
	if gadgets > 0: parts.append("%d gadget%s" % [gadgets, "" if gadgets == 1 else "s"])
	if chips > 0: parts.append("%d chip%s" % [chips, "" if chips == 1 else "s"])
	if bp.has("box"): parts.append("%d blocks" % int(bp.box.n))
	return ", ".join(parts) if not parts.is_empty() else "nothing"

static func chip_lines(bp: Dictionary) -> Array:
	var out := []
	for e: Dictionary in bp.props:
		if e.has("l") and (e.l as Dictionary).has("code"):
			var code: String = e.l.code
			out.append({"def": e.d, "lines": code.count("\n") + 1, "code": code})
	return out

## Rotated block cells of a blueprint pasted at origin (cell centre x, z; y = floor) turned by yaw (a multiple of 90 degrees).
static func block_cells(bp: Dictionary, origin: Vector3, yaw: float) -> Array:
	var out := []
	if not bp.has("box"): return out
	var box: Dictionary = bp.box
	var s: Array = box.s; var o: Array = box.o
	var data := Marshalls.base64_to_raw(box.d).decompress_dynamic(int(s[0]) * int(s[1]) * int(s[2]) + 16, FileAccess.COMPRESSION_GZIP)
	var pal: Array = box.pal
	var abs: bool = bp.get("abs", false)
	var b := Basis(Vector3.UP, yaw)
	var base := Vector3(floorf(origin.x), floorf(origin.y), floorf(origin.z))
	var i := 0
	for y in int(s[1]):
		for z in int(s[2]):
			for x in int(s[0]):
				var v := data[i]; i += 1
				if v == 0: continue
				var d := Vector3(int(o[0]) + x, int(o[1]) + y + 0.5, int(o[2]) + z)
				if abs: out.append([Vector3i(int(o[0]) + x, int(o[1]) + y, int(o[2]) + z), pal[v - 1]]); continue
				var r := b * d
				var cell := Vector3i(floori(base.x + roundf(r.x) + 0.5), floori(base.y + r.y), floori(base.z + roundf(r.z) + 0.5))
				out.append([cell, LbDefs.turned_key(str(pal[v - 1]), -roundi(yaw / (PI / 2.0)))])   # a signal block keeps pointing the right way when the blueprint is turned
	return out

static func prop_transform(e: Dictionary, origin: Vector3, yaw: float, abs: bool) -> Transform3D:
	var x: Array = e.x
	var local := Transform3D(Basis(Quaternion(x[3], x[4], x[5], x[6]).normalized()), Vector3(x[0], x[1], x[2]))
	return local if abs else Transform3D(Basis(Vector3.UP, yaw), origin) * local

# --- pasting (server) ------------------------------------------------------------------------------------------------
## Puts the blueprint into the world. peer 0 is the game itself (cartridges): it skips the per-player limits and mode
## rules but never the global prop cap. run_trusted: chips start at once with the game API (approved cartridges only).
## Chips otherwise start stopped, untrusted, until their owner or an admin approves them.
## Returns {ok, text, pids, cids, cells, chips, blocks}.
static func paste(world: World, bp: Dictionary, peer: int, origin: Vector3, yaw: float, frozen := false, run_trusted := false) -> Dictionary:
	var abs: bool = bp.get("abs", false)
	if abs and peer != 0: return {"ok": false, "text": "That is cartridge data: it has fixed positions and only the game can place it."}
	if abs: origin = Vector3.ZERO; yaw = 0.0
	elif bp.has("box"): yaw = roundf(yaw / (PI / 2.0)) * (PI / 2.0)   # blocks only turn in quarters
	var who: PlayerInfo = Game.players.get(peer)
	var props: Array = bp.props
	var cons: Array = bp.cons
	var cells: Array = block_cells(bp, origin, yaw)
	if peer > 0:
		if who == null or not who.alive: return {"ok": false, "text": "You cannot paste right now."}
		var room := world.mode.max_props() - world.props.count_for(peer)
		if props.size() > room: return {"ok": false, "text": "Not enough room: this needs %d props and you can place %d more." % [props.size(), maxi(0, room)]}
		var left_c: int = world.constraints.limit - world.constraints.count_owned(peer)
		if cons.size() > left_c: return {"ok": false, "text": "Not enough room for the welds, ropes and hinges (%d needed, %d left)." % [cons.size(), maxi(0, left_c)]}
		if cells.size() > MAX_PEER_CELLS: return {"ok": false, "text": "That is too many blocks to paste at once (%d, the limit is %d)." % [cells.size(), MAX_PEER_CELLS]}
		var eye := world.players.eye(who)
		for c: Array in cells:
			if eye.distance_to(Vector3(c[0]) + Vector3(0.5, 0.5, 0.5)) > PASTE_REACH: return {"ok": false, "text": "Part of that is too far away."}
	var cap := int(Config.sv("max_props_total", 400))
	if world.props.props.size() + props.size() > cap: return {"ok": false, "text": "The server is full of props (%d of %d)." % [world.props.props.size(), cap]}
	var xfs: Array[Transform3D] = []
	for e: Dictionary in props:
		if Registry.prop(str(e.d)).get("vehicle", false): return {"ok": false, "text": "Vehicles cannot be pasted."}
		var xf := prop_transform(e, origin, yaw, abs)
		if not world.voxels.near_world(xf.origin):
			return {"ok": false, "text": "That would end up outside the world."}
		if who != null and not world.mode.can_spawn_prop(who, str(e.d), xf.origin): return {"ok": false, "text": Refusals.spawn(world, who, "mode")}   # the mode's own reason when it names one (a depot's cost, a tier)
		if peer > 0:
			if world.players.eye(who).distance_to(xf.origin) > PASTE_REACH: return {"ok": false, "text": "Part of that is too far away."}
			var half: Vector3 = Registry.prop_size(str(e.d)) * 0.5
			if world.players.overlaps_player(AABB(xf.origin - half, half * 2.0)): return {"ok": false, "text": "A player is in the way."}
		xfs.append(xf)
	var replace := abs and peer == 0
	var placeable: Array = []
	var blocked := 0
	for c: Array in cells:
		var cell: Vector3i = c[0]
		var id := Registry.block_id(str(c[1]))
		var cur := world.voxels.get_block(cell) if world.voxels.is_loaded(cell) else -1   # -1: outside the world or not loaded
		if cur == id: continue   # already there
		if peer > 0 and world.players.overlaps_player(AABB(Vector3(cell), Vector3.ONE)): blocked += 1; continue   # never entomb a player
		var free := cur == 0 or (replace and cur > 0 and BlockTable.protected_[cur] == 0)   # a cartridge may rebuild the ground
		if not free or BlockTable.hidden[id] == 1: blocked += 1; continue
		if who != null and not world.mode.can_edit_block(who, cell, id): return {"ok": false, "text": "You cannot build blocks there in this game mode."}
		placeable.append([cell, id])
	var pids: Array[int] = []
	var map := {}
	for i in props.size():
		var e: Dictionary = props[i]
		var pr := world.props.spawn(str(e.d), xfs[i], peer, false)
		if pr == null:
			for pid in pids: world.props.remove(pid)
			return {"ok": false, "text": "The server could not make that many props."}
		pids.append(pr.pid); map[i] = pr.pid
		if int(e.t) > 0: world.props.set_tint(pr, int(e.t))
	var cids: Array[int] = []
	for e: Dictionary in cons:
		var a: int = map[int(e.a)]
		var b: int = map[int(e.b)] if int(e.b) >= 0 else 0
		var prm := {}
		for k in e.p:
			var v: Variant = e.p[k]
			if v is Array:
				var vec := to_v3(v)
				if abs: prm[k] = vec
				elif (k == "pos" and str(e.k) != "thruster") or (k == "lb" and b == 0): prm[k] = Transform3D(Basis(Vector3.UP, yaw), origin) * vec
				elif k == "axis": prm[k] = Basis(Vector3.UP, yaw) * vec
				else: prm[k] = vec
			else: prm[k] = v
		var cid := world.constraints.add(str(e.k), a, b, prm, peer)
		if cid != 0: cids.append(cid)
	for i in props.size():   # freeze last: a weld between two frozen props is refused
		if frozen or int(props[i].f) == 1:
			var fp: Prop = world.props.get_prop(map[i])
			if fp != null: world.props.set_user_frozen(fp, true)
	var lm := world.logic
	var chips: Array[int] = []
	lm.foreign_load = true
	for i in props.size():
		var e: Dictionary = props[i]
		if not e.has("l"): continue
		lm.prop_load(map[i], e.l)
		var g: Gadget = lm.gadgets.get(map[i])
		if g != null and (e.l as Dictionary).has("code"):
			g.owner_name = who.name if who != null else "cartridge"
			chips.append(map[i])
			if run_trusted: g.scratch["cart_trust"] = true
	lm.foreign_load = false
	var wires := 0
	for w: Array in bp.wires:
		if lm.add_wire(map[int(w[0])], str(w[1]), map[int(w[2])], str(w[3]), -1) == "": wires += 1
	if run_trusted:
		for pid in chips: lm.approve_chips(pid)
		chips.clear()
	var placed: Array = []
	for c: Array in placeable:
		if world.voxels.set_block_hand(c[0], c[1], peer): placed.append(c)
	var text := "Pasted %s." % _made(props.size(), cids, wires, placed.size(), bp)
	if blocked > 0: text += " %d block(s) were skipped because the space was taken." % blocked
	if not chips.is_empty(): text += " %d chip(s) wait to be started." % chips.size()
	return {"ok": true, "text": text, "pids": pids, "cids": cids, "cells": placed, "chips": chips, "blocks": placed.size(), "wires": wires}

static func _made(np: int, cids: Array, wires: int, nblocks: int, bp: Dictionary) -> String:
	var chips := 0; var gadgets := 0
	for e: Dictionary in bp.props:
		if e.has("l"):
			if (e.l as Dictionary).has("code"): chips += 1
			else: gadgets += 1
	var parts: Array[String] = []
	if np > 0: parts.append("%d prop%s" % [np, "" if np == 1 else "s"])
	if not cids.is_empty(): parts.append("%d joint%s" % [cids.size(), "" if cids.size() == 1 else "s"])
	if wires > 0: parts.append("%d wire%s" % [wires, "" if wires == 1 else "s"])
	if gadgets > 0: parts.append("%d gadget%s" % [gadgets, "" if gadgets == 1 else "s"])
	if chips > 0: parts.append("%d chip%s" % [chips, "" if chips == 1 else "s"])
	if nblocks > 0: parts.append("%d blocks" % nblocks)
	return ", ".join(parts) if not parts.is_empty() else "nothing"
