class_name RelayProto
extends RefCounted
## Wire format of the join-code relay (rendezvous + fallback relay), shared by the relay, the host and the joining client.
##
## Every datagram: [0] MAGIC, [1] type, then fixed-size fields (little endian). Nothing is variable length, so a reader only
## has to check the total size. Requests to the control port are at least MIN_REQUEST bytes (padded with zeros) and every
## answer is shorter than that, so the relay can never amplify a spoofed request.
## Messages that the host and the relay exchange end in an 8 byte MAC: HMAC-SHA256 over bytes [1, mac_offset) with the
## per-session key the relay issued when the host registered. Only the registering host and the relay know that key.
const MAGIC := 0xB7
const VERSION := 1
const MIN_REQUEST := 64
const MAX_REQUEST := 128
const MAX_DATAGRAM := 1500          ## relayed game packets above this are dropped (ENet's MTU is 1392)
const MAC_BYTES := 8
const KEY_BYTES := 16
const TICKET_BYTES := 8
const NONCE_BYTES := 8
const CODE_LEN := 6
## No vowels (no accidental words), no 0/O/1/I/L (no copying mistakes): 28 symbols, 28^6 = 482 million codes.
const ALPHABET := "23456789BCDFGHJKMNPQRSTVWXYZ"

enum T {
	REGISTER = 0x01, KEEPALIVE = 0x02, PROBE = 0x03, CLOSE = 0x04,
	JOIN = 0x10, RELAY_REQ = 0x11, DATA_HELLO = 0x12, HOST_HELLO = 0x20, PUNCH_PACKET = 0x30,
	REGISTERED = 0x81, ACK = 0x82, PROBED = 0x83, PUNCH = 0x84, JOINED = 0x90, RELAYED = 0x91, ERROR = 0xFF,
}
enum Err { UNKNOWN_CODE = 1, RATE_LIMITED = 2, HOST_NOT_READY = 3, SESSION_FULL = 4, RELAY_BUSY = 5, BAD_VERSION = 6, BAD_TICKET = 7 }
enum Mode { DIRECT = 0, RELAYED = 1 }

# --- codes -------------------------------------------------------------------------------------
static func random_code() -> String:
	var b := Crypto.new().generate_random_bytes(CODE_LEN * 2)
	var s := ""
	var n := ALPHABET.length()
	var i := 0
	while s.length() < CODE_LEN and i < b.size():
		if b[i] < 252: s += ALPHABET[b[i] % n]   # 252 = 9 * 28: no modulo bias
		i += 1
	while s.length() < CODE_LEN: s += ALPHABET[randi() % n]
	return s

## "K7Q-M4D" for display.
static func pretty(code: String) -> String:
	return code.substr(0, 3) + "-" + code.substr(3) if code.length() == CODE_LEN else code

## Normalises what a player typed to six symbols, or "". Accepts lower case, spaces and dashes; vowels and the look-alikes
## O, I, L never occur in a code, so they are read as 0 and 1 and rejected.
static func clean_code(text: String) -> String:
	var s := text.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if s.length() != CODE_LEN: return ""
	for c in s: if ALPHABET.find(c) < 0: return ""
	return s

## What a player typed in the join box: "K7Q-M4D" or "K7Q-M4D@relay.example.com:24580" -> {code, relay} ({} if it is no relay code).
## A ten character LAN code or anything with a dot or colon in front of the "@" is not handled here.
static func parse_join(text: String) -> Dictionary:
	var t := text.strip_edges()
	var at := t.find("@")
	var code := clean_code(t if at < 0 else t.substr(0, at))
	if code == "": return {}
	var relay := "" if at < 0 else t.substr(at + 1).strip_edges()
	if at >= 0 and not valid_address(relay): return {}
	return {"code": code, "relay": relay}

## "host" or "host:port" with a plausible host name or address.
static func valid_address(a: String) -> bool:
	var p := split_address(a, 0)
	return not p.is_empty()

## "host[:port]" or "[v6]:port" -> {host, port}; port falls back to `default_port`. {} when unusable.
static func split_address(a: String, default_port: int) -> Dictionary:
	var t := a.strip_edges()
	if t.is_empty() or t.length() > 253: return {}
	var host := t
	var port := default_port
	if t.begins_with("["):
		var e := t.find("]")
		if e < 0: return {}
		host = t.substr(1, e - 1)
		var rest := t.substr(e + 1)
		if rest != "":
			if not rest.begins_with(":") or not rest.substr(1).is_valid_int(): return {}
			port = int(rest.substr(1))
	elif t.count(":") == 1:
		var i := t.find(":")
		host = t.substr(0, i)
		if not t.substr(i + 1).is_valid_int(): return {}
		port = int(t.substr(i + 1))
	if host.is_empty() or port < 0 or port > 65535: return {}
	if not host.is_valid_ip_address():
		for c in host: if not (c.is_valid_identifier() or c in ".-0123456789"): return {}
	return {"host": host, "port": port}

# --- addresses ---------------------------------------------------------------------------------
## IPv4 or IPv6 text -> 16 bytes (IPv4 as ::ffff:a.b.c.d). Empty array when it is neither.
static func ip_to_bytes(ip: String) -> PackedByteArray:
	var out := PackedByteArray(); out.resize(16)
	var s := ip.strip_edges()
	if s.begins_with("::ffff:") and s.count(".") == 3: s = s.substr(7)
	if s.count(".") == 3 and not s.contains(":"):
		var parts := s.split(".")
		for i in 4:
			if not parts[i].is_valid_int() or int(parts[i]) < 0 or int(parts[i]) > 255: return PackedByteArray()
			out[12 + i] = int(parts[i])
		out[10] = 0xFF; out[11] = 0xFF
		return out
	if not s.contains(":") or s.count("::") > 1: return PackedByteArray()
	var halves := s.split("::")
	var head := [] if halves[0] == "" else Array(halves[0].split(":"))
	var tail := [] if halves.size() < 2 or halves[1] == "" else Array(halves[1].split(":"))
	if halves.size() == 1 and head.size() != 8: return PackedByteArray()
	if head.size() + tail.size() > (7 if halves.size() == 2 else 8): return PackedByteArray()
	var groups := []
	groups.append_array(head)
	for i in 8 - head.size() - tail.size(): groups.append("0")
	groups.append_array(tail)
	for i in 8:
		var g: String = groups[i]
		if g.is_empty() or g.length() > 4 or not g.is_valid_hex_number(): return PackedByteArray()
		var v := g.hex_to_int()
		out[i * 2] = v >> 8; out[i * 2 + 1] = v & 255
	return out

static func bytes_to_ip(b: PackedByteArray) -> String:
	if b.size() != 16: return ""
	var mapped := true
	for i in 10: if b[i] != 0: mapped = false
	if mapped and b[10] == 0xFF and b[11] == 0xFF: return "%d.%d.%d.%d" % [b[12], b[13], b[14], b[15]]
	var parts := []
	for i in 8: parts.append("%x" % ((b[i * 2] << 8) | b[i * 2 + 1]))
	return ":".join(parts)

static func is_zero(b: PackedByteArray) -> bool:
	for x in b: if x != 0: return false
	return true

# --- fields ------------------------------------------------------------------------------------
static func new_packet(type: int, size: int) -> PackedByteArray:
	var p := PackedByteArray(); p.resize(size)
	p[0] = MAGIC; p[1] = type
	return p

## True when `p` starts like one of ours and is at least `min_size` long.
static func is_ours(p: PackedByteArray, min_size: int) -> bool:
	return p.size() >= min_size and p[0] == MAGIC

static func put_ip(p: PackedByteArray, at: int, ip: String) -> void:
	var b := ip_to_bytes(ip)
	if b.size() == 16: for i in 16: p[at + i] = b[i]

static func get_ip(p: PackedByteArray, at: int) -> String:
	return bytes_to_ip(p.slice(at, at + 16))

static func mac(key: PackedByteArray, data: PackedByteArray, from: int, to: int) -> PackedByteArray:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key, data.slice(from, to)).slice(0, MAC_BYTES)

## Writes the MAC of bytes [1, at) into [at, at + 8).
static func seal(key: PackedByteArray, p: PackedByteArray, at: int) -> void:
	var m := mac(key, p, 1, at)
	for i in MAC_BYTES: p[at + i] = m[i]

## Checks the MAC at `at` without leaking where the first difference is.
static func verify(key: PackedByteArray, p: PackedByteArray, at: int) -> bool:
	if p.size() < at + MAC_BYTES or key.size() != KEY_BYTES: return false
	var m := mac(key, p, 1, at)
	var diff := 0
	for i in MAC_BYTES: diff |= m[i] ^ p[at + i]
	return diff == 0

static func random_bytes(n: int) -> PackedByteArray:
	return Crypto.new().generate_random_bytes(n)

static func pad_request(p: PackedByteArray) -> PackedByteArray:
	if p.size() < MIN_REQUEST: p.resize(MIN_REQUEST)
	return p
