class_name ArcadeKinds
extends RefCounted
## Gadget kinds of the arcade layer (docs/VISION.md moonshot 6), read by GadgetDefs next to its own table: two pixel screens
## and the control seat. Their props are in data/gadgets_p3.json, made by arcade/gen_models.gd.
const SCREEN_SMALL := "pixelscreen"
const SCREEN_BIG := "pixelscreen_big"
const SEAT := "controlseat"
const KINDS := {
	"pixelscreen": {"name": "Pixel screen", "ins": [["Link", "string"]], "outs": [], "vis": "none", "cfg": [], "w": 32, "h": 32,
		"desc": "A 32 x 32 screen with 16 colours. Wire an output of a chip to Link; that chip draws on it with the gfx functions."},
	"pixelscreen_big": {"name": "Big pixel screen", "ins": [["Link", "string"]], "outs": [], "vis": "none", "cfg": [], "w": 64, "h": 48,
		"desc": "A 64 x 48 screen with 16 colours. Wire an output of a chip to Link; that chip draws on it with the gfx functions."},
	"controlseat": {"name": "Control seat", "ins": [], "vis": "none", "cfg": [],
		"outs": [["X", "number"], ["Y", "number"], ["Jump", "number"], ["Fire", "number"], ["Alt", "number"], ["Seated", "number"], ["Player", "string"],
			["Boost", "number"], ["Brake", "number"], ["Yaw", "number"], ["Pitch", "number"]],
		"desc": "A seat you can weld to anything. Sit on it with {use}. While seated, the movement keys give X (right) and Y (forward), eased like a stick; Space gives Jump, the mouse buttons Fire and Alt, Shift gives Boost and Ctrl gives Brake; Yaw (degrees to the right of the seat's front) and Pitch (degrees above the horizon) follow where the rider looks."},
}

static func is_screen(kind: String) -> bool: return kind == SCREEN_SMALL or kind == SCREEN_BIG
static func size_of(kind: String) -> Vector2i:
	var d: Dictionary = KINDS.get(kind, {})
	return Vector2i(int(d.get("w", 32)), int(d.get("h", 32)))
