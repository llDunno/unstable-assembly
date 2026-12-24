class_name Outfit
extends RefCounted
## One player's whole look as plain data, with its compact binary form (WARDROBE.md section 4, at most 512 bytes).
## Body, five slider steps, six role colours (palette indices), a movement style, one built-in part per slot with up to three
## region colours and a pattern, and up to ten accessories (built-in id or 32-byte item id, point, placement).
const FORMAT := 1
const MAX_BYTES := 512
const FIXED_BYTES := 55
const ITEM_KEY := 32
const MAX_ID := 65535

## One worn accessory. `key` is empty for a built-in piece (then `id` names it) or the 32-byte id of a player-made item.
class Acc extends RefCounted:
	var id := 0
	var key := PackedByteArray()
	var point := 0           ## index into Wardrobe.POINTS
	var ox := 0              ## offset steps, -127..127, about 0.8 mm each (at most 10 cm)
	var oy := 0
	var oz := 0
	var yaw := 0             ## 0..255, 360 degrees
	var tilt := 128          ## 0..255, -45..45 degrees around the sideways axis
	var sc := 128            ## 0..255, scale 0.8..1.2

	func is_custom() -> bool: return not key.is_empty()
	func item_ref() -> Variant: return key if is_custom() else id

	func placement() -> Transform3D:
		var b := Basis.from_euler(Vector3(deg_to_rad((tilt - 128) / 128.0 * 45.0), deg_to_rad(yaw * 360.0 / 256.0), 0.0))
		b = b.scaled(Vector3.ONE * (0.8 + sc / 255.0 * 0.4))
		return Transform3D(b, Vector3(ox, oy, oz) / 127.0 * 0.10)

	func copy() -> Acc:
		var a := Acc.new()
		a.id = id; a.key = key.duplicate(); a.point = point; a.ox = ox; a.oy = oy; a.oz = oz; a.yaw = yaw; a.tilt = tilt; a.sc = sc
		return a

	func same(o: Acc) -> bool:
		return id == o.id and key == o.key and point == o.point and ox == o.ox and oy == o.oy and oz == o.oz and yaw == o.yaw and tilt == o.tilt and sc == o.sc

var body := 0
var sliders: Array[int] = [8, 8, 8, 8, 8]
var colours: Array[int] = [3, 14, 49, 24, 26, 56]     ## skin, hair, main, second, trim, team (palette indices)
var movement := 0
var parts: Array[Dictionary] = []                      ## per slot {id, c: [a, b, c], pat}
var acc: Array[Acc] = []

func _init() -> void:
	for _s in Wardrobe.SLOTS.size(): parts.append({"id": 0, "c": [255, 255, 255], "pat": 0})

func copy() -> Outfit:
	var o := Outfit.new()
	o.body = body; o.sliders = sliders.duplicate(); o.colours = colours.duplicate(); o.movement = movement
	o.parts = []
	for p in parts: o.parts.append({"id": p.id, "c": (p.c as Array).duplicate(), "pat": p.pat})
	o.acc = []
	for a in acc: o.acc.append(a.copy())
	return o

func same(o: Outfit) -> bool:
	return to_bytes() == o.to_bytes()

## The character skin index the old code and the menu know (classic bodies only).
func skin_index() -> int: return body if body < Wardrobe.CLASSIC else (0 if body == Wardrobe.CLASSIC else 3)

static func default_for(body: int) -> Outfit:
	var o := Outfit.new()
	o.set_body(body)
	return o

## Changes the body. The adult builds get a face and hair when they have none (their classic-body clothes come with the model).
func set_body(b: int) -> void:
	body = clampi(b, 0, Wardrobe.BODY_NAMES.size() - 1)
	if body >= Wardrobe.CLASSIC:
		if int(parts[0].id) == 0: parts[0].id = WardrobeSource.number_of("face_neutral")
		if int(parts[1].id) == 0: parts[1].id = WardrobeSource.number_of("hair_crop")
	if body >= HumanChar.FIRST and colours[3] == 24: colours[3] = 28    # the human default outfit: charcoal trousers under a coloured tee

# --- binary form -----------------------------------------------------------------------------------------------
func to_bytes() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(FORMAT); b.put_u8(body)
	var packed := 0
	for i in 5: packed |= (sliders[i] & 15) << (i * 4)
	b.put_u8(packed & 255); b.put_u8((packed >> 8) & 255); b.put_u8((packed >> 16) & 255)
	for i in 6: b.put_u8(colours[i])
	b.put_u8(movement)
	for p in parts:
		b.put_u16(p.id)
		for c: int in p.c: b.put_u8(c)
		b.put_u8(p.pat)
	b.put_u8(mini(acc.size(), 255))
	for a in acc.slice(0, 255):
		b.put_u8(1 if a.is_custom() else 0)
		if a.is_custom():
			var k: PackedByteArray = a.key.duplicate(); k.resize(ITEM_KEY)
			b.put_data(k)
		else: b.put_u16(a.id)
		b.put_u8(a.point)
		for v: int in [a.ox, a.oy, a.oz]: b.put_8(clampi(v, -127, 127))
		b.put_u8(a.yaw); b.put_u8(a.tilt); b.put_u8(a.sc)
	return b.data_array

## Strict decoder: returns null for anything that is not exactly an outfit of this format. Values are read as they are;
## sanitise() brings them into range.
static func from_bytes(data: PackedByteArray) -> Outfit:
	if data.size() < FIXED_BYTES or data.size() > MAX_BYTES or data[0] != FORMAT: return null
	var b := StreamPeerBuffer.new()
	b.data_array = data
	b.get_u8()
	var o := Outfit.new()
	o.body = b.get_u8()
	var packed := b.get_u8() | (b.get_u8() << 8) | (b.get_u8() << 16)
	for i in 5: o.sliders[i] = (packed >> (i * 4)) & 15
	for i in 6: o.colours[i] = b.get_u8()
	o.movement = b.get_u8()
	for p in o.parts:
		p.id = b.get_u16()
		p.c = [b.get_u8(), b.get_u8(), b.get_u8()]
		p.pat = b.get_u8()
	var n := b.get_u8()
	for _i in n:
		if b.get_available_bytes() < 1: return null
		var a := Acc.new()
		var kind := b.get_u8()
		if kind == 0:
			if b.get_available_bytes() < 2: return null
			a.id = b.get_u16()
		elif kind == 1:
			if b.get_available_bytes() < ITEM_KEY: return null
			a.key = (b.get_data(ITEM_KEY) as Array)[1]
		else: return null
		if b.get_available_bytes() < 7: return null
		a.point = b.get_u8()
		a.ox = b.get_8(); a.oy = b.get_8(); a.oz = b.get_8()
		a.yaw = b.get_u8(); a.tilt = b.get_u8(); a.sc = b.get_u8()
		o.acc.append(a)
	if b.get_available_bytes() != 0: return null
	return o

## Saved form (JSON friendly): the bytes in base64, so nothing is lost on a round trip.
func to_text() -> String: return Marshalls.raw_to_base64(to_bytes())

static func from_text(s: String) -> Outfit:
	if s.length() > 1024: return null
	return from_bytes(Marshalls.base64_to_raw(s))

## Item ids this outfit needs that are player-made (as hex strings).
func custom_keys() -> Array[String]:
	var out: Array[String] = []
	for a in acc: if a.is_custom() and Wardrobe.hex(a.key) not in out: out.append(Wardrobe.hex(a.key))
	return out

func acc_at(point: int) -> Array[Acc]:
	var out: Array[Acc] = []
	for a in acc: if a.point == point: out.append(a)
	return out

# --- making looks -----------------------------------------------------------------------------------------------
## A random coherent look: classic body, a matching colour family, two or three accessories at different points.
static func random(rng: RandomNumberGenerator) -> Outfit:
	var o := Outfit.new()
	o.body = rng.randi_range(0, Wardrobe.CLASSIC - 1)
	for i in 5: o.sliders[i] = clampi(8 + rng.randi_range(-3, 3), 0, 15)
	o.colours = [rng.randi_range(0, 11), rng.randi_range(12, 23), rng.randi_range(24, 63), rng.randi_range(24, 63), rng.randi_range(24, 63), 56]
	o.movement = rng.randi_range(0, Wardrobe.MOVES.size() - 1)
	var pool := WardrobeSource.accessory_ids()
	var used := {}
	for _k in rng.randi_range(2, 3):
		if pool.is_empty(): break
		var id: int = pool[rng.randi_range(0, pool.size() - 1)]
		var it := WardrobeSource.item(id)
		var pt := Wardrobe.point_index(str(it.get("point", "")))
		if it.is_empty() or pt < 0 or used.has(pt): continue
		used[pt] = true
		var a := Acc.new(); a.id = id; a.point = pt
		o.acc.append(a)
	return o
