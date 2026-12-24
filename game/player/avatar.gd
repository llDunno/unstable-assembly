class_name Avatar
extends Node3D
## One character: animation tree (locomotion, upper-body aim and shoot, hit, death, sitting), aim pitch,
## held blaster, name tag, prop disguise and the wardrobe look (body, sliders, clothes, accessories, colours; built by CharBuilder).
## Origin = feet, forward = -Z. Used for remote players and, in third person, for the local one.
const SCALE := 0.72
const STATES := {"idle": "Idle", "walk": "Walking_A", "run": "Running_A", "back": "Walking_Backwards",
	"strafe_l": "Running_Strafe_Left", "strafe_r": "Running_Strafe_Right", "air": "Jump_Idle", "sit": "Sit_Chair_Idle",
	"sit_floor": "Sit_Floor_Idle", "swim": "Running_A", "tread": "Idle", "climb": "Running_A", "lie": "Idle", "dead": "Death_A"}
## Movement styles of the wardrobe: which idle, walk and run clips replace the standard ones (all exist in the KayKit pack).
const STYLES := [{}, {"walk": "Walking_B", "run": "Running_B"}, {"idle": "Unarmed_Idle", "walk": "Walking_C"}, {"walk": "Walking_C", "run": "Running_B"}]
const LOOPED := ["Idle", "Walking_A", "Walking_B", "Walking_C", "Running_A", "Running_B", "Unarmed_Idle", "Walking_Backwards", "Running_Strafe_Left", "Running_Strafe_Right",
	"Jump_Idle", "Sit_Chair_Idle", "Sit_Floor_Idle"]
const UPPER := ["spine", "chest", "head", "upperarm.l", "lowerarm.l", "wrist.l", "hand.l", "handslot.l",
	"upperarm.r", "lowerarm.r", "wrist.r", "hand.r", "handslot.r"]
## What a player holds, as sent in the state flags: 0 nothing, 1..11 the weapon id of data/weapons.json, 12..14 tools.
const HELD_KEYS := ["", "blaster", "repeater", "shotgun", "smg", "rifle", "marksman", "launcher", "grenade", "knife", "bat", "axe", "physgun", "gravgun", "toolgun"]
const MELEE_FROM := 9
const MELEE_TO := 11
const GRENADE := 8
const HAND_SCALE := 1.4          ## first-person models are in metres, the rig is 1 / SCALE bigger
const LIE_LIFT := 0.04         ## the back of a body lying on the mattress is this far below its origin line
const SKIN_ROOT := "Rig/Skeleton3D:"
## Where the left hand holds a weapon of a human, in the frame of the right hand slot (+Y along the barrel, -Z up).
const GRIP_LEFT := Vector3(0.0, 0.17, 0.03)

var skin := -1          ## body drawn: 0-4 the classic characters, 5 and 6 the new builds
var held := 0
var style := 0
var look_key := ""
var show_tag := true
var tag_goal := 1.0       ## 0 hides the name tag (behind cover), 1 shows it; `tag_alpha` follows smoothly (ui/tag_cover.gd)
var tag_alpha := 1.0
var aim_pitch := 0.0
var _model: Node3D
var _skel: Skeleton3D
var _tree: AnimationTree
var _tag: Label3D
var _mark: Sprite3D
var _state := ""
var _aim := 0.0
var _squash := 0.0
var _lie := 0.0          ## 0..1: how far the body has lain down on its back (beds)
var _swim := 0.0         ## 0..1: how far the body has leaned into the swimming pose
var _weapon: Node3D
var _muzzle: Marker3D
var _muzzle_bone := -1       ## the bone of the hand slot and the muzzle in its frame: muzzle_global() reads the skeleton, not the bone attachment (which lags a frame)
var _muzzle_local := Transform3D.IDENTITY
var aim_point := Vector3.ZERO      ## where the held tool points instead of along the view, while `aim_at` is fresh (beam end, held prop)
var _aim_until := 0
var _emote_anim: AnimationNodeAnimation
var _emote_id := 0               ## the emote id of the flags last seen (classic bodies play it on a change, humans: HumanMotion.emote)
var emote_pose := ""             ## "sit" or "lie" while the player holds that emote, else ""
var _act: AnimationNodeAnimation   ## the animation of the Shot one-shot, chosen by what is held
var _prop_id := ""
var _prop: Node3D
var _mod: AimModifier
var _ap: AnimationPlayer
var _base_scale := Vector3.ONE * SCALE   ## model scale standing up (body scale and sliders)
var _lod := 0
var _lod_want := 0
var _lod_since := 0
var _x1: Dictionary = {}
var _detail := 0
var _human := false     ## the model is a HumanChar (Quaternius rig, see tools/characters/README.md)
var _motion: HumanMotion   ## movement and pose of a human model
var _acc := 0.0
var _tick_yaw := 0.0       ## the view and the flags at the last full pose update (an early update is due when they move on)
var _tick_pitch := 0.0
var carry_load := 0.0       ## 0..1, how heavy the prop in the physgun's beam is (RemotePlayer works it out from the prop's mass): how hard the body leans and strains
var steer_input := 0.0      ## -1 (left) .. 1 (right): the steering of the vehicle this body drives, so that the hands turn the wheel (RemotePlayer reads it from the vehicle)
var steer_bars := false     ## the vehicle has handlebars
var _tick_flags := -1
var _ledge := {}             ## the ledge a mantling body pulls itself onto, found in the voxels when the pull-up starts: {"r": world point, "l": world point}
var _mantle_t := -1.0        ## seconds since the pull-up began (-1: not pulling up)
var _burst := 0             ## frames still to follow one by one after a change of state (near bodies only, see _update_human)
var _force_tick := false
var seat_drop := 0.22         ## humans: how far a driver is lowered into the cabin (VehicleManager.seat_drop_of)
var manual_clock := false   ## tests: every update_motion call advances the pose by the dt given, whatever the detail level

## Bends the spine and head to the aim pitch after the animations ran, then turns the right arm so that the held barrel points along the aim (classic bodies;
## the humans do this in HumanMotion.Pose._aim). Applied by hand right after the tree was advanced (not as an engine SkeletonModifier3D, which runs at the end of the
## frame and restores the animated pose afterwards): the skeleton and so muzzle_global() are final when update_motion returns.
class AimModifier extends RefCounted:
	var skel: Skeleton3D
	var pitch := 0.0
	var weights := {"spine": 0.2, "chest": 0.35, "head": 0.3}
	var arm_w := 0.0                       ## 0..1: how much the arm is turned onto the aim
	var barrel := Vector3(0, 1, 0)         ## barrel direction in the frame of the hand slot bone
	func apply() -> void:
		var sk := skel
		if sk == null: return
		if not is_zero_approx(pitch):
			for b: String in weights:
				var i := sk.find_bone(b)
				if i < 0: continue
				var gp := sk.get_bone_global_pose(i)
				gp.basis = Basis(Vector3.RIGHT, -pitch * weights[b]) * gp.basis
				sk.set_bone_global_pose(i, gp)
		if arm_w > 0.01:
			var ia := sk.find_bone("upperarm.r"); var isl := sk.find_bone("handslot.r")
			if ia < 0 or isl < 0: return
			var want := Vector3(0, sin(pitch), cos(pitch))   # the skeleton faces +Z; the avatar is already turned to the view yaw
			var now := (sk.get_bone_global_pose(isl).basis * barrel).normalized()
			var ga := sk.get_bone_global_pose(ia)
			ga.basis = Basis(Quaternion(now, want).slerp(Quaternion.IDENTITY, 1.0 - arm_w)) * ga.basis
			sk.set_bone_global_pose(ia, ga)

func _ready() -> void:
	_tag = Label3D.new()
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.pixel_size = 0.0042; _tag.font_size = 56; _tag.outline_size = 14
	_tag.no_depth_test = true; _tag.render_priority = 5; _tag.position.y = 2.0
	_tag.double_sided = false; _tag.shaded = false
	add_child(_tag)

const TAG_NEAR := 6.0       ## m: closer than this the name tag shrinks with the distance, so it is never larger on the screen than at 6 m
const TAG_FADE_FROM := 0.8  ## m: the tag is gone this close to the camera and fully there from the second number on
const TAG_FADE_TO := 1.6

## Keeps the name tag (a world-size text, outline included) from growing without limit when a player stands right in front of the camera: it was a black
## ellipse over the middle of the screen. Returns 0..1, the fade of the tag at short range.
func _tag_near() -> float:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null: return 1.0
	var d := cam.global_position.distance_to(_tag.global_position)
	var k := clampf(d / TAG_NEAR, 0.15, 1.0)
	_tag.scale = Vector3.ONE * k
	if _mark != null: _mark.scale = Vector3.ONE * k
	return clampf((d - TAG_FADE_FROM) / (TAG_FADE_TO - TAG_FADE_FROM), 0.0, 1.0)

## Draws the plain look of a body (before a look arrives): 0-4 the classic characters, 5 and 6 the adult builds.
func set_skin(idx: int) -> void:
	idx = clampi(idx, 0, Wardrobe.BODY_NAMES.size() - 1)
	if idx == skin and _model != null: return
	var o := Outfit.default_for(idx)
	_install(WardrobeSource.to_x1(o), o, 0)

## Builds the character with CharBuilder (one skinned mesh, one material however much is worn) and puts it in place of the old one.
func _install(x1: Dictionary, o: Outfit, lod: int) -> void:
	skin = o.body
	_lod = lod
	_x1 = x1
	if _model: _model.queue_free()
	_model = CharBuilder.build(x1, lod, true)
	_human = _model.has_meta("human")
	_model.set_meta("classic", o.body < Wardrobe.CLASSIC)
	if o.body < Wardrobe.CLASSIC:
		var w := Wardrobe.slider_value(1, o.sliders[1]); var h := Wardrobe.slider_value(0, o.sliders[0])
		_model.scale = Vector3(SCALE * w, SCALE * h, SCALE * w)
	_base_scale = _model.scale
	_model.rotation.y = 0.0 if _human else PI     # humans already face -Z
	add_child(_model)
	_skel = _model.find_children("*", "Skeleton3D", true, false)[0]
	for slot in ["handslot_l", "handslot_r"]:
		var n := _skel.get_node_or_null(slot)
		if n: for c in n.get_children(): (c as Node3D).visible = false
	var ap: AnimationPlayer = _model.find_children("*", "AnimationPlayer", true, false)[0]
	_ap = ap
	_motion = null; _tree = null; _mod = null
	_acc = randf() * 0.05   # spreads the updates of many avatars over the frames
	if _human:
		_motion = HumanMotion.new()
		_motion.setup(_model, _skel, ap, str(_model.get_meta("sex", "m")))
		for _i in 2:   # the first evaluation of a tree gives the rest pose (a T), so run it before anybody sees the avatar
			_skel.reset_bone_poses(); _motion.tree.advance(0.02)
	else:
		for a: String in LOOPED: if ap.has_animation(a): ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		for a: String in ["Death_A", "Hit_A", "1H_Ranged_Shoot", "1H_Melee_Attack_Chop", "Throw", "1H_Ranged_Aiming"]: if ap.has_animation(a): ap.get_animation(a).loop_mode = Animation.LOOP_NONE
		_mod = AimModifier.new(); _mod.skel = _skel
		style = o.movement
		_build_tree(ap)
	_build_weapon()
	_state = ""
	_apply_disguise()

func _build_tree(ap: AnimationPlayer) -> void:
	if _tree: _tree.queue_free()
	var states := STATES.duplicate()
	var st: Dictionary = STYLES[clampi(style, 0, STYLES.size() - 1)]
	for s: String in st:
		if ap.has_animation(st[s]): states[s] = st[s]
	if not ap.has_animation(states.sit_floor): states.sit_floor = states.sit   # the adult builds have no floor clip
	var bt := AnimationNodeBlendTree.new()
	var loco := AnimationNodeTransition.new()
	loco.xfade_time = 0.16
	loco.input_count = states.size()
	var i := 0
	for s: String in states:
		loco.set_input_name(i, s)
		var an := AnimationNodeAnimation.new(); an.animation = states[s]
		if _human and s == "back": an.play_mode = AnimationNodeAnimation.PLAY_MODE_BACKWARD
		bt.add_node("a_" + s, an)
		i += 1
	bt.add_node("Loco", loco)
	i = 0
	for s: String in states:
		bt.connect_node("Loco", i, "a_" + s); i += 1
	bt.add_node("Speed", AnimationNodeTimeScale.new())
	bt.connect_node("Speed", 0, "Loco")
	var aim_anim := AnimationNodeAnimation.new(); aim_anim.animation = HumanChar.CLIP_AIM if _human else "1H_Ranged_Aiming"
	bt.add_node("a_aim", aim_anim)
	var blend := AnimationNodeBlend2.new(); blend.filter_enabled = true
	var shot := AnimationNodeOneShot.new(); shot.filter_enabled = true
	shot.fadein_time = 0.03; shot.fadeout_time = 0.12
	for b: String in (HumanChar.upper_bones() if _human else UPPER):
		blend.set_filter_path(NodePath(SKIN_ROOT + b), true)
		shot.set_filter_path(NodePath(SKIN_ROOT + b), true)
	bt.add_node("Aim", blend)
	bt.connect_node("Aim", 0, "Speed"); bt.connect_node("Aim", 1, "a_aim")
	var shoot_anim := AnimationNodeAnimation.new(); shoot_anim.animation = "1H_Ranged_Shoot"
	_act = shoot_anim
	bt.add_node("a_shoot", shoot_anim)
	bt.add_node("Shot", shot)
	bt.connect_node("Shot", 0, "Aim"); bt.connect_node("Shot", 1, "a_shoot")
	var hit_anim := AnimationNodeAnimation.new(); hit_anim.animation = HumanChar.CLIP_HIT if _human else "Hit_A"
	bt.add_node("a_hit", hit_anim)
	var hit := AnimationNodeOneShot.new(); hit.fadein_time = 0.05; hit.fadeout_time = 0.2
	bt.add_node("Hit", hit)
	bt.connect_node("Hit", 0, "Shot"); bt.connect_node("Hit", 1, "a_hit")
	EmoteAnims.install(ap, _skel)   # the emote layer: arms only, over everything else (comfort/emote_anims.gd)
	_emote_anim = AnimationNodeAnimation.new(); _emote_anim.animation = EmoteAnims.anim_name(0)
	bt.add_node("a_emote", _emote_anim)
	var emote := AnimationNodeOneShot.new(); emote.filter_enabled = true; emote.fadein_time = 0.25; emote.fadeout_time = 0.3
	for b: String in UPPER: emote.set_filter_path(NodePath(SKIN_ROOT + b), true)
	bt.add_node("Emote", emote)
	bt.connect_node("Emote", 0, "Hit"); bt.connect_node("Emote", 1, "a_emote")
	bt.connect_node("output", 0, "Emote")
	_tree = AnimationTree.new()
	_tree.tree_root = bt
	_model.add_child(_tree)
	_tree.anim_player = _tree.get_path_to(ap)
	_tree.active = true

## The value for the state flags of a hotbar item ("weapon:rifle" -> 5, "tool:physgun" -> 12, anything else 0).
static func held_for_item(item: String) -> int:
	if item.begins_with("weapon:"):
		var i := HELD_KEYS.find(item.get_slice(":", 1))
		return i if i >= 1 and i <= MELEE_TO else 0
	if item.begins_with("tool:"):
		match item.get_slice(":", 1):
			"physgun": return 12
			"gravgun": return 13
		return 14
	return 0

static func is_melee(h: int) -> bool: return h >= MELEE_FROM and h <= MELEE_TO

func _build_weapon() -> void:
	if _weapon: _weapon.queue_free(); _weapon = null
	_muzzle = null
	if _motion: _motion.set_armed(false, GRIP_LEFT)
	if held <= 0 or held >= HELD_KEYS.size(): return
	var slot := _skel.get_node_or_null("handslot_r")
	if slot == null: return
	var path := "res://assets/weapons/view/%s.glb" % HELD_KEYS[held]
	if not ResourceLoader.exists(path): return
	_weapon = Node3D.new()
	var m: Node3D = (load(path) as PackedScene).instantiate()
	var small := held == 1 or held == 9   # the blaster and the knife are tiny in the rig's hand
	if _human:
		# The hand slot of a human has +Y along the barrel and -Z up; the models point along -Z with +Y up and are in metres.
		m.basis = Basis(Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, -1, 0))
	else:
		# In the raised-arm aiming pose the hand slot's forward is +X (turned 30 degrees outward); with the arm hanging
		# (melee, grenade) it is +Y and the slot's -X is up.
		if is_melee(held) or held == GRENADE: m.basis = Basis(Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, -1, 0))
		else: m.basis = Basis(Vector3.UP, deg_to_rad(-60.0))
		m.basis = m.basis * Basis.from_scale(Vector3.ONE * HAND_SCALE * (1.7 if small else 1.0))
	_weapon.add_child(m)
	_muzzle = Marker3D.new()
	var mz := m.find_child("Muzzle", true, false) as Node3D
	if mz != null: mz.add_child(_muzzle)
	else: _weapon.add_child(_muzzle)
	slot.add_child(_weapon)
	_muzzle_bone = _skel.find_bone((slot as BoneAttachment3D).bone_name) if slot is BoneAttachment3D else -1
	_muzzle_local = _weapon.transform * m.transform * (mz.transform if mz != null else Transform3D.IDENTITY)
	var barrel := (m.basis * Vector3(0, 0, -1)).normalized(); var up := (m.basis * Vector3(0, 1, 0)).normalized()
	if _mod: _mod.barrel = barrel
	if _motion:
		var on := not is_melee(held) and held != GRENADE
		_motion.set_armed(on, GRIP_LEFT)
		if on: _motion.set_hold(held, barrel, up, absf(mz.position.z) if mz != null else 0.3)

var _view := {}

## Draws a look from WardrobeHub.view(): body, sliders, movement style, accessories and colours. `detail` is 0 near, 1 mid, 2 far.
## A far look is built with fewer, simpler parts; the build only changes after the distance has stayed the same for a second.
func set_view(view: Dictionary, detail: int) -> void:
	_detail = detail
	_apply_rate()
	var o: Outfit = view.outfit
	var want := clampi(detail, 0, 2) if o.body >= HumanChar.FIRST else (2 if detail >= 2 else 0)
	if want != _lod_want: _lod_want = want; _lod_since = Time.get_ticks_msec()
	var lod := _lod
	if want != _lod and (_model == null or Time.get_ticks_msec() - _lod_since > 1000): lod = want
	var key := "%s|%d" % [view.key, lod]
	if key == look_key and _model != null: return
	if _model != null and not _take_build_slot(): return    ## too many characters were rebuilt this frame; the caller asks again a moment later
	_view = view
	look_key = key
	_install(WardrobeSource.to_x1(o, view.team_color), o, lod)

static var _slot_frame := -1
static var _slot_used := 0
const BUILDS_PER_FRAME := 1

## A frame builds at most BUILDS_PER_FRAME looks, so sixteen new looks arriving together spread over a few frames instead of one long one.
static func _take_build_slot() -> bool:
	var f := Engine.get_process_frames()
	if f != _slot_frame: _slot_frame = f; _slot_used = 0
	if _slot_used >= BUILDS_PER_FRAME: return false
	_slot_used += 1
	return true

## Number of accessories drawn right now (tests and statistics).
func accessories_drawn() -> int: return (_x1.get("acc", []) as Array).size() if _model and _model.visible else 0

func set_held(kind: int) -> void:
	if kind == held: return
	held = kind
	if _skel: _build_weapon()

## `icon` (a Palette icon name) puts a small shape above the name, so a team is never told by colour alone.
func set_label(text: String, color: Color, icon := "") -> void:
	_tag.text = text; _tag.modulate = color; _tag.outline_modulate = Color(0, 0, 0, 0.85)
	var tex := Palette.texture(icon) if icon != "" else null
	if tex == null:
		if _mark != null: _mark.visible = false
		return
	if _mark == null:
		_mark = Sprite3D.new(); _mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED; _mark.pixel_size = 0.0065
		_mark.no_depth_test = true; _mark.render_priority = 5; _mark.shaded = false; _mark.position.y = 2.3
		add_child(_mark)
	_mark.texture = tex; _mark.modulate = Color(color.r, color.g, color.b, tag_alpha); _mark.visible = _tag.visible

func set_disguise(prop_id: String) -> void:
	if prop_id == _prop_id: return
	_prop_id = prop_id
	_apply_disguise()

func _apply_disguise() -> void:
	if _prop: _prop.queue_free(); _prop = null
	if _model: _model.visible = _prop_id == ""
	_tag.visible = _prop_id == ""
	if _prop_id != "" and Registry.has_prop(_prop_id):
		_prop = Registry.prop_visual(_prop_id)
		_prop.position.y = Registry.prop_size(_prop_id).y * 0.5
		add_child(_prop)

## World position of the muzzle (falls back to chest height in front of the body).
func muzzle_global() -> Vector3:
	if _muzzle_bone >= 0 and _weapon != null and _skel.is_inside_tree():
		return (_skel.global_transform * (_skel.get_bone_global_pose(_muzzle_bone) * _muzzle_local)).origin
	if _muzzle and _muzzle.is_inside_tree(): return _muzzle.global_position
	return global_position + global_transform.basis * Vector3(0.2, 1.3, -0.6)

## Points the held tool at a world position for the next `secs` (a beam's end, the prop it holds) instead of along the view; the view takes over again afterwards.
func aim_at(p: Vector3, secs := 0.4) -> void:
	aim_point = p; _aim_until = Time.get_ticks_msec() + int(secs * 1000.0)

## An event (a shot, a hit, a throw) shows at the next frame for near and mid bodies: ONE pose update is due at once, the rest stays at the rate of the level (a body that
## fires three times a second must not turn into a full-rate one: far bodies were four times dearer in a fight than idle ones). A far body (35 m and more, a few dozen
## pixels, 8 Hz) shows the event at its next update, at most 125 ms later; the recoil and the one-shot clips are still there then.
func _wake() -> void:
	if _detail <= 1 and _acc >= 0.5 * _interval(): _force_tick = true   # not when the regular update is due within half an interval anyway: rapid fire stays near the rate of its level

## The attack or throw animation of whatever is held: a chop for melee, a throw for the grenade, else the ranged shot.
func shoot() -> void:
	_wake()
	if _motion:
		if not is_melee(held) and held != GRENADE: _motion.shoot()   # swings and throws come as PMsg.ACT (see act())
		return
	if _tree == null: return
	if is_melee(held): _act.animation = "1H_Melee_Attack_Chop"
	elif held == GRENADE: _act.animation = "Throw"
	else: _act.animation = "1H_Ranged_Shoot"
	if not _ap.has_animation(_act.animation): _act.animation = "1H_Ranged_Shoot"   # the adult builds have no chop or throw clip
	_tree.set("parameters/Shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

## A hit. `code` (humans): -1 unknown, else the octant it came from (bits 0-2), heavy (bit 3), head (bit 4).
func hurt(code := -1) -> void:
	_wake()
	if _motion:
		if code < 0 and _motion.hit_recent(): return
		_motion.hurt(code); return
	if _tree and _state != "dead": _tree.set("parameters/Hit/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

## Plays emote `i` of EmoteAnims.LIST: a short arm clip, or (sit, lie) a pose that holds until `stop_emote`.
func play_emote(i: int) -> void:
	if EmoteAnims.is_hold(i): emote_pose = str(EmoteAnims.LIST[i].id); return
	emote_pose = ""
	if _tree == null or not EmoteAnims.has_clip(i) or not _ap.has_animation(EmoteAnims.anim_name(i)): return
	_emote_anim.animation = EmoteAnims.anim_name(i)
	_tree.set("parameters/Emote/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func stop_emote() -> void:
	emote_pose = ""
	if _tree != null: _tree.set("parameters/Emote/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)

## Plays a one-shot action of the humans: HumanMotion.ACT_RELOAD, ACT_MELEE (arg 1 = sword), ACT_THROW, ACT_INTERACT, ACT_HIT (arg = hurt code).
func act(kind: int, arg := 0) -> void:
	if _motion == null: return
	_wake()
	match kind:
		HumanMotion.ACT_RELOAD: _motion.reload()
		HumanMotion.ACT_MELEE: _motion.melee(arg == 1)
		HumanMotion.ACT_THROW: _motion.throw_item()
		HumanMotion.ACT_INTERACT: _motion.interact()
		HumanMotion.ACT_HIT: _motion.hurt(arg)

## Ends a one-shot action early (only ACT_RELOAD so far), on this body only: nothing is sent.
func stop_act(kind: int) -> void:
	if _motion != null and kind == HumanMotion.ACT_RELOAD: _motion.stop_reload()

## Pose updates per detail level: every frame near, 20 Hz at mid and 8 Hz far. The animation tree is advanced by hand (HumanMotion makes it manual),
## then the pose modifiers (twist, aim, lean, hand IK) are applied. Far avatars skip them unless something is in the hand (then the arms but no fingers: mid ones skip the fingers too), because a gun
## that does not point along the aim, or a muzzle a metre off, is seen from afar as well, but a bare far body gains nothing from them.
func _apply_rate() -> void:
	if _motion == null: return
	_motion.pose.active = _detail < 2 or _weapon != null
	_motion.pose.lod = _detail

## Seconds between pose updates: every frame within 4 m, then 30 Hz to 8 m, 20 Hz at near detail further out, 15 Hz mid, 8 Hz far.
## What is not updated is held for those frames only: the blend continues from where it was by the time that passed.
func _interval() -> float:
	if _detail >= 2: return 0.125
	if _detail == 1: return 0.0667
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null: return 0.0
	var d := cam.global_position.distance_to(global_position)
	return 0.0 if d < 4.0 else (0.0333 if d < 8.0 else 0.05)

func _update_human(dt: float, vel: Vector3, yaw: float, pitch: float, flags: int) -> void:
	rotation.y = yaw
	_emote_id = Emotes.of_flags(flags)
	_apply_rate()
	var beam := _aim_until > Time.get_ticks_msec() and _weapon != null   # a beam starts at the muzzle: no lag behind the hand at any distance (the few bodies that hold one are updated every frame)
	var iv := 0.0 if manual_clock or beam else _interval()
	_acc += dt
	if _acc < iv and not _force_tick:
		# a body is refreshed early when its state changes (once) or, with something in the hand, its aim moves (near and mid bodies): the muzzle and the barrel stay on the
		# view. A far body is a few dozen pixels and updated at 8 Hz: a shot or a turn does not make it dearer
		var moved := absf(wrapf(yaw - _tick_yaw, -PI, PI)) + absf(pitch - _tick_pitch) if _weapon != null and _detail <= 1 else 0.0
		if flags == _tick_flags and moved < (0.04 if _detail == 0 else 0.12) and _burst <= 0: return   # mid bodies: 7 degrees of aim
	if flags != _tick_flags: _burst = 6 if _detail == 0 else (2 if _detail == 1 else 0)   # a change of state is followed frame by frame for a moment, so the cross-fade is not stepped
	elif _burst > 0: _burst -= 1
	_tick_yaw = yaw; _tick_pitch = pitch; _tick_flags = flags
	_force_tick = false
	var d := _acc
	_acc = 0.0
	_motion.seat_drop = seat_drop
	_motion.weight = carry_load
	_motion.steer = steer_input; _motion.bars = steer_bars
	_track_ledge(d, yaw, flags)
	_motion.update(d, vel, yaw, pitch, flags, global_position.y if is_inside_tree() else position.y)
	if beam:   # pointing at a place: the beam's end, not the view
		var to := aim_point - muzzle_global()
		if to.length() > 0.5:
			to = to.normalized()
			_motion.pose.aim_pitch = asin(clampf(to.y, -1.0, 1.0)); _motion.pose.aim_yaw = wrapf(atan2(-to.x, -to.z) - yaw, -PI, PI)
	_skel.reset_bone_poses()   # bones without a track would keep last tick's twist
	_motion.tree.advance(d)
	_motion.pose.apply()
	aim_pitch = pitch
	_state = _motion.state
	var tag_at := Vector3(0.0, 2.0 - (0.4 if flags & PMsg.F_CROUCH != 0 else 0.0), 0.0)
	if _state == "lie": tag_at = Vector3(0.0, 0.8, 1.45)   # over the head of a body lying down
	_tag.position = _tag.position.lerp(tag_at, minf(1.0, d * 8.0))
	tag_alpha = move_toward(tag_alpha, tag_goal, d * 6.0)
	var shown := tag_alpha * _tag_near()
	_tag.modulate.a = shown; _tag.outline_modulate.a = 0.85 * shown
	_tag.visible = show_tag and flags & PMsg.F_ALIVE != 0 and _prop_id == "" and shown > 0.02
	if _mark != null:   # the team shape above the name (Palette icons), drawn like the tag
		_mark.visible = _tag.visible; _mark.modulate.a = shown; _mark.position.y = _tag.position.y + 0.3

## A pull-up (F_MANTLE with F_CLIMB): the ledge is looked up in the voxels (every client has them, so remote players' hands hold the real edge) and the hands are
## put on its edge, planted while the body rises past them, let go as the body comes over.
func _track_ledge(d: float, yaw: float, flags: int) -> void:
	var on := flags & PMsg.F_MANTLE != 0 and flags & PMsg.F_CLIMB != 0
	if not on:
		_mantle_t = -1.0; _motion.pose.ledge_w = 0.0
		return
	if _mantle_t < 0.0:
		_mantle_t = 0.0; _ledge = {}
		var w: World = Game.world
		if w != null and w.voxels != null:
			var f := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var le := Climb.find_ledge(w, global_position, f, 0.3)
			if not le.is_empty():
				var to: Vector3 = le.to
				var ax := Vector3(signf(f.x), 0.0, 0.0) if absf(f.x) > absf(f.z) else Vector3(0.0, 0.0, signf(f.z))   # the wall's normal faces the other way
				var edge := to - ax * 0.5 + ax * 0.1 + Vector3.UP * 0.02
				var side := ax.cross(Vector3.UP)
				_ledge = {"r": edge + side * 0.22, "l": edge - side * 0.22}
	_mantle_t += d
	var t := _mantle_t
	var wgt := smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.3, 0.46, t))
	if _ledge.is_empty(): wgt = 0.0
	else: _motion.pose.ledge_r = _ledge.r; _motion.pose.ledge_l = _ledge.l
	_motion.pose.ledge_w = wgt

## Drives the pose. `vel` is the world velocity, `flags` the PMsg state flags.
func update_motion(dt: float, vel: Vector3, yaw: float, pitch: float, flags: int) -> void:
	if _motion != null: _update_human(dt, vel, yaw, pitch, flags); return
	if _tree == null: return
	rotation.y = yaw
	var em := Emotes.of_flags(flags)
	if em != _emote_id:   # the id travels in the state flags: late joiners and replays get it too
		_emote_id = em
		var ci := Emotes.classic(em) if em != 0 else -1
		if ci >= 0: play_emote(ci)
		else: stop_emote()
	var alive := flags & PMsg.F_ALIVE != 0
	var seated := flags & PMsg.F_SEATED != 0
	var crouch := flags & PMsg.F_CROUCH != 0
	var local := Vector3(vel.x, 0.0, vel.z).rotated(Vector3.UP, -yaw)
	var spd := local.length()
	var state := "idle"
	var ref := 3.0
	if not alive: state = "dead"
	elif seated: state = "lie" if flags & PMsg.F_LIE != 0 else ("sit_floor" if flags & PMsg.F_SIT_FLOOR != 0 else "sit")
	elif flags & PMsg.F_CLIMB != 0: state = "climb"
	elif flags & PMsg.F_SWIM != 0: state = "swim" if spd > 0.4 else "tread"
	elif flags & PMsg.F_GROUND == 0: state = "air"
	elif spd > 0.4:
		var f := -local.z; var s := local.x
		if absf(s) > absf(f) * 1.2:
			state = "strafe_r" if s > 0.0 else "strafe_l"; ref = 6.0
		elif f < 0.0: state = "back"
		elif spd < 3.8 or crouch: state = "walk"
		else: state = "run"; ref = 6.5
	if alive and not seated and emote_pose != "" and state in ["idle", "walk", "back", "strafe_l", "strafe_r"]:   # emotes that hold (Emotes.classic)
		if emote_pose == "sit": state = "sit_floor"
		elif emote_pose == "lie": state = "lie"
	if state != _state:
		_state = state
		_tree.set("parameters/Loco/transition_request", state)
	_tree.set("parameters/Speed/scale", clampf(spd / ref, 0.6, 1.5) if state in ["walk", "run", "back", "strafe_l", "strafe_r"] else (0.55 if state == "swim" else (clampf(absf(vel.y) / Climb.UP_SPEED, 0.0, 1.2) if state == "climb" else 1.0)))
	var want_aim := 1.0 if held > 0 and not is_melee(held) and held != GRENADE and state not in ["dead", "sit", "sit_floor", "lie", "swim", "tread", "climb"] else 0.0
	_aim = move_toward(_aim, want_aim, dt * 6.0)
	_tree.set("parameters/Aim/blend_amount", _aim)
	aim_pitch = pitch
	_mod.pitch = pitch if alive and not seated else 0.0
	_mod.arm_w = _aim
	_squash = move_toward(_squash, 1.0 if crouch and alive else 0.0, dt * 8.0)
	_swim = move_toward(_swim, 1.0 if state in ["swim", "tread"] else 0.0, dt * 4.0)
	_lie = move_toward(_lie, 1.0 if state == "lie" else 0.0, dt * 3.0)
	if _model:
		_model.scale = Vector3(_base_scale.x, _base_scale.y * (1.0 - 0.22 * _squash), _base_scale.z)
		_model.rotation = Vector3(1.25 * _swim - (PI * 0.5) * _lie, PI, 0.0)   # lean forward into a crawl stroke at the surface, or lie on the back with the head behind
		_model.position.y = 0.62 * _swim + LIE_LIFT * _lie
	_tag.position = Vector3(0.0, 2.0 - 0.4 * _squash, 0.0).lerp(Vector3(0.0, 0.75, 1.5), _lie)   # over the head of a body lying down
	tag_alpha = move_toward(tag_alpha, tag_goal, dt * 6.0)
	var shown := tag_alpha * _tag_near()
	_tag.modulate.a = shown; _tag.outline_modulate.a = 0.85 * shown
	_tag.visible = show_tag and alive and _prop_id == "" and shown > 0.02
	if _mark != null:
		_mark.visible = _tag.visible; _mark.modulate.a = shown; _mark.position.y = _tag.position.y + 0.3
	# The tree is advanced here and the aim applied by hand (as for the humans), not at the end of the engine's frame, so that the skeleton (muzzle_global) is final when this
	# returns. Only bodies that are driven by update_motion do this (a preview that is never updated keeps the engine's own processing).
	if _tree.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
		_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for _i in 2: _skel.reset_bone_poses(); _tree.advance(0.02)   # the first evaluation of a tree gives the rest pose (a T)
	_skel.reset_bone_poses()
	_tree.advance(dt)
	_mod.apply()
