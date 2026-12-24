class_name SoftProps
extends Node
## Soft props (docs/DEPTH.md item 245): a bush lets players through, rustles when somebody pushes through it and hides name tags and
## chat bubbles of whoever stands inside. Which props are soft is data (`soft.words` in data/use.json; a prop is soft when one of the
## words of its id is listed). A soft prop keeps its collision for shots, props and vehicles: only players' bodies pass, through
## collision exceptions on every body of a player (the local controller on a client, every proxy on the server).
## Child "Soft" of PropMatter, both sides; the sound and leaves are client only.
const EVERY := 0.25
const RUSTLE_GAP := 0.5
const RUSTLE_SPEED := 1.2
const MARGIN := 0.1

var matter: PropMatter
var props := {}           ## pid -> Prop
var _done := {}           ## "body id:pid" -> true once the exception exists
var _t := 0.0
var _clock := 0.0
var _rustled := {}        ## "who:pid" -> clock of the last rustle

## True when the definition is soft.
static func is_soft(def_id: String) -> bool:
	var words: Array = UseData.data().get("soft", {}).get("words", [])
	for w: String in def_id.split("_"):
		if w in words: return true
	return false

func note(p: Prop) -> void:
	if is_soft(p.def_id): props[p.pid] = p
	else: props.erase(p.pid)

func forget(pid: int) -> void:
	props.erase(pid)
	for k: String in _done.keys():   # a reused pid must get its collision exceptions again
		if k.ends_with(":%d" % pid): _done.erase(k)

## True when `point` (a world position, a head or a chest) is inside a soft prop.
func hides(point: Vector3) -> bool:
	for p: Prop in props.values():
		if is_instance_valid(p) and p.is_inside_tree() and AABB(-p.size * 0.5, p.size).grow(MARGIN).has_point(p.to_local(point)): return true
	return false

func _physics_process(dt: float) -> void:
	if props.is_empty(): return
	_t += dt; _clock += dt
	if _t < EVERY: return
	_t = 0.0
	_exceptions()
	if not Net.is_dedicated(): _rustle()

## Lets every body of a player pass through every soft prop (a body that arrives later is caught within a quarter second).
func _exceptions() -> void:
	if _done.size() > 512: _done.clear()   # exceptions are idempotent: dropping the memo only repeats them once
	var bodies: Array[PhysicsBody3D] = []
	var pm: PlayerManager = matter.world.players
	if pm.local != null and is_instance_valid(pm.local): bodies.append(pm.local)
	if Net.is_server():
		for peer: int in Game.players.keys():
			var sp := pm.server_player(peer)
			if sp != null and is_instance_valid(sp.proxy): bodies.append(sp.proxy)
	for pid: int in props.keys():
		var p: Prop = props[pid]
		if not is_instance_valid(p): props.erase(pid); continue
		for b in bodies:
			var key := "%d:%d" % [b.get_instance_id(), pid]
			if _done.has(key): continue
			_done[key] = true
			b.add_collision_exception_with(p)

## Client: somebody moving inside a bush makes it rustle and shed a few leaves.
func _rustle() -> void:
	var w := matter.world
	var who := {}
	var lc: LocalController = w.players.local
	if lc != null and lc.alive: who[Net.my_id()] = [lc.global_position, lc.velocity]
	for peer: int in Game.players.keys():
		if peer == Net.my_id(): continue
		var rp := w.players.node_of(peer) as RemotePlayer
		if rp != null: who[peer] = [rp.global_position, rp.vel]
	for pid: int in props:
		var p: Prop = props[pid]
		for peer: int in who:
			var at: Vector3 = who[peer][0]; var v: Vector3 = who[peer][1]
			if Vector2(v.x, v.z).length() < RUSTLE_SPEED: continue
			if not AABB(-p.size * 0.5, p.size).grow(MARGIN).has_point(p.to_local(at + Vector3.UP * 0.8)): continue
			var key := "%d:%d" % [peer, pid]
			if _clock - float(_rustled.get(key, -9.0)) < RUSTLE_GAP: continue
			_rustled[key] = _clock
			MatSound.play("scrape", Materials.id_of("plant"), at + Vector3.UP * 0.8, clampf(Vector2(v.x, v.z).length() / 5.0, 0.3, 1.0), p.mass)
			Fx.dust(w, at + Vector3.UP * 1.0, Color(0.22, 0.45, 0.16), 4, 0.25, 1.0, 0.5)
