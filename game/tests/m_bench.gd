extends SceneTree
## Timings for the report. `./gd run -s res://tests/m_bench.gd`
func ms(f: Callable) -> float:
	var t := Time.get_ticks_usec(); f.call(); return (Time.get_ticks_usec() - t) / 1000.0

func _init() -> void:
	var a := ForgeSolid.box(Vector3.ONE, true); var b := ForgeSolid.sphere(0.65, 32)
	print("[m] bench boolean box+sphere(32): %.2f ms" % ms(func(): a.unite(b)))
	var big := ForgeSolid.sphere(0.5, 128)
	print("[m] bench boolean sphere(128)-cylinder(128): %.2f ms (%d tris)" % [ms(func(): big.subtract(ForgeSolid.cylinder(1.0, 0.2, -1.0, 128, true))), big.tri_count()])
	print("[m] bench extension class registration + first call: %.2f ms" % ms(func(): ForgeSolid.box(Vector3.ONE, true)))
	var r := ForgeRecipe.new_recipe()
	for i in 10: ForgeRecipe.add_feature(r, ["box", "cylinder", "sphere"][i % 3], {"size": [0.2 + 0.02 * i, 0.3, 0.2], "pos": [0.1 * i - 0.5, 0.15, 0.1 * (i % 3)], "op": "add" if i < 6 else "cut", "seg": 32})
	ForgeRecipe.add_feature(r, "round", {"r": 0.01})
	var h := {}
	var t_full := ms(func(): h.res = ForgeEval.build(r))
	print("[m] bench full rebuild of 11 features: %.1f ms (%s)" % [t_full, h.res.summary()])
	var cache := {}
	ForgeEval.build(r, {"cache": cache})
	ForgeRecipe.apply(r, {"o": "set", "id": r.features[10].id, "p": {"r": 0.012}})
	print("[m] bench rebuild after editing the last step: %.1f ms" % ms(func(): h.res = ForgeEval.build(r, {"cache": cache})))
	var t_bake := ms(func(): h.bk = ForgeBake.bake(r))
	var bk: Dictionary = h.bk
	print("[m] bench bake (rebuild, simplify, mass, hulls, mesh): %.0f ms -> %d hulls, %d tris, mesh %d bytes compressed" % [t_bake, bk.def.hulls.size(), bk.def.tris, bk.mesh.size()])
	var cyl := ForgeSolid.cylinder(1.0, 0.5, -1.0, 96, true)
	print("[m] bench convex decomposition of a 96-segment cylinder: %.0f ms" % ms(func(): cyl.convex_hulls(8, 32, 40000, 4000)))
	print("[m] bench minkowski round (box): %.1f ms" % ms(func(): a.minkowski_diff(ForgeSolid.sphere(0.1, 16)).minkowski_sum(ForgeSolid.sphere(0.1, 16))))
	var sk := ForgeSketch.empty(); ForgeSketch.add_rect(sk, 0, 0, 1, 1); ForgeSketch.add_con(sk, "fixed", [0])
	for i in 20: ForgeSketch.add_circle(sk, ForgeSketch.add_point(sk, i * 0.05, 0.5), 0.02)
	print("[m] bench sketch solve (4 lines, 20 circles): %.2f ms" % ms(func(): ForgeSketch.solve(sk)))
	print("[m] bench mesh arrays for rendering (%d tris): %.2f ms" % [cyl.tri_count(), ms(func(): cyl.mesh_arrays(12.0))])
	quit()
