class_name ForgeNet
extends RefCounted
## Message ids 260-279 and the byte helpers shared by the forge manager and its clients. Payloads are var_to_bytes data,
## compressed with zstd behind a 4-byte size header (capped, so a hostile header cannot make us allocate gigabytes).
const OPEN_REQ := 260     ## C->S [bench_pid]                       open (or watch) the model on a bench
const OP_REQ := 261       ## C->S [model, cid, bytes]               one edit; bytes = packed op
const OP_CHUNK := 262     ## C->S [model, cid, part, parts, bytes]   an edit that did not fit one message
const CLOSE_REQ := 263    ## C->S [model]
const BAKE_REQ := 264     ## C->S [model, name, spawn]
const LOCK_REQ := 265     ## C->S [model, feature, on]
const CURSOR_REQ := 266   ## C->S [model, pos, selection]
const UNDO_REQ := 267     ## C->S [model, redo]
const HOST_REQ := 268     ## C->S [cmd, arg]                        admin tools: off, on, hide, show, delete, block, unblock, open, close
const DEF_REQ := 269      ## C->S [def_id]                          send me the bake of this definition
const HELPER_REQ := 270   ## C->S [model, peer, on]                 invite or remove an editor; peer 0 toggles "everyone may edit"
const STATE := 271        ## S->C [model, part, parts, bytes]       full model state (packed {id, bench, owner, name, seq, recipe, helpers, open})
const OP := 272           ## S->C [model, seq, who, cid, bytes]     an accepted edit
const RESULT := 273      ## S->C [model, seq, bytes]                server rebuild: errors, hash, triangles, bounds
const LOCKS := 274        ## S->C [model, bytes]
const CURSOR := 275       ## S->C [model, peer, pos, selection]
const DEF := 276          ## S->C [bytes]                           a custom definition (without the mesh)
const DEF_DATA := 277     ## S->C [def_id, part, parts, bytes]      the baked mesh, 32 KB/s per client
const DEF_GONE := 278     ## S->C [def_id]
const NOTE := 279         ## S->C [text, model]                     short message for the player; model 0 = general
## S->C [model] closes the model on clients when the bench is gone is sent through STATE with empty bytes.

const CHUNK := 3600
const MAX_RAW := 262144

static func pack(v: Variant) -> PackedByteArray:
	var raw := var_to_bytes(v)
	if raw.size() > MAX_RAW: return PackedByteArray()
	var z := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var head := PackedByteArray(); head.resize(4)
	head.encode_u32(0, raw.size())
	head.append_array(z)
	return head

## null on any problem
static func unpack(b: PackedByteArray) -> Variant:
	if b.size() < 5 or b.size() > MAX_RAW: return null
	var n := b.decode_u32(0)
	if n == 0 or n > MAX_RAW: return null
	var raw := b.slice(4).decompress(n, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != n: return null
	return bytes_to_var(raw)

static func split(b: PackedByteArray) -> Array:
	var out := []
	var i := 0
	while i < b.size():
		out.append(b.slice(i, i + CHUNK)); i += CHUNK
	if out.is_empty(): out.append(PackedByteArray())
	return out

## Collects chunks of one transfer. `store` is any Dictionary the caller keeps per key.
static func add_part(store: Dictionary, key: Variant, part: int, parts: int, data: PackedByteArray, max_parts := 80) -> PackedByteArray:
	if parts < 1 or parts > max_parts or part < 0 or part >= parts: store.erase(key); return PackedByteArray()
	var e: Dictionary = store.get(key, {})
	if e.is_empty() or e.parts != parts: e = {"parts": parts, "got": {}, "t": Time.get_ticks_msec()}; store[key] = e
	e.got[part] = data
	if e.got.size() < parts: return PackedByteArray()
	var out := PackedByteArray()
	for i in parts: out.append_array(e.got[i])
	store.erase(key)
	return out
