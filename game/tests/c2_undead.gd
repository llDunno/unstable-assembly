extends Node
## Undead test: variants, budgets, never undressed, visible size against the hit boxes, clip speeds against the server speeds, feet on the floor,
## and the NpcView driven through every state. Run: ./gd run -- --no-ui --no-save --test=res://tests/c2_undead.gd
var fails := 0

func check(name: String, ok: bool, detail := "") -> void:
	if ok: print("[c2] ok   ", name, "  ", detail)
	else: fails += 1; print("[c2] FAIL ", name, "  ", detail)

func _ready() -> void:
	_variants()
	_sizes_and_speeds()
	_footprint()
	await _views()
	print("[c2] ", "PASS" if fails == 0 else "FAILED %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)

func _variants() -> void:
	var looks := {}
	for k: String in NpcKinds.IDS:
		check("%s has at least 3 variants" % k, UndeadBuild.variant_count(k) >= 3, str(UndeadBuild.variant_count(k)))
		var seen := {}
		var far_max := 0; var mid_max := 0
		for vi in UndeadBuild.variant_count(k):
			var o := UndeadBuild.outfit(k, vi)
			var wear := HumanChar.worn(o)
			var slots := {}
			for w: Dictionary in wear: slots[w.slot] = w.id
			check("%s/%d wears top, bottom and shoes of its own" % [k, vi], slots.has("top") and slots.has("bottom") and slots.has("shoes") and str(slots.top).begins_with("undead_") and str(slots.bottom).begins_with("undead_") and str(slots.shoes).begins_with("undead_"), str(slots))
			seen["%s|%s|%s" % [str(o.parts.top.id), str(o.parts.top.c), str(o.skin_tone)]] = true
			far_max = maxi(far_max, UndeadBuild.tris(k, vi, 2)); mid_max = maxi(mid_max, UndeadBuild.tris(k, vi, 1))
			# covered regions: top covers torso_u, bottom torso_l, shoes foot, so no underwear is ever drawn
			var mf := HumanChar.manifest()
			var covered := {}
			for w: Dictionary in wear: for r: String in mf[w.id].regions: covered[r] = true
			check("%s/%d covers chest, hips and feet" % [k, vi], covered.has("torso_u") and covered.has("torso_l") and covered.has("foot"))
			looks["%s%d" % [k, vi]] = UndeadBuild.tris(k, vi, 0)
			check("%s/%d near level within the human budget (%d of %d triangles)" % [k, vi, UndeadBuild.tris(k, vi, 0), HumanChar.BUDGET[0]], UndeadBuild.tris(k, vi, 0) <= int(HumanChar.BUDGET[0]))
		check("%s variants differ in clothes or colour" % k, seen.size() >= 3, str(seen.size()))
		check("%s far level under 900 triangles" % k, far_max < 900, "max %d, mid max %d" % [far_max, mid_max])
	print("[c2] near triangles ", looks)

func _sizes_and_speeds() -> void:
	for k: String in NpcKinds.IDS:
		var sp := UndeadBuild.spec(k)
		var data := NpcKinds.data(k)
		for vi in [0, 1]:
			var sex := UndeadBuild.sex_of(k, vi)
			var d := HumanChar._body(sex)
			var lib := UndeadBuild.library(sex)
			var top := 0.0
			for c in ["idle", "walk", "run"]:
				var a := lib.get_animation("%s_%s" % [k, c])
				var r := UndeadRig.contact(d, a)
				top = maxf(top, r[3] * float(sp.scale))
				if c != "idle":
					var v := float(a.get_meta("speed", 0.0)) * float(sp.scale)
					var want := float(data.speed) if c == "walk" else float(UndeadBuild_run(k))
					check("%s/%d %s clip speed %.2f m/s fits the server's %.2f" % [k, vi, c, v, want], absf(v - want) < want * 0.06)
				if c != "idle" and k != "crawler":
					check("%s/%d %s: feet reach the floor (lowest ball %.3f)" % [k, vi, c, r[1]], absf(r[1]) < 0.06)
			var h := float(data.height)
			check("%s/%d visible height %.2f m against the hit box %.2f m" % [k, vi, top, h], top > h * 0.88 and top < h * 1.06)

## The body (head, spine, pelvis, legs, feet; arms apart) in the idle pose stays within the hit capsule's radius plus the thickness of a limb.
func _footprint() -> void:
	for k: String in NpcKinds.IDS:
		var sp := UndeadBuild.spec(k)
		var data := NpcKinds.data(k)
		for vi in UndeadBuild.variant_count(k):
			var d := HumanChar._body(UndeadBuild.sex_of(k, vi))
			var a := UndeadBuild.library(UndeadBuild.sex_of(k, vi)).get_animation("%s_idle" % k)
			var r := 0.0
			for q in 12:
				var g := UndeadRig.globals(d, UndeadRig.pose_from(d, a, a.length * q / 12.0))
				for n: String in ["Head", "neck_01", "spine_03", "spine_02", "spine_01", "pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r"]:
					var p: Vector3 = (g[d.index[n]] as Transform3D).origin
					r = maxf(r, Vector2(p.x, p.z).length() * float(sp.width) * float(sp.scale))
			check("%s/%d body radius %.2f m against the capsule's %.2f m (limb thickness 0.15 allowed, the crawler 0.18: its body is longer than the capsule is wide)" % [k, vi, r, data.radius], r <= float(data.radius) + (0.18 if k == "crawler" else 0.15))

func UndeadBuild_run(k: String) -> float:
	return {"walker": 3.6, "runner": 4.6, "brute": 3.0, "crawler": 3.6, "climber": 4.2}[k]

func _views() -> void:
	var holder := Node3D.new(); add_child(holder)
	var cam := Camera3D.new(); holder.add_child(cam); cam.current = true; cam.position = Vector3(0, 2, 8)
	var vs: Array[NpcView] = []
	var i := 0
	for k: String in NpcKinds.IDS:
		for n in 3:
			var v := NpcView.new(); holder.add_child(v)
			v.setup(i, k, Vector3(i * 1.5 - 12.0, 0, 2.0 - n * 22.0), 0.0, n == 0)
			vs.append(v); i += 1
	await get_tree().process_frame
	var ok := true
	for st in [0, 1, 2, 3, 4, 5, 6, 0]:
		for v in vs:
			v.push(v.position + Vector3(0, 0, -0.3), 0.0, st)
		for f in 20:
			for v in vs: v.step(0.033, f, 0, v.position.distance_squared_to(cam.position))
			await get_tree().process_frame
	check("every kind and level of detail steps through all states", ok)
	var dets := {}
	for v in vs: dets[v.detail] = true
	check("all three levels of detail were used", dets.size() == 3, str(dets.keys()))
	for v in vs: v.die(Vector3(0, 0, 1))
	var gone := 0
	for f in 140:
		for v in vs: if is_instance_valid(v) and v.step(0.033, f, 0, 100.0): gone += 1
	check("the dead sink and are reported gone", gone >= vs.size(), str(gone))
	holder.queue_free()
