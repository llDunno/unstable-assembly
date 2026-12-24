extends SceneTree
## Dev tool (wave 6, calm map dressing): bakes pieces of the CC0 kits (kit_city, kit_nature, kit_scifi, see docs/ASSETS_READY.md) into
## assets/dress/<name>.res: one mesh, one surface, the palette in the vertex colours (so everything shares one material and a
## piece costs one draw call), plus assets/dress/dress_index.gd (box size of every piece, read by the server, which loads no meshes).
## Also makes a few own pieces (shrubs) that no kit has. Textures are NOT copied: the restyle is flat palette colour.
## Run:  ./gd run --script res://tools_dev/dress_bake.gd -- [list]   (needs the packs in .tools/dl/packs; "list" prints materials)
const PACKS := "res://../.tools/dl/packs/"
const CITY := PACKS + "kit_city/x/Exports/glTF (Godot)/"
const NAT := PACKS + "kit_nature/x/glTF/"
const SCI := PACKS + "kit_scifi/x/Modular SciFi MegaKit[Standard]/glTF/"
const OUT := "res://assets/dress/"
## The one palette (daylight, grown-up, amber accent). Keys are what the material-name rules and the maps use.
const PAL := {
	"concrete": Color(0.66, 0.67, 0.66), "concrete_dk": Color(0.40, 0.42, 0.44), "steel": Color(0.46, 0.50, 0.54), "steel_dk": Color(0.24, 0.27, 0.30),
	"white": Color(0.86, 0.87, 0.86), "amber": Color(0.93, 0.62, 0.16), "brick": Color(0.60, 0.36, 0.28), "rock": Color(0.56, 0.56, 0.53),
	"rock_dk": Color(0.38, 0.39, 0.38), "leaf": Color(0.31, 0.46, 0.21), "leaf_lt": Color(0.42, 0.55, 0.26), "bark": Color(0.36, 0.26, 0.18), "dirt": Color(0.43, 0.34, 0.24),
	"glass": Color(0.55, 0.72, 0.80), "light": Color(1.0, 0.92, 0.70), "black": Color(0.12, 0.13, 0.14), "wood": Color(0.55, 0.42, 0.28), "red": Color(0.62, 0.20, 0.17)}
## name part (lower case) -> palette key; the first that matches wins
const RULES := [["trim_03_dark", "steel_dk"], ["trim_02", "steel"], ["paddedwall", "concrete_dk"], ["decal_red", "amber"], ["decal_line", "amber"], ["bark", "bark"], ["rocks", "rock"], ["pathrock", "rock"], ["dirt", "dirt"], ["leaves", "leaf"], ["glass", "glass"], ["window", "glass"], ["brick", "brick"],
	["ornament", "steel"], ["metalconcrete", "concrete"], ["concrete", "concrete"], ["asphalt", "concrete_dk"], ["marble", "white"], ["roof", "concrete_dk"], ["trim", "concrete"],
	["light", "light"], ["emissive", "light"], ["glow", "light"], ["screen", "glass"], ["dark", "steel_dk"], ["black", "black"], ["yellow", "amber"], ["orange", "amber"], ["red", "red"],
	["white", "white"], ["wood", "wood"], ["plastic", "white"], ["metal", "steel"]]
## [source file, name, default palette key (when the material name matches no rule), scale, (true: use that key for every material)]
const PIECES := [
	[NAT + "Rock_Medium_1.gltf", "rock_a", "rock", 1.0], [NAT + "Rock_Medium_2.gltf", "rock_b", "rock", 1.0], [NAT + "Rock_Medium_3.gltf", "rock_c", "rock", 1.0],
	[NAT + "Pebble_Round_1.gltf", "pebble_a", "rock", 1.0], [NAT + "Pebble_Round_3.gltf", "pebble_b", "rock", 1.0], [NAT + "Pebble_Square_2.gltf", "pebble_c", "rock", 1.0],
	[NAT + "RockPath_Square_Wide.gltf", "stone_path", "rock", 1.0], [NAT + "RockPath_Round_Wide.gltf", "stone_round", "rock", 1.0],
	[CITY + "Prop_Bollard.gltf", "bollard", "concrete", 1.0], [CITY + "Prop_Planter_Single.gltf", "planter", "concrete", 1.0], [CITY + "Prop_ACUnit.gltf", "ac_unit", "steel", 1.0],
	[CITY + "Prop_ManholeCover.gltf", "manhole", "steel_dk", 1.0], [CITY + "Prop_Drain.gltf", "drain", "steel_dk", 1.0],
	[CITY + "Sidewalk_Straight_3m.gltf", "kerb_3m", "concrete", 1.0], [CITY + "Sidewalk_Corner_Round_3m.gltf", "kerb_corner", "concrete", 1.0],
	[CITY + "Metal_Column_Small_Center.gltf", "post_steel", "steel", 1.0],
	[SCI + "Props/Prop_Crate3.gltf", "crate_a", "steel", 1.0], [SCI + "Props/Prop_Crate4.gltf", "crate_b", "steel", 1.0], [SCI + "Props/Prop_Barrel_Large.gltf", "barrel", "steel", 1.0],
	[SCI + "Props/Prop_Light_Floor.gltf", "lamp_floor", "steel", 1.0], [SCI + "Props/Prop_Vent_Big.gltf", "vent_big", "steel", 1.0], [SCI + "Props/Prop_Computer.gltf", "computer", "steel", 1.0],
	[SCI + "Props/Prop_Chest.gltf", "chest", "steel", 1.0], [SCI + "Props/Prop_Fan_Small.gltf", "fan_small", "steel", 1.0],
	[SCI + "Columns/Column_Round.gltf", "column_round", "concrete", 1.0], [SCI + "Columns/Column_Simple.gltf", "column_simple", "concrete", 1.0],
	[SCI + "Columns/Column_MetalSupport.gltf", "column_support", "steel", 1.0], [SCI + "Columns/Column_Pipes.gltf", "column_pipes", "steel", 1.0],
	[SCI + "Walls/WallAstra_Straight.gltf", "wall_astra", "concrete", 1.0], [SCI + "Walls/WallBand_Straight.gltf", "wall_band", "concrete", 1.0],
	[SCI + "Walls/WallWindow_Straight.gltf", "wall_window", "concrete", 1.0], [SCI + "Walls/ShortWall_Simple1_Straight.gltf", "wall_short", "concrete", 1.0],
	[SCI + "Walls/TopSimple_Straight.gltf", "wall_top", "concrete", 1.0], [SCI + "Walls/BottomSimple_Straight.gltf", "wall_bottom", "concrete", 1.0],
	[SCI + "Walls/WallAstra_Corner_Square_Outer.gltf", "wall_corner", "concrete", 1.0],
	[SCI + "Platforms/Platform_Simple.gltf", "platform", "concrete", 1.0], [SCI + "Platforms/Platform_Rails_4.gltf", "platform_rail", "steel", 1.0],
	[SCI + "Platforms/Door_Frame_Square.gltf", "door_frame", "steel", 1.0], [SCI + "Platforms/Platform_Stairs_4.gltf", "stairs_4", "steel", 1.0],
	[SCI + "Decals/Decal_Line_Straight.gltf", "line_straight", "amber", 1.0], [SCI + "Decals/Decal_Line_Straight.gltf", "line_white", "white", 1.0, true], [SCI + "Decals/Decal_Sign.gltf", "sign_plate", "amber", 1.0], [SCI + "Decals/Decal_Dashes.gltf", "dashes", "amber", 1.0]]

var _index := {}
var _list := false

func _init() -> void:
	_list = "list" in OS.get_cmdline_user_args()
	_run.call_deferred()

func _run() -> void:
	if not _list: DirAccess.make_dir_recursive_absolute(OUT)
	for p: Array in PIECES: _bake(p[0], p[1], p[2], float(p[3]), p.size() > 4)
	if not _list:
		_shrubs()
		var f := FileAccess.open(OUT + "dress_index.gd", FileAccess.WRITE)
		f.store_string("extends RefCounted\n## Generated by tools_dev/dress_bake.gd: the box (min, max) and triangle count of every baked dress piece. A script, not a json file, so it is in every\n## export (export_presets.cfg lists the json folders it wants) and the dedicated server reads it without loading a single mesh.\nconst INDEX := " + JSON.stringify(_index, "\t") + "\n")
		f.close()
	print("[dress_bake] done ", _index.size(), " pieces")
	quit(0)

static func _meshes(n: Node, xf: Transform3D, out: Array) -> void:
	if n is Node3D: xf = xf * n.transform
	if n is MeshInstance3D and n.mesh: out.append([n.mesh, xf])
	for c in n.get_children(): _meshes(c, xf, out)

func _key_for(mat_name: String, fallback: String) -> String:
	var l := mat_name.to_lower()
	for r: Array in RULES: if r[0] in l: return r[1]
	return fallback

func _bake(path: String, piece: String, fallback: String, scale_: float, force := false) -> void:
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK: print("[dress_bake] FAIL load ", path); return
	var root_node := doc.generate_scene(st)
	var parts := []
	_meshes(root_node, Transform3D(Basis().scaled(Vector3.ONE * scale_)), parts)
	var pos := PackedVector3Array(); var nor := PackedVector3Array(); var col := PackedColorArray(); var idx := PackedInt32Array()
	for pr: Array in parts:
		var m: Mesh = pr[0]; var xf: Transform3D = pr[1]
		for s in m.get_surface_count():
			var mat := m.surface_get_material(s)
			var mname: String = mat.resource_name if mat != null else ""
			var key := fallback if force else _key_for(mname, fallback)
			if _list: print("[dress_bake] ", piece, " material '", mname, "' -> ", key)
			var arr := m.surface_get_arrays(s)
			if arr[Mesh.ARRAY_VERTEX] == null: continue
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var base := pos.size()
			var c: Color = PAL[key]
			for i in v.size():
				pos.append(xf * v[i]); nor.append((xf.basis * n[i]).normalized() if i < n.size() else Vector3.UP)
				var shade := 0.86 + 0.14 * clampf(pos[pos.size() - 1].y / 0.8, 0.0, 1.0)   # a little darker at the foot: it sits on the ground
				col.append(Color(c.r * shade, c.g * shade, c.b * shade))
			if ix.is_empty(): for i in v.size(): idx.append(base + i)
			else: for i in ix: idx.append(base + i)
	root_node.queue_free()
	if pos.is_empty(): print("[dress_bake] FAIL empty ", path); return
	_save(piece, pos, nor, col, idx)

func _save(piece: String, pos: PackedVector3Array, nor: PackedVector3Array, col: PackedColorArray, idx: PackedInt32Array) -> void:
	var mn := pos[0]; var mx := pos[0]
	for p in pos: mn = mn.min(p); mx = mx.max(p)
	_index[piece] = {"min": [snappedf(mn.x, 0.001), snappedf(mn.y, 0.001), snappedf(mn.z, 0.001)], "max": [snappedf(mx.x, 0.001), snappedf(mx.y, 0.001), snappedf(mx.z, 0.001)], "tris": idx.size() / 3}
	if _list: print("[dress_bake] ", piece, " size ", mx - mn, " tris ", idx.size() / 3); return
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos; arrays[Mesh.ARRAY_NORMAL] = nor; arrays[Mesh.ARRAY_COLOR] = col; arrays[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	am.resource_name = piece
	ResourceSaver.save(am, OUT + piece + ".res", ResourceSaver.FLAG_COMPRESS)
	print("[dress_bake] ", piece, " ", pos.size(), " vertices, ", idx.size() / 3, " triangles, size ", mx - mn)

## Own pieces: lumpy low-poly shrubs (the kits' bushes are alpha-cut leaf cards, which do not fit the block look).
func _shrubs() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 6606
	for k in 3:
		var pos := PackedVector3Array(); var nor := PackedVector3Array(); var col := PackedColorArray(); var idx := PackedInt32Array()
		var blobs := 3 + k
		for b in blobs:
			var centre := Vector3(rng.randf_range(-0.45, 0.45), 0.0, rng.randf_range(-0.45, 0.45)) * (1.0 + 0.3 * k)
			var r := rng.randf_range(0.45, 0.7) + 0.08 * k
			centre.y = r * 0.62
			var sm := SphereMesh.new(); sm.radius = r; sm.height = r * 1.5; sm.radial_segments = 8; sm.rings = 4
			var arr := sm.get_mesh_arrays()
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var base := pos.size()
			var jitter := PackedVector3Array(); jitter.resize(v.size())
			for i in v.size(): jitter[i] = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * r * 0.12
			var tone: Color = PAL["leaf"].lerp(PAL["leaf_lt"], rng.randf())
			for i in v.size():
				var p := centre + v[i] + jitter[i]
				if p.y < 0.0: p.y = 0.0
				pos.append(p); nor.append((v[i] + jitter[i]).normalized())
				var shade := 0.8 + 0.2 * clampf(p.y / 1.0, 0.0, 1.0)
				col.append(Color(tone.r * shade, tone.g * shade, tone.b * shade))
			for i in ix: idx.append(base + i)
		_save("shrub_" + "abc"[k], pos, nor, col, idx)
