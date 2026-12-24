extends Node
## Humans test (Quaternius bodies): builds both sexes at all levels, nobody is undressed, budgets, skin tones, eyes, points, hand slots,
## clips on both bodies (feet on the floor, hands clear of the body), routing through CharBuilder and the Outfit codec.
## Run: ./gd run -- --no-ui --no-save --test=res://tests/h0_humans.gd
var fails := 0

func check(name: String, ok: bool, detail := "") -> void:
	if ok: print("[h0] ok   ", name, "  ", detail)
	else: fails += 1; print("[h0] FAIL ", name, "  ", detail)

func _x1(body: int, extra := {}) -> Dictionary:
	var o := {"body": body, "colors": [3, 14, 49, 28, 26, 56], "parts": {"hair": "hair_crop"}, "sliders": {}}
	o.merge(extra, true)
	return o

func _surfaces(n: Node3D) -> Dictionary:
	var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
	var out := {}
	for i in mi.mesh.get_surface_count():
		out[mi.mesh.surface_get_material(i).resource_name] = mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX].size() / 3
	return out

func _ready() -> void:
	_build_levels()
	_never_undressed()
	_skin()
	_points()
	_routing()
	_clips()
	_files()
	print("[test] ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)

func _build_levels() -> void:
	var want := {0: [9000, 18000], 1: [3000, 4600], 2: [500, 1100]}
	for body in [7, 8]:
		for lod in 3:
			var t0 := Time.get_ticks_usec()
			var n := CharBuilder.build(_x1(body), lod, true)
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			var tris := int(n.get_meta("tris"))
			check("body %d lod %d triangles in budget" % [body, lod], tris >= want[lod][0] and tris <= want[lod][1], "%d tris, built in %.1f ms" % [tris, ms])
			check("body %d lod %d is human, faces -Z" % [body, lod], n.has_meta("human") and absf(n.get_node("Rig").rotation.y - PI) < 0.001)
			check("body %d lod %d has skeleton of 79 bones and the clips" % [body, lod], (n.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D).get_bone_count() == 79 and (n.get_node("AnimationPlayer") as AnimationPlayer).has_animation("Walk_Loop"))
			n.free()
	var n := CharBuilder.build(_x1(7), 0, false)
	check("no animation player when not asked", n.get_node_or_null("AnimationPlayer") == null)
	n.free()

func _never_undressed() -> void:
	for body in [7, 8]:
		for parts in [{}, {"top": "nonsense", "bottom": {"id": "x"}}, {"hair": "hair_long"}]:
			var o := _x1(body); o["parts"] = parts
			var n := CharBuilder.build(o, 0, false)
			var s := _surfaces(n)
			var w := HumanChar.worn(CharBuilder.normalize(o))
			var ids := w.map(func(d): return d.id)
			check("body %d outfit %s is dressed" % [body, str(parts.keys())], "top_tee" in ids and "bot_work" in ids and "shoe_trainers" in ids and s.has("CharLook") == false and _cloth_tris(n) > 1500, str(ids) + " " + str(s))
			# the skin that is drawn holds only head, neck, forearms and hands: its triangles are far below the bare body
			var skin_tris: int = s.get("human_skin", 0)
			check("body %d skin surface leaves out the covered regions" % body, skin_tris > 0 and skin_tris < 8000, "skin %d tris" % skin_tris)
			n.free()
	# nothing under the default clothes may be left in the skin surface: no triangle of the skin lies inside all planes of a garment's cell
	var d := HumanChar._body("m")
	var mf := HumanChar.manifest()
	var hide := {}
	for id in ["top_tee", "bot_work", "shoe_trainers"]:
		var hs: Dictionary = (mf[id].hide as Dictionary).m
		for r: String in hs:
			if not hide.has(r): hide[r] = []
			(hide[r] as Array).append_array(hs[r])
	var skin: Dictionary = HumanChar._skin_arrays(d, "m", 0, hide, "t")
	var bare: Dictionary = HumanChar._skin_arrays(d, "m", 0, {}, "bare")
	check("skin surface leaves out what is under the clothes", (skin.idx as PackedInt32Array).size() > 0 and (skin.idx as PackedInt32Array).size() < (bare.idx as PackedInt32Array).size() * 0.62, "%d of %d" % [(skin.idx as PackedInt32Array).size() / 3, (bare.idx as PackedInt32Array).size() / 3])

func _cloth_tris(n: Node3D) -> int:
	var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
	for i in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(i) == CharLook.material(): return mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX].size() / 3
	return 0

func _skin() -> void:
	var tones := {}
	for i in Wardrobe.SKIN_COUNT:
		var n := CharBuilder.build(_x1(7, {"colors": [i, 14, 49, 28, 26, 56]}), 2, false)
		var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
		var m := mi.mesh.surface_get_material(0) as ShaderMaterial
		tones[(m.get_shader_parameter("tone") as Color).to_html(false)] = true
		n.free()
	check("%d skin tones through one shader colour" % tones.size(), tones.size() >= 8 and tones.size() == Wardrobe.SKIN_COUNT)
	var e := HumanLook.eyes()
	check("eyes have colour and normal maps", e.get_shader_parameter("albedo_tex") != null and e.get_shader_parameter("normal_map") != null)
	var n := CharBuilder.build(_x1(8), 0, false)
	var s := _surfaces(n)
	check("eyes, hair and brows are drawn near", s.has("human_eyes") and s.get("human_hair", 0) > 600, str(s))
	var m := (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D)
	check("plain-body morph target exists", m.find_blend_shape_by_name("plain") == 0)
	n.free()

func _points() -> void:
	for body in [7, 8]:
		var n := CharBuilder.build(_x1(body), 0, false)
		var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
		var ok := true
		for p: String in Wardrobe.POINTS:
			if sk.find_bone("wp_" + p) < 0: ok = false
		check("body %d has all 12 attachment points" % body, ok)
		var g := HumanChar._globals(HumanChar._body(HumanChar.sex_of(body)), HumanChar._body(HumanChar.sex_of(body)).rest)
		var d := HumanChar._body(HumanChar.sex_of(body))
		var top := (g[d.index["wp_head_top"]] as Transform3D).origin
		var head := (g[d.index["Head"]] as Transform3D).origin
		check("body %d head_top is above the head joint (%.2f m)" % [body, top.y], top.y > head.y + 0.1 and top.y < 2.0)
		check("body %d has hand slots as attachments" % body, sk.get_node_or_null("handslot_r") is BoneAttachment3D and sk.get_node_or_null("handslot_l") is BoneAttachment3D)
		# the head: 1.8 m after scaling for the man
		var tall := top.y * float((n as Node3D).scale.y)
		check("body %d stands %.2f m tall (man 1.8, woman about 1.75)" % [body, tall], absf(tall - (1.8 if body == 7 else 1.75)) < 0.03)
		n.free()
	# an accessory (hard hat) goes on the head point
	var o := _x1(8, {"acc": [{"id": "head_hardhat", "point": "head_top"}]})
	var n := CharBuilder.build(o, 0, false)
	check("an accessory is drawn on a human", _cloth_tris(n) > _cloth_tris(CharBuilder.build(_x1(8), 0, false)))
	n.free()

func _routing() -> void:
	for body in [7, 8]:
		var oc := Outfit.default_for(body)
		var back := Outfit.from_bytes(oc.to_bytes())
		check("outfit body %d round trips" % body, back != null and back.body == body and back.same(oc))
		var x1 := WardrobeSource.to_x1(oc)
		check("outfit body %d maps to builder body %d" % [body, body], int(x1.body) == body)
		var o2 := WardrobeSource.from_x1(x1)
		check("builder dictionary maps back", o2 != null and o2.body == body)
		check("default outfit has a hair choice", int(oc.parts[1].id) != 0)
	check("body names list the humans", Wardrobe.BODY_NAMES[7] == "Man" and Wardrobe.BODY_NAMES[8] == "Woman")
	# the old bodies still go their own way
	var k := CharBuilder.build({"body": 0}, 0, false)
	check("build A still builds", k != null and not k.has_meta("human"))
	k.free()

## Poses a skeleton from a clip without the scene tree; returns [min foot joint height, max, min hand distance to the body axis].
func _eval(sex: String, clip: String) -> Array:
	var d := HumanChar._body(sex)
	var a := HumanChar.library(sex).get_animation(clip)
	var lo := 1e9; var hi := -1e9; var hand := 1e9; var low_any := 1e9
	var feet := ["foot_l", "foot_r", "ball_l", "ball_r"]
	var steps := int(ceil(a.length * 30.0))
	for k in steps + 1:
		var t := minf(k / 30.0, a.length)
		var pose: Array = d.rest.duplicate()
		for tr in a.get_track_count():
			var bi := int(d.index.get(String(a.track_get_path(tr)).get_slice(":", 1), -1))
			if bi < 0: continue
			var cur := pose[bi] as Transform3D
			if a.track_get_type(tr) == Animation.TYPE_ROTATION_3D: pose[bi] = Transform3D(Basis(a.rotation_track_interpolate(tr, t)), cur.origin)
			elif a.track_get_type(tr) == Animation.TYPE_POSITION_3D: pose[bi] = Transform3D(cur.basis, a.position_track_interpolate(tr, t))
		var g := HumanChar._globals(d, pose)
		var m := 1e9
		for f: String in feet: m = minf(m, (g[d.index[f]] as Transform3D).origin.y)
		lo = minf(lo, m); hi = maxf(hi, m)
		var pel := (g[d.index["pelvis"]] as Transform3D).origin
		for h in ["hand_l", "hand_r"]:
			var ho := (g[d.index[h]] as Transform3D).origin
			hand = minf(hand, Vector2(ho.x - pel.x, ho.z - pel.z).length())
		for b in ["head", "Head", "hand_l", "hand_r", "pelvis", "spine_03"]:
			if d.index.has(b): low_any = minf(low_any, (g[d.index[b]] as Transform3D).origin.y)
	return [lo, hi, hand, low_any]

func _clips() -> void:
	var rest := {}
	for sex in ["m", "f"]:
		var d := HumanChar._body(sex)
		var g := HumanChar._globals(d, d.rest)
		rest[sex] = minf((g[d.index["ball_l"]] as Transform3D).origin.y, (g[d.index["foot_l"]] as Transform3D).origin.y)
	for sex in ["m", "f"]:
		for state: String in ["idle", "walk", "run", "sprint", "back", "crouch", "crouch_walk", "strafe_l", "sit", "air"]:
			var clip: String = HumanChar.STATES[state]
			check("%s has clip %s" % [sex, clip], HumanChar.library(sex).has_animation(clip))
		for clip: String in ["Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Crouch_Idle_Loop", "Crouch_Fwd_Loop", "Pistol_Idle_Loop", "Pistol_Aim_Neutral", "Hit_Chest"]:
			var r := _eval(sex, clip)
			var lowest: float = r[0] - float(rest[sex])
			var tol := 0.04 if clip.begins_with("Crouch") else 0.03   # the crouch clips keep the heels about 2.5 cm up on the man, 3.5 on the woman
			check("%s %-18s feet reach the floor within %d cm (lowest joint %+.3f, highest %+.3f)" % [sex, clip, int(tol * 100), lowest, r[1] - float(rest[sex])], absf(lowest) < tol)
			check("%s %-18s hands stay clear of the pelvis (%.2f m)" % [sex, clip, r[2]], r[2] > 0.12)
		var rs := _eval(sex, "Death01")
		check("%s Death01 stays above the floor (%.3f)" % [sex, rs[3]], rs[3] > -0.03)
	var looped := true
	for clip in ["Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Crouch_Idle_Loop", "Crouch_Fwd_Loop", "Jump_Loop", "Sitting_Idle_Loop", "Pistol_Idle_Loop", "Swim_Fwd_Loop", "Zombie_Walk_Fwd_Loop"]:
		if HumanChar.library("m").get_animation(clip).loop_mode != Animation.LOOP_LINEAR: looped = false; print("  not looping: ", clip)
	for clip in ["Death01", "Hit_Chest", "Pistol_Shoot", "Roll"]:
		if HumanChar.library("m").get_animation(clip).loop_mode != Animation.LOOP_NONE: looped = false; print("  looping: ", clip)
	check("loops are flagged correctly", looped)
	check("85 pack clips + %d baked gait clips + Surf_Loop and Fly_Loop in each library" % HumanMotion.GAIT_N, HumanChar.library("m").get_animation_list().size() == 85 + HumanMotion.GAIT_N + 2 and HumanChar.library("f").get_animation_list().size() == 85 + HumanMotion.GAIT_N + 2)
	check("library files are small", FileAccess.get_file_as_bytes("res://assets/humans/anims_m.res").size() < 1000000)

func _files() -> void:
	var mf := HumanChar.manifest()
	var ok := true
	for id: String in mf:
		for sex in ["m", "f"]:
			for lod in 3:
				if (HumanChar._garment(id, sex, lod).get("v", PackedVector3Array()) as PackedVector3Array).is_empty(): ok = false; print("  missing garment ", id, sex, lod)
	check("every registered garment exists for both bodies at three levels", ok and mf.size() >= 3)
	var hair_ok := true
	for style in ["crop", "side", "swept", "curls", "bun", "ponytail", "braids", "afro", "buzz", "long", "beard"]:
		if HumanChar._hair(style, "m", 0).is_empty(): hair_ok = false; print("  missing hair ", style)
	for style in ["crop", "side", "swept", "curls", "bun", "ponytail", "braids", "afro", "buzz", "long"]:
		if HumanChar._hair(style, "f", 0).is_empty(): hair_ok = false; print("  missing hair ", style)
	check("all ten hair styles load for both bodies (and the beard)", hair_ok)
	var cat := HumanChar.catalog()
	var mapped := true
	for id: String in WardrobeCatalog.ids("hair"):
		if not (cat.hair as Dictionary).has(id): mapped = false; print("  hair without human style: ", id)
	check("every catalogue hair maps to a human style", mapped)
