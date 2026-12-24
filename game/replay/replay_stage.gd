class_name ReplayStage
extends Node3D
## OWNER H. Plays a ReplayData: rebuilds the map, blocks, props, vehicles, constraints and players from the start
## keyframe, then follows the frame stream (interpolated) and the event stream (block edits, effects, sounds).
## Used by the end-screen highlight, the clip editor preview and the offline clip renderer. It owns a Camera3D;
## the caller moves it (recorded camera, follow, orbit, free keyframes).
signal kill_feed(text: String)
signal highlight_hit(kind: String, text: String)

var data: ReplayData
var cam: Camera3D
var voxels: ReplayVoxels
var sound := true              ## false = muted (previews inside the running game)
var hide_names := false
var me := 0
var time := -1.0               ## clip time of the last advance()
var focus_radius := INF
var kills: Array = []          ## [[t, text]] shown by the HUD overlay
var _decor: Node3D
var _fx_root: Node3D
var _gfx: GfxEnv
var _props := {}               ## pid -> Prop
var _poses := {}               ## pid -> [Vector3, Quaternion] at frame _fi
var _moving := {}              ## pid -> [Vector3, Quaternion] pose at frame _fi + 1
var _veh := {}                 ## pid -> {speed, steer, rig}
var _avatars := {}             ## peer -> Avatar
var _infos := {}               ## peer -> {name, skin, team, disguise}
var _cur := {}                 ## decoded frame _fi
var _next := {}                ## decoded frame _fi + 1
var _fi := -1
var _ei := 0
var _ff := false
var _cons := {}                ## cid -> {kind, a, b, params, vis}
var _hide_me := false          ## first-person recorded view: do not draw the local avatar
var _names := {}               ## peer -> "Player N"
var _loaded := false
var _npcs := {}                ## nid -> NpcView (zombies)
var _loot := {}                ## id -> Node3D
var _projs := {}               ## id -> {node, vel, grav}
var _npc_frame := 0

func _init() -> void:
	name = "ReplayStage"

## Build the static parts (sky, map decoration, camera). Call once, after adding the stage to the tree.
## env: "full" = the game's own sky, grass and lamp lights (offline renderer, nothing else is running);
## "share" = reuse the running game's environment (previews inside a session); "none" = no sky (tests).
func setup(d: ReplayData, env := "full") -> void:
	data = d; me = int(d.meta.get("me", 0))
	cam = Camera3D.new(); cam.name = "Camera"; cam.near = 0.05; cam.far = 2500.0; cam.current = true; add_child(cam)
	var map := Registry.new_map(str(d.meta.get("map", "flatgrass")))
	voxels = ReplayVoxels.new(); voxels.name = "Voxels"; add_child(voxels)
	if env == "full":
		var shell := World.new(); shell.name = "Shell"; shell.voxels = voxels.shadow; add_child(shell)
		_gfx = GfxEnv.install(shell, map)
	elif env == "share": _share_environment()
	_decor = Node3D.new(); _decor.name = "Decor"; add_child(_decor)
	map.build_decor(_decor)
	_fx_root = Node3D.new(); _fx_root.name = "Fx"; add_child(_fx_root)
	for sh in _decor.find_children("*", "CollisionObject3D", true, false): (sh as CollisionObject3D).collision_layer = 0

## Previews inside a running session: same sky, fog and sun as the live world (the resources are shared).
func _share_environment() -> void:
	var live := Game.world.find_child("Gfx", false, false) as GfxEnv if Game.world != null else null
	var we := WorldEnvironment.new(); we.name = "Env"
	var sun := DirectionalLight3D.new(); sun.name = "Sun"
	if live != null:
		we.environment = live.env
		sun.rotation = live.sun.rotation; sun.light_energy = live.sun.light_energy; sun.light_color = live.sun.light_color
		sun.directional_shadow_max_distance = 90.0; sun.shadow_enabled = false
	else:
		we.environment = Environment.new(); sun.rotation_degrees = Vector3(-50, 35, 0)
	add_child(we); add_child(sun)

func _load_key() -> void:
	for p: Prop in _props.values(): if is_instance_valid(p): p.queue_free()
	_props.clear(); _poses.clear(); _moving.clear(); _veh.clear()
	for a: Avatar in _avatars.values(): if is_instance_valid(a): a.queue_free()
	_avatars.clear(); _infos.clear(); _cur = {}; _next = {}
	for c: Dictionary in _cons.values(): if c.vis != null and is_instance_valid(c.vis): c.vis.queue_free()
	_cons.clear()
	_clear_extras()
	var k := data.key
	voxels.load_chunks(k.chunks)
	for e: Array in k.props: _add_prop(e[0], e[1], e[2], e[3], e[4])
	for c: Array in k.cons: _add_con(c[0], c[1], c[2], c[3], c[4])
	for i: Array in k.infos: _set_info(i[0], i[1], i[2], i[3], i[4])
	var ex: Dictionary = k.get("extra", {})
	for z: Array in ex.get("npcs", []): _npc_add(z[0], z[1], z[2], z[3])
	for l: Array in ex.get("loot", []): _loot_add(l[0], l[1], l[2])
	for j: Array in ex.get("projs", []): _proj_add(j[0], j[1], j[2], j[3], j[4])
	_fi = -1; _ei = 0
	while _ei < data.events.size() and float(data.events[_ei][0]) <= data.t_start(): _ei += 1
	time = data.t_start() - 0.001
	_loaded = true

## Jump to clip time t (recorder clock). Cheap when moving forward, rebuilds from the keyframe when moving back.
func seek(t: float) -> void:
	if not _loaded or t < time - 0.0001: _load_key()
	_ff = true
	_step(t)
	_ff = false

## Move forward to t (and place everything between the last two frames).
func advance(t: float) -> void:
	if not _loaded: _load_key()
	if t < time: _load_key()
	_step(t)

func _step(t: float) -> void:
	t = clampf(t, data.t_start(), data.t_end())
	var dt := maxf(t - time, 0.0) if time >= data.t_start() else 0.0
	var n := data.times.size()
	# events up to t
	while _ei < data.events.size() and float(data.events[_ei][0]) <= t:
		_event(data.events[_ei]); _ei += 1
	# frames
	if _fi < 0 and n > 0:
		_fi = 0
		_cur = ReplayData.decode_frame(data.frames[0])
		_apply_cur()
		_next = ReplayData.decode_frame(data.frames[1]) if n > 1 else {}
		_begin_interval()
	while _fi + 1 < n and data.times[_fi + 1] <= t:
		_finish_interval()
		_fi += 1
		_cur = _next
		_apply_cur()
		_next = ReplayData.decode_frame(data.frames[_fi + 1]) if _fi + 1 < n else {}
		_begin_interval()
	var a := 0.0
	if _fi + 1 < n:
		var t0: float = data.times[_fi]; var t1: float = data.times[_fi + 1]
		a = clampf((t - t0) / maxf(t1 - t0, 0.0001), 0.0, 1.0)
	_place(a)
	_step_extras(dt)
	time = t

func _begin_interval() -> void:
	_moving.clear()
	for e: Array in _next.get("props", []): _moving[e[0]] = [e[1], e[2]]

func _finish_interval() -> void:
	for pid: int in _moving.keys():
		_poses[pid] = _moving[pid]
	_moving.clear()

func _apply_cur() -> void:
	for e: Array in _cur.props: _poses[e[0]] = [e[1], e[2]]
	var live := {}
	for e: Array in _cur.veh: live[e[0]] = e
	for pid: int in _veh.keys():
		if not live.has(pid): _veh[pid].speed = 0.0; _veh[pid].steer = 0.0
	for pid: int in live.keys():
		var v: Dictionary = _veh.get_or_add(pid, {"speed": 0.0, "steer": 0.0, "rig": null})
		v.speed = live[pid][1]; v.steer = live[pid][2]

func _place(a: float) -> void:
	for pid: int in _props.keys():
		var p: Prop = _props[pid]
		var pose: Array = _poses.get(pid, [])
		if pose.is_empty(): continue
		var pos: Vector3 = pose[0]; var q: Quaternion = pose[1]
		if _moving.has(pid):
			pos = pos.lerp(_moving[pid][0], a); q = q.slerp(_moving[pid][1], a)
		p.global_transform = Transform3D(Basis(q), pos)
	var cur_pl := {}
	for e: Dictionary in _cur.get("players", []): cur_pl[e.id] = e
	var nxt_pl := {}
	for e: Dictionary in _next.get("players", []): nxt_pl[e.id] = e
	for id: int in cur_pl.keys():
		var e: Dictionary = cur_pl[id]
		var av := _avatar(id)
		var pos: Vector3 = e.pos; var yaw: float = e.yaw; var vel: Vector3 = e.vel; var pitch: float = e.pitch
		if nxt_pl.has(id):
			var f: Dictionary = nxt_pl[id]
			if pos.distance_squared_to(f.pos) < 100.0:   # a teleport (respawn) is not smoothed
				pos = pos.lerp(f.pos, a); yaw = lerp_angle(yaw, f.yaw, a); vel = vel.lerp(f.vel, a); pitch = lerpf(pitch, f.pitch, a)
		av.position = pos
		av.visible = not (id == me and _hide_me)
		av.set_held((int(e.flags) >> PMsg.HELD_SHIFT) & PMsg.HELD_MASK)
		av.update_motion(get_process_delta_time(), vel, yaw, pitch, e.flags)
	for id: int in _avatars.keys():
		if not cur_pl.has(id): (_avatars[id] as Avatar).visible = false
	for pid: int in _veh.keys():
		var v: Dictionary = _veh[pid]
		var prop: Prop = _props.get(pid)
		if prop == null: continue
		if v.rig == null: v.rig = WheelRig.new(prop, Registry.prop(prop.def_id))
		var rig: WheelRig = v.rig
		rig._dust_t = 1.0e9
		rig.update(v.speed, v.steer, get_process_delta_time())
	_update_cons()

# --- entities -------------------------------------------------------------------------------------------------------
func _add_prop(pid: int, def_id: String, tint: int, pos: Vector3, q: Quaternion) -> void:
	if _props.has(pid) or not Registry.has_prop(def_id): return
	var p := Prop.new()
	p.setup(pid, def_id, true)
	p.collision_layer = 0; p.collision_mask = 0
	for c in p.get_children(): if c is CollisionShape3D: (c as CollisionShape3D).disabled = true
	p.tint = tint
	add_child(p)
	p.global_transform = Transform3D(Basis(q), pos)
	p.apply_look()
	_props[pid] = p
	_poses[pid] = [pos, q]

func _remove_prop(pid: int) -> void:
	var p: Prop = _props.get(pid)
	if p != null: p.queue_free()
	_props.erase(pid); _poses.erase(pid); _moving.erase(pid); _veh.erase(pid)

func _set_info(id: int, nm: String, skin: int, team: int, disguise: String) -> void:
	_infos[id] = {"name": nm, "skin": skin, "team": team, "disguise": disguise}
	if _avatars.has(id): _style(id)

func display_name(id: int) -> String:
	var nm: String = _infos.get(id, {}).get("name", "?")
	if not hide_names or id == me: return nm
	if not _names.has(id): _names[id] = "Player %d" % (_names.size() + 1)
	return _names[id]

func _style(id: int) -> void:
	var av: Avatar = _avatars[id]
	var inf: Dictionary = _infos.get(id, {})
	var o: Outfit = null
	var team_color := Color(0, 0, 0, 0)
	var looks: Variant = data.meta.get("looks") if data != null else null   # older clips have none
	var l: Variant = looks.get(id) if looks is Dictionary else null
	if l is Array and l.size() == 2 and l[0] is PackedByteArray and l[1] is Color:
		o = Outfit.from_bytes(l[0]); team_color = l[1]
	o = OutfitCheck.for_drawing(o) if o != null else WardrobeHub.default_look(id)
	av.set_view({"outfit": o, "team_color": team_color, "key": "replay%d" % id}, 0)
	av.set_label(display_name(id), Palette.team(clampi(int(inf.get("team", 0)), 0, 2)))
	av.set_disguise(str(inf.get("disguise", "")))

func _avatar(id: int) -> Avatar:
	var av: Avatar = _avatars.get(id)
	if av == null:
		av = Avatar.new(); av.name = "Player%d" % id
		add_child(av); _avatars[id] = av
		_style(id)
	return av

func set_first_person(on: bool) -> void: _hide_me = on

func avatar_of(id: int) -> Avatar: return _avatars.get(id)

func player_ids() -> Array: return _infos.keys()

## Eye position of a player in the current frame, or ZERO.
func player_pos(id: int) -> Vector3:
	var av: Avatar = _avatars.get(id)
	return av.position if av != null else Vector3.ZERO

func prop_pos(pid: int) -> Vector3:
	var p: Prop = _props.get(pid)
	return p.global_position if p != null else Vector3.ZERO

func recorded_camera() -> Dictionary:
	var c: Variant = _cur.get("cam")
	if c == null: return {}
	var xf: Transform3D = c; var fov: float = _cur.fov
	var nc: Variant = _next.get("cam")
	if nc != null and _fi + 1 < data.times.size():
		var t0: float = data.times[_fi]; var t1: float = data.times[_fi + 1]
		var a := clampf((time - t0) / maxf(t1 - t0, 0.0001), 0.0, 1.0)
		var xn: Transform3D = nc
		if xf.origin.distance_squared_to(xn.origin) < 100.0:
			xf = Transform3D(Basis(xf.basis.get_rotation_quaternion().slerp(xn.basis.get_rotation_quaternion(), a)), xf.origin.lerp(xn.origin, a))
		fov = lerpf(fov, float(_next.fov), a)
	return {"xf": xf, "fov": fov}

# --- zombies, loot and projectiles ---------------------------------------------------------------------------------------
func _clear_npcs() -> void:
	for v: NpcView in _npcs.values(): if is_instance_valid(v): v.queue_free()
	_npcs.clear()

func _clear_extras() -> void:
	_clear_npcs()
	for n: Node3D in _loot.values(): if is_instance_valid(n): n.queue_free()
	_loot.clear()
	for j: Dictionary in _projs.values(): if is_instance_valid(j.node): j.node.queue_free()
	_projs.clear()

func _npc_add(id: int, kind_index: int, pos: Vector3, yaw: float) -> void:
	if _npcs.has(id): return
	var v := NpcView.new()
	add_child(v)
	v.setup(id, NpcKinds.IDS[clampi(kind_index, 0, NpcKinds.IDS.size() - 1)], pos, yaw)
	_npcs[id] = v

## The 10-byte entries of NpcManager.SNAP: id u16, x y z u16, yaw u8, state u8.
func _npc_snap(bytes: PackedByteArray) -> void:
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	while b.get_available_bytes() >= 10:
		var id := b.get_u16()
		var pos := Vector3(b.get_u16(), b.get_u16(), b.get_u16()) / 65535.0 * 256.0 + Vector3(-64, -64, -64)
		var yaw := b.get_u8() / 255.0 * TAU
		var st := b.get_u8()
		var v: NpcView = _npcs.get(id)
		if v != null: v.push(pos, yaw, st)

func _loot_add(id: int, item: String, pos: Vector3) -> void:
	var n: Node3D = _loot.get(id)
	if n != null and is_instance_valid(n): n.position = pos; return
	n = Node3D.new(); n.name = "Loot%d" % id
	var sp := Sprite3D.new()
	sp.texture = ItemDefs.icon(item); sp.pixel_size = 0.0036; sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sp.shaded = false; sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD; sp.position.y = 0.32
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(sp)
	var disc := MeshInstance3D.new(); disc.mesh = ItemManager._disc_mesh(); disc.position.y = -0.27; disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(disc)
	add_child(n); n.position = pos
	_loot[id] = n

func _loot_del(id: int) -> void:
	var n: Node3D = _loot.get(id)
	if n != null and is_instance_valid(n): n.queue_free()
	_loot.erase(id)

func _proj_add(id: int, pos: Vector3, vel: Vector3, thrown: bool, grav: float) -> void:
	if _projs.has(id): return
	var node := MeshInstance3D.new()
	var m := SphereMesh.new(); m.radius = 0.09 if thrown else 0.1; m.height = m.radius * 2.0
	m.material = WeaponModels._mat(Color(0.3, 0.38, 0.22) if thrown else Color(0.95, 0.5, 0.15))
	node.mesh = m; node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node); node.position = pos
	_projs[id] = {"node": node, "vel": vel, "grav": grav}

func _proj_end(id: int, pos: Vector3) -> void:
	var j: Dictionary = _projs.get(id, {})
	if j.is_empty(): return
	_projs.erase(id)
	if is_instance_valid(j.node): j.node.queue_free()

func _step_extras(dt: float) -> void:
	_npc_frame += 1
	var dts := minf(dt, 0.1) if dt > 0.0 else get_process_delta_time()
	var gone := []
	for id: int in _npcs.keys():
		var v: NpcView = _npcs[id]
		if v.step(dts, _npc_frame, 0): gone.append(id)
	for id: int in gone:
		(_npcs[id] as NpcView).queue_free(); _npcs.erase(id)
	for j: Dictionary in _projs.values():
		if dt <= 0.0 or not is_instance_valid(j.node): continue
		j.vel.y -= j.grav * dt
		(j.node as Node3D).position += j.vel * dt

# --- constraints ------------------------------------------------------------------------------------------------------
func _add_con(cid: int, kind: String, a: int, b: int, params: Dictionary) -> void:
	if _cons.has(cid): return
	var c := {"kind": kind, "a": a, "b": b, "params": params, "vis": null}
	var pa: Prop = _props.get(a)
	if pa != null:
		match kind:
			"rope":
				var mi := MeshInstance3D.new()
				var cy := CylinderMesh.new(); cy.top_radius = 0.025; cy.bottom_radius = 0.025; cy.height = 1.0; cy.radial_segments = 6; cy.rings = 1
				var m := StandardMaterial3D.new(); m.albedo_color = Color(0.55, 0.38, 0.2); cy.material = m
				mi.mesh = cy; add_child(mi); c.vis = mi
			"axis":
				var mi := MeshInstance3D.new()
				var cm := CylinderMesh.new(); cm.top_radius = 0.07; cm.bottom_radius = 0.07; cm.height = 0.3
				var m := StandardMaterial3D.new(); m.albedo_color = Color(0.9, 0.75, 0.2); cm.material = m
				mi.mesh = cm
				var n: Vector3 = params.get("axis", Vector3.UP)
				var up := Vector3.RIGHT if absf(n.y) > 0.99 else Vector3.UP
				var root := Node3D.new(); root.add_child(mi); pa.add_child(root)
				root.global_transform = Transform3D(Basis.looking_at(n, up) * Basis.from_euler(Vector3(PI / 2, 0, 0)), params.get("pos", pa.global_position))
				c.vis = root
			"thruster":
				var mi := MeshInstance3D.new()
				var cm := CylinderMesh.new(); cm.top_radius = 0.1; cm.bottom_radius = 0.14; cm.height = 0.22
				var m := StandardMaterial3D.new(); m.albedo_color = Color(0.25, 0.27, 0.3); cm.material = m
				mi.mesh = cm
				var dir: Vector3 = params.get("dir", Vector3.UP)
				var up := Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP
				var root := Node3D.new(); root.add_child(mi); pa.add_child(root)
				root.transform = Transform3D(Basis.looking_at(-dir, up) * Basis.from_euler(Vector3(-PI / 2, 0, 0)), params.get("pos", Vector3.ZERO))
				c.vis = root
	_cons[cid] = c

func _remove_con(cid: int) -> void:
	var c: Dictionary = _cons.get(cid, {})
	if c.get("vis") != null and is_instance_valid(c.vis): c.vis.queue_free()
	_cons.erase(cid)

func _update_cons() -> void:
	for c: Dictionary in _cons.values():
		if c.kind != "rope" or c.vis == null or not is_instance_valid(c.vis): continue
		var pa: Prop = _props.get(c.a); var pb: Prop = _props.get(c.b) if c.b != 0 else null
		var mi: MeshInstance3D = c.vis
		if pa == null or (c.b != 0 and pb == null): mi.visible = false; continue
		var wa: Vector3 = pa.to_global(c.params.la)
		var wb: Vector3 = pb.to_global(c.params.lb) if pb else c.params.lb
		var d := wb - wa; var len := d.length()
		mi.visible = len > 0.01
		if len < 0.01: continue
		var y := d / len
		var x := y.cross(Vector3.UP if absf(y.y) < 0.99 else Vector3.RIGHT).normalized()
		mi.global_transform = Transform3D(Basis(x, y * len, x.cross(y)), (wa + wb) * 0.5)

# --- events -----------------------------------------------------------------------------------------------------------
func _event(e: Array) -> void:
	match e[1]:
		"blk": voxels.apply(e[2])
		"blkw": voxels.apply_wide(e[2])
		"padd": _add_prop(e[2], e[3], e[4], e[5], e[6])
		"pdel": _remove_prop(e[2])
		"ptint":
			var p: Prop = _props.get(e[2])
			if p != null: p.set_tint(e[3])
		"cadd": _add_con(e[2], e[3], e[4], e[5], e[6])
		"cdel": _remove_con(e[2])
		"pinfo": _set_info(e[2], e[3], e[4], e[5], e[6])
		"zadd": _npc_add(e[2], e[3], e[4], e[5])
		"zsnap": _npc_snap(e[2])
		"zdead":
			var zv: NpcView = _npcs.get(e[2])
			if zv != null:
				zv.die(e[3])
				if not _ff and sound: NSfx.play("zdeath", zv.position + Vector3.UP, 0.0, 1.0)
		"zevt":
			if e[3] == 4: _clear_npcs()
			elif not _ff and _npcs.has(e[2]):
				var zp: Vector3 = (_npcs[e[2]] as NpcView).position + Vector3.UP
				if sound and e[3] == 1: NSfx.play("zwindup", zp, -4.0, 1.0)
				elif sound and e[3] == 3: NSfx.play("zattack", zp, -8.0, 1.2)
		"ladd": _loot_add(e[2], e[3], e[4])
		"ldel": _loot_del(e[2])
		"jadd": _proj_add(e[2], e[3], e[4], e[5], e[6])
		"jend": _proj_end(e[2], e[3])
		"pgone":
			_infos.erase(e[2])
			if _avatars.has(e[2]): (_avatars[e[2]] as Avatar).queue_free(); _avatars.erase(e[2])
		_:
			if not _ff: _effect(e)

func _snd(n: String, pos: Variant = null) -> void:
	if sound: Sfx.play(n, pos)

## The report of the weapon with this id (its own sound when it has one).
func _gun_sound(wid: int, pos: Vector3) -> void:
	if not sound: return
	var def := WeaponNet.def_of(wid)
	if def.has("snd"): NSfx.play(def.snd, pos, 0.0, float(def.get("pitch", 1.0)))
	else: Sfx.play(str(def.get("sfx", "shoot")), pos)

func _effect(e: Array) -> void:
	match e[1]:
		"fx":
			var pos: Vector3 = e[3]; var extra: Vector3 = e[4]
			match e[2]:
				"explosion": _quiet(func() -> void: Fx.explosion(_fx_root, pos, extra.x))
				"drone_death": _quiet(func() -> void: Fx.explosion(_fx_root, pos, 1.5))
				"impact", "spark": _quiet(func() -> void: Fx.impact(_fx_root, pos, extra))
				"tracer": Fx.tracer(_fx_root, pos, extra)
		"shot":
			var av: Avatar = _avatars.get(e[2])
			var end: Vector3 = e[3]
			var start := end
			if av != null:
				av.shoot(); start = av.muzzle_global()
				_gun_sound(int(e[4]), start)
			Fx.tracer(_fx_root, start, end)
			if (e[5] as Vector3) != Vector3.ZERO: _quiet(func() -> void: Fx.impact(_fx_root, end, e[5]))
		"pfx":
			var pos: Vector3 = e[3]
			if e[2] == "break":
				_snd("break", pos); PropFx.burst(_fx_root, pos, e[4])
			else: _snd(e[2], pos)
		"sfx": _snd(e[2], e[3] if (e[3] as Vector3) != Vector3.ZERO else null)
		"death":
			var vic := display_name(e[2])
			var att := display_name(e[3]) if int(e[3]) != 0 else ""
			var line := "%s  >  %s" % [att, vic] if att != "" and e[3] != e[2] else "%s died" % vic
			kills.append([float(e[0]), line]); kill_feed.emit(line)
			var av: Avatar = _avatars.get(e[2])
			_snd("death", av.position if av else null)
		"swing":
			var sw: Avatar = _avatars.get(e[2])
			if sw != null:
				sw.shoot()
				_snd("swing", sw.position + Vector3.UP)
				if e[3]: _snd("melee_hit", sw.position + Vector3.UP)
		"hl": highlight_hit.emit(e[2], e[4])

## Runs an Fx call. Without sound the live game's sound output and camera shake are left untouched.
func _quiet(fn: Callable) -> void:
	if sound: fn.call(); return
	var local: LocalController = Game.world.players.local if Game.world != null and Game.world.players != null else null
	var shake := local.shake if local != null else 0.0
	Sfx._off = true
	fn.call()
	Sfx._off = false
	if local != null: local.shake = shake
