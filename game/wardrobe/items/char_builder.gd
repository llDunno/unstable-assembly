class_name CharBuilder
extends RefCounted
## Builds a character node from an outfit dictionary:
##   {body: 0|1 adult builds A and B, 2..6 classic KayKit bodies,
##    sliders: {height, width, head, shoulders, legs} (floats around 1),
##    colors: [skin, hair, main, second, trim, team] palette indices,
##    parts: {face|hair|top|bottom|shoes|gloves|outerwear: id or {id, c: [3 palette indices, -1 = role], pat, c2}},
##    acc: [id or {id, point, off: [x,y,z] metres, rot: [x,y,z] degrees, scl, c, pat, c2}], style: 0..2}
## The node has the shape of a KayKit model (Rig/Skeleton3D, AnimationPlayer next to Rig, BoneAttachment3D handslot_l/r)
## and ONE skinned mesh with ONE shared material, however many pieces are worn.

const SLOT_POINT := {"face": "face", "hair": "hair"}
const SLOT_ORDER := ["top", "bottom", "shoes", "gloves", "outerwear", "face", "hair"]
const LOD_MIN_ITEM_SIZE := 0.15
## Clip names per movement style: idle, walk, run, back, strafe left, strafe right. Style 0 is what avatar.gd plays today.
const STYLES := [
	{"idle": "Idle", "walk": "Walking_A", "run": "Running_A"},
	{"idle": "Unarmed_Idle", "walk": "Walking_B", "run": "Running_B"},
	{"idle": "Idle", "walk": "Walking_C", "run": "Running_A"}]

static var _lib: AnimationLibrary
static var _geo_cache := {}

static func library() -> AnimationLibrary:
	if _lib == null: _lib = load("res://assets/characters2/anims.res") as AnimationLibrary
	return _lib

static func normalize(o: Dictionary) -> Dictionary:
	var n := {"body": int(o.get("body", 0)), "sliders": o.get("sliders", {}), "colors": o.get("colors", [3, 14, 32, 25, 29, 56]),
		"style": int(o.get("style", 0)), "parts": {}, "acc": []}
	for slot: String in o.get("parts", {}):
		var p: Variant = o["parts"][slot]
		n["parts"][slot] = {"id": p} if p is String else p
	for a: Variant in o.get("acc", []):
		var d: Dictionary = {"id": a} if a is String else (a as Dictionary).duplicate(true)
		if not d.has("point"): d["point"] = WardrobeCatalog.points_of(d["id"])[0]
		n["acc"].append(d)
	return n

static func _slider(o: Dictionary, k: String) -> float:
	return clampf(float((o["sliders"] as Dictionary).get(k, 1.0)), 0.9, 1.1)

## Palette index chosen for a region of a worn piece.
static func region_color(o: Dictionary, part: Dictionary, id: String, region: int) -> int:
	var c: Array = part.get("c", [])
	if region < c.size() and int(c[region]) >= 0: return int(c[region])
	var roles := WardrobeCatalog.roles_of(id)
	return int((o["colors"] as Array)[roles[region]])

static func _map(o: Dictionary, part: Dictionary, id: String) -> Dictionary:
	var cols: Array = o["colors"]
	var m := {WGeo.REG_SKIN: WardrobePalette.color(cols[0]), WGeo.REG_HAIR: WardrobePalette.color(cols[1]), WGeo.REG_TEAM: WardrobePalette.color(cols[5])}
	for i in 3: m[i] = WardrobePalette.color(region_color(o, part, id, i))
	return m

static func _painted(src: WGeo, map: Dictionary, pattern: int, c2: int) -> WGeo:
	var g := WGeo.new()
	g.append(src, Transform3D.IDENTITY)
	g.paint(map, pattern, c2)
	return g

const CACHE_MAX := 256

## Slider values come from the network: they snap to the 16 steps of the 4-bit codec so equal looks share one entry.
static func snap_slider(v: float) -> float:
	var step := 0.2 / 15.0
	return 0.9 + roundf((clampf(v, 0.9, 1.1) - 0.9) / step) * step

static func cache_size() -> int:
	return _geo_cache.size()

static func _cached(key: String, f: Callable) -> WGeo:
	if not _geo_cache.has(key):
		if _geo_cache.size() >= CACHE_MAX: _geo_cache.clear()
		_geo_cache[key] = f.call()
	return _geo_cache[key]

## Triangles and accessory count of an outfit (what the budget of the host counts).
static func cost(outfit: Dictionary) -> Dictionary:
	var o := normalize(outfit)
	var tris := 0
	for slot: String in o["parts"]: tris += int(WardrobeCatalog.stats(o["parts"][slot]["id"])["tris"])
	for a: Dictionary in o["acc"]: tris += int(WardrobeCatalog.stats(a["id"])["tris"])
	return {"acc": (o["acc"] as Array).size(), "tris": tris}

## Full character. `lod`: 0 near, 1 mid (items lose fine details), 2 far (also drops items under 15 cm and faces).
static func build(outfit: Dictionary, lod: int = 0, with_anim: bool = true) -> Node3D:
	var o := normalize(outfit)
	if HumanChar.is_human(int(o["body"])): return HumanChar.build(o, lod, with_anim)
	if int(o["body"]) >= BodyRig.CLASSIC_FIRST: return _classic(o, lod)
	var build_id: int = o["body"]
	var sh_s := snap_slider(_slider(o, "shoulders")); var lg_s := snap_slider(_slider(o, "legs"))
	var root := Node3D.new(); root.name = "Character"
	var rig := Node3D.new(); rig.name = "Rig"; root.add_child(rig)
	var sk := BodyRig.make_skeleton(build_id, lg_s, sh_s)
	rig.add_child(sk)
	BodyRig.rest_pose(sk)
	BodyRig.settle_points_on_enter(sk)
	var cols: Array = o["colors"]
	var key := "%d|%d|%.3f|%.3f" % [build_id, lod, sh_s, lg_s]
	var g := WGeo.new()
	var base := _cached("base|" + key, func() -> WGeo: return BodyGen.base(sk, build_id, lod))
	g.append(_painted(base, {WGeo.REG_SKIN: WardrobePalette.color(cols[0])}, 0, 0), Transform3D.IDENTITY)
	for slot: String in SLOT_ORDER:
		if not o["parts"].has(slot): continue
		if slot == "face" and lod >= 2: continue
		var part: Dictionary = o["parts"][slot]
		var id: String = part["id"]
		if not WardrobeCatalog.has(id): continue
		var pat: int = int(part.get("pat", WardrobeCatalog.item(id).get("pattern", 0)))
		var c2: int = int(part.get("c2", cols[3]))
		var map := _map(o, part, id)
		if WardrobeCatalog.is_shell(id):
			var src := _cached("shell|%s|%s" % [id, key], func() -> WGeo: return BodyGen.shell(sk, build_id, WardrobeCatalog.shell_spec(id), lod))
			g.append(_painted(src, map, pat, c2), Transform3D.IDENTITY)
		else:
			var pt: String = SLOT_POINT[slot]
			var src := _cached("rig|%s|%d" % [id, mini(lod, 1)], func() -> WGeo: return WardrobeCatalog.rigid_geo(id, mini(lod, 1), ""))
			var xf := Transform3D(Basis.IDENTITY, BodyRig.point_position(sk, pt))
			g.append(_painted(src, map, pat, c2), xf, sk.find_bone(BodyRig.point_bone_name(pt)))
	var count := 0
	for a: Dictionary in o["acc"]:
		var id: String = a["id"]
		if not WardrobeCatalog.has(id) or count >= WardrobeCatalog.MAX_ACCESSORIES: continue
		var point: String = a["point"]
		if sk.find_bone(BodyRig.point_bone_name(point)) < 0: continue
		var src := _cached("rig|%s|%d|%s" % [id, mini(lod, 1), point], func() -> WGeo: return WardrobeCatalog.rigid_geo(id, mini(lod, 1), WardrobeCatalog.mirror_for(point)))
		if lod >= 2 and maxf(src.aabb().size.x, maxf(src.aabb().size.y, src.aabb().size.z)) < LOD_MIN_ITEM_SIZE: continue
		count += 1
		var off: Array = a.get("off", [0, 0, 0]); var rot: Array = a.get("rot", [0, 0, 0])
		var sc: float = clampf(float(a.get("scl", 1.0)), 0.8, 1.2)
		var local := Transform3D(Basis.from_euler(Vector3(rot[0], rot[1], rot[2]) * (PI / 180.0), EULER_ORDER_YXZ).scaled(Vector3.ONE * sc), Vector3(off[0], off[1], off[2]))
		var xf := Transform3D(Basis.IDENTITY, BodyRig.point_position(sk, point)) * local
		g.append(_painted(src, _map(o, a, id), int(a.get("pat", 0)), int(a.get("c2", cols[3]))), xf, sk.find_bone(BodyRig.point_bone_name(point)))
	var mi := MeshInstance3D.new(); mi.name = "Body"
	mi.mesh = CharLook.to_mesh(g)
	sk.add_child(mi)
	mi.skin = CharLook.make_skin(sk)
	mi.skeleton = NodePath("..")
	mi.set_meta("tris", g.tris())
	root.set_meta("tris", g.tris())
	for slot in ["handslot_l", "handslot_r"]:
		var ba := BoneAttachment3D.new(); ba.name = slot
		ba.bone_name = slot.replace("_", ".")
		sk.add_child(ba)
	_apply_sliders(root, rig, sk, o, build_id)
	if with_anim:
		var ap := AnimationPlayer.new(); ap.name = "AnimationPlayer"
		root.add_child(ap)
		ap.add_animation_library("", library())
	return root

static func _apply_sliders(root: Node3D, rig: Node3D, sk: Skeleton3D, o: Dictionary, build_id: int) -> void:
	var bs: float = BodyRig.BUILDS[build_id]["scale"]
	var w := _slider(o, "width"); var h := _slider(o, "height")
	root.scale = Vector3(w * bs, h * bs, w * bs)
	var hd := _slider(o, "head")
	sk.set_bone_pose_scale(sk.find_bone("head"), Vector3.ONE * hd)
	var base_hips := BodyRig.make_skeleton(build_id, 1.0, 1.0)
	rig.position.y = sk.get_bone_rest(sk.find_bone("hips")).origin.y - base_hips.get_bone_rest(base_hips.find_bone("hips")).origin.y
	base_hips.free()

## Scale of an accessory on a classic body: the point's scale times the slider, but a head item never reaches
## more than HEAD_REACH metres above its point (with the 0.1 m offset the spec's 0.5 m rule holds).
const HEAD_REACH := 0.4
static func classic_scale(point: String, scl: float, box: AABB) -> float:
	var sc: float = float(BodyRig.CLASSIC_ITEM_SCALE[point]) * clampf(scl, 0.8, 1.2)
	if (point == "head_top" or point == "hair") and box.end.y > 0.0001:
		sc = minf(sc, HEAD_REACH / box.end.y)
	return sc

## Classic KayKit body with accessories only (no clothing slots, no colour regions).
static func _classic(o: Dictionary, lod: int) -> Node3D:
	var idx := int(o["body"]) - BodyRig.CLASSIC_FIRST
	var scene := load("res://assets/characters/%s.glb" % BodyRig.BUILD_NAMES[BodyRig.CLASSIC_FIRST + idx]) as PackedScene
	var root := scene.instantiate() as Node3D
	var sk: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	BodyRig.add_classic_points(sk)
	BodyRig.settle_points_on_enter(sk)
	for slot in ["handslot_l", "handslot_r"]:   # the game draws weapons there itself
		var hs := sk.get_node_or_null(slot)
		if hs: for ch in hs.get_children(): (ch as Node3D).visible = false
	var cols: Array = o["colors"]
	var tris := 0
	var count := 0
	for a: Dictionary in o["acc"]:
		var id: String = a["id"]
		if not WardrobeCatalog.has(id) or count >= WardrobeCatalog.MAX_ACCESSORIES: continue
		var point: String = a["point"]
		if sk.find_bone(BodyRig.point_bone_name(point)) < 0: continue
		count += 1
		var g := WardrobeCatalog.rigid_geo(id, mini(lod, 1), WardrobeCatalog.mirror_for(point))
		g.paint(_map(o, a, id), int(a.get("pat", 0)), int(a.get("c2", cols[3])))
		tris += g.tris()
		var m := MeshInstance3D.new(); m.mesh = CharLook.to_mesh(g, false); m.name = "acc_" + id
		var off: Array = a.get("off", [0, 0, 0])
		var sc := classic_scale(point, float(a.get("scl", 1.0)), g.aabb())
		m.scale = Vector3.ONE * sc
		m.position = Vector3(off[0], off[1], off[2])
		var ba := BoneAttachment3D.new(); ba.name = "att_" + id
		ba.bone_name = BodyRig.point_bone_name(point)
		sk.add_child(ba)
		ba.add_child(m)
	root.set_meta("tris", tris)
	return root
