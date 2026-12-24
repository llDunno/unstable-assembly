class_name Wardrobe
extends RefCounted
## Shared constants and helpers of the character wardrobe: slots, attachment points and their size boxes, the colour
## palette, limits, local storage under user://wardrobe, and the calls other systems use (validate, try_on, keep).
const VERSION := 1
const ROLES: Array[String] = ["skin", "hair", "main", "second", "trim", "team"]
const SLOTS: Array[String] = ["face", "hair", "top", "bottom", "shoes", "gloves", "outerwear"]
const POINTS: Array[String] = ["head_top", "hair", "face", "neck", "chest", "back", "shoulder_l", "shoulder_r", "waist_front", "waist_back", "hand_l", "hand_r"]
const BODY_NAMES: Array[String] = ["Knight", "Barbarian", "Mage", "Rogue", "Rogue hooded", "Build A", "Build B", "Man", "Woman"]
const CLASSIC := 5            ## bodies 0 to 4 are the KayKit characters, 5 and 6 are builds A and B
const SLIDERS: Array[String] = ["height", "width", "head", "shoulders", "legs"]
const SLIDER_RANGE := [Vector2(0.92, 1.08), Vector2(0.92, 1.08), Vector2(0.9, 1.1), Vector2(0.9, 1.1), Vector2(0.92, 1.08)]
const MOVES: Array[String] = ["Standard", "Brisk", "Relaxed", "Heavy"]
const MAX_ACC := 10
const ITEM_REGIONS := 3       ## colour regions of a made item; its `roles` list names the role of each
const PER_POINT := 3
## Points that carry one piece in the wardrobe and the store: a second hat on the head, a second pair of glasses or scarf would sit inside the first. The server still allows PER_POINT.
const ONE_AT: Array[String] = ["head_top", "face", "neck"]
const ITEM_TRIS := 2000
const PLAYER_TRIS := 12000
const MAX_ABOVE_HEAD := 0.5
const CHANGE_COOLDOWN := 2.0
const COOLDOWN_SLACK := 0.3          ## the server accepts a change this much early, so network jitter never refuses a fair one
const MAX_OUTFITS := 50
const MAX_ITEM_BYTES := 16384
const BOX := {"head_top": Vector3(0.7, 0.6, 0.7), "hair": Vector3(0.6, 0.8, 0.6), "face": Vector3(0.4, 0.3, 0.3),
	"neck": Vector3(0.6, 0.4, 0.5), "chest": Vector3(0.6, 0.7, 0.35), "back": Vector3(1.2, 1.2, 0.6),
	"shoulder_l": Vector3(0.4, 0.5, 0.4), "shoulder_r": Vector3(0.4, 0.5, 0.4), "waist_front": Vector3(0.8, 0.5, 0.8),
	"waist_back": Vector3(0.8, 0.5, 0.8)}
const POINT_TITLES := {"head_top": "Head top", "hair": "Hair", "face": "Face", "neck": "Neck", "chest": "Chest", "back": "Back",
	"shoulder_l": "Left shoulder", "shoulder_r": "Right shoulder", "waist_front": "Waist front", "waist_back": "Waist back",
	"hand_l": "Left hand", "hand_r": "Right hand"}
const SKIN_COUNT := 12
const UNIFORMS: Array[String] = ["none", "trim", "full"]
const LEVELS: Array[String] = ["off", "shelf", "settled", "open"]
const SETTLE_SECONDS := 1800.0

static var _baker := Callable()

## The 64 colours of the wardrobe (WardrobePalette): 12 skin tones, 12 hair colours, 40 cloth colours.
static func palette() -> Array[Color]: return WardrobePalette.all()

## Colour of a role value: an index into the palette (skin 0-11, hair 12-23, cloth 24-63).
static func role_color(_role: int, index: int) -> Color:
	return WardrobePalette.color(index)

## Palette indices a role may take: skin and hair have their own rows, everything else the whole palette.
static func role_range(role: int) -> Vector2i:
	if role == 0: return Vector2i(WardrobePalette.SKIN_FIRST, WardrobePalette.SKIN_COUNT - 1)
	if role == 1: return Vector2i(WardrobePalette.HAIR_FIRST, WardrobePalette.HAIR_FIRST + WardrobePalette.HAIR_COUNT - 1)
	return Vector2i(0, WardrobePalette.COUNT - 1)

static func slider_value(slider: int, step: int) -> float:
	var r: Vector2 = SLIDER_RANGE[slider]
	return lerpf(r.x, 1.0, step / 8.0) if step < 8 else lerpf(1.0, r.y, (step - 8) / 7.0)

static func point_index(point: String) -> int: return POINTS.find(point)

## How many pieces the wardrobe lets the player put on the point with index `pt` (1 for the head, the face and the neck, else PER_POINT).
static func per_point(pt: int) -> int: return 1 if pt >= 0 and pt < POINTS.size() and POINTS[pt] in ONE_AT else PER_POINT

## True for the points a wearable may use (the hand points are for held tools).
static func wearable_point(point: String) -> bool: return BOX.has(point)

## Where the files live. Tests pass --wardrobe-dir to stay out of the player's real folder.
static func root() -> String: return str(Config.args.get("wardrobe-dir", "user://wardrobe"))

static func ensure_dirs() -> void:
	for sub in ["", "/items", "/outfits"]: DirAccess.make_dir_recursive_absolute(root() + sub)

static func hex(id: PackedByteArray) -> String: return id.hex_encode()

# --- the baker seam ------------------------------------------------------------------------------------
## The Forge's baker is installed here (ItemBaker.install, at start-up): fn(recipe: Dictionary, limits: Dictionary) -> {ok, mesh, geo, tris,
## aabb, regions, reason, hash}. It does everything the Forge can; recipes made of primitives only (no `fg` mark) keep the built-in baker.
static func set_baker(fn: Callable) -> void: _baker = fn

static func bake(recipe: Dictionary, limits: Dictionary = {}) -> Dictionary:
	if not _baker.is_valid(): ItemBaker.install()
	return _baker.call(recipe, limits)

# --- contract used by the sharing code and the Forge -----------------------------------------------------
## Checks a player-made item: {ok, reason, tris, aabb}. Applies the point box, triangle limit and rules of the item format.
static func validate(item: Dictionary, scale_box := 1.0) -> Dictionary:
	return WardrobeBake.validate_item(item, scale_box)

## Previews a piece on the local player (never sent to the server until Wear). Returns false when the screen is not open.
static func try_on(item: Dictionary) -> bool:
	var s := WardrobeScreen.current()
	if s == null: return false
	return s.try_on_item(item)

## Saves an item to the local folder. `source` is "made" for what this player made, "kept" for what came from somebody else. Returns its id (empty on failure).
static func keep(item: Dictionary, source := "made") -> PackedByteArray:
	return WardrobeStore.keep_item(item, source)

# --- settings ------------------------------------------------------------------------------------------------
static func simple_looks() -> bool:
	return bool(Config.setting("simple_looks", OS.has_feature("mobile")))

## Who's custom looks are drawn: "everyone" or "nobody".
static func show_custom() -> String: return ItemStore.show_custom()
