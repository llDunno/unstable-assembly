extends Node
## Gaps merge: the new human bodies (outfit bodies 7 and 8) lie in beds and on the ground, climb ladders and ropes, pull themselves up ledges and cheer.
## ./gd run -- --host --map=void --port=33500 --no-ui --no-save --test=res://tests/gaps_human.gd
const T := preload("res://tests/b_util.gd")
const G := PMsg.F_ALIVE | PMsg.F_GROUND
var w: World
var avs: Array[Avatar] = []

func _ready() -> void:
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	T.player(1, Vector3(0, 0, 30))
	await _probe()

func _av(body: int, flags: int, vel := Vector3.ZERO) -> Avatar:
	var a := Avatar.new(); a.show_tag = false; a.manual_clock = true; w.add_child(a)
	if body < 5: a.set_skin(body)
	else: a.set_view({"outfit": Outfit.default_for(body), "key": "gh_%d_%d" % [body, avs.size()], "team_color": Color(0, 0, 0, 0)}, 0)
	a.position = Vector3(avs.size() * 2.0, 0, 0)
	a.set_meta("flags", flags); a.set_meta("vel", vel); avs.append(a)
	return a

func _clear() -> void:
	for a in avs: a.queue_free()
	avs.clear()

func _tick(n: int) -> void:
	for i in n:
		for a in avs: a.update_motion(1.0 / 60.0, a.get_meta("vel"), 0.0, 0.0, a.get_meta("flags"))
		await get_tree().process_frame

func _bone(a: Avatar, n: String) -> Vector3:
	var sk := a._skel
	var i := sk.find_bone(n)
	if i < 0: return Vector3(NAN, NAN, NAN)
	return a.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(i)).origin

func _hand(a: Avatar, side: String) -> Vector3: return _bone(a, "hand_" + side)

func _probe() -> void:
	# ---- lying: a bed (seated + F_LIE) and the Lie down emote, both human bodies
	for b in [7, 8]: _av(b, G | PMsg.F_SEATED | PMsg.F_LIE)
	for b in [7, 8]: _av(b, G | (Emotes.LIE << PMsg.EMOTE_SHIFT))
	await _tick(120)
	for i in avs.size():
		var a := avs[i]
		var bed := i < 2
		var what := "%s of body %d" % ["bed" if bed else "emote", 7 + i % 2]
		var pel := _bone(a, "pelvis"); var head := _bone(a, "Head"); var foot := _bone(a, "foot_l"); var hand := _hand(a, "r")
		_check(a._motion.state == "lie", "%s: the state is lie (%s)" % [what, a._motion.state])
		_check(head.z > pel.z + 0.4 and pel.z > foot.z + 0.4, "%s: the head is behind the hips and the feet in front (z %.2f %.2f %.2f)" % [what, head.z, pel.z, foot.z])
		_check(absf(head.y - pel.y) < 0.25 and absf(foot.y - pel.y) < 0.25, "%s: the body is flat (y %.2f %.2f %.2f)" % [what, head.y, pel.y, foot.y])
		_check(pel.y > 0.02 and pel.y < 0.2, "%s: the back lies on the surface, not in it or above it (hips %.2f m)" % [what, pel.y])
		if bed: _check(foot.z > -0.2 and head.z < 1.75, "%s: it fits a 2.25 m bed from the seat origin (feet %.2f, head %.2f)" % [what, foot.z, head.z])
		else: _check(absf(pel.z) < 0.5, "%s: it lies where the player stands (hips %.2f m off)" % [what, pel.z])
		_check(absf(hand.x) < 0.7, "%s: the arms lie beside the body (hand x %.2f)" % [what, hand.x])
	await _tick(30)
	_clear()
	# ---- the tag moves over the head of a body lying down, and the team shape follows it
	var t := _av(7, G | PMsg.F_SEATED | PMsg.F_LIE)
	t.show_tag = true; t.set_label("Ben", Color.WHITE, "square")
	await _tick(90)
	_check(t._tag.position.z > 1.0 and t._tag.position.y < 1.2, "the name tag is over the head of a man lying down (%s)" % str(t._tag.position))
	_check(t._mark != null and t._mark.visible == t._tag.visible and is_equal_approx(t._mark.modulate.a, t.tag_alpha), "and so is the team shape, with the same alpha")
	t.tag_goal = 0.0
	await _tick(90)
	_check(t.tag_alpha < 0.05 and not t._tag.visible, "a tag behind cover fades out on a human body (tag_alpha %.2f)" % t.tag_alpha)
	_clear()
	# ---- climbing: hands reach alternately, the feet step, a rope too
	for b in [7, 8]: _av(b, PMsg.F_ALIVE | PMsg.F_CLIMB, Vector3(0, 2.4, 0))
	var seen := {"r_high": 0, "l_high": 0, "r_foot_up": 0, "l_foot_up": 0}
	for k in 90:
		await _tick(1)
		var a := avs[1]
		var hr := _hand(a, "r").y; var hl := _hand(a, "l").y
		if hr > hl + 0.25: seen.r_high += 1
		if hl > hr + 0.25: seen.l_high += 1
		var fr := _bone(a, "foot_r").y; var fl := _bone(a, "foot_l").y
		if fr > fl + 0.2: seen.r_foot_up += 1
		if fl > fr + 0.2: seen.l_foot_up += 1
	for a in avs: _check(a._motion.state == "climb", "body in climb state (%s)" % a._motion.state)
	_check(seen.r_high > 8 and seen.l_high > 8, "the hands reach up alternately (right high %d frames, left high %d)" % [seen.r_high, seen.l_high])
	_check(seen.r_foot_up > 8 and seen.l_foot_up > 8, "and the knees come up alternately (%d, %d)" % [seen.r_foot_up, seen.l_foot_up])
	var h1 := _hand(avs[0], "r").y
	for a in avs: a.set_meta("vel", Vector3.ZERO)
	await _tick(40)
	var h2 := _hand(avs[0], "r").y
	await _tick(40)
	_check(absf(_hand(avs[0], "r").y - h2) < 0.02, "standing still on the ladder the pose holds (%.2f -> %.2f)" % [h2, _hand(avs[0], "r").y])
	_check(_hand(avs[0], "r").z < -0.1 and _hand(avs[1], "l").z < -0.1, "the hands are in front of the body, on the ladder")
	_clear()
	# ---- a ledge: the pull-up clip, only while F_MANTLE is set
	var m := _av(7, PMsg.F_ALIVE | PMsg.F_CLIMB | PMsg.F_MANTLE, Vector3(0, 3.0, 0))
	await _tick(20)
	_check(m._motion.state == "mantle", "F_MANTLE plays the pull-up (%s)" % m._motion.state)
	var hy := _hand(m, "r").y
	_check(hy > 0.5, "hands are up on the ledge (%.2f)" % hy)
	m.set_meta("flags", PMsg.F_ALIVE | PMsg.F_CLIMB)
	await _tick(20)
	_check(m._motion.state == "climb", "without it the same body climbs (%s)" % m._motion.state)
	m.set_meta("flags", G); m.set_meta("vel", Vector3.ZERO)
	await _tick(40)
	_check(m._motion.state == "gait", "and walks on afterwards (%s)" % m._motion.state)
	_clear()
	# ---- emotes: gestures with both arms, clips, and nothing while moving
	var c := _av(8, G | (14 << PMsg.EMOTE_SHIFT))
	await _tick(60)
	_check(_hand(c, "r").y > _bone(c, "Head").y and _hand(c, "l").y > _bone(c, "Head").y, "cheer: both hands above the head (%.2f, %.2f, head %.2f)" % [_hand(c, "r").y, _hand(c, "l").y, _bone(c, "Head").y])
	c.set_meta("flags", G)
	await _tick(60)
	_check(_hand(c, "r").y < _bone(c, "Head").y - 0.2, "and they come down when the emote ends")
	c.set_meta("flags", G | (7 << PMsg.EMOTE_SHIFT))
	await _tick(90)
	_check(c._motion.state == "emote" and c._emote_id == 7, "sit on the ground is a clip state")
	c.set_meta("flags", G | (7 << PMsg.EMOTE_SHIFT)); c.set_meta("vel", Vector3(0, 0, -4))
	await _tick(30)
	_check(c._motion.state == "gait", "a moving body does not emote")
	_clear()
	# ---- the classic bodies: the same flags give arm clips and the held poses
	var k := _av(0, G | (Emotes.LIE << PMsg.EMOTE_SHIFT))
	await _tick(30)
	_check(k.emote_pose == "lie" and k._state == "lie", "classic body lies down for the same emote")
	k.set_meta("flags", G | (7 << PMsg.EMOTE_SHIFT))
	await _tick(30)
	_check(k.emote_pose == "sit" and k._state == "sit_floor", "and sits")
	k.set_meta("flags", G | PMsg.F_CLIMB)
	await _tick(10)
	_check(k._state == "climb", "and climbs")
	_clear()
	# ---- every emote of the wheel runs on both kinds of body without errors and with a state
	for id in range(1, Emotes.COUNT + 1):
		var hb := _av(7, G | (id << PMsg.EMOTE_SHIFT)); var cb := _av(1, G | (id << PMsg.EMOTE_SHIFT))
		await _tick(20)
		_check(hb._motion.emote == id and cb._emote_id == id, "emote %d (%s) reaches both bodies" % [id, Emotes.name_of(id)])
		_clear()
	T.finish(get_tree(), "gaps_human")

func _check(ok: bool, what: String) -> void: T.ok(ok, what)
