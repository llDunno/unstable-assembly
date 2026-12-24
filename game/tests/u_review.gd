extends Node
## Regression tests for the review of the use layer: modes forbid sitting and carrying, seats cannot be entered through walls,
## doors stop for blocks in their arc, locks survive a save, a locked box is closed on every path, a full barrel spills over
## several steps, an unfrozen door is not stale.
## ./gd run -- --host --map=void --port=27310 --no-ui --no-save --test=res://tests/u_review.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var me: PlayerInfo

## A mode that can forbid verbs and tools.
class StubMode extends GameMode:
	var verbs_ok := true
	var tools_ok := true
	func can_use_verb(_p: PlayerInfo, _verb: String, _prop: Node) -> bool: return verbs_ok
	func can_use_tool(_p: PlayerInfo, _tool: String, _prop: Node) -> bool: return tools_ok

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "u_review"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	await _mode_rules()
	await _walls()
	await _door_arc()
	await _stale_door()
	await _locks_survive_saves()
	await _locked_box()
	await _spill()
	T.finish(get_tree(), "u_review")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func slab(center: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = Layers.WORLD; b.collision_mask = 0
	b.set_meta("kind", "decor")
	var cs := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = size; cs.shape = s
	b.add_child(cs)
	w.add_child(b)
	b.global_position = center
	return b

func _mode_rules() -> void:
	var stub := StubMode.new(); stub.world = w
	var real := w.mode
	var chair := U.prop(w, "furniture_chair_a", Vector3(0, 0.5, -2.2), 0.0)
	var box := U.prop(w, "proto_box_a", Vector3(8, 0.3, -2.0), 0.0, false)
	await wait(0.4)
	w.mode = stub
	stub.verbs_ok = false
	U.aim_at(w, me, Vector3(0, 0.05, 0), chair.global_position)
	U.press_e(w, me)
	await wait(0.2)
	T.ok(me.vehicle == 0, "a mode that forbids verbs keeps E from seating the player (the Prop Hunt hider case)")
	Net.to_server(EMsg.VEH_USE, [chair.pid])
	await wait(0.2)
	T.ok(me.vehicle == 0, "and so does the seat message")
	T.ok(not w.vehicles.enter(me, chair), "VehicleManager.enter itself refuses")
	stub.verbs_ok = true
	stub.tools_ok = false
	T.ok(w.verbs.carry.start(me, box) != "" and w.verbs.carry.carried_by(1) == 0, "a mode without tools has no hands either: no carrying")
	T.ok(w.verbs.verbs_of(box, me, 1.5).all(func(v: Dictionary) -> bool: return v.verb != "carry"), "and the prompt does not offer it")
	stub.tools_ok = true
	w.mode = real
	T.ok(w.verbs.carry.start(me, box) == "" and w.verbs.carry.carried_by(1) == box.pid, "back in the sandbox the same prop is carried")
	w.verbs.carry.release(1)
	w.props.remove(chair.pid); w.props.remove(box.pid)

func _walls() -> void:
	var room := Vector3(40, 0, 40)
	var parts: Array[StaticBody3D] = [
		slab(room + Vector3(0, 1.5, 3), Vector3(6.4, 3, 0.4)), slab(room + Vector3(0, 1.5, -3), Vector3(6.4, 3, 0.4)),
		slab(room + Vector3(3, 1.5, 0), Vector3(0.4, 3, 6.4)), slab(room + Vector3(-3, 1.5, 0), Vector3(0.4, 3, 6.4))]
	var chair := U.prop(w, "furniture_chair_a", room + Vector3(0, 0.5, 1.5), 0.0)
	await wait(0.4)
	var thief := U.fake(w, 3701, room + Vector3(0, 0.05, 6.0))
	U.aim_at(w, thief, room + Vector3(0, 0.05, 6.0), chair.global_position)
	w.vehicles._sv_use(3701, [chair.pid])
	T.ok(thief.vehicle == 0, "the seat message does not seat somebody behind a wall (vehicle %d)" % thief.vehicle)
	U.press_e(w, thief)
	T.ok(thief.vehicle == 0, "E does not either")
	var inside := U.fake(w, 3702, room + Vector3(0, 0.05, -1.0))
	U.aim_at(w, inside, room + Vector3(0, 0.05, -1.0), chair.global_position)
	w.vehicles._sv_use(3702, [chair.pid])
	T.ok(inside.vehicle == chair.pid, "with a clear view the seat message still works")
	w.vehicles._sv_use(3702, [0])
	T.ok(inside.vehicle == 0, "and 0 leaves")
	U.drop_fake(w, 3701); U.drop_fake(w, 3702)
	for s in parts: s.queue_free()
	w.props.remove(chair.pid)

func _door_arc() -> void:
	var door := U.prop(w, "proto_door_a", Vector3(60, 1.05, 60), 0.0, false)
	var column := slab(Vector3(59.6, 1.5, 59.2), Vector3(1.0, 3.0, 1.0))   # in the arc: opened from +Z the door swings towards -Z
	await wait(0.4)
	U.aim_at(w, me, Vector3(60, 0.05, 63), door.global_position)
	U.press_e(w, me)
	await wait(1.5)
	var d: UseDoors.Door = w.verbs.doors.doors[door.pid]
	T.ok(absf(d.angle) < 85.0, "a door standing on the floor stops for a block in its arc (angle %.0f)" % d.angle)
	var hit := door.global_position.distance_to(Vector3(60, 1.05, 60))
	T.ok(not _overlaps(door, column), "and does not overlap it (%.2f m from its place)" % hit)
	column.queue_free()
	await wait(1.3)
	T.ok(is_equal_approx(absf(d.angle), 90.0), "it opens once the block is gone (angle %.0f)" % d.angle)
	w.props.remove(door.pid)

func _overlaps(prop: Prop, body: StaticBody3D) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.collision_mask = Layers.WORLD; q.margin = -0.03
	for c in prop.get_children():
		if c is CollisionShape3D:
			q.shape = (c as CollisionShape3D).shape; q.transform = (c as CollisionShape3D).global_transform
			for r: Dictionary in w.get_world_3d().direct_space_state.intersect_shape(q, 8):
				if r.collider == body: return true
	return false

func _stale_door() -> void:
	var door := U.prop(w, "proto_door_a", Vector3(100, 1.05, 20), 0.0, false)
	await wait(0.4)
	U.aim_at(w, me, Vector3(100, 0.05, 22), door.global_position)
	U.press_e(w, me)
	await wait(1.2)
	T.ok(w.verbs.doors.is_open(door.pid), "the door opened")
	w.props.set_user_frozen(door, false)
	await wait(0.2)
	T.ok(not w.verbs.doors.doors.has(door.pid) and w.verbs.st.get(door.pid, 0) & UseVerbs.OPEN == 0, "unfreezing a door makes it a loose prop again: no stale Close")
	var shown := w.verbs.verbs_of(door, me, 2.0)
	T.ok(shown.size() > 0 and shown[0].label == "Open", "the prompt says Open again (%s)" % [shown[0].label if shown.size() > 0 else "-"])
	door.global_position += Vector3(5, 0, 0)
	U.aim_at(w, me, Vector3(105, 0.05, 22), door.global_position)
	await wait(0.2)
	U.press_e(w, me)
	T.ok(w.verbs.doors.doors.has(door.pid) and door.user_frozen, "the very next E fixes it where it is and swings it")
	await wait(1.2)
	w.props.remove(door.pid)

func _locks_survive_saves() -> void:
	var owner := U.fake(w, 3711, Vector3(0, 0.05, 30)); owner.uid = "uid-review-owner"; owner.admin = false
	var other := U.fake(w, 3712, Vector3(2, 0.05, 30)); other.uid = "uid-review-other"; other.admin = false
	var chest := w.props.spawn("dungeon_chest", Transform3D(Basis(), Vector3(0, 0.49, 28)), 3711, true)
	var door := w.props.spawn("proto_door_a", Transform3D(Basis(), Vector3(4, 1.05, 28)), 3711, true)
	await wait(0.3)
	w.verbs.set_bit(chest.pid, UseVerbs.LOCKED, true); w.verbs.set_bit(door.pid, UseVerbs.LOCKED, true)
	var data := w.props.save_data().filter(func(e: Dictionary) -> bool: return e.get("t", "") == "prop" and e.def in ["dungeon_chest", "proto_door_a"])
	T.ok(data.size() == 2 and data.all(func(e: Dictionary) -> bool: return e.use.get("owner_uid", "") == "uid-review-owner"), "a save keeps who owns a lockable prop (by identity, not by peer id)")
	w.props.remove(chest.pid); w.props.remove(door.pid)
	w.props.load_data(data)
	var chest2: Prop = null
	var door2: Prop = null
	for p: Prop in w.props.props.values():
		if p.def_id == "dungeon_chest": chest2 = p
		if p.def_id == "proto_door_a" and p.global_position.x > 3: door2 = p
	T.ok(chest2 != null and chest2.owner_peer == 3711 and door2.owner_peer == 3711, "a loaded lock goes back to its owner when that player is in the game")
	T.ok(w.verbs.owns(owner, chest2) and not w.verbs.owns(other, chest2) and w.verbs.st.get(chest2.pid, 0) & UseVerbs.LOCKED != 0, "the owner, who is not an admin, opens their own lock; a stranger cannot")
	# the owner joins after the load
	owner.uid = "uid-gone"   # the owner is not around when the save loads
	w.props.remove(chest2.pid)
	w.props.load_data(data)
	for p: Prop in w.props.props.values(): if p.def_id == "dungeon_chest": chest2 = p
	T.ok(chest2.owner_peer == 0 and w.verbs.st.get(chest2.pid, 0) & UseVerbs.LOCKED != 0, "without its owner a loaded lock stays locked and waits")
	var late := U.fake(w, 3713, Vector3(0, 0.05, 34)); late.uid = "uid-review-owner"; late.admin = false
	w.verbs._claim_loaded(late)
	T.ok(chest2.owner_peer == 3713 and w.verbs.owns(late, chest2), "and when the owner joins later, they get it then")
	# an unowned, unlocked prop can be locked by anybody, and then belongs to them
	var free := w.props.spawn("dungeon_chest", Transform3D(Basis(), Vector3(8, 0.49, 28)), 0, true)
	T.ok(w.verbs.owns(other, free), "anybody may lock a thing nobody owns")
	w.verbs._toggle_lock(other, free)
	T.ok(free.owner_peer == 3712 and w.verbs.owns(other, free) and not w.verbs.owns(owner, free), "and it is theirs from then on")
	for p: Prop in w.props.props.values(): if p.def_id in ["dungeon_chest", "proto_door_a"]: w.props.remove(p.pid)
	U.drop_fake(w, 3711); U.drop_fake(w, 3712); U.drop_fake(w, 3713)

func _locked_box() -> void:
	var chest := w.props.spawn("dungeon_chest", Transform3D(Basis(), Vector3(20, 0.49, 100)), 1, false)
	var thief := U.fake(w, 3721, Vector3(20, 0.05, 98)); thief.admin = false
	await wait(0.4)
	w.verbs.set_bit(chest.pid, UseVerbs.LOCKED, true)
	var burger := w.props.spawn("kitchen_ketchup", Transform3D(Basis(), Vector3(20, 0.3, 98.6)), 3721)
	await wait(0.3)
	T.ok(w.verbs.boxes.open(thief, chest) == "Locked" and w.verbs.boxes.viewing.get(3721, 0) == 0, "a stranger cannot open a locked chest")
	T.ok(w.verbs.boxes.put(thief, chest, burger) == "Locked", "nor put things into it")
	w.verbs.carry.start(thief, burger)
	w.verbs._sv_store(3721, [chest.pid, burger.pid])
	T.ok(w.verbs.boxes.item_count(chest.pid) == 0 and w.props.props.has(burger.pid), "the store message is refused too")
	w.verbs.set_bit(chest.pid, UseVerbs.LOCKED, false)
	T.ok(w.verbs.boxes.put(thief, chest, burger) == "" and w.verbs.boxes.item_count(chest.pid) == 1, "unlocked, it takes the prop")
	w.props.remove(chest.pid)
	U.drop_fake(w, 3721)

func _spill() -> void:
	var barrel := w.props.spawn("dungeon_barrel_large_decorated", Transform3D(Basis(), Vector3(100, 0.6, 60)), 1, false)
	await wait(0.4)
	var stacks: Array = []
	for i in 24: stacks.append(["kitchen_knife", 0, 16])
	w.verbs.boxes.load_state(barrel.pid, stacks)
	var total := w.verbs.boxes.item_count(barrel.pid)
	T.ok(total == 384, "a barrel holds 24 stacks of knives (%d)" % total)
	var before := w.props.props.size()
	w.props.damage(barrel, 100000.0, 1)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var first := w.props.props.size() - (before - 1)
	T.ok(first <= UseContainers.SPILL_PER_STEP * 2, "a break lets out only a dozen props per step, not all at once (%d after two steps)" % first)
	await wait(1.5)
	var out := w.props.props.size() - (before - 1)
	T.ok(out == UseContainers.MAX_SPILL, "and a break spills at most %d (%d)" % [UseContainers.MAX_SPILL, out])
	for p: Prop in w.props.props.values().duplicate(): if p.def_id == "kitchen_knife": w.props.remove(p.pid)
