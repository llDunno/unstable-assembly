class_name BeltView
extends Node3D
## Draws the belts and the items on them: one MultiMesh per belt tile kind and one per item type. Items are positioned from the segments'
## gap lists and extrapolated between the 10 Hz steps with the distance each item moved in the last one. Near players only.
const VIEW := 70.0
const SCALE := 1.3          ## items are drawn a little larger than they are, so they read from a distance
const KINDS := ["flat", "up", "down", "corner_r", "corner_l"]

var fm: FactoryManager
var sim: BeltSim
var _tiles := {}          ## kind -> MultiMeshInstance3D
var _items := {}          ## item id -> MultiMeshInstance3D
var _bufs := {}           ## item id -> Buf
var _by_idx: Array = []   ## item index -> Buf
var _dirty := true
var _last_steps := -1
var _step_at := 0.0
var _clock := 0.0
var shown_items := 0
var frame_us := 0
var _frame := 0

func setup(m: FactoryManager) -> void:
	fm = m; sim = m.sim
	for k in KINDS:
		var mmi := MultiMeshInstance3D.new()
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = FactoryModels.belt_tile(k); mm.instance_count = 0
		mmi.multimesh = mm; mmi.name = "Tiles_" + k; mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mmi.custom_aabb = AABB(Vector3(-4000, -400, -4000), Vector3(8000, 800, 8000))
		add_child(mmi); _tiles[k] = mmi
	fm.belt_changed.connect(func(_c: Vector3i) -> void: _dirty = true)

func mark_dirty() -> void: _dirty = true

class Buf:
	var data := PackedFloat32Array()
	var count := 0
	var mm: MultiMesh

func _item_node(item: String) -> MultiMeshInstance3D:
	if _items.has(item): return _items[item]
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = FactoryModels.item_mesh(item)
	mm.instance_count = 64; mm.visible_instance_count = 0
	mmi.multimesh = mm; mmi.material_override = FactoryModels.item_material(item); mmi.name = "Items_" + item
	mmi.custom_aabb = AABB(Vector3(-4000, -400, -4000), Vector3(8000, 800, 8000))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_items[item] = mmi
	var b := Buf.new(); b.data.resize(64 * 12); b.mm = mm
	_bufs[item] = b
	var idx := FactoryItems.idx(item)
	while _by_idx.size() <= idx: _by_idx.append(null)
	_by_idx[idx] = b
	return mmi

func _rebuild_tiles() -> void:
	_dirty = false
	var lists := {}
	for k in KINDS: lists[k] = []
	for key: int in sim.belts:
		var code: int = sim.belts[key]
		var slope := BeltSim.slope_of(code)
		var kind := "flat" if slope == 0 else ("up" if slope > 0 else "down")
		var sg: BeltSim.Seg = sim.seg_of.get(key)
		if slope == 0 and sg != null and sg.cells[0] == key and sg.corner != 0: kind = "corner_r" if sg.corner > 0 else "corner_l"
		var c := BeltSim.cell_of(key)
		lists[kind].append(Transform3D(Basis(Vector3.UP, -float(BeltSim.dir_of(code)) * PI * 0.5), Vector3(c) + Vector3(0.5, 0, 0.5)))
	for k in KINDS:
		var mm: MultiMesh = (_tiles[k] as MultiMeshInstance3D).multimesh
		var l: Array = lists[k]
		mm.instance_count = l.size()
		for i in l.size(): mm.set_instance_transform(i, l[i])

func _process(delta: float) -> void:
	_clock += delta
	if _dirty: _rebuild_tiles()
	if sim.steps != _last_steps:
		_last_steps = sim.steps; _step_at = _clock
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	# a busy factory is redrawn every second or third frame: the items still move smoothly enough at 20 to 30 Hz
	_frame += 1
	var every := 1 if shown_items < 700 else (2 if shown_items < 2600 else 3)
	if _frame % every != 0:
		frame_us = 0
		return
	var t0 := Time.get_ticks_usec()
	var cpos := cam.global_position
	var alpha := clampf((_clock - _step_at) / BeltSim.STEP, 0.0, 1.0)
	var budget := BeltSim.BASE_SPEED * sim.speed_factor * BeltSim.STEP
	for b: Buf in _bufs.values(): b.count = 0
	var total := 0
	for sg: BeltSim.Seg in sim.seg_list:
		var n := sg.ids.size()
		if n == 0 or not sg.active: continue
		var sc := BeltSim.cell_of(sg.key)
		if absf(sc.x + 0.5 - cpos.x) > VIEW or absf(sc.z + 0.5 - cpos.z) > VIEW: continue
		var p0 := BeltSim.point(sg, 0.0)
		var v := BeltSim.dir_vec(sg.dir, sg.slope)
		var fwd := v.normalized()
		var z := fwd.cross(Vector3.UP).normalized()
		var up := z.cross(fwd)
		var xx := z.x * SCALE; var xy := z.y * SCALE; var xz := z.z * SCALE
		var yx := up.x * SCALE; var yy := up.y * SCALE; var yz := up.z * SCALE
		var zx := -fwd.x * SCALE; var zy := -fwd.y * SCALE; var zz := -fwd.z * SCALE
		var corner_kind := "" if sg.corner == 0 else ("corner_r" if sg.corner > 0 else "corner_l")
		var yaw := Basis(Vector3.UP, -float(sg.dir) * PI * 0.5)
		var d := 0.0
		var running := not sg.jam
		var slen := sg.len
		var gaps := sg.gaps
		var ids := sg.ids
		var ms := sg.ms
		var k := sg.k
		for i in n:
			d += gaps[i]
			var s := slen - d
			if running: s += alpha * (ms[i] if i < k else budget)
			if s > slen: s = slen
			elif s < 0.0: s = 0.0
			var idx := ids[i]
			var buf: Buf = _by_idx[idx] if idx < _by_idx.size() else null
			if buf == null:
				_item_node(FactoryItems.id_of(idx)); buf = _by_idx[idx]
			var cnt := buf.count
			if (cnt + 1) * 12 > buf.data.size():
				buf.data.resize(buf.data.size() * 2)
				buf.mm.instance_count = buf.data.size() / 12
			var px: float; var py: float; var pz: float
			var ax := xx; var ay := xy; var az := xz; var cx := zx; var cy := zy; var cz := zz; var bx_ := yx; var by_ := yy; var bz_ := yz
			if corner_kind != "" and s < 1.0:
				var e := FactoryModels.tile_path(corner_kind, s)
				var pos := Vector3(sc) + Vector3(0.5, 0, 0.5) + yaw * (e[0] as Vector3)
				px = pos.x; py = pos.y; pz = pos.z
				var f := (yaw * (e[1] as Vector3)).normalized()
				var r := f.cross(Vector3.UP).normalized()
				ax = r.x * SCALE; ay = r.y * SCALE; az = r.z * SCALE
				cx = -f.x * SCALE; cy = -f.y * SCALE; cz = -f.z * SCALE
				bx_ = 0.0; by_ = SCALE; bz_ = 0.0
			else:
				px = p0.x + v.x * s; py = p0.y + v.y * s; pz = p0.z + v.z * s
			var o := cnt * 12
			buf.data[o] = ax; buf.data[o + 1] = bx_; buf.data[o + 2] = cx; buf.data[o + 3] = px
			buf.data[o + 4] = ay; buf.data[o + 5] = by_; buf.data[o + 6] = cy; buf.data[o + 7] = py
			buf.data[o + 8] = az; buf.data[o + 9] = bz_; buf.data[o + 10] = cz; buf.data[o + 11] = pz
			buf.count = cnt + 1
			total += 1
	for item: String in _items:
		var mm: MultiMesh = (_items[item] as MultiMeshInstance3D).multimesh
		var buf: Buf = _bufs[item]
		mm.visible_instance_count = buf.count
		if buf.count > 0: mm.buffer = buf.data
	shown_items = total
	frame_us = Time.get_ticks_usec() - t0
