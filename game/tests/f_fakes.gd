class_name FFakes
extends RefCounted
## Test doubles for the other owners' managers (they are stubs in this work copy) and helpers to spawn gadget props.
class FakeVoxels extends VoxelWorld:
	var cells := {}
	var sets: Array = []
	func get_block(c: Vector3i) -> int: return cells.get(c, 0)
	func set_block(c: Vector3i, id: int, by := 0) -> bool:
		cells[c] = id; sets.append([c, id, by]); return true
	func set_blocks(list: Array, id: int, by := 0, _hand := false) -> void:
		for c in list: set_block(c, id, by)

class FakeCombat extends Combat:
	var log: Array = []
	func damage(vic: PlayerInfo, amount: int, att: PlayerInfo, cause: String, _dir := Vector3.ZERO) -> void:
		log.append(["damage", vic.id, amount, att.id if att else 0, cause]); vic.health -= amount
	func heal(p: PlayerInfo, amount: int) -> void: log.append(["heal", p.id, amount]); p.health += amount
	func explode(pos: Vector3, radius: float, dmg: float, by := 0) -> void: log.append(["explode", pos, radius, dmg, by])

class FakePlayers extends PlayerManager:
	var log: Array = []
	func teleport(p: PlayerInfo, xf: Transform3D) -> void: log.append(["teleport", p.id, xf.origin]); p.position = xf.origin
	func kill(p: PlayerInfo, _att: PlayerInfo, cause: String) -> void: log.append(["kill", p.id, cause]); p.alive = false
	func impulse(p: PlayerInfo, v: Vector3) -> void: log.append(["impulse", p.id, v])
	func set_frozen(p: PlayerInfo, on: bool) -> void: log.append(["freeze", p.id, on])
	func spawn(p: PlayerInfo) -> void: log.append(["spawn", p.id])

class FakeMode extends GameMode:
	var deny_x_over := 1000
	var set_time_calls: Array = []
	var custom_score := 0
	func can_edit_block(_p: PlayerInfo, cell: Vector3i, _id: int) -> bool: return cell.x <= deny_x_over
	func set_time(t: float) -> void: set_time_calls.append(t); time_left = t
	func set_team_score(team: int, score: int) -> void: team_scores[team] = score

static func player(id: int, pname: String, admin := false, pos := Vector3.ZERO) -> PlayerInfo:
	var p := PlayerInfo.new(); p.uid = "uid_" + pname
	p.id = id; p.name = pname; p.admin = admin; p.ready = true; p.alive = true; p.position = pos
	Game.players[id] = p
	return p

## Swaps the managers a server-side logic test talks to for doubles; returns them in a dictionary.
static func install(w: World) -> Dictionary:
	var f := {"voxels": FakeVoxels.new(), "combat": FakeCombat.new(), "players": FakePlayers.new(), "mode": FakeMode.new()}
	for k in f: w.add_child(f[k])
	f.voxels.world = w; w.voxels = f.voxels; w.combat = f.combat; w.players = f.players; w.mode = f.mode; f.mode.world = w
	return f

## A gadget prop as PropManager.spawn would make it: node in the tree, registered, signal emitted.
static func spawn(w: World, def_id: String, pos: Vector3, owner: int, pid := 0, frozen := true) -> Prop:
	var p := Prop.new()
	p.pid = pid if pid > 0 else w.props.props.size() + 1
	p.def_id = def_id; p.def = Registry.prop(def_id); p.owner_peer = owner
	p.freeze = frozen
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new(); b.size = Registry.prop_size(def_id); shape.shape = b
	p.add_child(shape)
	if not Net.is_dedicated(): p.add_child(Registry.prop_visual(def_id))
	p.set_meta("kind", "prop"); p.set_meta("ref", p.pid)
	p.collision_layer = Layers.PROPS
	w.props.add_child(p)
	p.global_position = pos
	w.props.props[p.pid] = p
	w.props.prop_added.emit(p)
	return p

static func remove(w: World, pid: int) -> void:
	var p: Prop = w.props.props.get(pid)
	if p == null: return
	w.props.prop_removed.emit(p)
	w.props.props.erase(pid)
	p.queue_free()
