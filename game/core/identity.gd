class_name Identity
extends RefCounted
## This player's key pair (RSA-2048, the size Godot's Crypto offers) and the handshake proof built on it.
##
## Handshake: the server sends a random 32-byte challenge; the client signs "challenge + the host:port it dialled
## + protocol version" and sends the signature with its public key. The server rebuilds the text, verifies it and
## derives the uid from the public key. The signed address is what stops a malicious server from relaying another
## server's challenge: a signature made for the malicious server's own address is useless at the real one.
## The private key never leaves user://identity_<name>.key (or memory only with --no-save).
const KEY_BITS := 2048
const CHALLENGE_BYTES := 32
const MAX_PUBLIC_PEM := 480

static var _key: CryptoKey
static var _state := 0          ## 0 not started, 1 generating, 2 ready
static var _thread: Thread
static var _pem := ""
static var _uid := ""

## Starts loading or generating the key in the background; safe to call again.
static func start() -> void:
	if _state != 0: return
	_state = 1
	_thread = Thread.new()
	_thread.start(_make)

static func _path() -> String:
	return "user://identity_%s.key" % str(Config.args.get("identity", "main")).validate_filename()

static func _make() -> void:
	var k := CryptoKey.new()
	var persist := not Config.args.has("no-save")
	var ok := persist and FileAccess.file_exists(_path()) and k.load(_path()) == OK and not k.is_public_only()
	if not ok:
		k = Crypto.new().generate_rsa(KEY_BITS)
		if persist: k.save(_path())
	_finish(k)

static func _finish(k: CryptoKey) -> void:
	_key = k
	_pem = _public_pem(k)
	_uid = uid_of(_pem)
	_state = 2

## Called when the program quits: a key still being generated must finish before the engine shuts down.
static func shutdown() -> void:
	if _thread != null:
		_thread.wait_to_finish(); _thread = null

static func is_ready() -> bool:
	if _state == 2 and _thread != null and not _thread.is_alive():
		_thread.wait_to_finish(); _thread = null
	return _state == 2

## Blocks (one frame at a time) until the key exists. Call from a coroutine.
static func wait_ready(tree: SceneTree) -> void:
	start()
	while not is_ready(): await tree.process_frame

## Synchronous variant for tests and tools.
static func ensure_sync() -> void:
	if _state == 0: _make_sync()
	else:
		while not is_ready(): OS.delay_msec(20)

static func _make_sync() -> void:
	_state = 1
	var k := CryptoKey.new()
	var persist := not Config.args.has("no-save")
	if not (persist and FileAccess.file_exists(_path()) and k.load(_path()) == OK):
		k = Crypto.new().generate_rsa(KEY_BITS)
		if persist: k.save(_path())
	_finish(k)

static func _public_pem(k: CryptoKey) -> String:
	return k.save_to_string(true)

static func public_pem() -> String: return _pem

## This player's uid on any server: derived from the public key, the same everywhere.
static func uid() -> String: return _uid

## The same key written differently (CRLF, one long line, other wrapping) gives the same uid: the text is first
## rewritten in the form Godot itself produces. Text that is not a valid key is hashed as it is.
static func uid_of(public_pem_text: String) -> String:
	return ("blockyard-uid|" + canonical_pem(public_pem_text)).sha256_text().substr(0, 32)

## The 64-column PEM of a public key, without the final newline (what Godot writes, trimmed).
static func canonical_pem(pem_text: String) -> String:
	var t := pem_text.strip_edges()
	const HEAD := "-----BEGIN PUBLIC KEY-----"
	const TAIL := "-----END PUBLIC KEY-----"
	if not t.begins_with(HEAD) or not t.ends_with(TAIL): return t
	var b64 := t.trim_prefix(HEAD).trim_suffix(TAIL)
	for ch in ["\n", "\r", " ", "\t"]: b64 = b64.replace(ch, "")
	b64 = Marshalls.raw_to_base64(Marshalls.base64_to_raw(b64))   # drops non-canonical padding bits
	var out := HEAD
	for i in range(0, b64.length(), 64): out += "\n" + b64.substr(i, 64)
	return out + "\n" + TAIL

## The exact bytes both sides sign and verify.
static func signed_text(challenge: PackedByteArray, dialled: String, version: int) -> PackedByteArray:
	return ("blockyard-auth|%d|%s|%s" % [version, challenge.hex_encode(), dialled.to_lower()]).to_utf8_buffer()

static func sign(challenge: PackedByteArray, dialled: String, version: int) -> PackedByteArray:
	var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256)
	h.update(signed_text(challenge, dialled, version))
	return Crypto.new().sign(HashingContext.HASH_SHA256, h.finish(), _key)

## Server side: does `signature` prove the owner of `public_pem_text` answered this very challenge for this address?
static func verify(public_pem_text: String, signature: PackedByteArray, challenge: PackedByteArray, dialled: String, version: int) -> bool:
	if public_pem_text.length() > MAX_PUBLIC_PEM or signature.size() != KEY_BITS / 8 or not _is_rsa2048_public(public_pem_text): return false
	var k := CryptoKey.new()
	if k.load_from_string(public_pem_text, true) != OK: return false
	var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256)
	h.update(signed_text(challenge, dialled, version))
	return Crypto.new().verify(HashingContext.HASH_SHA256, h.finish(), signature, k)

## Cheap structural check so a hostile client cannot make the key parser print errors: only the standard
## 294-byte SubjectPublicKeyInfo of an RSA-2048 key is accepted.
static func _is_rsa2048_public(pem_text: String) -> bool:
	var t := pem_text.strip_edges()
	if not t.begins_with("-----BEGIN PUBLIC KEY-----") or not t.ends_with("-----END PUBLIC KEY-----"): return false
	var b64 := t.trim_prefix("-----BEGIN PUBLIC KEY-----").trim_suffix("-----END PUBLIC KEY-----").replace("\n", "").replace("\r", "")
	var raw := Marshalls.base64_to_raw(b64)
	return raw.size() == 294 and raw.slice(0, 28) == RSA2048_SPKI_HEAD

static var RSA2048_SPKI_HEAD := PackedByteArray([0x30, 0x82, 0x01, 0x22, 0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00, 0x03, 0x82, 0x01, 0x0f, 0x00, 0x30, 0x82, 0x01, 0x0a])

## "host:port" as the player typed it; IPv6 literals are bracketed.
static func dial_string(host: String, port: int) -> String:
	return "%s:%d" % [host.to_lower(), port]

# --- server side: which addresses are ours ---------------------------------------------------------
## Host names or addresses a client may legitimately dial to reach this server: loopback, its own LAN addresses,
## the external address when known (UPnP or public_ip) and the names in server.cfg `public_names` (comma list).
static func own_hosts(external_ip: String) -> Array[String]:
	var out: Array[String] = ["localhost", "127.0.0.1", "::1", "[::1]"]
	for a in IP.get_local_addresses(): out.append(a.to_lower())
	if external_ip != "": out.append(external_ip.to_lower())
	for n in str(Config.sv("public_names", "")).split(",", false): out.append(n.strip_edges().to_lower())
	var pub := str(Config.sv("public_ip", ""))
	if pub != "": out.append(pub.to_lower())
	return out

## True when `dialled` ("host:port") names this server. `ports` are the listen port and any public_port.
static func is_own_address(dialled: String, hosts: Array[String], ports: Array) -> bool:
	var i := dialled.rfind(":")
	if i <= 0: return false
	var h := dialled.substr(0, i).to_lower()
	var port := dialled.substr(i + 1)
	if not port.is_valid_int() or int(port) not in ports: return false
	return h in hosts or ("[" + h + "]") in hosts
