extends Node
## Doors, windows and grates (docs/DEPTH.md items 237, 238, 279): E swings a door about its hinge edge, it waits for anybody in
## its way and never crushes, owners lock it, windows and grates swap with their open sibling.
## ./gd run -- --host --map=void --port=27303 --no-ui --no-save --test=res://tests/u_door.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "u_door"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	await _swing()
	await _crush()
	await _lock()
	await _windows()
	await _save()
	T.finish(get_tree(), "u_door")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _swing() -> void:
	var door := U.prop(w, "proto_door_a", Vector3(0, 1.05, -2.5), 0.0, false)
	await wait(0.4)
	U.aim_at(w, me, Vector3(0, 0.05, 0), door.global_position)
	var v := w.verbs.verb_for(w.aim(w.players.eye(me), w.players.look(me), 7.0, Layers.WORLD | Layers.PROPS))
	T.ok(v.get("label", "") == "Open" and v.get("noun", "") == "Door A", "the prompt says Open on a door")
	U.press_e(w, me)
	T.ok(w.verbs.doors.doors.has(door.pid) and door.user_frozen, "the first E fixes the standing door in place and starts the swing")
	await wait(0.25)
	var mid: float = absf(w.verbs.doors.doors[door.pid].angle)
	T.ok(mid > 10.0 and mid < 85.0, "it swings, not jumps (%.0f degrees after 0.25 s)" % mid)
	await wait(0.8)
	var d: UseDoors.Door = w.verbs.doors.doors[door.pid]
	T.ok(is_equal_approx(d.angle, 90.0) and not d.moving, "it ends at 90 degrees (%.1f)" % d.angle)
	var hinge := Vector3(-0.6, 1.05, -2.5)
	T.ok(absf(door.global_position.x - hinge.x) < 0.1 and absf(door.global_position.z - (hinge.z - 0.6)) < 0.1, "about the hinge edge, away from the opener: %s" % [door.global_position])
	T.ok(door.freeze and door.freeze_mode == RigidBody3D.FREEZE_MODE_STATIC, "and rests as a fixed prop")
	var v2 := w.verbs.verb_for(w.aim(Vector3(0, 1.6, 0), (door.global_position + Vector3(0, 0, 0.3) - Vector3(0, 1.6, 0)).normalized(), 7.0, Layers.WORLD | Layers.PROPS))
	T.ok(v2.get("label", "") == "Close", "an open door offers Close (%s)" % [v2.get("label", "")])
	U.aim_at(w, me, Vector3(0, 0.05, -1.4), door.global_position)
	U.press_e(w, me)
	await wait(1.1)
	T.ok(is_equal_approx(d.angle, 0.0), "E again closes it")
	T.ok(door.global_transform.is_equal_approx(d.closed) or door.global_position.distance_to(Vector3(0, 1.05, -2.5)) < 0.02, "back where it was")
	# from the far side it opens the other way
	U.aim_at(w, me, Vector3(0, 0.05, -5.0), door.global_position)
	U.press_e(w, me)
	await wait(1.1)
	T.ok(door.global_position.z > -2.5 + 0.4, "opened from the back it swings towards the front (z %.2f)" % door.global_position.z)
	U.aim_at(w, me, Vector3(0, 0.05, -5.0), door.global_position)
	U.press_e(w, me)
	await wait(1.1)
	w.props.remove(door.pid)

func _crush() -> void:
	var door := U.prop(w, "proto_door_a", Vector3(10, 1.05, -2.5), 0.0, true)
	await wait(0.3)
	U.aim_at(w, me, Vector3(10, 0.05, 0), door.global_position)
	U.press_e(w, me)
	await wait(1.1)
	var d: UseDoors.Door = w.verbs.doors.doors[door.pid]
	T.ok(is_equal_approx(d.angle, 90.0), "second door open")
	var victim := U.fake(w, 3041, Vector3(10.2, 0.05, -2.9))
	await wait(0.3)
	var before := w.players.server_player(3041).proxy.global_position
	U.aim_at(w, me, Vector3(10, 0.05, 0), door.global_position + Vector3(0, 0, 0.3))
	U.press_e(w, me)
	await wait(1.2)
	T.ok(d.target == 0.0 and d.angle > 5.0 and d.moving, "the closing door stops for the player in its way (angle %.0f)" % d.angle)
	T.ok(w.players.server_player(3041).proxy.global_position.distance_to(before) < 0.01, "and does not push them (moved %s)" % [w.players.server_player(3041).proxy.global_position - before])
	T.ok(d.blocked > 0.5, "it waits (%.1f s)" % d.blocked)
	victim.position = Vector3(14, 0.05, -2.9)
	w.players.server_player(3041).reset_motion(victim.position)
	await wait(1.2)
	T.ok(is_equal_approx(d.angle, 0.0) and not d.moving, "and closes as soon as the way is clear")
	# opening against someone standing where it swings
	victim.position = Vector3(10.0, 0.05, -3.2)
	w.players.server_player(3041).reset_motion(victim.position)
	await get_tree().physics_frame
	U.aim_at(w, me, Vector3(10, 0.05, 0), door.global_position)
	U.press_e(w, me)
	await wait(1.0)
	T.ok(absf(d.angle) < 60.0 and d.moving, "it does not swing through somebody on the other side (%.0f)" % d.angle)
	victim.position = Vector3(14, 0.05, -2.9)
	w.players.server_player(3041).reset_motion(victim.position)
	await wait(1.2)
	T.ok(absf(d.angle) > 85.0, "then it opens")
	U.drop_fake(w, 3041)
	w.props.remove(door.pid)

func _lock() -> void:
	var door := U.prop(w, "kitchen_door_a", Vector3(-8, 0.84, -2.5), 0.0, true)
	await wait(0.3)
	var friend := U.fake(w, 3051, Vector3(-8, 0.05, 0))
	var sp := w.players.server_player(1)
	U.aim_at(w, me, Vector3(-8, 0.05, 0), door.global_position)
	sp.crouch = true
	U.press_e(w, me)
	sp.crouch = false
	T.ok(w.verbs.st.get(door.pid, 0) & UseVerbs.LOCKED != 0, "the owner locks with crouch + E")
	U.aim_at(w, friend, Vector3(-8, 0.05, 0), door.global_position)
	U.press_e(w, friend)
	await wait(0.2)
	T.ok(not w.verbs.doors.doors.has(door.pid) or not w.verbs.doors.is_open(door.pid), "a locked door stays shut for others")
	var shown := w.verbs.verbs_of(door, friend, 2.0)
	T.ok(shown.size() == 1 and shown[0].dim and shown[0].why == "Locked", "the prompt of a locked door says Locked")
	U.aim_at(w, me, Vector3(-8, 0.05, 0), door.global_position)
	U.press_e(w, me)
	await wait(1.1)
	T.ok(w.verbs.doors.is_open(door.pid), "the owner may open it")
	U.aim_at(w, me, Vector3(-8, 0.05, 0), door.global_position + Vector3(0, 0, 0.3))
	U.press_e(w, me)
	await wait(1.1)
	T.ok(not w.verbs.doors.is_open(door.pid), "and close it")
	# the friend cannot unlock either
	var sp2 := w.players.server_player(3051)
	sp2.crouch = true
	U.press_e(w, friend)
	sp2.crouch = false
	T.ok(w.verbs.st.get(door.pid, 0) & UseVerbs.LOCKED != 0, "only the owner unlocks")
	sp.crouch = true
	U.aim_at(w, me, Vector3(-8, 0.05, 0), door.global_position)
	U.press_e(w, me)
	sp.crouch = false
	T.ok(w.verbs.st.get(door.pid, 0) & UseVerbs.LOCKED == 0, "the owner unlocks")
	U.press_e(w, friend)
	await wait(1.1)
	T.ok(w.verbs.doors.is_open(door.pid), "and anybody may open it again")
	U.drop_fake(w, 3051)
	w.props.remove(door.pid)
	# a loose door of somebody else cannot be fixed by a stranger
	var theirs := U.prop(w, "proto_door_b", Vector3(-12, 1.05, -2.5), 0.0, false, 77)
	await wait(0.3)
	var stranger := U.fake(w, 3052, Vector3(-12, 0.05, 0))
	U.aim_at(w, stranger, Vector3(-12, 0.05, 0), theirs.global_position)
	U.press_e(w, stranger)
	U.drop_fake(w, 3052)
	T.ok(not theirs.user_frozen and not w.verbs.doors.doors.has(theirs.pid), "somebody else's loose door is not fixed in place by a stranger")
	w.props.remove(theirs.pid)

func _windows() -> void:
	var win := U.prop(w, "kitchen_wall_window_closed", Vector3(0, 1.2, -9), 0.0, true)
	await wait(0.3)
	U.aim_at(w, me, Vector3(0, 0.05, -6), win.global_position)
	var v := w.verbs.verb_for(w.aim(w.players.eye(me), w.players.look(me), 7.0, Layers.WORLD | Layers.PROPS))
	T.ok(v.get("label", "") == "Open", "a closed window offers Open")
	var pid := win.pid
	U.press_e(w, me)
	T.ok(w.props.get_prop(pid).def_id == "kitchen_wall_window_open", "E swaps the window for its open sibling")
	v = w.verbs.verb_for(w.aim(w.players.eye(me), w.players.look(me), 7.0, Layers.WORLD | Layers.PROPS))
	T.ok(v.get("label", "") == "Close", "and offers Close")
	U.press_e(w, me)
	T.ok(w.props.get_prop(pid).def_id == "kitchen_wall_window_closed", "E closes it again")
	w.props.remove(pid)
	var grate := U.prop(w, "dungeon_floor_tile_grate", Vector3(4, 0.4, -9), 0.0, true)
	await wait(0.3)
	U.aim_at(w, me, Vector3(4, 0.05, -7), grate.global_position + Vector3(0, 0.3, 0))
	U.press_e(w, me)
	T.ok(w.props.get_prop(grate.pid).def_id == "dungeon_floor_tile_grate_open", "a floor grate opens too")
	w.props.remove(grate.pid)

func _save() -> void:
	var door := U.prop(w, "proto_door_a", Vector3(-6, 1.05, -9), 0.0, true)
	await wait(0.3)
	U.aim_at(w, me, Vector3(-6, 0.05, -6), door.global_position)
	U.press_e(w, me)
	await wait(1.1)
	w.verbs.set_bit(door.pid, UseVerbs.LOCKED, true)
	var data := w.props.save_data()
	var entry := {}
	for e: Dictionary in data: if e.get("t", "") == "prop" and e.def == "proto_door_a": entry = e
	T.ok(entry.has("use") and entry.use.has("door") and entry.use.get("locked", false), "a save keeps the door angle and its lock")
	w.props.remove(door.pid)
	w.verbs.st.clear()
	w.props.load_data(data.filter(func(e: Dictionary) -> bool: return e.get("t", "") == "prop" and e.def == "proto_door_a"))
	var back: Prop = null
	for p: Prop in w.props.props.values(): if p.def_id == "proto_door_a": back = p
	T.ok(back != null and w.verbs.doors.doors.has(back.pid) and is_equal_approx(w.verbs.doors.doors[back.pid].angle, 90.0), "after loading it is still open")
	T.ok(back != null and w.verbs.st.get(back.pid, 0) & UseVerbs.LOCKED != 0 and w.verbs.st.get(back.pid, 0) & UseVerbs.OPEN != 0, "locked and open flags came back")
	U.aim_at(w, me, Vector3(-6, 0.05, -6), back.global_position)
	w.verbs.set_bit(back.pid, UseVerbs.LOCKED, false)
	U.press_e(w, me)
	await wait(1.1)
	T.ok(is_equal_approx(w.verbs.doors.doors[back.pid].angle, 0.0), "a loaded door can be closed")
	w.props.remove(back.pid)
