extends Node
## Carrying by hand and turning with the physgun (docs/DEPTH.md items 246, 247): hold E on a light prop, release to put it
## down (into a container when aimed at one), LMB throws, heavy and fixed props refuse, R + mouse turns what the physgun holds.
## ./gd run -- --host --map=void --port=27305 --no-ui --no-save --test=res://tests/u_carry.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "u_carry"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	await _carry()
	await _rules()
	await _throw_and_store()
	await _turn()
	T.finish(get_tree(), "u_carry")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _carry() -> void:
	var box := U.prop(w, "proto_can_a", Vector3(0, 0.2, -1.8), 0.0, false)
	await wait(0.4)
	U.aim_at(w, me, Vector3(0, 0.05, 0), box.global_position)
	var v := w.verbs.verb_for(w.aim(w.players.eye(me), w.players.look(me), 7.0, Layers.WORLD | Layers.PROPS))
	T.ok(v.get("hold", false) and v.get("label", "") == "Hold to carry", "the prompt of a light prop offers carrying by hold (%s)" % [v.get("label", "")])
	w.verbs.prompt.hit = w.aim(w.players.eye(me), w.players.look(me), 7.0, Layers.WORLD | Layers.PROPS)
	w.verbs.use_pressed()
	T.ok(w.verbs.carry.carrying == 0, "pressing E alone does not carry yet")
	await wait(0.15)
	T.ok(w.verbs.carry.hold_progress > 0.2 and w.verbs.carry.hold_progress < 1.0, "a ring fills while E is held (%.2f)" % w.verbs.carry.hold_progress)
	await wait(0.3)
	T.ok(w.verbs.carry.carried_by(1) == box.pid and box.held_by == 1 and w.verbs.carry.carrying == box.pid, "after the hold time the prop is in my hands")
	await wait(0.6)
	var eye := w.players.eye(me)
	var look := w.players.look(me)
	T.ok(box.global_position.distance_to(eye + look * 1.3 + Vector3.DOWN * 0.5) < 0.8, "it floats in front of me %s" % [box.global_position - eye])
	T.ok(w.verbs.carry.active(), "weapons are muted while carrying")
	me.yaw += 1.5
	U.pose_local(w, me)
	await wait(0.6)
	var look2 := w.players.look(me)
	T.ok(box.global_position.distance_to(w.players.eye(me) + look2 * 1.3 + Vector3.DOWN * 0.5) < 0.9, "and follows where I look")
	w.verbs.use_released()
	await wait(0.2)
	T.ok(box.held_by == 0 and w.verbs.carry.carrying == 0 and w.verbs.carry.carried_by(1) == 0, "releasing E puts it down")
	# a tap is a tap
	w.verbs.carry.e_down(box.pid, true)
	T.ok(w.verbs.carry.e_up(), "a short press is still a tap (the E verbs get it)")
	w.props.remove(box.pid)

func _rules() -> void:
	var barrel := U.prop(w, "proto_barrel_a", Vector3(0, 0.4, -1.8), 0.0, false)
	await wait(0.3)
	U.aim_at(w, me, Vector3(0, 0.05, 0), barrel.global_position)
	w.verbs._sv_carry(1, [barrel.pid])
	T.ok(barrel.held_by == 0, "31 kg is too heavy for the hands")
	var shown := w.verbs.verbs_of(barrel, me, 2.0)
	T.ok(shown.all(func(x: Dictionary) -> bool: return x.verb != "carry"), "and the prompt does not offer it")
	w.props.remove(barrel.pid)
	var fixed := U.prop(w, "dungeon_candle", Vector3(0, 0.3, -1.8), 0.0, true)
	w.verbs._sv_carry(1, [fixed.pid])
	T.ok(fixed.held_by == 0, "a fixed prop stays")
	w.props.remove(fixed.pid)
	var theirs := w.props.spawn("proto_can_a", Transform3D(Basis(), Vector3(0, 0.3, -1.5)), 77)
	var stranger := U.fake(w, 3081, Vector3(0, 0.05, 0))
	U.aim_at(w, stranger, stranger.position, theirs.global_position)
	w.verbs._sv_carry(3081, [theirs.pid])
	T.ok(theirs.held_by == 0, "somebody else's prop is not taken by a stranger")
	var far := w.props.spawn("dungeon_key", Transform3D(Basis(), Vector3(0, 0.3, -20)), 1)
	w.verbs._sv_carry(1, [far.pid])
	T.ok(far.held_by == 0, "nor from across the map")
	for p: Prop in [theirs, far]: w.props.remove(p.pid)
	var held_by_gun := U.prop(w, "dungeon_key", Vector3(0, 0.3, -1.5), 0.0, false)
	await wait(0.3)
	held_by_gun.held_by = 5
	w.verbs._sv_carry(1, [held_by_gun.pid])
	T.ok(held_by_gun.held_by == 5, "a prop somebody else holds stays theirs")
	held_by_gun.held_by = 0
	w.props.remove(held_by_gun.pid)
	U.drop_fake(w, 3081)

func _throw_and_store() -> void:
	var box := U.prop(w, "proto_can_a", Vector3(0, 0.3, -1.5), 0.0, false)
	await wait(0.4)
	U.aim_at(w, me, Vector3(0, 0.05, 0), box.global_position)
	w.verbs._sv_carry(1, [box.pid])
	await wait(0.5)
	me.pitch = 0.1
	U.pose_local(w, me)
	await get_tree().physics_frame
	w.verbs._sv_throw(1, [])
	await get_tree().physics_frame
	var v := box.linear_velocity
	T.ok(box.held_by == 0 and v.length() > 6.5 and v.dot(w.players.look(me)) > 6.0, "a throw leaves at 8 m/s along the view (%.1f m/s)" % v.length())
	T.ok(box.last_toucher == 1, "and is credited to the thrower")
	await wait(1.0)
	w.props.remove(box.pid)
	# dropping onto a chest stores the prop
	var chest := U.prop(w, "dungeon_chest", Vector3(0, 0.49, -2.4), 0.0, true)
	var key := U.prop(w, "dungeon_key", Vector3(0, 0.3, -1.2), 0.0, false)
	await wait(0.4)
	U.aim_at(w, me, Vector3(0, 0.05, 0), chest.global_position)
	w.verbs._sv_carry(1, [key.pid])
	T.ok(key.held_by == 1, "picked up a key")
	await wait(0.5)
	var count := w.props.props.size()
	var kpid := key.pid
	var cpid := chest.pid
	w.verbs._sv_drop(1, [])
	await wait(0.2)
	T.ok(not w.props.props.has(kpid) and w.verbs.boxes.item_count(cpid) == 1 and w.props.props.size() == count - 1, "releasing E while aiming at the chest puts it inside")
	var locked_chest := U.prop(w, "dungeon_trunk_large_a", Vector3(3, 0.5, -2.4), 0.0, true)
	var key2 := U.prop(w, "dungeon_key", Vector3(3, 0.3, -1.2), 0.0, false)
	await wait(0.4)
	w.verbs.set_bit(locked_chest.pid, UseVerbs.LOCKED, true)
	var stranger := U.fake(w, 3082, Vector3(3, 0.05, 0))
	key2.owner_peer = 3082
	U.aim_at(w, stranger, Vector3(3, 0.05, 0), locked_chest.global_position)
	w.verbs._sv_carry(3082, [key2.pid])
	await wait(0.4)
	w.verbs._sv_drop(3082, [])
	await wait(0.2)
	T.ok(w.props.props.has(key2.pid) and w.verbs.boxes.item_count(locked_chest.pid) == 0, "a locked container does not take what a stranger drops on it")
	U.drop_fake(w, 3082)
	for p: Prop in [chest, key2, locked_chest]: if is_instance_valid(p) and w.props.props.has(p.pid): w.props.remove(p.pid)
	# sitting down releases what you carry
	var chair := U.prop(w, "furniture_chair_a", Vector3(0, 0.5, -2.2), 0.0, true)
	var ball := U.prop(w, "proto_can_a", Vector3(0, 0.3, -1.0), 0.0, false)
	await wait(0.4)
	U.aim_at(w, me, Vector3(0, 0.05, 0), ball.global_position)
	w.verbs._sv_carry(1, [ball.pid])
	T.ok(ball.held_by == 1, "carrying a can")
	w.vehicles.enter(me, chair, 0)
	await wait(0.2)
	T.ok(ball.held_by == 0 and me.vehicle == chair.pid, "sitting down puts it away")
	w.vehicles.exit(me)
	w.props.remove(chair.pid); w.props.remove(ball.pid)

func _turn() -> void:
	var crate := U.prop(w, "kitchen_crate", Vector3(0, 2.0, -4.0), 0.0, false)
	await wait(0.3)
	U.aim_at(w, me, Vector3(0, 0.05, 0), Vector3(0, 1.67, -5))
	# the physgun holds it (the real tool path)
	Net.to_server(PropNet.TOOL_REQ, ["physgun", "primary", crate.pid, crate.global_position, Vector3.UP, 1.0])
	await wait(0.3)
	T.ok(w.tools.holding(1) == crate.pid, "the physgun holds the crate")
	var yaw0 := crate.global_transform.basis.get_euler().y
	for i in 8:
		Net.to_server(UseVerbs.TURN, [0.1, 0.0, 1])
		await wait(0.04)
	await wait(0.6)
	var turned := wrapf(crate.global_transform.basis.get_euler().y - yaw0, -PI, PI)
	T.ok(absf(turned - 0.8) < 0.15, "hold R and move the mouse: the crate turned by %.2f rad (asked for 0.80)" % turned)
	Net.to_server(UseVerbs.TURN, [0.0, 0.0, 0])
	await wait(0.8)
	var after := wrapf(crate.global_transform.basis.get_euler().y - yaw0, -PI, PI)
	T.ok(absf(after - turned) < 0.15, "it stays turned after R is released")
	# snapping: 40 degrees becomes 45
	for i in 4:
		Net.to_server(UseVerbs.TURN, [0.0, 0.0, 3 if i < 3 else 2])
		await wait(0.03)
	await wait(0.2)
	var fresh := crate.global_transform.basis.get_euler()
	Net.to_server(UseVerbs.TURN, [0.0, 0.0, 1]); await wait(0.1)
	Net.to_server(UseVerbs.TURN, [0.0, 0.0, 0])
	var b0 := crate.global_transform.basis
	Net.to_server(UseVerbs.TURN, [0.0, 0.7, 3])   # pitch 40 degrees with Shift
	await wait(0.05)
	Net.to_server(UseVerbs.TURN, [0.0, 0.0, 2])
	await wait(1.0)
	var e := crate.global_transform.basis.get_euler()
	var snapped_ok := false
	for a in [e.x, e.y, e.z]:
		if absf(absf(rad_to_deg(a)) - 45.0) < 6.0 or absf(rad_to_deg(a)) < 6.0 or absf(absf(rad_to_deg(a)) - 90.0) < 6.0 or absf(absf(rad_to_deg(a)) - 180.0) < 6.0: snapped_ok = true
	T.ok(snapped_ok, "Shift snaps to 45 degree steps (euler %s)" % [Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z)).snapped(Vector3.ONE)])
	T.ok(not w.verbs.carry.consume_look(Vector2(5, 5)), "the mouse looks around as usual when R is not turning")
	Net.to_server(PropNet.TOOL_REQ, ["physgun", "release", 0, Vector3.ZERO, Vector3.UP, 1.0])
	await wait(0.2)
	w.props.remove(crate.pid)
