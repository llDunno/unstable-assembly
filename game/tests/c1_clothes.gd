extends Node
## Clothes, hair, faces and presets of the human characters (team C1):
##   ./gd run -- --no-ui --no-save --test=res://tests/c1_clothes.gd
## Every built-in wearable of docs/WARDROBE.md exists for both bodies and all levels of detail, stays inside the triangle budget in any combination,
## holds in extreme poses (no stretched triangles), faces differ, hats sit on every hairstyle, the eight presets build and survive the outfit codec.
var failed := 0

func check(label: String, ok: bool, detail := "") -> void:
	print("[c1] %s %s %s" % ["ok  " if ok else "FAIL", label, detail])
	if not ok: failed += 1

func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func(): print("[c1] timeout"); get_tree().quit(1))
	_catalogue()
	_hair_and_hats()
	_faces()
	_budgets()
	_presets()
	_default_looks()
	_accessories()
	_poses()
	print("[test] %s" % ("PASS" if failed == 0 else "FAIL %d" % failed))
	get_tree().quit(1 if failed > 0 else 0)

func _x1(body: int, parts := {}, acc := [], cols := [3, 14, 49, 28, 26, 56]) -> Dictionary:
	return CharBuilder.normalize({"body": body, "colors": cols, "parts": parts, "sliders": {}, "acc": acc})

func _catalogue() -> void:
	var mf := HumanChar.manifest()
	var want := {"top": 8, "bottom": 6, "shoes": 5, "gloves": 3, "outerwear": 4}
	var got := {}
	var all_ok := true
	for slot: String in want:
		var ids := WardrobeCatalog.ids(slot)
		got[slot] = 0
		for id: String in ids:
			if not mf.has(id) or str(mf[id].slot) != slot:
				all_ok = false
				print("  no garment for ", id)
				continue
			got[slot] += 1
			for sex in ["m", "f"]:
				for lod in 3:
					if (HumanChar._garment(id, sex, lod).get("v", PackedVector3Array()) as PackedVector3Array).size() < 40:
						all_ok = false; print("  empty ", id, sex, lod)
				if not (mf[id].get("hide", {}) as Dictionary).has(sex) and id != "shoe_sandals":
					all_ok = false; print("  no hide planes ", id, sex)
	check("every built-in top, bottom, shoe, glove and outerwear of the wardrobe is a garment for both bodies at three levels (%s)" % str(got), all_ok and got == want)
	# every garment is worn when asked for, and replaces the default
	var worn_ok := true
	for slot: String in want:
		for id: String in WardrobeCatalog.ids(slot):
			var w := HumanChar.worn(_x1(7, {slot: {"id": id}}))
			var ids: Array = w.map(func(d): return d.id)
			if not id in ids: worn_ok = false; print("  not worn: ", id)
	check("each garment is worn when the outfit names it", worn_ok)
	# colour regions and patterns reach the cloth: three region colours give three colours in the mesh
	var o := _x1(7, {"top": {"id": "top_work_shirt", "c": [32, 49, 40]}})
	var n := CharBuilder.build(o, 0, false)
	var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
	var cols := {}
	for s in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(s) == CharLook.material():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			for c: Color in arr[Mesh.ARRAY_COLOR]: cols[c.to_html(false)] = 1
	n.free()
	check("three colour regions show as different colours in the cloth", cols.size() >= 3, str(cols.size()))
	var pat0 := _cloth_signature(_x1(7, {"top": {"id": "top_tee", "pat": 0}}))
	var pat9 := _cloth_signature(_x1(7, {"top": {"id": "top_tee", "pat": 9}}))
	check("a pattern changes the cloth", pat0 != pat9)

func _cloth_signature(o: Dictionary) -> int:
	var n := CharBuilder.build(o, 0, false)
	var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
	var h := 0
	for s in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(s) == CharLook.material():
			for u: Vector2 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV]: h = (h * 31 + int(u.x * 1000.0) * 7 + int(u.y * 1000.0)) & 0x7fffffff
	n.free()
	return h

func _hair_and_hats() -> void:
	var cat := HumanChar.catalog()
	var ok := true
	var maxt := 0
	var tops := {}
	for id: String in WardrobeCatalog.ids("hair"):
		var style := str(((cat.hair as Dictionary)[id] as Dictionary).get("m", ""))
		for sex in ["m", "f"]:
			var st := str(((cat.hair as Dictionary)[id] as Dictionary).get(sex, ""))
			for lod in 3:
				for hat in [false, true]:
					var h := HumanChar._hair(st, sex, lod, hat)
					if h.is_empty(): ok = false; print("  no hair ", id, sex, lod, hat)
					elif lod == 0: maxt = maxi(maxt, (h.idx as PackedInt32Array).size() / 3)
			var hh := HumanChar._hair(st, sex, 0, true)
			var top := -1.0
			for p: Vector3 in hh.v: top = maxf(top, p.y)
			tops[id + sex] = top
	check("ten hair styles for both bodies, three levels, with and without a hat (largest %d triangles)" % maxt, ok and maxt <= 3400)
	# under a hat nothing of the hair rises above the head
	var head_top := {"m": 1.8101, "f": 1.7666}
	var low := true
	for k: String in tops:
		var sex := k.right(1)
		if float(tops[k]) > float(head_top[sex]) + 0.016: low = false; print("  hair too high under a hat: ", k, tops[k])
	check("hair under a hat stays inside the hat (no volume above the head)", low)
	# a hat on every hairstyle: the built character has the hat variant of the hair (fewer triangles on top)
	var vol_ok := true
	for id: String in ["hair_afro", "hair_bun", "hair_curls", "hair_swept", "hair_side"]:
		for sex in ["m", "f"]:
			var st := str(((cat.hair as Dictionary)[id] as Dictionary)[sex])
			var a := HumanChar._hair(st, sex, 0, false)
			var b := HumanChar._hair(st, sex, 0, true)
			var ta := -1.0; var tb := -1.0
			for p: Vector3 in a.v: ta = maxf(ta, p.y)
			for p: Vector3 in b.v: tb = maxf(tb, p.y)
			if not (tb < ta - 0.01 or ta < float(head_top[sex]) + 0.02): vol_ok = false; print("  hat variant not lower: ", id, sex, ta, tb)
	check("the hat variant of the high hairstyles is lower than the free one", vol_ok)
	var built := true
	for hat_id in ["head_hardhat", "head_beanie", "head_cap", "head_bucket", "head_widebrim", "head_cone", "head_headlamp", "head_welding"]:
		for hid: String in WardrobeCatalog.ids("hair"):
			var n := CharBuilder.build(_x1(7 if hid.hash() % 2 == 0 else 8, {"hair": hid}, [{"id": hat_id, "point": "head_top"}]), 0, false)
			if int(n.get_meta("tris")) > 20000: built = false
			n.free()
	check("every hat builds with every hairstyle within budget", built)

func _faces() -> void:
	var ids := ["face_neutral", "face_wry", "face_tired", "face_grin", "face_stern", "face_scarred"]
	for sex in ["m", "f"]:
		var body := 7 if sex == "m" else 8
		var sigs := {}
		var ok := true
		for fid in ids:
			var o := _x1(body, {"face": fid})
			var f := HumanChar.face_of(o, sex)
			if f.is_empty() or str(f.id) != fid: ok = false; print("  no face ", fid); continue
			if not ResourceLoader.exists(HumanChar.DIR + "tex/" + str(f.overlay)) and not ResourceLoader.exists(HumanChar.DIR + str(f.overlay)): ok = false; print("  no overlay ", f.overlay)
			# a signature: warped head vertices, eye colour, beard, overlay name
			var d := HumanChar._body(sex)
			var hp: Dictionary = (d.lods[0] as Dictionary)["reg_head"]
			var w := HumanChar._warp(hp.v, f)
			var h := 0
			for i in range(0, w.size(), 7): h = (h * 31 + int(w[i].x * 20000.0) + int(w[i].y * 20000.0) + int(w[i].z * 20000.0)) & 0x7fffffff
			sigs[fid] = "%d|%s|%s|%s" % [h, f.eyes.to_html(false), f.beard, f.overlay]
			var n := CharBuilder.build(o, 0, false)
			n.free()
		var distinct := {}
		for k: String in sigs: distinct[sigs[k]] = 1
		check("%s: six faces, each with its own shape, eyes and overlay" % sex, ok and sigs.size() == 6 and distinct.size() == 6)
		# the faces differ in shape by at least 2 mm somewhere on the head (clearly different, not only recoloured)
		var d := HumanChar._body(sex)
		var hp: Dictionary = (d.lods[0] as Dictionary)["reg_head"]
		var base := HumanChar._warp(hp.v, HumanChar.face_of(_x1(body, {"face": "face_neutral"}), sex))
		var moved := 0
		for fid in ids.slice(1):
			var w := HumanChar._warp(hp.v, HumanChar.face_of(_x1(body, {"face": fid}), sex))
			var mx := 0.0
			for i in w.size(): mx = maxf(mx, (w[i] - base[i]).length())
			if mx > 0.004: moved += 1
		check("%s: the five other faces move the head's shape by more than 4 mm" % sex, moved == 5, str(moved))

func _stress_outfit(rng: RandomNumberGenerator, body: int) -> Dictionary:
	var parts := {}
	for slot in ["top", "bottom", "shoes", "gloves", "outerwear", "hair", "face"]:
		var ids := WardrobeCatalog.ids(slot)
		if slot in ["gloves", "outerwear"] and rng.randf() < 0.3: continue
		parts[slot] = {"id": ids[rng.randi() % ids.size()]}
	var acc := []
	for _i in rng.randi_range(0, 4):
		var all := WardrobeCatalog.all_ids()
		var id: String = all[rng.randi() % all.size()]
		if str(WardrobeCatalog.item(id).get("slot", "")) != "accessory": continue
		acc.append({"id": id, "point": WardrobeCatalog.points_of(id)[0]})
	return _x1(body, parts, acc, [rng.randi() % 12, 12 + rng.randi() % 12, 24 + rng.randi() % 40, 24 + rng.randi() % 40, 24 + rng.randi() % 40, 56])

func _budgets() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 20260101
	var worst := [0, 0, 0]
	var slow := 0.0
	var ok := true
	for i in 60:
		var o := _stress_outfit(rng, 7 + (i % 2))
		for lod in 3:
			var t0 := Time.get_ticks_usec()
			var n := CharBuilder.build(o, lod, false)
			slow = maxf(slow, (Time.get_ticks_usec() - t0) / 1000.0)
			var t := int(n.get_meta("tris"))
			worst[lod] = maxi(worst[lod], t)
			if t > int(HumanChar.BUDGET[lod]): ok = false; print("  over budget: ", i, " lod ", lod, " ", t)
			n.free()
	check("60 random outfits (any garments, hair, face, accessories) stay inside 20,000 / 5,000 / 1,300 triangles", ok, "worst %s, slowest build %.0f ms" % [str(worst), slow])
	# the heaviest thing a player can put on: long hair, hoodie, jacket, cargo trousers, work boots, gloves, several accessories
	var heavy := _x1(8, {"hair": "hair_long", "top": "top_hoodie", "bottom": "bot_cargo", "shoes": "shoe_wellies", "gloves": "glove_rubber", "outerwear": "out_rain", "face": "face_stern"},
		[{"id": "head_beanie", "point": "head_top"}, {"id": "back_toolbox", "point": "back"}, {"id": "waist_belt", "point": "waist_front"}, {"id": "chest_rig", "point": "chest"}])
	var tr := []
	for lod in 3:
		var n := CharBuilder.build(heavy, lod, false)
		tr.append(int(n.get_meta("tris")))
		n.free()
	check("the heaviest outfit is inside the budget at every level", tr[0] <= 20000 and tr[1] <= 5000 and tr[2] <= 1300, str(tr))
	# a default dressed character costs far less than the budget
	var d0 := CharBuilder.build(_x1(7), 0, false)
	var t_def := int(d0.get_meta("tris"))
	d0.free()
	check("the plain default character is about 17,000 triangles", t_def < 18500, str(t_def))

## Players without a look of their own (not arrived yet, hidden by the viewer) are drawn as one of the human presets, never as a classic body and never undressed.
func _default_looks() -> void:
	var bodies := {}
	var ok := true
	var seen := {}
	for peer in range(1, 40):
		var o := WardrobeHub.default_look(peer)
		if o == null or o.body < HumanChar.FIRST: ok = false; continue
		bodies[o.body] = 1
		seen[o.to_text()] = 1
		var n := CharBuilder.build(CharBuilder.normalize(WardrobeSource.to_x1(o)), 0, false)
		var wear := HumanChar.worn(CharBuilder.normalize(WardrobeSource.to_x1(o)))
		var slots := {}
		for w: Dictionary in wear: slots[w.slot] = true
		if not (slots.has("top") and slots.has("bottom") and slots.has("shoes")): ok = false; print("  peer ", peer, " is not dressed")
		n.free()
	check("39 players without a look get human presets, both bodies, many different looks, always dressed (top, bottom, shoes)", ok and bodies.size() == 2 and seen.size() >= 12, "%d looks" % seen.size())
	check("a default look is the same for the same player on every client", WardrobeHub.default_look(7).to_text() == WardrobeHub.default_look(7).to_text())

func _presets() -> void:
	var pre := HumanChar.presets()
	check("eight preset outfits", pre.size() == 8)
	var ok := true
	var names := {}
	var bodies := {}
	for p: Dictionary in pre:
		names[p.name] = 1
		bodies[p.body] = 1
		var o := WardrobeSource.from_x1(p)
		if o == null: ok = false; print("  preset did not convert: ", p.name); continue
		var bytes := o.to_bytes()
		var back := Outfit.from_bytes(bytes)
		if bytes.size() > Outfit.MAX_BYTES or back == null or not back.same(o): ok = false; print("  codec ", p.name, bytes.size())
		for lod in 3:
			var n := CharBuilder.build(CharBuilder.normalize(WardrobeSource.to_x1(o)), lod, false)
			if int(n.get_meta("tris")) > int(HumanChar.BUDGET[lod]): ok = false; print("  over budget ", p.name, lod, " ", n.get_meta("tris"), " > ", HumanChar.BUDGET[lod])
			n.free()
	check("each preset converts to the wardrobe outfit, survives its binary codec (at most 512 bytes) and builds inside the budget", ok)
	check("the presets have eight different names, men and women", names.size() == 8 and bodies.size() == 2)
	var listed := false
	for e: Dictionary in WardrobeSource.presets(): if e.name == "Site foreman": listed = true
	check("the wardrobe lists the presets", listed)
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var s := HumanChar.shuffle(rng)
	check("a shuffled preset (for bots) is a valid outfit", WardrobeSource.from_x1(s) != null and int(s.body) >= HumanChar.FIRST)

func _accessories() -> void:
	# items sit where they belong on both bodies: measured on the built geometry (rest pose, model space of the body arrays)
	var res := {}
	for body in [7, 8]:
		var sex := HumanChar.sex_of(body)
		var d := HumanChar._body(sex)
		var lm: Dictionary = HumanChar._lm.get(sex, {})
		if lm.is_empty(): HumanChar.face_of(_x1(body), sex); lm = HumanChar._lm[sex]
		var head_top := (lm["skull_top"] as Vector3).y
		var eye_y := (lm["eye_l"] as Vector3).y
		for id: String in ["head_hardhat", "head_beanie", "head_cap", "head_bucket", "head_widebrim"]:
			var g := _item_box(id, "head_top", d)
			var ok: bool = g.position.y + g.size.y < head_top + 0.1 and g.position.y > eye_y - 0.01 and g.position.y + g.size.y > head_top - 0.01
			res["%s %d" % [id, body]] = ok
		for id: String in ["face_glasses", "face_goggles"]:
			var g := _item_box(id, "face", d)
			res["%s %d" % [id, body]] = absf(g.position.y + g.size.y * 0.5 - eye_y) < 0.03
		var g2 := _item_box("neck_headphones", "neck", d)
		res["headphones %d" % body] = g2.position.y + g2.size.y > eye_y - 0.02 and g2.position.y < eye_y
		var g3 := _item_box("back_pack", "back", d)
		res["pack %d" % body] = g3.position.y + g3.size.y < (lm["skull_top"] as Vector3).y - 0.2 and g3.position.y > 0.95 and g3.position.z < -0.03
		var g4 := _item_box("waist_belt", "waist_front", d)
		res["belt %d" % body] = g4.position.y > 0.85 and g4.position.y + g4.size.y < 1.2
	var bad := []
	for k: String in res: if not res[k]: bad.append(k)
	check("hats sit on the head, glasses at the eyes, headphones at the ears, pack on the back, belt at the waist, on both bodies", bad.is_empty(), str(bad))

func _item_box(id: String, point: String, d: Dictionary) -> AABB:
	var src := WardrobeCatalog.rigid_geo(id, 0, WardrobeCatalog.mirror_for(point))
	var bone: int = d.index[BodyRig.point_bone_name(point)]
	var xf := Transform3D(Basis.IDENTITY, (d.grest[bone] as Transform3D).origin) * HumanChar._fit(point, id)
	var a := src.aabb()
	var lo := Vector3(1e9, 1e9, 1e9); var hi := Vector3(-1e9, -1e9, -1e9)
	for i in 8:
		var c := xf * (a.position + Vector3(a.size.x * (i & 1), a.size.y * ((i >> 1) & 1), a.size.z * ((i >> 2) & 1)))
		lo = lo.min(c); hi = hi.max(c)
	return AABB(lo, hi - lo)

## Share of triangle edges that stretch by more than 60 percent in a pose (every 2nd triangle).
func _stretch(g: Dictionary, skin: Array) -> PackedInt32Array:
	var v: PackedVector3Array = g.v
	var b: PackedInt32Array = g.b
	var w: PackedFloat32Array = g.w
	var pv := PackedVector3Array(); pv.resize(v.size())
	for i in v.size():
		var p := Vector3.ZERO
		for k in 4: p += (skin[b[i * 4 + k]] as Transform3D) * v[i] * w[i * 4 + k]
		pv[i] = p
	var idx: PackedInt32Array = g.idx
	var bad := 0
	var n := 0
	for t in range(0, idx.size() / 3, 2):
		for e in 3:
			var a := idx[t * 3 + e]; var c := idx[t * 3 + (e + 1) % 3]
			var l0 := (v[a] - v[c]).length(); var l1 := (pv[a] - pv[c]).length()
			n += 1
			if l0 > 0.004 and l1 > l0 * 1.6: bad += 1
	return PackedInt32Array([bad, n])

## Garments in extreme poses against the body itself: the share of stretched edges of a garment may not be much above the body's own (the pack's
## skinning stretches the crotch and the fingers too); weights that tear a garment at a joint would show far above it.
func _poses() -> void:
	var clips := ["Pistol_Aim_Neutral", "Crouch_Idle_Loop", "Sitting_Idle_Loop", "Sprint_Loop", "Climb_Up_1m_RM", "Swim_Fwd_Loop"]
	var ids: Array = HumanChar.manifest().keys()
	var worst := 0.0
	var worst_id := ""
	var bad_count := 0
	for sex in ["m", "f"]:
		var node := CharBuilder.build(_x1(7 if sex == "m" else 8), 0, true)
		add_child(node)
		var sk: Skeleton3D = node.find_children("*", "Skeleton3D", true, false)[0]
		var ap := node.get_node("AnimationPlayer") as AnimationPlayer
		var d := HumanChar._body(sex)
		for clip: String in clips:
			if not ap.has_animation(clip): continue
			ap.play(clip); ap.seek(ap.get_animation(clip).length * 0.4, true); ap.pause()
			sk.force_update_all_bone_transforms()
			var skin: Array = []
			for i in sk.get_bone_count(): skin.append(sk.get_bone_global_pose(i) * sk.get_bone_global_rest(i).affine_inverse())
			var regs := {}
			for r: String in HumanChar.REGIONS:
				var p: Dictionary = (d.lods[0] as Dictionary)["reg_" + r]
				regs[r] = _stretch({"v": p.v, "b": p.b, "w": p.w, "idx": p.idx}, skin)
			for id: String in ids:
				if id.begins_with("undead_"): continue   # torn shell cloth of the undead (their own tests: c2_undead)
				# the body's own share where this garment is worn
				var bb := 0; var bnn := 0
				for r: String in HumanChar.manifest()[id].regions:
					bb += (regs[r] as PackedInt32Array)[0]; bnn += (regs[r] as PackedInt32Array)[1]
				var base := float(bb) / maxf(bnn, 1)
				var gs := _stretch(HumanChar._garment(id, sex, 0), skin)
				var share := float(gs[0]) / maxf(gs[1], 1)
				var limit := maxf(0.015, base * 2.2)
				if share / maxf(limit, 1e-6) > worst: worst = share / limit; worst_id = "%s %s %s %.2f %% (body %.2f %%)" % [id, sex, clip, share * 100.0, base * 100.0]
				if share > limit: bad_count += 1; print("  stretched: %s %s %s %.2f %% (body %.2f %%)" % [id, sex, clip, share * 100.0, base * 100.0])
		node.queue_free()
	check("garments hold in aim, crouch, sit, sprint, climb and swim poses: stretched edges stay under 2.2 times the body's own share where it is worn", bad_count == 0, "worst %.2f of the limit (%s)" % [worst, worst_id])
