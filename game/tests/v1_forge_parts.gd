extends Node
## V1 idea 146: faces tagged `axle` and `lever` in a Forge model turn the baked prop into a wheel or a lever. Listen host.
## ./gd run -- --host --map=void --port=33602 --no-ui --no-save --test=res://tests/v1_forge_parts.gd
const T := preload("res://tests/b_util.gd")
var w: World
var lm: LogicManager

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "v1_forge_parts"))
	await get_tree().process_frame
	w = Game.world; lm = w.logic
	T.add_floor(w)
	w.players.process_mode = Node.PROCESS_MODE_DISABLED
	if w.players.get("local") is Node: w.players.local.process_mode = Node.PROCESS_MODE_DISABLED
	T.player(1, Vector3(0, 0.05, 8)).admin = true
	await _run()
	T.finish(get_tree(), "v1_forge_parts")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

## The face reference the editor would make for the patch whose normal is `dir`.
func face(recipe: Dictionary, dir: Vector3) -> Dictionary:
	var res := ForgeEval.build(recipe)
	var pt := res.solid.patches(ForgeEval.PATCH_DEG)
	for i in pt.normals.size():
		if pt.normals[i].dot(dir) > 0.99 and pt.planar[i] == 1:
			var n: Vector3 = pt.normals[i]; var c: Vector3 = pt.centers[i]
			return {"n": [n.x, n.y, n.z], "c": [c.x, c.y, c.z], "p": true, "ar": maxf(float(pt.areas[i]), 0.0001)}
	return {}

func wheel_recipe(tag := true) -> Dictionary:
	var r := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(r, "cylinder", {"size": [0.6, 0.2, 0.6], "seg": 24})
	if tag:
		var ref := face(r, Vector3.UP)
		ForgeRecipe.add_feature(r, "tag", {"face": ref, "kind": "axle"})
	return r

func bake_and_register(r: Dictionary, name: String) -> Dictionary:
	var bk := ForgeBake.bake(r, {"name": name})
	if not bk.ok: return bk
	w.forge._add_def(bk.def, bk.mesh, bk.ids, r)
	return bk

func _run() -> void:
	var r := wheel_recipe()
	var bk := bake_and_register(r, "My wheel")
	T.ok(bk.ok, "the tagged model bakes (%s)" % bk.get("err", ""))
	var def: Dictionary = Registry.prop(bk.def.id)
	T.ok(def.get("gadget") == "wheel", "an axle tag makes the prop a wheel (gadget %s)" % def.get("gadget"))
	var m: Dictionary = MachineParts.mount_of(def)
	T.ok(not m.is_empty() and absf(absf(m.dir.y) - 1.0) < 0.01 and m.pos.length() < 0.2, "its mount is the face: axle %s through %s" % [m.get("dir"), m.get("pos")])
	var plain := bake_and_register(wheel_recipe(false), "Plain disc")
	T.ok(plain.ok and not Registry.prop(plain.def.id).has("gadget"), "the same model without a tag is an ordinary prop")
	# it works: two forged wheels and two stock wheels on a pallet, driven by a toggle
	var pal := w.props.spawn("proto_pallet_small", Transform3D(Basis(), Vector3(0, 0.62, 0)), 1, false)
	var wheels: Array[Prop] = []
	for s: Vector3 in [Vector3(-0.95, 0.3, -0.5), Vector3(0.95, 0.3, -0.5), Vector3(-0.95, 0.3, 0.5), Vector3(0.95, 0.3, 0.5)]:
		var wh := w.props.spawn(bk.def.id, Transform3D(Basis(Vector3.BACK, PI / 2.0), s), 1, false)
		wheels.append(wh)
		Net.to_server(PropNet.TOOL_REQ, ["weld", "primary", wh.pid, wh.global_position, Vector3.UP, 1.0])
		Net.to_server(PropNet.TOOL_REQ, ["weld", "primary", pal.pid, pal.global_position, Vector3.UP, 1.0])
	var axes := w.constraints.cons.values().filter(func(c: ConstraintManager.Con) -> bool: return c.kind == "axis")
	T.ok(axes.size() == 4, "welding the forged wheels makes four hinges")
	T.ok(wheels.all(func(p: Prop) -> bool: return lm.gadgets.has(p.pid) and lm.gadgets[p.pid].kind == "wheel"), "each forged wheel is a wired wheel gadget")
	var tg := w.props.spawn("gadget_toggle", Transform3D(Basis(), Vector3(3, 0.3, 0)), 1, false)
	for wh: Prop in wheels: lm.add_wire(tg.pid, "Out", wh.pid, "Drive")
	await wait(1.0)
	var z0 := pal.global_position.z
	lm.set_out(lm.gadgets[tg.pid], "Out", 1.0)
	await wait(2.5)
	T.ok(absf(pal.global_position.z - z0) > 3.0 and absf(pal.global_position.x) < 1.0, "a pallet on modelled wheels drives (%.1f m)" % (pal.global_position.z - z0))
	# lever
	var lr := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(lr, "box", {"size": [0.1, 0.8, 0.1], "pos": [0, 0.4, 0]})
	var lref := face(lr, Vector3.RIGHT)
	ForgeRecipe.add_feature(lr, "tag", {"face": lref, "kind": "lever"})
	var lb := bake_and_register(lr, "My lever")
	T.ok(lb.ok and Registry.prop(lb.def.id).get("gadget") == "lever" and float(Registry.prop(lb.def.id).get("limit", 0)) == 45.0, "a lever tag makes a lever with a 45 degree stop")
	# refusals
	var mixed := wheel_recipe()
	var lref2 := face(mixed, Vector3.DOWN)
	ForgeRecipe.add_feature(mixed, "tag", {"face": lref2, "kind": "lever"})
	var mb := ForgeBake.bake(mixed, {"name": "Both"})
	T.ok(not mb.ok and "wheel" in mb.err, "a wheel and a lever tag on one part is refused: %s" % mb.get("err", ""))
	var gone := wheel_recipe()
	gone.features[1].p.face = {"n": [0.0, 1.0, 0.0], "c": [0.0, 9.0, 0.0], "p": true}
	var gb := ForgeBake.bake(gone, {"name": "Lost"})
	T.ok(not gb.ok and "gone" in gb.err, "a tag whose face is missing is refused: %s" % gb.get("err", ""))
	# a hostile definition cannot claim to be a gadget
	var evil := {"id": "forge_evil", "name": "Evil", "cat": "Forge", "forge": "object", "gadget": "chip", "mount": {"pos": [0, 0, 0], "dir": [1, 0, 0]}, "limit": 3, "size": [0.3, 0.3, 0.3], "mass": 1.0, "hulls": [], "center": [0, 0, 0], "scale": 1.0}
	ForgeParts.clean(evil)
	T.ok(not evil.has("gadget") and not evil.has("mount") and not evil.has("limit"), "gadget claims without tagged parts are stripped")
	var evil2 := {"id": "forge_evil2", "forge": "object", "parts": [{"kind": "chip", "pos": [0, 0, 0], "dir": [1, 0, 0]}, {"kind": "axle", "pos": [0, 0, "x"], "dir": [1, 0, 0]}, {"kind": "axle", "pos": [0, 0, 0], "dir": [0, 0, 0]}]}
	ForgeParts.clean(evil2)
	T.ok(not evil2.has("gadget") and not evil2.has("parts"), "unknown kinds, non-numbers and empty directions are dropped")
	var ok_def := {"id": "forge_ok", "forge": "object", "parts": [{"kind": "axle", "pos": [0, 0, 0], "dir": [0, 2, 0]}]}
	ForgeParts.clean(ok_def)
	T.ok(ok_def.get("gadget") == "wheel", "a well-formed part passes")
	# the recipe is part of the model: the editor path adds and removes tags
	var r3 := wheel_recipe(false)
	var ed_res := ForgeRecipe.apply(r3, {"o": "add", "f": {"type": "tag", "p": {"face": face(r3, Vector3.UP), "kind": "lever"}}})
	T.ok(ed_res.ok and r3.features.back().type == "tag", "a tag is an ordinary recipe feature (undo, share, MCP)")
	var bad := ForgeRecipe.apply(r3, {"o": "add", "f": {"type": "tag", "p": {"face": {}, "kind": "rocket"}}})
	T.ok(bad.ok and r3.features.back().p.kind == "axle", "an unknown kind falls back to the default")
