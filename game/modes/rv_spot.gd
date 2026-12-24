class_name RvSpot
extends RvBase
## TEAM V3, Prop Hunt variant "Spot The Difference" (idea 110). The hiding phase is split in two. First the seekers study the room
## (the area around the hiders' spawn ring) for 20 seconds while the hiders wait out of sight at the viewing spot. Then the seekers
## are sent to the viewing spot, blind and frozen, and the hiders go into the room and become props, which are only allowed inside
## the room. When the seekers return they look for what changed. The seekers keep "study notes": what the room held when they left.
const STUDY_SECONDS := 20.0
const ROOM_RADIUS := 22.0
const NOTE_LINES := 8
var stage := "none"            ## none | study | add | hunt
var notes: Array = []          ## [[name, count]] of what the room held when the seekers left
var _snapshot := {}            ## def id -> count
var _tp_cool := {}

func key() -> String: return "spot"
func rules() -> Array:
	return ["Seekers study the room for 20 seconds, then leave. Hiders wait out of sight.",
		"Hiders go into the room and become props ({use} on a prop), but must stay inside the room.",
		"Seekers come back and look for what changed. Your study notes list what the room held before."]
func chip() -> String:
	match stage:
		"study": return "STUDY THE ROOM"
		"add": return "HIDERS ADD THEMSELVES"
	return "WHAT CHANGED?"
func extra() -> Dictionary:
	return {"stage": stage, "notes": notes, "room": room_center(), "radius": ROOM_RADIUS}

func room_center() -> Vector3:
	var pts: Array = world.map.spawns(1)
	if pts.is_empty(): return Vector3(64, 20, 64)
	var c := Vector3.ZERO
	for xf: Transform3D in pts: c += xf.origin
	return c / float(pts.size())

func in_room(pos: Vector3) -> bool: return PUtil.hdist(pos, room_center()) <= ROOM_RADIUS

func _spot_xf(team: int, i: int) -> Transform3D:
	var pts: Array = world.map.spawns(team)
	return pts[i % pts.size()] as Transform3D

func build_seconds() -> float: return STUDY_SECONDS + 20.0

## The seekers walk about the room, the hiders wait at the viewing spot (the seekers' normal spawn) without seeing anything.
func study() -> void:
	stage = "study"; notes = []; _snapshot = {}
	var i := 0
	for p: PlayerInfo in mode.members():
		if p.team == 2: world.players.teleport(p, _spot_xf(1, i))
		else: _wait_out(p, i)
		i += 1
	Game.announce("Seekers: study the room!", BYTheme.AMBER, 3.0)
	mode.objective = "Seekers study the room. Hiders wait out of sight"
	mode.push_state()

func _wait_out(p: PlayerInfo, i: int) -> void:
	world.players.teleport(p, _spot_xf(2, i))
	world.players.set_frozen(p, true)
	Net.send(p.id, EMsg.BLIND, [mode.time_left / Config.rule_scale - 20.0, "The seekers are studying the room..."])
	mode.announce_to(p, "You are a HIDER: wait, then become a prop in the room", Color(0.4, 1, 0.5), 3.0)

func tick(dt: float) -> void:
	if mode.phase == GameMode.Phase.BUILD and stage == "study" and mode.time_left <= mode.sc(20.0): _start_add()
	if (stage == "add" and mode.phase == GameMode.Phase.BUILD) or (stage == "hunt" and mode.phase == GameMode.Phase.PLAY):
		_keep_in_room()

func _start_add() -> void:
	stage = "add"
	_take_notes()
	var i := 0
	for p: PlayerInfo in mode.members():
		if p.team == 2:
			world.players.teleport(p, _spot_xf(2, i)); world.players.set_frozen(p, true)
			Net.send(p.id, EMsg.BLIND, [20.0, "The hiders are adding themselves..."])
			mode.announce_to(p, "Remember the room! Back in 20 seconds", BYTheme.AMBER, 3.0)
		else:
			_enter_room(p, i)
		i += 1
	mode.objective = "Hiders: become a prop in the room ({use} on a prop)"
	mode.push_state()

func _enter_room(p: PlayerInfo, i: int) -> void:
	world.players.teleport(p, _spot_xf(1, i))
	world.players.set_frozen(p, false)
	Net.send(p.id, EMsg.BLIND, [0.0, ""])
	mode.announce_to(p, "Hide as a prop that fits in: look at one and use it. Stay in the room", Color(0.4, 1, 0.5), 3.5)

func _keep_in_room() -> void:
	var now := Time.get_ticks_msec()
	for p: PlayerInfo in mode.members(1):
		if not p.alive or in_room(p.position) or now - int(_tp_cool.get(p.id, 0)) < 600: continue
		if stage == "study": continue
		_tp_cool[p.id] = now
		world.players.teleport(p, _spot_xf(1, p.id % 7))
		mode.announce_to(p, "Stay inside the room", Color(1, 0.7, 0.3), 1.5)

func _take_notes() -> void:
	_snapshot = {}
	for pr: Prop in world.props.props.values():
		if is_instance_valid(pr) and in_room(pr.global_position) and pr.owner_peer == 0: _snapshot[pr.def_id] = int(_snapshot.get(pr.def_id, 0)) + 1
	var rows := []
	for id: String in _snapshot: rows.append([str(Registry.prop(id).get("name", id)), _snapshot[id]])
	rows.sort_custom(func(a: Array, b: Array): return a[1] > b[1] or (a[1] == b[1] and a[0] < b[0]))
	notes = rows.slice(0, NOTE_LINES)

func play_started() -> void:
	if stage == "none": return
	stage = "hunt"
	for p: PlayerInfo in mode.members(1):
		world.players.set_frozen(p, false); Net.send(p.id, EMsg.BLIND, [0.0, ""])
	mode.objective = "Find what changed: hiders left %d" % (mode as PropHunt).hiders_alive().size()
	mode.push_state()

func joined(p: PlayerInfo) -> void:
	if mode.phase != GameMode.Phase.BUILD: return
	if stage == "study": _wait_out(p, p.id % 7)
	elif stage == "add" and p.team == 1: _enter_room(p, p.id % 7)

## Hiders may only copy a prop that stands in the room.
func may_copy(prop: Prop) -> bool: return in_room(prop.global_position)
