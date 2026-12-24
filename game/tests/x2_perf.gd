extends Node
## Sixteen full looks (ten accessories each) on real characters: time per frame, draw calls and triangles with all of them drawn, with
## detail levels, and with simple looks. Needs rendering: ./gd shot 60 -- --no-ui --no-save --wardrobe-dir=user://x2_perf --test=res://tests/x2_perf.gd
const C := preload("res://tests/x2_util.gd")

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): print("[x2] perf timeout"); get_tree().quit(1))
	var world := Node3D.new(); add_child(world)
	var cam := Camera3D.new(); world.add_child(cam)
	cam.position = Vector3(0, 2.2, 9); cam.look_at(Vector3(0, 1.0, 0)); cam.current = true
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 30, 0); world.add_child(sun)
	var floor_mesh := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60, 60); floor_mesh.mesh = pm; world.add_child(floor_mesh)
	var ids := WardrobeSource.accessory_ids()
	var avatars: Array[Avatar] = []
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	for i in 16:
		var a := Avatar.new(); a.show_tag = false; world.add_child(a)
		a.position = Vector3(-6.0 + (i % 8) * 1.7, 0, -2.0 * (i / 8))
		avatars.append(a)
	var tris_per_look := 0
	var looks: Array[Outfit] = []
	for i in 16:
		var o := Outfit.new(); o.body = i % 5
		var used := {}
		for k in ids:
			var it := WardrobeSource.item(k)
			var pt := Wardrobe.point_index(str(it.point))
			if used.get(pt, 0) < 2 and o.acc.size() < 10:
				used[pt] = int(used.get(pt, 0)) + 1
				var acc := Outfit.Acc.new(); acc.id = k; acc.point = pt; o.acc.append(acc)
		looks.append(o)
		tris_per_look = OutfitCheck.triangles(o)
	var base := await _measure("bodies only", avatars, looks, true, 0)
	var full := await _measure("16 full looks", avatars, looks, false, 0)
	var mid := await _measure("detail 1 (mid distance)", avatars, looks, false, 1)
	var far := await _measure("detail 2 (far)", avatars, looks, false, 2)
	print("[x2] triangles per full look: %d, accessories per look: %d" % [tris_per_look, looks[0].acc.size()])
	C.check("a full look stays inside the player triangle budget", tris_per_look <= Wardrobe.PLAYER_TRIS, str(tris_per_look))
	C.check("detail levels draw fewer calls than full looks", far.calls <= mid.calls and mid.calls <= full.calls, str([far.calls, mid.calls, full.calls]))
	C.check("sixteen full looks add fewer than 600 draw calls over bare bodies", full.calls - base.calls < 600, str(full.calls - base.calls))
	C.check("frame time with sixteen full looks under 40 ms", full.ms < 40.0, "%.1f ms" % full.ms)
	C.finish(get_tree(), "x2_perf")

func _measure(label: String, avatars: Array[Avatar], looks: Array[Outfit], bare: bool, detail: int) -> Dictionary:
	for i in avatars.size():
		var o := looks[i].copy()
		if bare: o.acc.clear()
		avatars[i].set_view({"outfit": o, "team_color": Color(0, 0, 0, 0), "key": "%s%d%d" % [label, i, detail]}, detail)
	for _f in 30: await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	for _f in 60: await get_tree().process_frame
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / 60.0
	var calls := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	print("[x2] %s: %.1f ms per frame, %d draw calls, %d primitives" % [label, ms, calls, tris])
	return {"ms": ms, "calls": calls}
