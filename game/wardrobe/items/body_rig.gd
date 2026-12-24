class_name BodyRig
extends RefCounted
## The skeleton of the adult bodies (builds A and B): the KayKit bone names, hierarchy and rest rotations, so every
## KayKit clip drives it, with new bone lengths in metres (1.8 m tall, about 6.5 heads). Also the twelve attachment
## points (bones `wp_<name>`) and the point positions on the classic KayKit bodies.

const BUILD_A := 0
const BUILD_B := 1
const CLASSIC_FIRST := 2
const BUILD_NAMES := ["Broad", "Slim", "Knight", "Barbarian", "Mage", "Rogue", "Rogue_Hooded"]

## name, parent, rest rotation (x, y, z, w), local offset for build A (x mirrored for .r).
const BONES := [
	["root", "", [0.0, 0.0, 0.0, 1.0], [0.0, 0.0, 0.0]],
	["hips", "root", [0.0, 0.0, 0.0, 1.0], [0.0, 0.90, 0.0]],
	["spine", "hips", [0.0, 0.0, 0.0, 1.0], [0.0, 0.13, 0.0]],
	["chest", "spine", [0.0, 0.0, 0.0, 1.0], [0.0, 0.20, 0.0]],
	["upperarm.l", "chest", [-0.514121, -0.485468, -0.485468, 0.514122], [0.21, 0.21, 0.0]],
	["lowerarm.l", "upperarm.l", [0.0, 0.0, -0.055286, 0.998471], [0.0, 0.29, 0.0]],
	["wrist.l", "lowerarm.l", [0.0, 0.0, 0.026658, 0.999645], [0.0, 0.26, 0.0]],
	["hand.l", "wrist.l", [0.0, 0.0, -0.000005, 1.0], [0.0, 0.05, 0.0]],
	["handslot.l", "hand.l", [0.0, 0.0, -0.707107, 0.707107], [0.0, 0.085, -0.05]],
	["upperarm.r", "chest", [-0.514121, 0.485468, 0.485468, 0.514122], [-0.21, 0.21, 0.0]],
	["lowerarm.r", "upperarm.r", [0.0, 0.0, 0.055286, 0.998471], [0.0, 0.29, 0.0]],
	["wrist.r", "lowerarm.r", [0.0, 0.0, -0.026658, 0.999645], [0.0, 0.26, 0.0]],
	["hand.r", "wrist.r", [0.0, 0.0, 0.000005, 1.0], [0.0, 0.05, 0.0]],
	["handslot.r", "hand.r", [0.0, 0.0, 0.707107, 0.707107], [0.0, 0.085, -0.05]],
	["head", "chest", [0.0, 0.0, 0.0, 1.0], [0.0, 0.27, 0.0]],
	["upperleg.l", "hips", [0.999849, 0.0, 0.0, 0.017373], [0.095, 0.05, 0.0]],
	["lowerleg.l", "upperleg.l", [0.106225, 0.0, 0.0, 0.994342], [0.0, 0.43, 0.0]],
	["foot.l", "lowerleg.l", [-0.455239, 0.0, 0.0, 0.890369], [0.0, 0.40, 0.0]],
	["toes.l", "foot.l", [0.0, 0.920355, -0.391084, 0.0], [0.0, 0.13, 0.0]],
	["upperleg.r", "hips", [0.999849, 0.0, 0.0, 0.017373], [-0.095, 0.05, 0.0]],
	["lowerleg.r", "upperleg.r", [0.106225, 0.0, 0.0, 0.994342], [0.0, 0.43, 0.0]],
	["foot.r", "lowerleg.r", [-0.455239, 0.0, 0.0, 0.890369], [0.0, 0.40, 0.0]],
	["toes.r", "foot.r", [0.0, 0.920355, -0.391084, 0.0], [0.0, 0.13, 0.0]]]

## Build differences: shoulder joint half width, hip joint half width, overall scale.
const BUILDS := [
	{"sx": 0.225, "hx": 0.100, "scale": 1.0, "chest": 1.06, "waist": 1.0, "hip": 1.0},
	{"sx": 0.190, "hx": 0.092, "scale": 0.975, "chest": 0.88, "waist": 0.90, "hip": 0.96}]

const POINTS := ["head_top", "hair", "face", "neck", "chest", "back", "shoulder_l", "shoulder_r", "waist_front", "waist_back", "hand_l", "hand_r"]
const SIDE_POINT := {"shoulder_l": 1.0, "shoulder_r": -1.0, "hand_l": 1.0, "hand_r": -1.0}

## Size boxes in metres, in the point's own frame (+Y up, +Z the way the character faces, +X its left).
const BOX := {
	"head_top": AABB(Vector3(-0.35, -0.3, -0.35), Vector3(0.7, 0.6, 0.7)),
	"hair": AABB(Vector3(-0.3, -0.4, -0.3), Vector3(0.6, 0.8, 0.6)),
	"face": AABB(Vector3(-0.2, -0.15, -0.23), Vector3(0.4, 0.3, 0.3)),
	"neck": AABB(Vector3(-0.3, -0.15, -0.25), Vector3(0.6, 0.4, 0.5)),
	"shoulder_l": AABB(Vector3(-0.15, -0.15, -0.2), Vector3(0.4, 0.5, 0.4)),
	"shoulder_r": AABB(Vector3(-0.25, -0.15, -0.2), Vector3(0.4, 0.5, 0.4)),
	"chest": AABB(Vector3(-0.3, -0.35, -0.1), Vector3(0.6, 0.7, 0.35)),
	"back": AABB(Vector3(-0.6, -0.6, -0.5), Vector3(1.2, 1.2, 0.6)),
	"waist_front": AABB(Vector3(-0.4, -0.25, -0.5), Vector3(0.8, 0.5, 0.8)),
	"waist_back": AABB(Vector3(-0.4, -0.25, -0.3), Vector3(0.8, 0.5, 0.8)),
	"hand_l": AABB(Vector3(-0.2, -0.2, -0.2), Vector3(0.4, 0.4, 0.4)),
	"hand_r": AABB(Vector3(-0.2, -0.2, -0.2), Vector3(0.4, 0.4, 0.4))}

## Bone that carries each point, and the point's rest position on the adult bodies (build-independent except x).
const POINT_BONE := {"head_top": "head", "hair": "head", "face": "head", "neck": "chest", "chest": "chest", "back": "chest",
	"shoulder_l": "chest", "shoulder_r": "chest", "waist_front": "spine", "waist_back": "spine", "hand_l": "handslot.l", "hand_r": "handslot.r"}

static func bone_index(sk: Skeleton3D, name: String) -> int:
	return sk.find_bone(name)

static func point_bone_name(point: String) -> String:
	return "wp_" + point

## Builds the skeleton of build 0 (A) or 1 (B). Rest heights are fitted so the toes stand on the ground.
static func make_skeleton(build: int, leg_scale: float = 1.0, shoulder_scale: float = 1.0) -> Skeleton3D:
	var b: Dictionary = BUILDS[clampi(build, 0, 1)]
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	for e: Array in BONES:
		var i := sk.get_bone_count()
		sk.add_bone(e[0])
		if e[1] != "": sk.set_bone_parent(i, sk.find_bone(e[1]))
		var q: Array = e[2]; var o: Array = e[3]
		var pos := Vector3(o[0], o[1], o[2])
		var nm: String = e[0]
		if nm.begins_with("upperarm"): pos.x = signf(pos.x) * float(b["sx"]) * shoulder_scale
		elif nm.begins_with("upperleg"): pos.x = signf(pos.x) * float(b["hx"])
		elif nm.begins_with("lowerleg") or nm.begins_with("foot"): pos.y *= leg_scale
		sk.set_bone_rest(i, Transform3D(Basis(Quaternion(q[0], q[1], q[2], q[3])), pos))
	# fit the hips so the toe joints sit 18 mm above the ground
	var toe := sk.get_bone_global_rest(sk.find_bone("toes.l")).origin.y
	var hips := sk.find_bone("hips")
	var hr := sk.get_bone_rest(hips)
	hr.origin.y += 0.018 - toe
	sk.set_bone_rest(hips, hr)
	_add_points(sk)
	rest_pose(sk)
	return sk

static func world_rest(sk: Skeleton3D, name: String) -> Vector3:
	return sk.get_bone_global_rest(sk.find_bone(name)).origin

## Rest position of an attachment point on the adult body.
static func point_position(sk: Skeleton3D, point: String) -> Vector3:
	var head := world_rest(sk, "head")
	var chest := world_rest(sk, "chest")
	var spine := world_rest(sk, "spine")
	var hs := world_rest(sk, "handslot.l")
	match point:
		"head_top": return head + Vector3(0, 0.315, 0.005)
		"hair": return head + Vector3(0, 0.18, 0.0)
		"face": return head + Vector3(0, 0.168, 0.122)
		"neck": return head + Vector3(0, 0.04, 0.0)
		"chest": return chest + Vector3(0, 0.07, 0.106)
		"back": return chest + Vector3(0, 0.07, -0.106)
		"shoulder_l": return world_rest(sk, "upperarm.l") + Vector3(0.0, 0.03, 0)
		"shoulder_r": return world_rest(sk, "upperarm.r") + Vector3(0.0, 0.03, 0)
		"waist_front": return spine + Vector3(0, -0.01, 0.1)
		"waist_back": return spine + Vector3(0, -0.01, -0.1)
		"hand_l": return hs
		"hand_r": return world_rest(sk, "handslot.r")
	return head

static func _add_points(sk: Skeleton3D) -> void:
	for p: String in POINTS:
		var parent := sk.find_bone(POINT_BONE[p])
		var i := sk.get_bone_count()
		sk.add_bone(point_bone_name(p))
		sk.set_bone_parent(i, parent)
		var world := Transform3D(Basis.IDENTITY, point_position(sk, p))
		sk.set_bone_rest(i, sk.get_bone_global_rest(parent).affine_inverse() * world)

## Adds `wp_` bones to a classic KayKit skeleton. The classic bodies are chibi: the points sit on their big heads.
static func add_classic_points(sk: Skeleton3D) -> void:
	var head := world_rest(sk, "head")
	var chest := world_rest(sk, "chest")
	var spine := world_rest(sk, "spine")
	var sh := world_rest(sk, "upperarm.l")
	var pos := {"head_top": head + Vector3(0, 0.9, 0.0), "hair": head + Vector3(0, 0.53, 0.0), "face": head + Vector3(0, 0.46, 0.5),
		"neck": head + Vector3(0, 0.0, 0), "chest": chest + Vector3(0, -0.05, 0.39), "back": chest + Vector3(0, -0.05, -0.39),
		"shoulder_l": sh + Vector3(0.24, 0.14, 0), "shoulder_r": Vector3(-sh.x - 0.24, sh.y + 0.14, 0),
		"waist_front": spine + Vector3(0, -0.02, 0.39), "waist_back": spine + Vector3(0, -0.02, -0.39),
		"hand_l": world_rest(sk, "handslot.l"), "hand_r": world_rest(sk, "handslot.r")}
	for p: String in POINTS:
		if sk.find_bone(point_bone_name(p)) >= 0: continue
		var parent := sk.find_bone(POINT_BONE[p])
		var i := sk.get_bone_count()
		sk.add_bone(point_bone_name(p))
		sk.set_bone_parent(i, parent)
		sk.set_bone_rest(i, sk.get_bone_global_rest(parent).affine_inverse() * Transform3D(Basis.IDENTITY, pos[p]))
	rest_pose(sk)

## Scale applied to items on classic bodies (their heads are about five times the size of the adult ones).
const CLASSIC_ITEM_SCALE := {"head_top": 4.4, "hair": 4.6, "face": 4.0, "neck": 3.0, "chest": 2.1, "back": 2.1,
	"shoulder_l": 2.5, "shoulder_r": 2.5, "waist_front": 2.1, "waist_back": 2.1, "hand_l": 1.0, "hand_r": 1.0}

## Puts every bone at its rest pose (set one by one: reset_bone_poses leaves the global pose cache stale).
static func rest_pose(sk: Skeleton3D) -> void:
	for i in sk.get_bone_count():
		sk.set_bone_pose(i, Transform3D(Basis.IDENTITY, Vector3.ONE * 7.0))   # a different pose first: setting an equal one is skipped
		sk.set_bone_pose(i, sk.get_bone_rest(i))

## A skeleton built outside the tree keeps stale global poses, so its rest pose is applied again when it enters the tree
## (animations then overwrite the rotations they drive; the attachment points are never animated).
static func settle_points_on_enter(sk: Skeleton3D) -> void:
	sk.tree_entered.connect(func() -> void: rest_pose(sk), CONNECT_ONE_SHOT)
