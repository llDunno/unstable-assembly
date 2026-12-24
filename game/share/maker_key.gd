class_name MakerKey
extends RefCounted
## The optional maker key: an RSA-2048 pair that signs items you make. It is separate from the identity key on
## purpose (the identity uid is never shown to other players); a maker key is shown as a name and a four-character tag.
## The signature covers the item id and the maker name, so neither can be swapped. A copy keeps the original signature;
## nothing here proves who made it first, only that two items share one maker.
const BITS := 2048
const DER_BYTES := 294

static var _key: CryptoKey
static var _public_b64 := ""

static func _path() -> String:
	var who := str(Config.args.get("identity", "main")).validate_filename()
	return "user://wardrobe%s/maker.key" % ("" if who == "main" else "_" + who)

static func _persist() -> bool: return not Config.args.has("no-save")

## Loads the key if one exists. Safe to call again.
static func load_key() -> bool:
	if _key != null: return true
	if _persist() and FileAccess.file_exists(_path()):
		var k := CryptoKey.new()
		if k.load(_path()) == OK and not k.is_public_only():
			_adopt(k); return true
	return false

static func has_key() -> bool: return _key != null or load_key()

static func create() -> bool:
	var k := Crypto.new().generate_rsa(BITS)
	if _persist():
		DirAccess.make_dir_recursive_absolute(_path().get_base_dir())
		if k.save(_path()) != OK: return false
	_adopt(k)
	return true

## Forget the key (the file too): the player becomes a new maker.
static func delete_key() -> void:
	if _persist() and FileAccess.file_exists(_path()): DirAccess.remove_absolute(_path())
	_key = null; _public_b64 = ""

static func _adopt(k: CryptoKey) -> void:
	_key = k
	_public_b64 = _der_b64(k)

static func _der_b64(k: CryptoKey) -> String:
	var pem := k.save_to_string(true).strip_edges()
	return pem.trim_prefix("-----BEGIN PUBLIC KEY-----").trim_suffix("-----END PUBLIC KEY-----").replace("\n", "").replace("\r", "")

static func public_b64() -> String:
	load_key()
	return _public_b64

static func _signed_bytes(item_id: String, maker_name: String) -> PackedByteArray:
	var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256)
	h.update(("blockyard-wear|%s|%s" % [item_id, maker_name]).to_utf8_buffer())
	return h.finish()

## Returns a copy of `item` with maker_name, maker_key and sig set; the item is left alone when there is no key.
static func sign_item(item: Dictionary, maker_name: String) -> Dictionary:
	if not has_key() or not ItemCheck.clean_name(maker_name): return item
	var d := without_maker(item)
	d.maker_name = maker_name
	d.maker_key = _public_b64
	var sig := Crypto.new().sign(HashingContext.HASH_SHA256, _signed_bytes(ItemCodec.id_of(d), maker_name), _key)
	d.sig = Marshalls.raw_to_base64(sig).trim_suffix("=").trim_suffix("=")
	return d

static func without_maker(item: Dictionary) -> Dictionary: return ItemCodec.without_maker(item)

static func _structural_ok(b64: String) -> bool:
	if b64.length() != 392: return false
	for c in b64:
		if c not in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=": return false
	var raw := Marshalls.base64_to_raw(b64)
	return raw.size() == DER_BYTES and raw.slice(0, 28) == Identity.RSA2048_SPKI_HEAD

## True when `sig_b64` is the maker's signature of this id and name. Never throws on hostile input.
static func verify(item_id: String, maker_name: String, key_b64: String, sig_b64: String) -> bool:
	if not _structural_ok(key_b64) or sig_b64.length() < 340 or sig_b64.length() > 344: return false
	for c in sig_b64:
		if c not in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=": return false
	var sig := Marshalls.base64_to_raw(sig_b64 + "=".repeat((4 - sig_b64.length() % 4) % 4))
	if sig.size() != BITS / 8: return false
	var k := CryptoKey.new()
	var pem := "-----BEGIN PUBLIC KEY-----\n" + key_b64 + "\n-----END PUBLIC KEY-----\n"
	if k.load_from_string(pem, true) != OK: return false
	return Crypto.new().verify(HashingContext.HASH_SHA256, _signed_bytes(item_id, maker_name), sig, k)

## Stable fingerprint of a maker key (64 hex characters) used by block and allow lists.
static func fingerprint(key_b64: String) -> String:
	return ItemCodec.sha256(Marshalls.base64_to_raw(key_b64)).hex_encode()

## {text: four letters or digits, color} derived from the key, the same on every machine.
static func tag_of(key_b64: String) -> Dictionary:
	var h := ItemCodec.sha256(Marshalls.base64_to_raw(key_b64))
	var chars := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var text := ""
	for i in 4: text += chars[h[i] % chars.length()]
	return {"text": text, "color": Color.from_hsv(float(h[4]) / 255.0, 0.45 + float(h[5] % 40) / 100.0, 0.8)}
