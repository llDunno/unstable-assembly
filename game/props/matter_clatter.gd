class_name MatterClatter
extends Node
## Item 256: props clatter and scrape. Entirely client side and silent on the wire: every 50 ms the tracker looks at how
## each awake prop near the camera moved (mirrors are interpolated snapshots, the listen host's props are the real
## bodies). A sudden loss of speed or a bounce is a hit: the prop's material sounds, heavier and faster is louder, and
## a hard fall also sounds the ground. A prop that keeps sliding along the ground with speed scrapes: a loop of its
## family, louder with speed and weight. Only the nearest few scrapes play.

const STEP := 0.05
const NEAR := 38.0
const HIT_MIN := 1.7             ## m/s of velocity change that counts as a hit
const TELEPORT := 35.0           ## a larger change is a teleport, not a hit
const SLIDE_MIN := 0.55
const MAX_SCRAPES := 3
const MAX_RAYS := 8
const COOLDOWN := 0.12

var matter: PropMatter

var _acc := 0.0
var _track := {}                 ## pid -> {pos, v, cool}
var _scraping: Array[String] = []

func _physics_process(dt: float) -> void:
	_acc += dt
	if _acc < STEP: return
	var step := _acc
	_acc = 0.0
	var cam := get_viewport().get_camera_3d()
	if cam == null: _stop_all(); return
	var cp := cam.global_position
	var props: Dictionary = matter.world.props.props
	var seen := {}
	var scrapes: Array = []
	var rays := 0
	for p: Prop in props.values():
		if not is_instance_valid(p): continue
		var pos := p.global_position
		if p.held_by != 0 or pos.distance_squared_to(cp) > NEAR * NEAR: continue
		if _at_rest(p):
			var tr: Dictionary = _track.get(p.pid, {})
			if tr.is_empty() or Vector3(tr.v).length() < 0.3: _track.erase(p.pid); continue
		seen[p.pid] = true
		var t: Dictionary = _track.get(p.pid, {})
		if t.is_empty():
			_track[p.pid] = {"pos": pos, "v": Vector3.ZERO, "cool": 0.0, "n": 0}
			continue
		var v := (pos - Vector3(t.pos)) / step
		var old: Vector3 = t.v
		var change := (old - v).length()
		t.cool = float(t.cool) - step
		t.n = int(t.n) + 1
		if int(t.n) > 2 and change > HIT_MIN and change < TELEPORT and float(t.cool) <= 0.0 and old.length() > v.length() * 0.9 - 0.2:
			_hit(p, change, old, v)
			t.cool = COOLDOWN
		var slide := Vector2(v.x, v.z).length()
		if slide > SLIDE_MIN and absf(v.y) < 0.4 and rays < MAX_RAYS and int(t.n) > 3:
			rays += 1
			if _grounded(p, pos): scrapes.append([slide * sqrt(p.mass), p, slide])
		t.pos = pos; t.v = v
	for pid: int in _track.keys(): if not seen.has(pid): _track.erase(pid)
	_scrape(scrapes)

func _at_rest(p: Prop) -> bool:
	return p.asleep if p.mirror else (p.sleeping or p.freeze)

func _hit(p: Prop, change: float, before: Vector3, after: Vector3) -> void:
	var strength := clampf(change * sqrt(p.mass) / 45.0, 0.0, 1.0)
	if strength < 0.07: return
	MatSound.play("hit", p.mat, p.global_position, strength, p.mass)
	if change > 3.2 and before.y < -2.0 and after.y > -0.5:
		var below := _ground_mat(p)
		if below >= 0 and MatSound.family(below) != MatSound.family(p.mat): MatSound.play("hit", below, p.global_position, strength * 0.6, p.mass)

func _ground_mat(p: Prop) -> int:
	var from := p.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (p.radius() + 0.25), Layers.WORLD | Layers.PROPS, [p.get_rid()])
	var h := matter.world.get_world_3d().direct_space_state.intersect_ray(q)
	if h.is_empty(): return -1
	var c: Node = h.collider
	if c is Prop: return (c as Prop).mat
	var cell := Vector3i((h.position - h.normal * 0.02).floor())
	var id := matter.world.voxels.get_block(cell)
	return BlockTable.mat[id] if id != 0 else -1

func _grounded(p: Prop, pos: Vector3) -> bool:
	var b := p.global_transform.basis
	var half := absf(b.x.y) * p.size.x * 0.5 + absf(b.y.y) * p.size.y * 0.5 + absf(b.z.y) * p.size.z * 0.5
	var q := PhysicsRayQueryParameters3D.create(pos, pos + Vector3.DOWN * (half + 0.12), Layers.WORLD | Layers.PROPS, [p.get_rid()])
	return not matter.world.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _scrape(list: Array) -> void:
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var keep: Array[String] = []
	for i in mini(list.size(), MAX_SCRAPES):
		var p: Prop = list[i][1]
		var speed: float = list[i][2]
		var key := "scrape%d" % p.pid
		var strength := clampf(speed / 5.0, 0.12, 1.0) * clampf(sqrt(p.mass) / 8.0, 0.25, 1.0)
		var pl := MatSound.loop(key, p.mat, "scrape", p.global_position, strength)
		if pl != null: pl.pitch_scale = clampf(0.8 + speed * 0.07, 0.8, 1.35)
		keep.append(key)
	for k in _scraping: if k not in keep: MatSound.stop_loop(k)
	_scraping = keep

func _stop_all() -> void:
	for k in _scraping: MatSound.stop_loop(k)
	_scraping.clear()

func _exit_tree() -> void:
	_stop_all()
