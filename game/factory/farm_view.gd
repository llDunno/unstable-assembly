class_name FarmView
extends Node3D
## Draws the crops of FarmManager.shown: one small vertex-coloured mesh per crop and stage (shared between all crops of a kind), so a field of
## hundreds costs a few meshes. Cell positions are turned a little by a hash so rows do not look cloned.
var farm: FarmManager
var _nodes := {}          ## cell key -> MeshInstance3D
static var _meshes := {}
static var _mat: StandardMaterial3D

func setup(f: FarmManager) -> void:
	farm = f
	for key: int in farm.shown: changed(key)

func clear() -> void:
	for n: MeshInstance3D in _nodes.values(): n.queue_free()
	_nodes.clear()

func changed(key: int) -> void:
	var s: Array = farm.shown.get(key, [])
	if s.is_empty():
		var old: MeshInstance3D = _nodes.get(key)
		if old != null: old.queue_free()
		_nodes.erase(key)
		return
	var mi: MeshInstance3D = _nodes.get(key)
	if mi == null:
		mi = MeshInstance3D.new(); mi.material_override = material(); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var c := BeltSim.cell_of(key)
		mi.position = Vector3(c) + Vector3(0.5, 0.0, 0.5)
		mi.rotation.y = float((c.x * 73 + c.z * 151) % 360) * PI / 180.0
		add_child(mi); _nodes[key] = mi
	mi.mesh = mesh(FarmManager.kinds[clampi(int(s[0]), 0, FarmManager.kinds.size() - 1)], int(s[1]))

static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true; _mat.vertex_color_is_srgb = true; _mat.roughness = 0.9; _mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat

## The mesh of a crop at a stage (0 seed, 1 sprout, 2 growing, 3 ripe): crossed leaf blades round the stem, wheat with golden heads, potato bushes with
## pale flowers, carrot fronds with the orange tops showing.
static func mesh(kind: String, stage: int) -> ArrayMesh:
	var key := "%s%d" % [kind, stage]
	if _meshes.has(key): return _meshes[key]
	FarmManager.ensure()
	var d: Dictionary = FarmManager.defs[kind]
	var leaf := Color(str(d.leaf)); var ripe := Color(str(d.color))
	var parts: Array = []
	parts.append([FactoryModels._lump(0.2, 3.0, 0.3, Color(0.27, 0.17, 0.1)), Transform3D(Basis(), Vector3(0, 0.02, 0))])
	var count: int = [0, 4, 8, 13][stage]
	var h: float = [0.0, 0.18, 0.4, 0.9 if kind == "wheat" else (0.5 if kind == "carrot" else 0.4)][stage]
	for i in count:
		var a := float(i) * 2.399
		var r := 0.06 + 0.27 * float(i % 4) / 3.0
		var hh: float = h * (0.82 + 0.12 * float(i % 3))
		var base := Vector3(cos(a) * r, 0.03, sin(a) * r)
		var lean := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.1 + 0.07 * float(i % 3))
		var col := leaf.darkened(0.08 * float(i % 3))
		match kind:
			"wheat":
				var stalk: Color = leaf.lerp(ripe, float(stage - 1) / 2.0) if stage < 3 else ripe.darkened(0.12)
				parts.append([FactoryModels._boxmesh(Vector3(0.022, hh, 0.022), stalk), Transform3D(lean, base + Vector3(0, hh * 0.5, 0))])
				if stage == 3:
					parts.append([FactoryModels._boxmesh(Vector3(0.075, 0.26, 0.075), ripe), Transform3D(lean, base + lean * Vector3(0, hh + 0.09, 0))])
					parts.append([FactoryModels._boxmesh(Vector3(0.012, 0.1, 0.012), ripe.lightened(0.25)), Transform3D(lean, base + lean * Vector3(0, hh + 0.26, 0))])
				elif stage == 2: parts.append([FactoryModels._boxmesh(Vector3(0.05, 0.11, 0.035), col), Transform3D(lean, base + lean * Vector3(0, hh * 0.9, 0))])
				else: parts.append([FactoryModels._boxmesh(Vector3(0.05, hh * 0.7, 0.016), col), Transform3D(lean, base + lean * Vector3(0, hh * 0.4, 0))])
			"potato":
				parts.append([FactoryModels._lump(0.09 + 0.016 * float(stage), float(i), 0.62, col), Transform3D(lean, base + Vector3(0, 0.05 + hh * 0.5, 0))])
				if stage == 3 and i % 2 == 0:
					parts.append([FactoryModels._lump(0.034, float(i) + 4.0, 0.8, ripe), Transform3D(Basis(), base + Vector3(0, 0.12 + hh, 0))])
			"carrot":
				for side in [0.0, PI * 0.5]:
					parts.append([FactoryModels._boxmesh(Vector3(0.09, hh, 0.014), col), Transform3D(lean * Basis(Vector3.UP, side), base + lean * Vector3(0, hh * 0.5, 0))])
				if stage == 3 and i < 4:
					parts.append([FactoryModels._boxmesh(Vector3(0.07, 0.08, 0.07), ripe), Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * r * 0.5, 0.05, sin(a) * r * 0.5))])
	var m := FactoryModels._merge(parts)
	_meshes[key] = m
	return m
