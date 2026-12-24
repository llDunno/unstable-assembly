extends RefCounted
## Fake managers and map for the mode tests: they subclass the stubs and record what the modes ask of them.

class FakeMap extends MapDef:
	var pts := {}
	var spawn_list := [Transform3D(Basis(), Vector3(30, 10, 64)), Transform3D(Basis(), Vector3(100, 10, 64))]
	func modes() -> Array: return ["sandbox", "fortwars", "skystack", "prophunt", "brawl"]
	func title() -> String: return "Fake"
	func points(tag: String) -> Array: return pts.get(tag, [])
	func spawns(_team: int) -> Array: return spawn_list

class FakeVoxels extends VoxelWorld:
	var cells := {}
	func get_block(c: Vector3i) -> int: return cells.get(c, 0)
	func set_block(c: Vector3i, id: int, by := 0) -> bool:
		var old: int = cells.get(c, 0)
		if id == 0: cells.erase(c)
		else: cells[c] = id
		block_changed.emit(c, old, id, by)
		return true

class FakeProps extends PropManager:
	var next_pid := 1
	func spawn(def_id: String, xf: Transform3D, owner := 0, _frozen := false) -> Prop:
		var p := Prop.new()
		p.pid = next_pid; next_pid += 1
		p.def_id = def_id; p.def = Registry.prop(def_id); p.owner_peer = owner
		p.freeze = true; p.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC; p.health = 100.0
		add_child(p); p.global_transform = xf
		props[p.pid] = p
		prop_added.emit(p)
		return p
	func remove(pid: int, _broke := false) -> void:
		var p: Prop = props.get(pid)
		if p == null: return
		props.erase(pid); prop_removed.emit(p); p.queue_free()
	func set_user_frozen(p: Prop, on: bool) -> void: p.user_frozen = on

class FakeConstraints extends ConstraintManager:
	var links := {}   ## pid -> Array of connected pids (including itself)
	func connected_props(pid: int) -> Array: return links.get(pid, [pid])

class FakeCombat extends Combat:
	var log: Array = []
	func damage(vic: PlayerInfo, amount: int, att: PlayerInfo, cause: String, _dir := Vector3.ZERO) -> void:
		log.append(["damage", vic.id, amount, att.id if att else 0, cause])
	func heal(p: PlayerInfo, amount: int) -> void: log.append(["heal", p.id, amount]); p.health = mini(100, p.health + amount)
	func explode(pos: Vector3, radius: float, dmg: float, by := 0) -> void: log.append(["explode", pos, radius, dmg, by])
	func fx(kind: String, pos: Vector3, _extra := Vector3.ZERO) -> void: log.append(["fx", kind, pos])
	func count(kind: String) -> int: return log.filter(func(e): return e[0] == kind).size()

class FakePlayers extends PlayerManager:
	var log: Array = []
	func teleport(p: PlayerInfo, xf: Transform3D) -> void: log.append(["teleport", p.id, xf.origin]); p.position = xf.origin
	func set_frozen(p: PlayerInfo, on: bool) -> void: log.append(["frozen", p.id, on])
	func set_disguise(p: PlayerInfo, prop_id: String) -> void: log.append(["disguise", p.id, prop_id]); p.disguise = prop_id
	func count(kind: String) -> int: return log.filter(func(e): return e[0] == kind).size()

class FakeLogic extends LogicManager:
	var overrides := {}   ## hook name -> value
	var events: Array = []
	func rule(name: String, _args: Array) -> Variant: return overrides.get(name)
	func game_event(name: String, data: Dictionary) -> void: events.append([name, data])
	func count(name: String) -> int: return events.filter(func(e): return e[0] == name).size()
