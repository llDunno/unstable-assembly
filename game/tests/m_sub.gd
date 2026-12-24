extends SceneTree
## M5: subdivision cages with creases, thicken and patch. `./gd run -s res://tests/m_sub.gd`
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[m] ", "ok   " if ok else "FAIL ", what)

func cage_recipe(levels: int, crease: float) -> Dictionary:
	var r := ForgeRecipe.new_recipe()
	var pre := ForgeSubdiv.preset("box", 1.0)
	var creases := []
	if crease > 0.0:
		for f: Array in pre.faces:
			for i in 4: creases.append([f[i], f[(i + 1) % 4], crease])
	ForgeRecipe.add_feature(r, "cage", {"verts": pre.verts, "faces": pre.faces, "creases": creases, "levels": levels})
	return r

func _init() -> void:
	var vols := []
	for lv in [1, 2, 3, 4]:
		var res := ForgeEval.build(cage_recipe(lv, 0.0))
		check(res.errors.is_empty() and res.ok() and res.solid.genus() == 0, "smooth cage level %d: closed, genus 0, %d tris, volume %.4f (%s)" % [lv, res.tri_count, res.solid.volume() if res.ok() else 0.0, str(res.errors)])
		vols.append(res.solid.volume() if res.ok() else 0.0)
	check(absf(vols[3] - vols[2]) / vols[3] < 0.02, "volume is stable across detail levels: level 3 %.4f vs level 4 %.4f (%.2f%%)" % [vols[2], vols[3], 100.0 * absf(vols[3] - vols[2]) / vols[3]])
	check(vols[0] > vols[3] * 0.9 and vols[3] < 1.0, "a smoothed cube is smaller than the cube (%.3f)" % vols[3])
	var sharp := ForgeEval.build(cage_recipe(3, 10.0))
	check(sharp.errors.is_empty() and sharp.solid.volume() > 0.985, "fully creased cage stays a cube (volume %.4f)" % sharp.solid.volume())
	var semi := ForgeEval.build(cage_recipe(3, 1.0))
	check(semi.errors.is_empty() and semi.solid.volume() > vols[2] and semi.solid.volume() < sharp.solid.volume(), "semi-sharp creases sit between smooth and sharp (%.4f)" % semi.solid.volume())
	# open cage + thicken
	var r := ForgeRecipe.new_recipe()
	var pl := ForgeSubdiv.preset("plane", 1.0)
	var cid := ForgeRecipe.add_feature(r, "cage", {"verts": pl.verts, "faces": pl.faces, "levels": 2})
	ForgeRecipe.add_feature(r, "thicken", {"src": cid, "t": 0.05})
	var rt := ForgeEval.build(r)
	check(rt.errors.is_empty() and rt.ok() and absf(rt.solid.volume() - 1.0 * 0.05) < 0.15 * 0.05 + 0.004, "an open cage thickened into a plate: volume %.4f (%s)" % [rt.solid.volume() if rt.ok() else 0.0, str(rt.errors)])
	# patch of a bent loop + thicken
	var rp := ForgeRecipe.new_recipe()
	var loop := []
	for i in 16: var a := TAU * i / 16.0; loop.append([cos(a) * 0.3, 0.2 * sin(2.0 * a) * 0.5, sin(a) * 0.3])
	var pid := ForgeRecipe.add_feature(rp, "patch", {"loop": loop})
	ForgeRecipe.add_feature(rp, "thicken", {"src": pid, "t": 0.03})
	var rpp := ForgeEval.build(rp)
	check(rpp.errors.is_empty() and rpp.ok() and rpp.solid.volume() > 0.005 and rpp.solid.volume() < 0.05, "a patch over a wavy loop, thickened (%.4f, %s)" % [rpp.solid.volume() if rpp.ok() else 0.0, str(rpp.errors)])
	# bad cages are refused cleanly
	var bad := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(bad, "cage", {"verts": [[0, 0, 0], [1, 0, 0], [0, 1, 0], [0, 0, 1]], "faces": [[0, 1, 2]], "levels": 2})
	var rb := ForgeEval.build(bad)
	check(not rb.errors.is_empty() or not rb.ok(), "an open one-face cage is not a solid (%s)" % str(rb.errors))
	var big := ForgeRecipe.new_recipe()
	var pre := ForgeSubdiv.preset("box", 1.0)
	ForgeRecipe.add_feature(big, "cage", {"verts": pre.verts, "faces": pre.faces, "levels": 4})
	var t0 := Time.get_ticks_msec()
	var rbig := ForgeEval.build(big)
	check(rbig.errors.is_empty() and Time.get_ticks_msec() - t0 < 1500, "level 4 cage builds in %d ms (%d tris)" % [Time.get_ticks_msec() - t0, rbig.tri_count])
	print("[m] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)
