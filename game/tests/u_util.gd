extends RefCounted
## Helpers of the u_* tests (the E verbs): fake players that press E through the real server path, a spawner that waits
## for props to settle, and the ray alignment the server uses.
const T := preload("res://tests/b_util.gd")

## A second (or third...) player for the server: not connected, but known to Game, PlayerManager and the physics.
static func fake(world: World, peer: int, pos: Vector3, yaw := 0.0, pitch := 0.0) -> PlayerInfo:
	var p := PlayerInfo.new()
	p.id = peer; p.name = "Fake%d" % peer; p.ready = true; p.alive = true; p.position = pos; p.yaw = yaw; p.pitch = pitch
	Game.players[peer] = p
	var sp := world.players._record(peer)
	sp.reset_motion(pos); sp.set_proxy_enabled(true)
	return p

static func drop_fake(world: World, peer: int) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p != null: world.vehicles.player_left(peer)
	world.verbs.player_left(peer)
	world.players.despawn(peer)
	Game.players.erase(peer)

## Put the player at `pos` and aim at `target` (world point).
static func aim_at(world: World, p: PlayerInfo, pos: Vector3, target: Vector3) -> void:
	p.position = pos
	var sp := world.players.server_player(p.id)
	if sp != null: sp.reset_motion(pos)
	var d := target - (pos + Vector3.UP * PlayerManager.EYE)
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = asin(clampf(d.y / d.length(), -1.0, 1.0))
	if p.id == 1: pose_local(world, p)

## The host plays peer 1 through a real LocalController that streams its own state; hold it where the test put the player.
static func pose_local(world: World, p: PlayerInfo) -> void:
	var lc := world.players.local
	if lc == null: return
	lc.bot = {"yaw": p.yaw, "pitch": p.pitch}
	lc.place(p.position, p.yaw, lc.corr_echo)
	lc.pitch = p.pitch

## E from player `p` (peer 1 uses the real message path, others call the server handler).
static func press_e(world: World, p: PlayerInfo) -> void:
	if p.id == 1: Net.to_server(PMsg.USE)
	else: world.players._sv_use(p.id, [])

static func settle(tree: SceneTree, seconds := 0.6) -> void:
	await tree.create_timer(seconds).timeout

## Spawns a frozen prop (so that it stays where the test wants it) and waits a frame.
static func prop(world: World, def_id: String, pos: Vector3, yaw := 0.0, frozen := true, owner := 1) -> Prop:
	var p := world.props.spawn(def_id, Transform3D(Basis(Vector3.UP, yaw), pos), owner, frozen)
	return p
