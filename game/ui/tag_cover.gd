class_name TagCover
extends Node
## Client: name tags hide behind cover (docs/DEPTH.md item 258). Ten times a second one ray from the camera to each other
## player's head; if a block or a big prop is in the way the tag fades out, unless that player is on your team or the mode
## says tags show through walls (`tags_through_walls()` on the mode, optional). Chat bubbles use the same answer.
const HZ := 0.1
const NEAR := 2.2   ## closer than this (to the tag) the tag fades out: a billboard that near fills the screen with its outline (a big dark oval over Barricade's start)
var world: World
var covered := {}   ## peer -> true when something stands between the camera and that head
var _t := 0.0

func visible_to_me(peer: int) -> bool: return not covered.get(peer, false)

func _physics_process(dt: float) -> void:
	_t += dt
	if _t < HZ: return
	_t = 0.0
	var cam := world.players.camera()
	if cam == null: return
	var me := Game.me()
	var always: bool = world.mode.has_method("tags_through_walls") and bool(world.mode.call("tags_through_walls"))
	for peer: int in Game.players.keys():
		if peer == Net.my_id(): continue
		var rp := world.players.node_of(peer) as RemotePlayer
		var info: PlayerInfo = Game.players[peer]
		if rp == null: covered.erase(peer); continue
		var blocked := is_blocked(world, cam.global_position, rp.global_position + Vector3.UP * 1.9)
		var in_cover := blocked or world.matter.soft.hides(rp.global_position + Vector3.UP * 1.0) or world.matter.soft.hides(rp.global_position + Vector3.UP * 1.7)
		blocked = in_cover   # standing in a bush hides the tag like a wall does
		covered[peer] = blocked
		var mate: bool = me != null and info.team != 0 and info.team == me.team
		rp.avatar.tag_goal = 1.0 if (not blocked or mate or always) else 0.0
		if cam.global_position.distance_to(rp.global_position + Vector3.UP * 2.0) < NEAR: rp.avatar.tag_goal = 0.0

## True when something you cannot see through stands on the line from `from` to `to`: a block, decor, or a prop bigger than
## a crate. Glass and ice, ladders and small props are looked through (the ray goes on behind them).
static func is_blocked(world: World, from: Vector3, to: Vector3) -> bool:
	var origin := from
	var dir := (to - from).normalized()
	for i in 5:
		var dist := origin.distance_to(to)
		if dist < 1.0: return false
		var hit := world.aim(origin, dir, dist - 0.2, Layers.WORLD | Layers.PROPS)
		if hit.is_empty(): return false
		match str(hit.kind):
			"prop":
				var prop: Prop = world.props.get_prop(int(hit.ref))
				if prop != null and prop.size.y >= 1.2 and maxf(prop.size.x, prop.size.z) >= 1.0: return true
			"block":
				var id := world.voxels.get_block(hit.cell)
				if BlockTable.solid[id] == 1 and BlockTable.kind[id] != BlockTable.BLEND: return true
			_: return true
		origin = (hit.pos as Vector3) + dir * 0.06
	return false
