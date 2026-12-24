class_name UndeadBuild
extends RefCounted
## OWNER C2. The five undead kinds made from the Quaternius human bodies (HumanChar): looks, variants, proportions, clips.
## A "template" is one finished character (kind, variant, level of detail) built once through HumanChar.build and kept; every npc is a duplicate of
## it (the meshes, skin and materials are shared, only the skeleton and the nodes are new). The clips come from assets/humans/undead_anims_<m|f>.res
## (tools/characters/gen_undead_anims.gd). Colours are palette indices of the wardrobe palette (muted cloth colours); skin tones are plain colours.
const LIB := "res://assets/humans/undead_anims_%s.res"
const FIT := HumanChar.FIT
## Per kind: node scale (absolute), width factor, bone scales (proportions) and the variants.
## Variant: sex, skin tone, hair (palette index or -1 none, style id of the catalogue), build (0.9 plain .. 1.1 muscular), garments, accessories.
## A garment is [id, main, second, trim, pattern, pattern colour]; -1 keeps the garment's own default.
const KINDS := {
	"walker": {"scale": 0.99, "width": 1.0, "bones": {}, "variants": [
		{"sex": "m", "skin": Color(0.62, 0.66, 0.57), "hair": 20, "style": "hair_side", "build": 1.0,
			"top": ["undead_shirt", 49, 27, 28, 15, 31], "bottom": ["undead_trousers", 27, 29, 28, 15, 31], "shoes": ["undead_shoes", 28, 31, 29]},
		{"sex": "f", "skin": Color(0.66, 0.64, 0.58), "hair": 15, "style": "hair_long", "build": 1.0,
			"top": ["undead_tee", 47, 31, 28, 15, 31], "bottom": ["undead_trousers", 33, 31, 28, 15, 31], "shoes": ["undead_shoes", 29, 27, 31]},
		{"sex": "m", "skin": Color(0.56, 0.59, 0.55), "hair": 14, "style": "hair_crop", "build": 1.0,
			"top": ["undead_tee", 55, 27, 28], "outer": ["undead_jacket", 44, 26, 28, 15, 31], "bottom": ["undead_trousers", 31, 27, 28], "shoes": ["undead_shoes", 29, 31, 28]},
		{"sex": "f", "skin": Color(0.47, 0.46, 0.41), "hair": 13, "style": "hair_bun", "build": 1.0,
			"top": ["undead_shirt", 50, 61, 28], "bottom": ["undead_trousers", 45, 27, 28, 15, 31], "shoes": ["undead_shoes", 30, 27, 31]}]},
	"runner": {"scale": 1.07, "width": 0.92, "bones": {}, "variants": [
		{"sex": "f", "skin": Color(0.67, 0.65, 0.58), "hair": 15, "style": "hair_bun", "build": 0.9,
			"top": ["undead_tee", 42, 31, 28, 15, 31], "bottom": ["undead_shorts", 50, 27, 28, 15, 31], "shoes": ["undead_shoes", 26, 27, 31]},
		{"sex": "m", "skin": Color(0.60, 0.64, 0.57), "hair": 20, "style": "hair_crop", "build": 0.9,
			"top": ["undead_vest", 41, 31, 28], "bottom": ["undead_shorts", 28, 27, 29, 15, 31], "shoes": ["undead_shoes", 31, 27, 28]},
		{"sex": "m", "skin": Color(0.50, 0.50, 0.45), "hair": 12, "style": "hair_side", "build": 0.9,
			"top": ["undead_tee", 44, 27, 28], "bottom": ["undead_trousers", 27, 27, 28, 15, 31], "shoes": ["undead_shoes", 27, 31, 28]},
		{"sex": "f", "skin": Color(0.58, 0.61, 0.56), "hair": 12, "style": "hair_long", "build": 0.9,
			"top": ["undead_vest", 29, 27, 28], "bottom": ["undead_trousers", 29, 27, 28, 15, 31], "shoes": ["undead_shoes", 28, 31, 27]}]},
	"brute": {"scale": 1.45, "width": 1.08, "bones": {"Head": 0.84, "clavicle_l": 1.1, "clavicle_r": 1.1}, "variants": [
		{"sex": "m", "skin": Color(0.60, 0.62, 0.54), "hair": -1, "style": "", "build": 1.1,
			"top": ["undead_vest", 31, 27, 28], "bottom": ["undead_trousers", 27, 31, 28, 15, 30], "shoes": ["undead_shoes", 28, 31, 29]},
		{"sex": "m", "skin": Color(0.55, 0.57, 0.52), "hair": 20, "style": "hair_crop", "build": 1.1,
			"top": ["undead_shirt", 26, 27, 28], "outer": ["undead_jacket", 47, 27, 28, 15, 31], "bottom": ["undead_trousers", 29, 27, 28], "shoes": ["undead_shoes", 29, 31, 28]},
		{"sex": "m", "skin": Color(0.46, 0.45, 0.40), "hair": 13, "style": "hair_side", "build": 1.1,
			"top": ["undead_tee", 33, 31, 28, 15, 30], "bottom": ["undead_shorts", 28, 27, 29, 15, 30], "shoes": ["undead_shoes", 31, 27, 28],
			"acc": [{"id": "head_hardhat", "point": "head_top", "c": [61, 27, 28]}]}]},
	"crawler": {"scale": 0.78, "width": 1.0, "bones": {}, "variants": [
		{"sex": "f", "skin": Color(0.60, 0.65, 0.57), "hair": 15, "style": "hair_long", "build": 0.95,
			"top": ["undead_tee", 44, 27, 28], "bottom": ["undead_trousers", 27, 29, 28, 15, 31], "shoes": ["undead_shoes", 28, 31, 29]},
		{"sex": "m", "skin": Color(0.64, 0.64, 0.58), "hair": 14, "style": "hair_crop", "build": 0.95,
			"top": ["undead_shirt", 53, 31, 28, 15, 31], "bottom": ["undead_shorts", 49, 27, 28], "shoes": ["undead_shoes", 29, 31, 28]},
		{"sex": "f", "skin": Color(0.50, 0.50, 0.45), "hair": 20, "style": "hair_bun", "build": 0.95,
			"top": ["undead_vest", 45, 27, 28], "outer": ["undead_jacket", 31, 27, 28, 15, 30], "bottom": ["undead_trousers", 55, 27, 28], "shoes": ["undead_shoes", 27, 31, 28]}]},
	"climber": {"scale": 0.99, "width": 0.95, "bones": {"upperarm_l": 1.08, "upperarm_r": 1.08, "lowerarm_l": 1.06, "lowerarm_r": 1.06}, "variants": [
		{"sex": "m", "skin": Color(0.58, 0.62, 0.56), "hair": 15, "style": "hair_side", "build": 0.95,
			"top": ["undead_tee", 55, 27, 28, 15, 31], "outer": ["undead_jacket", 49, 26, 28, 15, 31], "bottom": ["undead_trousers", 29, 27, 28, 15, 31], "shoes": ["undead_shoes", 28, 31, 29],
			"acc": [{"id": "back_pack", "point": "waist_back", "c": [37, 31, 27], "scl": 0.85}]},
		{"sex": "f", "skin": Color(0.64, 0.64, 0.57), "hair": 20, "style": "hair_bun", "build": 0.95,
			"top": ["undead_shirt", 44, 27, 28], "bottom": ["undead_trousers", 29, 27, 28, 15, 31], "shoes": ["undead_shoes", 31, 27, 28],
			"acc": [{"id": "back_pack", "point": "waist_back", "c": [47, 27, 28], "scl": 0.85}, {"id": "head_beanie", "point": "head_top", "c": [26, 27, 28]}]},
		{"sex": "m", "skin": Color(0.48, 0.47, 0.42), "hair": 12, "style": "hair_crop", "build": 0.95,
			"top": ["undead_vest", 40, 31, 28], "bottom": ["undead_trousers", 28, 27, 28], "shoes": ["undead_shoes", 29, 31, 28],
			"acc": [{"id": "sh_rope", "point": "shoulder_l", "c": [60, 27, 28]}, {"id": "head_cap", "point": "head_top", "c": [27, 29, 28]}]}]},
}

static var _tpl := {}
static var _libs := {}

static func kinds() -> Array: return KINDS.keys()
static func variant_count(kind: String) -> int: return (KINDS[kind].variants as Array).size()
static func spec(kind: String) -> Dictionary: return KINDS.get(kind, KINDS.walker)

## The same variant for the same npc id on every peer.
static func variant_of(kind: String, nid: int) -> int:
	return int(((nid * 2654435761) >> 7) & 0xffff) % variant_count(kind)

static func library(sex: String) -> AnimationLibrary:
	if not _libs.has(sex): _libs[sex] = load(LIB % sex) as AnimationLibrary
	return _libs[sex]

static func _part(g: Array) -> Dictionary:
	var p := {"id": str(g[0]), "c": [int(g[1]), int(g[2]), int(g[3])]}
	if g.size() > 4: p["pat"] = int(g[4]); p["c2"] = int(g[5])
	return p

## The outfit dictionary HumanChar.build takes.
static func outfit(kind: String, vi: int) -> Dictionary:
	var v: Dictionary = (spec(kind).variants as Array)[clampi(vi, 0, variant_count(kind) - 1)]
	var parts := {}
	for slot in [["top", "top"], ["bottom", "bottom"], ["shoes", "shoes"], ["outer", "outerwear"]]:
		if v.has(slot[0]): parts[slot[1]] = _part(v[slot[0]])
	if int(v.hair) >= 0 and str(v.style) != "": parts["hair"] = {"id": str(v.style)}
	var acc := []
	for a: Dictionary in v.get("acc", []): acc.append(a.duplicate(true))
	return {"body": HumanChar.FIRST + (1 if v.sex == "f" else 0), "colors": [3, maxi(int(v.hair), 12), 27, 28, 26, 56], "parts": parts, "acc": acc,
		"sliders": {"shoulders": float(v.build)}, "skin_tone": v.skin, "look": "undead"}

static func sex_of(kind: String, vi: int) -> String: return str((spec(kind).variants as Array)[clampi(vi, 0, variant_count(kind) - 1)].sex)

## One character, built once: Character > Rig > Skeleton3D > Body (no AnimationPlayer). lod 0 near, 1 mid, 2 far.
static func template(kind: String, vi: int, lod: int) -> Node3D:
	var key := "%s|%d|%d" % [kind, vi, lod]
	if _tpl.has(key): return _tpl[key]
	var sp := spec(kind)
	var o := outfit(kind, vi)
	if lod >= 2: o["parts"].erase("hair")     # beyond 35 m hair is not worth its triangles (the far level stays under 900)
	var c := HumanChar.build(o, lod, false)
	var w := float(sp.width) * float(sp.scale)
	c.scale = Vector3(w, float(sp.scale), w)
	var sk: Skeleton3D = c.get_node("Rig/Skeleton3D")
	for slot in ["handslot_l", "handslot_r"]:     # the undead hold nothing
		var ba := sk.get_node_or_null(slot)
		if ba != null: sk.remove_child(ba); ba.free()
	for bn: String in sp.bones:
		sk.set_bone_pose_scale(sk.find_bone(bn), Vector3.ONE * float(sp.bones[bn]))
	_tpl[key] = c
	return c

## A fresh copy of a template for one npc.
static func instance(kind: String, vi: int, lod: int) -> Node3D:
	return template(kind, vi, lod).duplicate() as Node3D

static func body_mesh(c: Node3D) -> MeshInstance3D: return c.get_node("Rig/Skeleton3D/Body") as MeshInstance3D

## Triangles of a template's body (all surfaces).
static func tris(kind: String, vi: int, lod: int) -> int: return int(template(kind, vi, lod).get_meta("tris", 0))

static func clip(kind: String, name: String) -> String: return "%s_%s" % [kind, name]

## Builds the mid and far levels of every variant ahead of time (about 20 ms each) so that the first sight of a kind does not stall a frame.
static func warm(lods := [1, 2]) -> void:
	for k: String in KINDS:
		for vi in variant_count(k):
			for l: int in lods: template(k, vi, l)

## Frees the cached templates and libraries (the exit hook of NSfx calls this so that nothing is leaked at exit).
static func clear_cache() -> void:
	for k: String in _tpl:
		if is_instance_valid(_tpl[k]): (_tpl[k] as Node).free()
	_tpl.clear(); _libs.clear()
