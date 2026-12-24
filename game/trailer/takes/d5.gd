extends TrailerShot
## D5 (2.5 s): Wasteland, Last Zone, variant "The Ground Leaves". The second ring closes (62 to 40 m): the ground beyond it is removed column by column by the
## game's own V4Ground (the real removal, called several times a frame so that it keeps up with the trailer's pace; the zone itself runs ten times faster,
## --rule-scale=0.1). A runner sprints inward ahead of the edge. Staging waits with the 3D view off until the ring is about to close; the camera is a drone
## over the part that is already gone, looking in.
const CENTRE := Vector2(64, 64)
const DIR_OUT := Vector2(-0.7071, -0.7071)      ## from the centre of the map towards the corner (0,0)
const SIDE := Vector2(0.7071, -0.7071)
const LANE := 0.0
const BOOST := 12                                ## extra V4Ground steps per frame
var mode: Node
var runner: TrailerPuppet
var mates: Array[TrailerPuppet] = []
var _started := false

func _pt(r: float, off := 0.0) -> Vector3:
	var p := CENTRE + DIR_OUT * r + SIDE * off
	return Vector3(p.x, rig.w.map.surface_y(p.x, p.y), p.y)

func _keep_alive() -> void:
	var me := Game.me()
	if me != null: me.health = 9999; me.alive = true

func _boost() -> void:
	for _i in BOOST: mode.ground.step(1.0 / 60.0, mode.zone_c, mode.zone_r)

func setup() -> void:
	mode = rig.w.mode
	_keep_alive()
	rig.park_local(Vector3(64, 60, 64))
	rig.sun(42.0, 40.0)
	var n := 0
	while not (mode.phase == GameMode.Phase.PLAY and mode.started): await rig.wait(0.2); n += 1; if n > 600: break
	for p: PlayerInfo in Game.players.values(): mode.common.glide.erase(p.id)
	rig.park_local(Vector3(64, rig.w.map.surface_y(64, 64) + 2.0, 64))
	runner = rig.puppet(1, _pt(80.0, LANE), 0.0, 7)
	runner.hold("rifle")
	mates.append(rig.puppet(2, _pt(34.0, 10.0), 0.0, 3)); mates.append(rig.puppet(3, _pt(40.0, -8.0), 0.0, 0))
	mates[0].hold("smg"); mates[1].hold("shotgun")
	while mode.clock < 66.0:
		await rig.wait(0.05)
		_keep_alive()
	print("[d5] ready: clock ", mode.clock, " zone_r ", mode.zone_r, " removed ", mode.ground.removed, " queued ", mode.ground.queued())

func camera() -> void:
	var outv := Vector3(DIR_OUT.x, 0.0, DIR_OUT.y)
	var sidev := Vector3(SIDE.x, 0.0, SIDE.y)
	var who := func() -> Vector3: return runner.position if runner != null else Vector3(64, 20, 64)
	cam = rig.path().dolly(_pt(101.0, 8.0) + Vector3(0, 22.0, 0), _pt(95.0, 5.0) + Vector3(0, 19.0, 0)).look_path(_pt(66.0, -2.0) + Vector3(0, 1.0, 0), _pt(52.0, 0.0) + Vector3(0, 1.0, 0)).lens(72.0, 66.0)

func frame(t: float, _dt: float) -> void:
	if not rig.recording: return
	_keep_alive()
	_boost()
	for n: Node in rig.get_tree().root.find_children("ZoneWall", "MeshInstance3D", true, false): (n as MeshInstance3D).visible = false
	if not _started:
		_started = true
		var r0: float = minf(mode.zone_r - 6.0, 80.0)
		runner.stand_at(_pt(r0, LANE), atan2(-(-DIR_OUT.x), -(-DIR_OUT.y)))
		runner.walk([_pt(30.0, LANE)], 6.6)
	runner.position.y = rig.w.map.surface_y(runner.position.x, runner.position.z)
	if int(round(t * 60.0)) % 15 == 0:
		print("[d5] t %.2f clock %.1f zone_r %.1f runner r %.1f removed %d queued %d" % [t, mode.clock, mode.zone_r, Vector2(runner.position.x, runner.position.z).distance_to(CENTRE), mode.ground.removed, mode.ground.queued()])
