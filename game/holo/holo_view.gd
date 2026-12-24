class_name HoloView
extends Node3D
## Team V6 (Tabletop Replay Hologram). Plays one HoloClip as a 2 m cube above a table, at 1:16: the cut-out of the blocks (the game's own
## ChunkMesher through ReplayVoxels, at most eight chunks), the props (their real models, no bodies) and the players (their real looks
## from the wardrobe, or a plain one for somebody who left). Client only; nothing here reads the network. A view farther than FAR metres
## from the camera is hidden and idle.
const FAR := 40.0
const BOX := Color(0.95, 0.65, 0.23, 0.55)

var clip: HoloClip
var time := 0.0
var names_on := false
var far := false              ## farther than FAR from the camera: the hub does not advance it
var voxels: ReplayVoxels
var _root: Node3D
var _props: Array[Node3D] = []
var _avatars: Array[Avatar] = []
var _cur_p: Array = []         ## per prop slot [pos, quat, visible]
var _nxt_p: Array = []
var _cur_q: Array = []         ## per player slot [pos, yaw, flags, visible]
var _nxt_q: Array = []
var _fi := -1
var _ei := 0
var _dirty_terrain := false
var _wait := 0.0

func setup(c: HoloClip, top: Vector3) -> void:
	clip = c
	name = "HoloView"
	position = top
	_root = Node3D.new(); _root.name = "Cut"
	_root.scale = Vector3.ONE * HoloClip.SCALE
	_root.position = Vector3(-HoloClip.SIZE * HoloClip.SCALE * 0.5, 0.03, -HoloClip.SIZE * HoloClip.SCALE * 0.5)
	add_child(_root)
	voxels = ReplayVoxels.new(); voxels.name = "Blocks"; _root.add_child(voxels)
	_load_terrain()
	for d: Array in clip.prop_defs:
		var n := Node3D.new(); n.add_child(Registry.prop_visual(str(d[0]))); n.visible = false
		_root.add_child(n); _props.append(n); _cur_p.append([Vector3.ZERO, Quaternion.IDENTITY, false])
	for i in clip.player_ids.size():
		var av := Avatar.new(); av.name = "Figure%d" % i; av.visible = false
		_root.add_child(av); _avatars.append(av); _cur_q.append([Vector3.ZERO, 0.0, 0, false])
		_style(i)
	_frame_box()
	_reset()

func _frame_box() -> void:
	var m := ArrayMesh.new()
	var pts := PackedVector3Array()
	var s := float(HoloClip.SIZE)
	var corners: Array[Vector3] = []
	for k in 8: corners.append(Vector3(s * (k & 1), s * ((k >> 1) & 1), s * ((k >> 2) & 1)))
	for k in 8:
		for bit in [1, 2, 4]:
			if k & bit == 0: pts.append(corners[k]); pts.append(corners[k | bit])
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = pts
	m.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.albedo_color = BOX; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.name = "Frame"; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(mi)

## The cut-out's blocks as the chunk data ReplayVoxels takes: eight chunks at (0..1, 0..1, 0..1) of its 8 x 3 x 8 grid.
func _terrain_chunks() -> Array:
	var src := []
	for i in ReplayVoxels.COUNT: src.append(PackedByteArray())
	var S := HoloClip.SIZE
	for cy in 2:
		for cz in 2:
			for cx in 2:
				var ids := PackedInt32Array(); ids.resize(4096)
				var wide := false; var any := false
				for y in 16: for z in 16: for x in 16:
					var id := clip.terrain[((cy * 16 + y) * S + cz * 16 + z) * S + cx * 16 + x]
					ids[y * 256 + z * 16 + x] = id
					if id > 255: wide = true
					if id != 0: any = true
				if not any: continue
				var b := PackedByteArray()
				if wide:
					b.resize(8192)
					for k in 4096: b[k * 2] = ids[k] & 255; b[k * 2 + 1] = ids[k] >> 8
				else:
					b.resize(4096)
					for k in 4096: b[k] = ids[k]
				src[(cy * ReplayVoxels.NZ + cz) * ReplayVoxels.NX + cx] = b
	return src

func _load_terrain() -> void:
	voxels.load_chunks(_terrain_chunks())
	_dirty_terrain = false

func _style(slot: int) -> void:
	var peer := int(clip.player_ids[slot])
	var av := _avatars[slot]
	var info: PlayerInfo = Game.players.get(peer)
	var look: Dictionary = WardrobeHub.view(peer) if info != null else {"outfit": WardrobeHub.default_look(peer), "team_color": Color(0, 0, 0, 0), "key": "holo%d" % peer}
	av.set_view(look, 2)
	var label := ""
	if names_on and clip.names and info != null: label = info.name
	av.set_label(label, Palette.team(clampi(info.team if info != null else 0, 0, 2)))

func set_names(on: bool) -> void:
	names_on = on
	for i in _avatars.size(): _style(i)

# --- playback -----------------------------------------------------------------------------------------
func _reset() -> void:
	_fi = -1; _ei = 0
	for c: Array in _cur_p: c[2] = false
	for c: Array in _cur_q: c[3] = false
	if _dirty_terrain: _load_terrain()
	_advance()

## Applies the next frame's changes (and the block edits of that frame) to the current state.
func _advance() -> void:
	_fi += 1
	var f: Dictionary = clip.frames[_fi]
	for e: Array in f.p: _cur_p[e[0]] = [e[1], e[2], true]
	for s in f.pg: _cur_p[s][2] = false
	for e: Array in f.q: _cur_q[e[0]] = [e[1], e[2], e[3], true]
	for s in f.qg: _cur_q[s][3] = false
	var batch := PackedInt32Array(); var wide := PackedInt32Array()
	while _ei < clip.events.size() / 3 and clip.events[_ei * 3] <= _fi:
		var cell := int(clip.events[_ei * 3 + 1]); var id := int(clip.events[_ei * 3 + 2]); _ei += 1
		var S := HoloClip.SIZE
		var wcell := (((cell / (S * S)) * 128) + (cell / S) % S) * 128 + cell % S     # the cut-out's cell in ReplayVoxels' 128-wide grid
		if id > 255: wide.append(wcell); wide.append(id)
		else: batch.append((wcell << 8) | id)
	if not batch.is_empty(): voxels.apply(batch); _dirty_terrain = true
	if not wide.is_empty(): voxels.apply_wide(wide); _dirty_terrain = true
	_nxt_p = _cur_p.duplicate(true); _nxt_q = _cur_q.duplicate(true)
	if _fi + 1 < clip.frames.size():
		var g: Dictionary = clip.frames[_fi + 1]
		for e: Array in g.p: _nxt_p[e[0]] = [e[1], e[2], true]
		for s in g.pg: _nxt_p[s][2] = false
		for e: Array in g.q: _nxt_q[e[0]] = [e[1], e[2], e[3], true]
		for s in g.qg: _nxt_q[s][3] = false

## Shows the clip at `t` seconds (it may jump back: the clip starts over).
func show_at(t: float, dt := 0.0) -> void:
	time = clampf(t, 0.0, clip.duration())
	var pos := time * clip.hz
	var f := mini(int(pos), clip.frames.size() - 1)
	if f < _fi: _reset()
	while _fi < f: _advance()
	var a := 0.0 if f >= clip.frames.size() - 1 else pos - float(f)
	for i in _props.size():
		var c: Array = _cur_p[i]; var n: Array = _nxt_p[i]
		var vis: bool = c[2]
		_props[i].visible = vis
		if not vis: continue
		var p: Vector3 = c[0]; var q: Quaternion = c[1]
		if n[2]:
			p = p.lerp(n[0], a); q = q.slerp(n[1], a)
		_props[i].transform = Transform3D(Basis(q), p)
	for i in _avatars.size():
		var c: Array = _cur_q[i]; var n: Array = _nxt_q[i]
		var av := _avatars[i]
		av.visible = c[3]
		if not c[3]: continue
		var p: Vector3 = c[0]; var yaw: float = c[1]
		var vel := Vector3.ZERO
		if n[3]:
			var p2: Vector3 = n[0]
			vel = (p2 - p) * clip.hz
			if p.distance_squared_to(p2) < 25.0: p = p.lerp(p2, a); yaw = lerp_angle(yaw, n[1], a)
		av.position = p
		av.update_motion(dt, vel, yaw, 0.0, int(c[2]))

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	far = cam != null and global_position.distance_to(cam.global_position) > FAR
	if _root.visible == far: _root.visible = not far
	if far: return
	voxels.pump(2, 2500)

func free_view() -> void:
	queue_free()
