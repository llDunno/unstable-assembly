class_name FxPool
extends RefCounted
## The pool and the budget of every one-shot effect (polish plan 5.3: a hard cap, newest and nearest win). Particle bursts, sprites,
## decals and the block pop shells are taken from here and given back when they end, so an effect costs no allocation after its
## first use and the node count of a storm comes back (idle spare nodes are freed again after TRIM_AFTER seconds).
## The budget counts the `amount` of every burst that is still running: take() asks admit() first, which evicts the bursts
## farthest from the camera (older counts as farther) or, when the new one is the far one, makes it smaller or drops it.
## Continuous emitters that can be many (the fire slots) report their running particles with set_ambient(): the bursts get the cap
## minus that, so everything on screen together stays under the cap. Machines are few and small and are not counted; the held beams report their sparks with set_ambient("beams") and spark only on Medium and High.

const CAP_PARTICLES := [150, 300, 400]   ## live particles per Quality level (Low, Medium, High)
const CAP_DECALS := [16, 32, 48]
const KEEP := 8                           ## idle spare nodes kept per kind: Fx.warm builds this many, so the node count of a quiet game is the same before and after a storm
const TRIM_AFTER := 3.0
const MIN_BURST := 3                      ## a burst the budget can only give fewer than this is dropped

static var _free := {}                    ## kind -> Array of idle nodes (they stay hidden in the tree)
static var _live: Array[Dictionary] = []  ## running bursts: {ref, n, pos, t0, end}
static var _gen := 0
static var _trim_pending := false
static var dropped := 0                   ## bursts the budget refused or shrank since the start (tests print it)
static var _ambient := {}                 ## who -> particles it keeps running (set_ambient)
static var quiet := false                 ## Fx.warm: everything drawn is 1 mm big, so nobody sees the warm-up

static func clear_cache() -> void:
	_free.clear(); _live.clear(); _trim_pending = false; _ambient.clear()

static func cap() -> int: return int(CAP_PARTICLES[Quality.level()])

## A continuous emitter group (the fire) says how many particles it runs now; the bursts have the rest of the cap.
static func set_ambient(who: String, n: int) -> void:
	if n > 0: _ambient[who] = n
	else: _ambient.erase(who)

static func ambient_particles() -> int:
	var s := 0
	for k: String in _ambient: s += int(_ambient[k])
	return s
static func decal_cap() -> int: return int(CAP_DECALS[Quality.level()])

static func _cam_pos() -> Vector3:
	var tree := Engine.get_main_loop() as SceneTree
	var cam := tree.root.get_viewport().get_camera_3d() if tree != null and tree.root != null else null
	return cam.global_position if cam != null else Vector3.ZERO

## Particles of the bursts running now.
static func live_particles() -> int:
	_prune()
	var s := 0
	for e: Dictionary in _live: s += int(e.n)
	return s

static func _prune() -> void:
	var now := Time.get_ticks_msec()
	for i in range(_live.size() - 1, -1, -1):
		var e: Dictionary = _live[i]
		if now >= int(e.end) or (e.ref as WeakRef).get_ref() == null: _live.remove_at(i)

## How many of `n` particles at `pos` the budget lets through now (0 = none): room first, then the bursts farthest from the camera.
static func admit(n: int, pos: Vector3, _life: float) -> int:
	var asked := n
	var room := cap() - ambient_particles()
	_prune()
	var total := 0
	for e: Dictionary in _live: total += int(e.n)
	if total + n <= room: return n
	var cam := _cam_pos()
	var d_new := cam.distance_to(pos)
	var now := Time.get_ticks_msec()
	while total + n > room:
		var worst := -1; var worst_score := d_new
		for i in _live.size():
			var e: Dictionary = _live[i]
			var age := clampf(float(now - int(e.t0)) / maxf(float(int(e.end) - int(e.t0)), 1.0), 0.0, 1.0)
			var score := cam.distance_to(e.pos as Vector3) * (1.0 + age)
			if score > worst_score: worst = i; worst_score = score
		if worst < 0: break
		var v: Dictionary = _live[worst]
		total -= int(v.n); _live.remove_at(worst)
		var node := (v.ref as WeakRef).get_ref() as Node3D
		if node != null: release(node)
	if total + n > room: n = room - total
	if n < mini(MIN_BURST, asked): dropped += 1; return 0
	return n

## A burst emitter for `n` particles living `life` seconds at `pos`, or null when the budget has no room. A reused emitter keeps what
## the last burst of its kind set, so every kind sets the same properties every time. Call start() when it is configured.
static func take(kind: String, n: int, life: float, pos: Vector3) -> CPUParticles3D:
	var got := admit(n, pos, life)
	if got <= 0: return null
	if got < n: dropped += 1
	var p := acquire(kind) as CPUParticles3D
	if p == null:
		p = CPUParticles3D.new(); p.one_shot = true; p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		adopt(p, kind)
	p.amount = got; p.lifetime = life
	var now := Time.get_ticks_msec()
	_live.append({"ref": weakref(p), "n": got, "pos": pos, "t0": now, "end": now + int((life + 0.5) * 1000.0)})
	return p

## Puts a configured burst into `parent` at `pos`, plays it and gives it back `life + 0.5` s later.
static func start(p: CPUParticles3D, parent: Node3D, pos: Vector3) -> void:
	seat(p, parent)
	p.global_position = pos
	if quiet: p.scale_amount_min = 0.001; p.scale_amount_max = 0.001; p.scale_amount_curve = null
	p.restart(); p.emitting = true
	Fx._free_later(p, p.lifetime + 0.5)

## Puts a pooled node under `parent` (a node that is already in the tree is moved), visible.
static func seat(n: Node3D, parent: Node3D) -> void:
	if n.get_parent() == null: parent.add_child(n)
	elif n.get_parent() != parent: n.reparent(parent, false)
	n.visible = true

## Marks a new node as pooled: it goes back to the pool of `kind` when its effect ends.
static func adopt(n: Node, kind: String) -> void:
	n.set_meta("fxkind", kind)
	rearm(n)

## A new use of a pooled node: a timer of the last use can no longer give it back.
static func rearm(n: Node) -> void:
	_gen += 1; n.set_meta("fxgen", _gen)

## An idle node of this kind, or null. It is not visible and not in any particular place.
static func acquire(kind: String) -> Node3D:
	var list: Array = _free.get(kind, [])
	while not list.is_empty():
		var n: Variant = list.pop_back()
		if is_instance_valid(n) and not (n as Node).is_queued_for_deletion() and (n as Node).is_inside_tree():
			rearm(n); return n
	return null

## Gives a pooled node back: hidden, stopped, and spare ones beyond KEEP are freed after a while.
static func release(n: Node3D) -> void:
	if not is_instance_valid(n) or n.is_queued_for_deletion(): return
	n.visible = false
	if n is CPUParticles3D: (n as CPUParticles3D).emitting = false
	var kind := str(n.get_meta("fxkind", ""))
	if kind == "": n.queue_free(); return
	n.set_meta("fxgen", -2)   # a timer still pending for the last use must not give it back again
	if not _free.has(kind): _free[kind] = []
	var list: Array = _free[kind]
	if kind == "decal" and list.size() >= int(CAP_DECALS.back()): n.queue_free(); return   # the ring is the cap; its idle nodes stay when the level drops (hidden)
	if not list.has(n): list.append(n)
	if list.size() > (int(CAP_DECALS.back()) if kind == "decal" else KEEP) and not _trim_pending and n.is_inside_tree():
		_trim_pending = true
		n.get_tree().create_timer(TRIM_AFTER).timeout.connect(_trim)

static func _trim() -> void:
	_trim_pending = false
	for kind: String in _free:
		var list: Array = _free[kind]
		var keep: int = int(CAP_DECALS.back()) if kind == "decal" else KEEP   # the decal ring is its own cap
		while list.size() > keep:
			var n: Variant = list.pop_front()
			if is_instance_valid(n): (n as Node).queue_free()

## Idle spare nodes (tests: the node count of a quiet game).
static func idle_count() -> int:
	var s := 0
	for kind: String in _free: s += (_free[kind] as Array).size()
	return s
