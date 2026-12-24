class_name WardrobePalette
extends RefCounted
## The 64-colour muted palette of the wardrobe: 12 skin tones (0-11), 12 hair colours (12-23), 40 cloth colours (24-63).
## Colour roles are what players recolour; every item region points at a role, never at a fixed colour (except `fixed`).

enum Role { SKIN, HAIR, MAIN, SECOND, TRIM, TEAM, FIXED }
const ROLE_NAMES := ["skin", "hair", "main", "second", "trim", "team"]
const SKIN_FIRST := 0
const SKIN_COUNT := 12
const HAIR_FIRST := 12
const HAIR_COUNT := 12
const COUNT := 64

const HEX := [
	# skin 0-11
	"f4d9c6", "ecc7a8", "e2b48d", "d4a077", "c28a62", "a9714a", "8d5b3b", "70472e", "5a3724", "452a1b", "f0cdbf", "cf9c74",
	# hair 12-23
	"121110", "2b1d15", "4b3322", "6f4c2e", "8f6b3c", "b58c43", "d8b86e", "a8472b", "7d7e7a", "cbcbc5", "2f3b57", "5c3d66",
	# neutrals 24-31
	"ece9e1", "c8c4ba", "9b9890", "6e6d69", "4a4a4e", "2f2f34", "1b1b1f", "5c4b3d",
	# warm 32-39
	"b8473b", "8f3a33", "d9783f", "e0a23f", "c8b04a", "9a6a3c", "7a5236", "d9a38f",
	# green 40-47
	"7f9a52", "5d7c3f", "3f5e3a", "93a584", "5f7a66", "2f4a3e", "a4a85a", "70704a",
	# cool 48-55
	"4c7aa6", "35557f", "233a5c", "86a8c4", "4a8f93", "2e6a6e", "6d88b5", "8ea3a8",
	# violet and others 56-63
	"7a5a9a", "553f73", "a16a9a", "c98fa6", "d6c9a4", "b9a47a", "e8d27a", "d0662f"]

static var _colors: Array[Color] = []

static func color(i: int) -> Color:
	if _colors.is_empty():
		for h: String in HEX: _colors.append(Color.html(h))
	return _colors[clampi(i, 0, COUNT - 1)]

static func all() -> Array[Color]:
	color(0)
	return _colors

static func role_of(name: String) -> int:
	return ROLE_NAMES.find(name)
