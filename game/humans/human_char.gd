class_name HumanChar
extends RefCounted
## The adult human characters (Quaternius base characters, CC0): a man and a woman on the 65-bone Universal rig.
## `CharBuilder.build` hands every outfit whose body is HumanChar.FIRST or HumanChar.FIRST + 1 to `build` here; `Avatar` asks
## this class for clip names, upper-body bones and aim weights. The contract for the three character teams is tools/characters/README.md.
##
## The node returned has the shape Avatar expects of every body:
##   Character (Node3D, faces -Z, scaled so the head reaches 1.8 m)
##     Rig (Node3D, turned half a circle because the glTF bodies face +Z)
##       Skeleton3D (65 Quaternius bones + handslot_l/r + wp_<point>)
##         Body (MeshInstance3D, ONE mesh: skin, cloth, eyes, hair, brows surfaces; morph target "plain")
##         handslot_l, handslot_r (BoneAttachment3D)
##     AnimationPlayer (the shared library assets/humans/anims.res, tracks "Rig/Skeleton3D:<bone>")
## Everything a body shows is chosen from what is worn: regions of the body under a garment are not drawn, so nothing clips.

const FIRST := 7                     ## outfit body ids (as CharBuilder sees them): 7 man, 8 woman
const DIR := "res://assets/humans/"
const FIT := 0.989                   ## scale so the man's head reaches 1.8 m (the capsule); the woman is then 1.75 m
const SOLE := 0.0095                 ## the soles of the source meshes lie this far below the origin
const REGIONS := ["head", "neck", "torso_u", "torso_l", "arm_u", "arm_l", "hand", "thigh", "calf", "foot"]
## Slots that always hold something (nobody is undressed) and the garment used when the outfit names none of ours.
const DEFAULTS := {"top": "top_tee", "bottom": "bot_work", "shoes": "shoe_trainers"}
const SLOT_ORDER := ["bottom", "top", "shoes", "gloves", "outerwear"]
## Which garment is outside which where two of them cover the same place: the triangles of a garment that lie inside the volume of a garment of a higher
## layer are not drawn (no cloth poking through cloth, and fewer triangles under a jacket).
const LAYER := {"bottom": 1, "top": 2, "shoes": 3, "gloves": 3, "outerwear": 4}

## Logical state -> clip of assets/humans/anims.res. `back` plays the walk backwards.
const STATES := {"idle": "Idle_Loop", "walk": "Walk_Loop", "run": "Jog_Fwd_Loop", "sprint": "Sprint_Loop", "back": "Walk_Loop",
	"strafe_l": "Jog_Fwd_Loop", "strafe_r": "Jog_Fwd_Loop", "crouch": "Crouch_Idle_Loop", "crouch_walk": "Crouch_Fwd_Loop",
	"air": "Jump_Loop", "sit": "Sitting_Idle_Loop", "dead": "Death01"}
const CLIP_AIM := "Pistol_Aim_Neutral"
const CLIP_SHOOT := "Pistol_Shoot"
const CLIP_HIT := "Hit_Chest"
const ONE_SHOTS := ["Death01", "Hit_Chest", "Pistol_Shoot", "Pistol_Aim_Neutral"]
## Bones the upper-body layer (aim, shoot) drives. Everything from the first spine bone up.
const UPPER := ["spine_01", "spine_02", "spine_03", "neck_01", "Head", "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l", "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"]
const FINGERS := ["index", "middle", "ring", "pinky", "thumb"]
## Aim pitch is spread over the spine and head (sums to 1).
const AIM_WEIGHTS := {"spine_01": 0.15, "spine_02": 0.25, "spine_03": 0.3, "neck_01": 0.1, "Head": 0.2}
const HEIGHT_STAND := 1.8
## Triangles of a dressed character at most (near, mid, far). Beyond that parts are drawn one level of detail lower, the biggest saving first:
## a top under a jacket, then the others. Typical outfits stay far below.
const BUDGET := [20000, 5000, 1300]

static var _bodies := {}
static var _libs := {}
static var _manifest := {}
static var _catalog := {}
static var _gcache := {}
static var _hcache := {}
static var _skin_cache := {}
## Pictures of single garments only: leaves the slots without a default (never set in the game).
static var debug_bare := false

static func is_human(body: int) -> bool: return body >= FIRST
static func sex_of(body: int) -> String: return "f" if body == FIRST + 1 else "m"

## The clips retargeted to one body (assets/humans/anims_<m|f>.res, made by tools/characters/gen_anims.gd).
static func library(sex: String = "m") -> AnimationLibrary:
	if not _libs.has(sex):
		var lib := load(DIR + "anims_%s.res" % sex) as AnimationLibrary
		var extra := load(DIR + "pose_anims_%s.res" % sex) as AnimationLibrary if ResourceLoader.exists(DIR + "pose_anims_%s.res" % sex) else null
		if extra != null:        # Surf_Loop and Fly_Loop (tools/characters/gen_pose_clips.gd)
			for n: StringName in extra.get_animation_list():
				if not lib.has_animation(n): lib.add_animation(n, extra.get_animation(n))
		_libs[sex] = lib
	return _libs[sex]

## All bone names the upper-body layer filters on, including the fingers.
static func upper_bones() -> Array[String]:
	var out: Array[String] = []
	out.append_array(UPPER)
	for sd in ["l", "r"]:
		for f in FINGERS:
			for k in 4: out.append("%s_%02d_%s" % [f, k + 1, sd] if k < 3 else "%s_04_leaf_%s" % [f, sd])
	return out

# ------------------------------------------------------------------------------------------------ data loading
static func _json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}

static func manifest() -> Dictionary:
	if _manifest.is_empty(): _manifest = _json(DIR + "garments.json")
	return _manifest

static func catalog() -> Dictionary:
	if _catalog.is_empty(): _catalog = _json(DIR + "catalog.json")
	return _catalog

## Reads the surfaces of a MeshInstance3D into plain arrays, bone indices mapped to skeleton bone numbers through `ref`.
## Returns {surface material name: piece}; piece = {v, n, uv, uv2, t, b, w, idx, d (morph delta)}.
static func _pieces(mi: MeshInstance3D, ref: Dictionary) -> Dictionary:
	var out := {}
	var mesh := mi.mesh as ArrayMesh
	var skin := mi.skin
	var remap := PackedInt32Array()
	if skin != null:
		for j in skin.get_bind_count():
			var nm := String(skin.get_bind_name(j))
			remap.append(int(ref.get(nm, 0)))
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var p := {"v": a[Mesh.ARRAY_VERTEX], "n": a[Mesh.ARRAY_NORMAL], "idx": a[Mesh.ARRAY_INDEX]}
		p["uv"] = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		p["t"] = a[Mesh.ARRAY_TANGENT] if a[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
		var ob: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var nb := PackedInt32Array(); nb.resize(ob.size())
		var per := ob.size() / maxi(1, (p.v as PackedVector3Array).size())
		for i in ob.size(): nb[i] = remap[ob[i]] if ob[i] < remap.size() else 0
		if per != 4:   # keep four influences per vertex
			var b4 := PackedInt32Array(); var w4 := PackedFloat32Array()
			var ow: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			for i in (p.v as PackedVector3Array).size():
				for k in 4: b4.append(nb[i * per + k]); w4.append(ow[i * per + k])
			p["b"] = b4; p["w"] = w4
		else:
			p["b"] = nb; p["w"] = a[Mesh.ARRAY_WEIGHTS]
		var d := PackedVector3Array()
		if mesh.get_blend_shape_count() > 0:
			var bs: Array = mesh.surface_get_blend_shape_arrays(s)[0]
			var bv: PackedVector3Array = bs[Mesh.ARRAY_VERTEX]
			var v: PackedVector3Array = p.v
			d.resize(v.size())
			for i in v.size(): d[i] = bv[i] - v[i]
		p["d"] = d
		var mat := mesh.surface_get_material(s)
		out[mat.resource_name if mat != null else str(s)] = p
	return out

static func _body(sex: String) -> Dictionary:
	if _bodies.has(sex): return _bodies[sex]
	var inst: Node = (load(DIR + "body_%s.glb" % sex) as PackedScene).instantiate()
	var sk: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
	var d := {"names": [], "parent": [], "rest": [], "index": {}, "lods": [], "eyes": [], "brows": []}
	for i in sk.get_bone_count():
		d.names.append(sk.get_bone_name(i)); d.parent.append(sk.get_bone_parent(i)); d.rest.append(sk.get_bone_rest(i))
		d.index[sk.get_bone_name(i)] = i
	for lod in 3:
		d.lods.append(_pieces(sk.get_node("body_lod%d" % lod), d.index))
	for lod in 2:
		var e := _pieces(sk.get_node("eyes_lod%d" % lod), d.index)
		d.eyes.append(e.values()[0])
		var b := _pieces(sk.get_node("brows_lod%d" % lod), d.index)
		d.brows.append(b.values()[0])
	inst.free()
	_fix_hand_slots(d, sex)
	d["grest"] = _globals(d, d.rest)
	_bodies[sex] = d
	return d

## The hand slots take the orientation of the weapon frame Avatar uses (+Y along the barrel, -Z up) as the pistol aim clip holds it,
## so every weapon and tool looks right without a per-model fix.
static func _fix_hand_slots(d: Dictionary, sex: String) -> void:
	var a := library(sex).get_animation(CLIP_AIM)
	var pose: Array = d.rest.duplicate()
	for t in a.get_track_count():
		var bi := int(d.index.get(String(a.track_get_path(t)).get_slice(":", 1), -1))
		if bi < 0: continue
		var tr := pose[bi] as Transform3D
		if a.track_get_type(t) == Animation.TYPE_ROTATION_3D: pose[bi] = Transform3D(Basis(a.rotation_track_interpolate(t, 0.0)), tr.origin)
		elif a.track_get_type(t) == Animation.TYPE_POSITION_3D: pose[bi] = Transform3D(tr.basis, a.position_track_interpolate(t, 0.0))
	var gp := _globals(d, pose)
	var gr := _globals(d, d.rest)
	var want := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
	for sd in ["l", "r"]:
		var hs: int = d.index["handslot_" + sd]
		var wp: int = d.index["wp_hand_" + sd]
		var hand: int = d.index["hand_" + sd]
		var hand_pose: Transform3D = gp[hand]
		var old_wp: Transform3D = gr[wp]
		var local: Transform3D = d.rest[hs]
		var nl := Transform3D(hand_pose.basis.inverse() * want, local.origin)
		d.rest[hs] = nl
		var new_global := (gr[hand] as Transform3D) * nl
		d.rest[wp] = new_global.affine_inverse() * old_wp

## World rest transform of every bone, composed by hand (a skeleton outside the tree keeps stale caches).
static func _globals(d: Dictionary, rests: Array) -> Array:
	var g := []
	g.resize(rests.size())
	for i in rests.size():
		var par := int(d.parent[i])
		g[i] = (g[par] as Transform3D) * (rests[i] as Transform3D) if par >= 0 else rests[i]
	return g

static func _skin(d: Dictionary) -> Skin:
	var sn := Skin.new()
	var g := _globals(d, d.rest)
	for i in g.size(): sn.add_bind(i, (g[i] as Transform3D).affine_inverse())
	return sn

static func _make_skeleton(d: Dictionary) -> Skeleton3D:
	var sk := Skeleton3D.new(); sk.name = "Skeleton3D"
	for n: String in d.names: sk.add_bone(n)
	for i in d.names.size():
		if int(d.parent[i]) >= 0: sk.set_bone_parent(i, int(d.parent[i]))
	for i in d.names.size(): sk.set_bone_rest(i, d.rest[i])
	BodyRig.rest_pose(sk)
	BodyRig.settle_points_on_enter(sk)
	return sk

## One garment of one body at one detail level, cached: {v, vs (v + morph), n, uv, reg, b, w, idx}.
static func _garment(id: String, sex: String, lod: int) -> Dictionary:
	var key := "%s|%s|%d" % [id, sex, lod]
	if _gcache.has(key): return _gcache[key]
	var scene := load(DIR + "garments/%s_%s.glb" % [id, sex]) as PackedScene
	var out := {}
	if scene != null:
		var inst: Node = scene.instantiate()
		var sk: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
		var ref := {}
		for i in sk.get_bone_count(): ref[sk.get_bone_name(i)] = i
		var mi := sk.get_node_or_null("lod%d" % lod) as MeshInstance3D
		if mi != null:
			var pcs := _pieces(mi, _body(sex).index)
			var g := {"v": PackedVector3Array(), "vs": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "reg": PackedInt32Array(),
				"b": PackedInt32Array(), "w": PackedFloat32Array(), "idx": PackedInt32Array()}
			for rn: String in pcs:
				var p: Dictionary = pcs[rn]
				var base: int = (g.v as PackedVector3Array).size()
				var role := maxi(0, ["role_main", "role_second", "role_trim"].find(rn))
				g.v.append_array(p.v); g.n.append_array(p.n); g.uv.append_array(p.uv); g.b.append_array(p.b); g.w.append_array(p.w)
				var vs := PackedVector3Array(); vs.resize((p.v as PackedVector3Array).size())
				for i in vs.size(): vs[i] = p.v[i] + p.d[i]
				g.vs.append_array(vs)
				var rg := PackedInt32Array(); rg.resize(vs.size()); rg.fill(role)
				g.reg.append_array(rg)
				for i: int in p.idx: g.idx.append(i + base)
			out = g
		inst.free()
	_gcache[key] = out
	return out

## Eight ready-made looks (assets/humans/presets.json) in the format of the catalogue's own ready outfits: for quick starts and for bots.
static func presets() -> Array:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "presets.json"))
	return d if d is Array else []

## A random preset with random skin and hair colour (bots): same shape as `presets()`.
static func shuffle(rng: RandomNumberGenerator) -> Dictionary:
	var all := presets()
	var o: Dictionary = (all[rng.randi() % all.size()] as Dictionary).duplicate(true)
	o["colors"][0] = rng.randi() % WardrobePalette.SKIN_COUNT
	o["colors"][1] = WardrobePalette.HAIR_FIRST + rng.randi() % WardrobePalette.HAIR_COUNT
	return o

static var _fit_data := {}

## Scale about the attachment point and offset (assets/humans/fit.json): the wardrobe's rigid items were made for the larger KayKit heads.
static func _fit(point: String, id: String) -> Transform3D:
	if _fit_data.is_empty(): _fit_data = _json(DIR + "fit.json")
	var e: Dictionary = (_fit_data.get("items", {}) as Dictionary).get(id, (_fit_data.get("points", {}) as Dictionary).get(point, {}))
	var off: Array = e.get("off", [0, 0, 0])
	return Transform3D(Basis.from_scale(Vector3.ONE * float(e.get("s", 1.0))), Vector3(off[0], off[1], off[2]))

static func _hair(style: String, sex: String, lod: int, hat := false) -> Dictionary:
	var key := "%s|%s|%d|%d" % [style, sex, lod, 1 if hat else 0]
	if _hcache.has(key): return _hcache[key]
	var out := {}
	var scene := load(DIR + "hair_%s_%s.glb" % [style, sex]) as PackedScene
	if scene != null:
		var inst: Node = scene.instantiate()
		var sk: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
		var mi := sk.get_node_or_null("lod%d%s" % [lod, "h" if hat else ""]) as MeshInstance3D
		if mi != null:
			var pcs := _pieces(mi, _body(sex).index)
			out = pcs.values()[0]
			out["tex"] = 2 if str(pcs.keys()[0]).ends_with("2") else 1
		inst.free()
	_hcache[key] = out
	return out

# ------------------------------------------------------------------------------------------------ faces
static var _faces := {}
static var _lm := {}
static var _wcache := {}

## The face definition of a wardrobe face id for one body: {handles: [{c, r, d}], eyes: Color, brow: float, beard: String, overlay, rect, id}.
## Handles come from assets/humans/faces.json (made by tools/characters/faces.py): a landmark of the face plus an offset, a radius and a displacement.
static func face_of(o: Dictionary, sex: String) -> Dictionary:
	var part: Variant = (o.get("parts", {}) as Dictionary).get("face", {})
	var id := str((part as Dictionary).get("id", "")) if part is Dictionary else str(part)
	if _faces.is_empty(): _faces = _json(DIR + "faces.json")
	if not _faces.has(id): id = "face_neutral"
	if not _faces.has(id): return {}
	var key := id + "|" + sex
	if _wcache.has(key): return _wcache[key]
	if not _lm.has(sex):
		var lm := _json(DIR + "landmarks_%s.json" % sex)
		var d := {}
		for k: String in lm: d[k] = Vector3(lm[k][0], lm[k][1], lm[k][2])
		_lm[sex] = d
	var L: Dictionary = _lm[sex]
	var spec: Dictionary = (_faces[id] as Dictionary).get(sex, {})
	var handles := []
	for h: Dictionary in spec.get("warp", []):
		var at := str(h["at"])
		if not L.has(at): continue
		var off: Array = h.get("o", [0, 0, 0]); var dd: Array = h["d"]
		handles.append({"c": (L[at] as Vector3) + Vector3(off[0], off[1], off[2]), "r": float(h["r"]), "d": Vector3(dd[0], dd[1], dd[2])})
		if h.get("m", false):      # the same on the other side of the face
			var partner := ""
			if at.ends_with("_l"): partner = at.substr(0, at.length() - 2) + "_r"
			elif at.ends_with("_r"): partner = at.substr(0, at.length() - 2) + "_l"
			var mc: Vector3
			if partner != "" and L.has(partner): mc = (L[partner] as Vector3) + Vector3(-off[0], off[1], off[2])
			else:
				var c0: Vector3 = (L[at] as Vector3) + Vector3(off[0], off[1], off[2])
				mc = Vector3(-c0.x, c0.y, c0.z)
			handles.append({"c": mc, "r": float(h["r"]), "d": Vector3(-dd[0], dd[1], dd[2])})
	var e: Array = spec.get("eyes", [0.45, 0.3, 0.18])
	var out := {"id": id, "handles": handles, "eyes": Color(e[0], e[1], e[2]), "brow": float(spec.get("brow", 1.0)), "beard": str(spec.get("beard", "")),
		"overlay": str(spec.get("overlay", "")), "rect": spec.get("rect", [0, 0, 1, 1]), "brow_c": [L.get("brow_l", Vector3.ZERO), L.get("brow_r", Vector3.ZERO)]}
	_wcache[key] = out
	return out

## Warped vertex array of a part (cached by part, body and face).
static func _warped(part: String, sex: String, face: Dictionary, v: PackedVector3Array, brows := false) -> PackedVector3Array:
	if face.is_empty() or (face.handles as Array).is_empty() and not brows: return v
	var key := "w|%s|%s|%s" % [part, sex, face.id]
	if _wcache.has(key): return _wcache[key]
	var out := _warp(v, face, brows)
	_wcache[key] = out
	return out

## The face shape applied to the vertices of the head (and what sits on it): gaussian pulls around the handles.
static func _warp(v: PackedVector3Array, face: Dictionary, brows := false) -> PackedVector3Array:
	var hs: Array = face.get("handles", [])
	var out := v.duplicate()
	var bc: Array = face.get("brow_c", [])
	var bk := float(face.get("brow", 1.0))
	for i in out.size():
		var p := out[i]
		var q := p
		for h: Dictionary in hs:
			var c: Vector3 = h.c
			var r: float = h.r
			var dist2 := (p - c).length_squared()
			if dist2 > r * r * 6.0: continue
			q += (h.d as Vector3) * exp(-dist2 / (r * r))
		if brows and bk != 1.0 and bc.size() == 2:
			var bcn: Vector3 = bc[0] if p.x > 0.0 else bc[1]
			q += Vector3(0.0, (p.y - bcn.y) * (bk - 1.0), (p.z - bcn.z) * (bk - 1.0) * 0.5)
		out[i] = q
	return out

# ------------------------------------------------------------------------------------------------ outfit -> garments
## The garments worn, bottom layer first: [{id, part}]. Top, bottom and shoes are always there.
static func worn(o: Dictionary) -> Array:
	var out := []
	var parts: Dictionary = o.get("parts", {})
	var mf := manifest()
	for slot: String in SLOT_ORDER:
		var part: Dictionary = parts.get(slot, {})
		var id := str(part.get("id", ""))
		if not mf.has(id) or str(mf[id].get("slot", "")) != slot:
			id = "" if debug_bare else str(DEFAULTS.get(slot, ""))
		if id == "" or not mf.has(id): continue
		out.append({"id": id, "part": part, "slot": slot})
	return out

static func _region_color(o: Dictionary, part: Dictionary, palette: Array, r: int) -> Color:
	var c: Array = part.get("c", [])
	var idx := 0
	if r < c.size() and int(c[r]) >= 0: idx = int(c[r])
	else:
		var role := Wardrobe.ROLES.find(str(palette[r])) if r < palette.size() else 2
		idx = int((o["colors"] as Array)[maxi(role, 0)])
	var col := WardrobePalette.color(idx)
	if o.get("look", "") == "undead":      # worn, washed out and dirty: two thirds of the colour gone, a little darker
		var l := col.get_luminance()
		col = Color(l, l, l).lerp(col, 0.32) * 0.96
	return col

static func _hair_id(o: Dictionary, sex: String) -> String:
	var part: Dictionary = (o.get("parts", {}) as Dictionary).get("hair", {})
	if part.is_empty(): return ""
	var cat := catalog()
	var map: Dictionary = cat.get("hair", {})
	var id := str(part.get("id", ""))
	if map.has(id): return str((map[id] as Dictionary).get(sex, ""))
	return str((cat.get("default_hair", {}) as Dictionary).get(sex, ""))

# ------------------------------------------------------------------------------------------------ the build
static func _surface(mesh: ArrayMesh, g: Dictionary, mat: Material) -> int:
	if (g.v as PackedVector3Array).is_empty(): return 0
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = g.v; arr[Mesh.ARRAY_NORMAL] = g.n
	if g.has("uv") and not (g.uv as PackedVector2Array).is_empty(): arr[Mesh.ARRAY_TEX_UV] = g.uv
	if g.has("uv2") and not (g.uv2 as PackedVector2Array).is_empty(): arr[Mesh.ARRAY_TEX_UV2] = g.uv2
	if g.has("col") and not (g.col as PackedColorArray).is_empty(): arr[Mesh.ARRAY_COLOR] = g.col
	if g.has("t") and not (g.t as PackedFloat32Array).is_empty(): arr[Mesh.ARRAY_TANGENT] = g.t
	arr[Mesh.ARRAY_BONES] = g.b; arr[Mesh.ARRAY_WEIGHTS] = g.w; arr[Mesh.ARRAY_INDEX] = g.idx
	var shape := []; shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = g.vs if g.has("vs") and not (g.vs as PackedVector3Array).is_empty() else g.v
	shape[Mesh.ARRAY_NORMAL] = g.n
	if arr[Mesh.ARRAY_TANGENT] != null: shape[Mesh.ARRAY_TANGENT] = arr[Mesh.ARRAY_TANGENT]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [shape])
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return (g.idx as PackedInt32Array).size() / 3

## Body surface for what is not under clothes (cached by body, level and garments). `hide`: {region: [plane list per garment]}. A body triangle
## is left out when all three corners lie inside every plane of one garment's list for its region (planes [nx, ny, nz, d]: n.p + d >= 0 inside;
## an empty list hides the whole region). The planes come from tools/characters/garmentlib.py: the cuts of the garment and a margin at its openings.
static func _skin_arrays(d: Dictionary, sex: String, lod: int, hide: Dictionary, key_ids: String, face: Dictionary = {}) -> Dictionary:
	var key := "%s|%d|%s|%s" % [sex, lod, key_ids, str(face.get("id", ""))]
	if _skin_cache.has(key): return _skin_cache[key]
	var g := {"v": PackedVector3Array(), "vs": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "t": PackedFloat32Array(),
		"b": PackedInt32Array(), "w": PackedFloat32Array(), "idx": PackedInt32Array()}
	for r: String in REGIONS:
		var p: Dictionary = (d.lods[lod] as Dictionary).get("reg_" + r, {})
		if p.is_empty(): continue
		var lists: Array = hide.get(r, [])
		var full := false
		for pl: Array in lists:
			if pl.is_empty(): full = true
		if full: continue
		var base: int = (g.v as PackedVector3Array).size()
		var src_idx: PackedInt32Array = p.idx
		var keep_idx := PackedInt32Array()
		if lists.is_empty():
			keep_idx = src_idx
		else:
			var pv: PackedVector3Array = p.v
			var inside: Array = []      # per list: a flag per vertex
			for pl: Array in lists:
				var fl := PackedByteArray(); fl.resize(pv.size())
				for i in pv.size():
					var ok := 1
					for q: Array in pl:
						if float(q[0]) * pv[i].x + float(q[1]) * pv[i].y + float(q[2]) * pv[i].z + float(q[3]) < 0.0:
							ok = 0
							break
					fl[i] = ok
				inside.append(fl)
			for t in src_idx.size() / 3:
				var a := src_idx[t * 3]
				var b := src_idx[t * 3 + 1]
				var c := src_idx[t * 3 + 2]
				var gone := false
				for fl: PackedByteArray in inside:
					if fl[a] == 1 and fl[b] == 1 and fl[c] == 1:
						gone = true
						break
				if not gone: keep_idx.append_array(PackedInt32Array([a, b, c]))
		if keep_idx.is_empty(): continue
		var pv2: PackedVector3Array = p.v
		if lod < 2 and not face.is_empty() and (r == "head" or r == "neck"): pv2 = _warp(pv2, face)
		g.v.append_array(pv2); g.n.append_array(p.n); g.uv.append_array(p.uv); g.t.append_array(p.t); g.b.append_array(p.b); g.w.append_array(p.w)
		var vs := PackedVector3Array(); vs.resize(pv2.size())
		for i in vs.size(): vs[i] = pv2[i] + p.d[i]
		g.vs.append_array(vs)
		for i: int in keep_idx: g.idx.append(i + base)
	_skin_cache[key] = g
	return g

static func _plain_of(o: Dictionary) -> float:
	var s := clampf(float((o.get("sliders", {}) as Dictionary).get("shoulders", 1.0)), 0.9, 1.1)
	# the pack's bodies are bodybuilders: the default (1.0) is already mostly the plain shape, 0.9 fully plain, 1.1 half muscular
	return clampf(0.85 - (s - 1.0) * 4.0 if s >= 1.0 else 0.85 + (1.0 - s) * 1.5, 0.0, 1.0)

static var _under_cache := {}

## All non-empty cells of a garment's hide planes for one body (a cell: list of planes [nx, ny, nz, d], inside when n.p + d >= 0 for all).
static func _cells(id: String, sex: String) -> Array:
	var out := []
	var hs: Dictionary = ((manifest().get(id, {}) as Dictionary).get("vol", {}) as Dictionary).get(sex, {})
	for r: String in hs:
		for cell: Array in hs[r]:
			if not cell.is_empty(): out.append(cell)
	return out

## The garment `id` without the triangles that lie inside the cells of garments of higher layers (`over`: ids), cached.
static func _garment_under(id: String, sex: String, lod: int, over: Array) -> Dictionary:
	var g := _garment(id, sex, lod)
	if over.is_empty() or (g.get("v", PackedVector3Array()) as PackedVector3Array).is_empty(): return g
	var key := "%s|%s|%d|%s" % [id, sex, lod, ",".join(over)]
	if _under_cache.has(key): return _under_cache[key]
	var cells := []
	for u: String in over: cells.append_array(_cells(u, sex))
	var out := GarmentClip.remove_inside(g, cells, lod < 2)
	# what lies under another garment sinks into the cloth over it (4.5 mm per layer of difference): where the upper cloth is smoothed
	# closer to the body (a coat over a jumper at the chest) the lower one no longer shows through in dots
	var mine := int(LAYER.get(str((manifest().get(id, {}) as Dictionary).get("slot", "")), 0))
	var top := mine
	for u: String in over: top = maxi(top, int(LAYER.get(str((manifest().get(u, {}) as Dictionary).get("slot", "")), 0)))
	var sink := 0.0045 * clampi(top - mine, 1, 2)
	var nn: PackedVector3Array = out.n
	var vv: PackedVector3Array = out.v
	var vs: PackedVector3Array = out.vs
	var v2 := vv.duplicate(); var vs2 := vs.duplicate()
	for i in vv.size():
		v2[i] = vv[i] - nn[i] * sink
		vs2[i] = vs[i] - nn[i] * sink
	out["v"] = v2; out["vs"] = vs2
	_under_cache[key] = out
	return out

## Triangles drawn of a garment at a level, after the part under garments of higher layers is cut away (`over`: their ids).
static func _gtris(id: String, sex: String, lod: int, over: Array = []) -> int:
	return (_garment_under(id, sex, lod, over).get("idx", PackedInt32Array()) as PackedInt32Array).size() / 3

static func _htris(style: String, sex: String, lod: int, hat: bool) -> int:
	return (_hair(style, sex, lod, hat).get("idx", PackedInt32Array()) as PackedInt32Array).size() / 3

## The level of detail of every part: starts at `l` and goes down while the character is over the budget of its level.
static func _plan(d: Dictionary, sex: String, l: int, wear: Array, skin_tris: int, style: String, hat: bool, acc_tris: int, overs: Dictionary = {}) -> Dictionary:
	var g := {}
	for w: Dictionary in wear: g[w.id] = l
	var plan := {"g": g, "hair": l, "eyes": l, "brows": l}
	for _i in 16:
		var total: int = skin_tris + acc_tris
		for w: Dictionary in wear: total += _gtris(w.id, sex, g[w.id], overs.get(w.id, []))
		if style != "": total += _htris(style, sex, plan.hair, hat)
		if plan.eyes < 2: total += (d.eyes[plan.eyes].idx as PackedInt32Array).size() / 3
		if plan.brows < 2: total += (d.brows[plan.brows].idx as PackedInt32Array).size() / 3
		if total <= int(BUDGET[l]) or debug_bare: break
		var best := ""
		var best_save := 0
		for w: Dictionary in wear:
			var cur: int = g[w.id]
			if cur < 2:
				var save := _gtris(w.id, sex, cur, overs.get(w.id, [])) - _gtris(w.id, sex, cur + 1, overs.get(w.id, []))
				if save > best_save: best_save = save; best = "g:" + str(w.id)
		if style != "" and plan.hair < 2:
			var hs := int((_htris(style, sex, plan.hair, hat) - _htris(style, sex, plan.hair + 1, hat)) * 0.6)
			if hs > best_save: best_save = hs; best = "hair"
		for k in ["brows", "eyes"]:
			if plan[k] < 2:
				var arr: Array = d[k]
				var nxt: int = int(plan[k]) + 1
				var save: int = (arr[plan[k]].idx as PackedInt32Array).size() / 3 - (((arr[nxt].idx as PackedInt32Array).size() / 3) if nxt < 2 else 0)
				if k == "brows": save = int(save * 1.8)       # brows first: nobody counts their triangles
				if save > best_save: best_save = save; best = k
		if best == "": break
		if best.begins_with("g:"): g[best.substr(2)] = int(g[best.substr(2)]) + 1
		else: plan[best] = int(plan[best]) + 1
	return plan

## Builds a character from a normalised outfit (CharBuilder.normalize): `body` 7 or 8, `colors` six palette indices,
## `parts` {top, bottom, shoes, gloves, outerwear, hair: {id, c, pat, c2}}, `acc` accessories, `sliders`.
static func build(o: Dictionary, lod: int = 0, with_anim: bool = true) -> Node3D:
	var sex := sex_of(int(o["body"]))
	var l := clampi(lod, 0, 2)
	var d := _body(sex)
	var cols: Array = o["colors"]
	var root := Node3D.new(); root.name = "Character"
	var rig := Node3D.new(); rig.name = "Rig"; rig.rotation.y = PI; rig.position.y = SOLE
	root.add_child(rig)
	var sk := _make_skeleton(d)
	rig.add_child(sk)
	var mf := manifest()
	var wear := worn(o)
	var hide := {}
	var ids := []
	for w: Dictionary in wear:
		ids.append(w.id)
		var hs: Dictionary = (mf[w.id].get("hide", {}) as Dictionary).get(sex, {})
		for r: String in hs:
			if not hide.has(r): hide[r] = []
			(hide[r] as Array).append_array(hs[r])
		if not mf[w.id].has("hide"):   # torn (undead) cloth: whole regions are hidden under it; `bare` regions keep their skin at the near level so holes show skin
			var bare: Array = mf[w.id].get("bare", []) if l < 1 else []
			for r: String in mf[w.id].get("regions", []):
				if bare.has(r): continue
				if not hide.has(r): hide[r] = []
				(hide[r] as Array).append([])
	var plain := _plain_of(o)
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED   # the morph arrays hold absolute positions
	mesh.add_blend_shape("plain")
	var tris := 0
	var style := _hair_id(o, sex)
	var hat := false
	var acc_tris := 0
	for a: Dictionary in o["acc"]:
		if WardrobeCatalog.has(str(a["id"])):
			if str(a.get("point", "")) == "head_top": hat = true
			acc_tris += int(WardrobeCatalog.stats(str(a["id"]))["tris"]) / (1 if l == 0 else 3)
	# skin
	var face := face_of(o, sex)
	var skin_g := _skin_arrays(d, sex, l, hide, ",".join(ids), face)
	var overs := {}      # per garment: the garments of a higher layer over it
	for w: Dictionary in wear:
		var over := []
		for u: Dictionary in wear:
			if int(LAYER.get(str(u.slot), 0)) > int(LAYER.get(str(w.slot), 0)): over.append(u.id)
		overs[w.id] = over
	var plan := _plan(d, sex, l, wear, (skin_g.idx as PackedInt32Array).size() / 3, style, hat, acc_tris, overs)
	var undead: bool = o.get("look", "") == "undead"
	var tone: Color = o["skin_tone"] if o.has("skin_tone") else WardrobePalette.color(int(cols[0]))   # `skin_tone` (a Color) and `look` ("undead") are the undead's own
	tris += _surface(mesh, skin_g, UndeadLook.skin(sex, tone, plain) if undead else HumanLook.skin(sex, tone, plain, face))
	# cloth: garments, then accessories, painted with the vertex-colour material of every body
	var cloth := {"v": PackedVector3Array(), "vs": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(),
		"col": PackedColorArray(), "b": PackedInt32Array(), "w": PackedFloat32Array(), "idx": PackedInt32Array()}
	for w: Dictionary in wear:
		var gp := _garment_under(w.id, sex, int((plan.g as Dictionary)[w.id]), overs[w.id])
		if (gp.get("v", PackedVector3Array()) as PackedVector3Array).is_empty(): continue
		var part: Dictionary = w.part
		var pal: Array = mf[w.id].get("palette", ["main", "second", "trim"])
		var wg := WGeo.new()
		wg.v = gp.v; wg.n = gp.n; wg.reg = gp.reg; wg.pat = gp.uv; wg.bones = gp.b; wg.weights = gp.w; wg.idx = gp.idx
		wg.shade = PackedFloat32Array(); wg.shade.resize(gp.v.size()); wg.shade.fill(1.0)
		var map := {}
		for r in 3: map[r] = _region_color(o, part, pal, r)
		wg.paint(map, int(part.get("pat", 0)), int(part.get("c2", cols[3])))
		_append_cloth(cloth, wg, gp.vs)
	var count := 0
	for a: Dictionary in o["acc"]:
		var id: String = a["id"]
		if not WardrobeCatalog.has(id) or count >= WardrobeCatalog.MAX_ACCESSORIES: continue
		var point: String = a["point"]
		var bone := sk.find_bone(BodyRig.point_bone_name(point))
		if bone < 0: continue
		var src := WardrobeCatalog.rigid_geo(id, mini(l, 1), WardrobeCatalog.mirror_for(point))
		if l >= 2 and maxf(src.aabb().size.x, maxf(src.aabb().size.y, src.aabb().size.z)) < CharBuilder.LOD_MIN_ITEM_SIZE: continue
		count += 1
		var off: Array = a.get("off", [0, 0, 0]); var rot: Array = a.get("rot", [0, 0, 0])
		var sc: float = clampf(float(a.get("scl", 1.0)), 0.8, 1.2)
		var local := Transform3D(Basis.from_euler(Vector3(rot[0], rot[1], rot[2]) * (PI / 180.0), EULER_ORDER_YXZ).scaled(Vector3.ONE * sc), Vector3(off[0], off[1], off[2]))
		var xf := Transform3D(Basis.IDENTITY, (d.grest[bone] as Transform3D).origin) * _fit(point, id) * local
		var painted := CharBuilder._painted(src, CharBuilder._map(o, a, id), int(a.get("pat", 0)), int(a.get("c2", cols[3])))
		var wg := WGeo.new()
		wg.append(painted, xf, bone)
		_append_cloth(cloth, wg, wg.v)
	tris += _surface(mesh, cloth, CharLook.material())
	# eyes and brows
	if int(plan.eyes) < 2:
		var e: Dictionary = d.eyes[int(plan.eyes)]
		var eg := {"v": _warped("eyes%d" % int(plan.eyes), sex, face, e.v), "n": e.n, "uv": e.uv, "t": e.t, "b": e.b, "w": e.w, "idx": e.idx}
		tris += _surface(mesh, eg, UndeadLook.eyes() if undead else HumanLook.eyes(face.get("eyes", Color(0.45, 0.3, 0.18))))
	var hair_col := WardrobePalette.color(int(cols[1]))
	if style != "":
		var h := _hair(style, sex, int(plan.hair), hat)
		if not h.is_empty():
			tris += _surface(mesh, {"v": _warped("hair|%s|%d|%d" % [style, int(plan.hair), 1 if hat else 0], sex, face, h.v), "n": h.n, "uv": h.uv, "t": h.t, "b": h.b, "w": h.w, "idx": h.idx}, HumanLook.hair(int(h.tex), hair_col))
	if int(plan.brows) < 2:
		var br: Dictionary = d.brows[int(plan.brows)]
		tris += _surface(mesh, {"v": _warped("brows%d" % int(plan.brows), sex, face, br.v, true), "n": br.n, "uv": br.uv, "t": br.t, "b": br.b, "w": br.w, "idx": br.idx}, HumanLook.hair(1, hair_col, 0.8))
	var beard := str(face.get("beard", ""))
	if beard != "" and l < 2:
		var bd := _hair(beard, sex, int(plan.hair), false)
		if not bd.is_empty():
			tris += _surface(mesh, {"v": _warped("beard|%d" % int(plan.hair), sex, face, bd.v), "n": bd.n, "uv": bd.uv, "t": bd.t, "b": bd.b, "w": bd.w, "idx": bd.idx}, HumanLook.hair(int(bd.tex), hair_col))
	mesh.custom_aabb = AABB(Vector3(-1.2, -0.3, -1.2), Vector3(2.4, 2.6, 2.4))
	var mi := MeshInstance3D.new(); mi.name = "Body"
	mi.mesh = mesh
	sk.add_child(mi)
	mi.skin = _skin(d)
	mi.skeleton = NodePath("..")
	mi.set_blend_shape_value(0, plain)
	mi.set_meta("tris", tris)
	root.set_meta("tris", tris)
	root.set_meta("human", true)
	root.set_meta("plan", plan)         # detail level chosen for every part (garments by id, hair, eyes, brows)
	root.set_meta("sex", sex)
	for slot in ["handslot_l", "handslot_r"]:
		var ba := BoneAttachment3D.new(); ba.name = slot
		ba.bone_name = slot
		sk.add_child(ba)
	_apply_sliders(root, sk, o)
	if with_anim:
		var ap := AnimationPlayer.new(); ap.name = "AnimationPlayer"
		root.add_child(ap)
		ap.add_animation_library("", library(sex))
	return root

static func _append_cloth(dst: Dictionary, wg: WGeo, vs: PackedVector3Array) -> void:
	var base: int = (dst.v as PackedVector3Array).size()
	dst.v.append_array(wg.v); dst.vs.append_array(vs); dst.n.append_array(wg.n)
	dst.uv.append_array(wg.pinfo); dst.uv2.append_array(wg.pat); dst.col.append_array(wg.col)
	dst.b.append_array(wg.bones); dst.w.append_array(wg.weights)
	for i: int in wg.idx: dst.idx.append(i + base)

static func _apply_sliders(root: Node3D, sk: Skeleton3D, o: Dictionary) -> void:
	var s: Dictionary = o.get("sliders", {})
	var w := clampf(float(s.get("width", 1.0)), 0.9, 1.1)
	var h := clampf(float(s.get("height", 1.0)), 0.9, 1.1)
	root.scale = Vector3(w, h, w) * FIT
	var hd := clampf(float(s.get("head", 1.0)), 0.9, 1.1)
	sk.set_bone_pose_scale(sk.find_bone("Head"), Vector3.ONE * hd)
