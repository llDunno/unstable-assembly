extends Node
## Keys fit locks (DEPTH 241): a key painted like a locked door or chest turns its lock when carried to it and let go, for anybody who
## holds it; a key of another colour or an unpainted one does nothing; an owner still locks with crouch + E.
## ./gd run -- --host --map=void --port=32907 --no-ui --no-save --test=res://tests/g1_keys.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var me: PlayerInfo

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func locked(p: Prop) -> bool: return w.verbs.st.get(p.pid, 0) & UseVerbs.LOCKED != 0

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "g1_keys"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	T.ok(UseKeys.is_key("dungeon_key") and UseKeys.is_key("dungeon_keyring") and not UseKeys.is_key("dungeon_chest") and not UseKeys.is_key("kitchen_door_a"), "a Key and a Key Ring are keys")
	var chest_id := ""
	for id: String in Registry.prop_ids: if UseData.container(id) != "" and not Registry.prop(id).get("vehicle", false): chest_id = id; break
	var door := U.prop(w, "proto_door_a", Vector3(0, 1.1, -3), 0.0)
	var chest := U.prop(w, chest_id, Vector3(4, 0.5, -3), 0.0)
	var key := U.prop(w, "dungeon_key", Vector3(2, 0.2, -1.5), 0.0, false, 1)   # the owner's key, carried by a friend
	var wrong := U.prop(w, "dungeon_key", Vector3(-2, 0.2, -1.5), 0.0, false, 1)
	var plain := U.prop(w, "dungeon_keyring", Vector3(3.0, 0.2, -1.5), 0.0, false, 0)
	await wait(0.5)
	w.props.set_tint(door, 3); w.props.set_tint(chest, 3); w.props.set_tint(key, 3); w.props.set_tint(wrong, 5)
	w.verbs._toggle_lock(me, door); w.verbs._toggle_lock(me, chest)
	T.ok(locked(door) and locked(chest) and door.owner_peer == 1, "the owner locks a door and a chest")
	var p2 := U.fake(w, 3070, Vector3(0.6, 0.05, -1.0))
	U.aim_at(w, p2, Vector3(0.6, 0.05, -1.0), door.global_position)
	var list := w.verbs.verbs_of(door, p2, 2.0)
	T.ok(list[0].dim and "colour" in list[0].why, "a stranger is told what opens it (%s)" % [list[0].why])
	# a key of another colour
	T.ok(w.verbs.carry.start(p2, wrong) == "", "any player may carry a key (not his)")
	w.verbs.carry.drop(p2)
	await wait(0.1)
	T.ok(locked(door), "a key of another colour does not turn the lock")
	# the right key
	T.ok(w.verbs.carry.start(p2, key) == "", "the right key is picked up")
	w.verbs.carry.drop(p2)
	await wait(0.1)
	T.ok(not locked(door), "let go at the door it unlocks")
	var list2 := w.verbs.verbs_of(door, p2, 2.0)
	T.ok(not list2[0].dim, "and the stranger can open the door now")
	w.verbs.carry.start(p2, key)
	w.verbs.carry.drop(p2)
	await wait(0.1)
	T.ok(locked(door), "the same key locks it again")
	# a griefer spawns his own key and paints it to match: it is not the owner's key
	var fake := U.prop(w, "dungeon_key", Vector3(0.9, 0.2, -1.0), 0.0, false, 3070)
	await wait(0.2)
	w.props.set_tint(fake, 3)
	T.ok(not UseKeys.fits(fake, door) and UseKeys.fits(key, door), "a key made by another player does not fit, the owner's does")
	w.verbs.carry.start(p2, fake)
	w.verbs.carry.drop(p2)
	await wait(0.1)
	T.ok(locked(door), "the griefer's matching key leaves the lock shut")
	# the chest and an unpainted key
	U.aim_at(w, p2, Vector3(3.4, 0.05, -1.0), chest.global_position)
	w.verbs.carry.start(p2, key)
	w.verbs.carry.drop(p2)
	await wait(0.1)
	T.ok(not locked(chest), "the same colour opens the chest too")
	var plain_pid := plain.pid
	w.verbs.carry.start(p2, plain)
	w.verbs.carry.drop(p2)
	await wait(0.1)
	T.ok(not locked(chest) and not w.verbs.boxes.save(chest.pid).is_empty() and w.props.get_prop(plain_pid) == null, "a key that does not fit is put into the open chest like any prop")
	w.props.set_tint(chest, 0)
	w.verbs._toggle_lock(me, chest)
	var k0 := U.prop(w, "dungeon_key", Vector3(3.5, 0.2, -1.0), 0.0, false, 1)
	await wait(0.3)
	w.verbs.carry.start(p2, k0)
	w.verbs.carry.drop(p2)
	await wait(0.1)
	T.ok(locked(chest), "an unpainted lock and an unpainted key do not fit")
	U.drop_fake(w, 3070)
	T.finish(get_tree(), "g1_keys")
