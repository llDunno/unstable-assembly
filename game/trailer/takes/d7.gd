extends TrailerShot
## D7 (1.5 s): two robots charge across the Robot League arena and collide. Both are the league's own house robots (Rammer and Hunter, built from
## their blueprints with their chips), set loose with the real RobotMatch bell.
var rm: RobotMatch
const CX := 64.5
const CZ := 48.5
const G := 16.0

func entry(id: String, name_: String) -> Dictionary:
	var bp := RobotExamples.blueprint(id, RobotArena.CX, RobotArena.CZ)
	var info := RobotRules.inspect(bp)
	return {"id": 0, "owner": 0, "owner_name": "House", "name": name_, "bp": bp, "mass": info.mass, "klass": info.klass.id, "klass_name": info.klass.name, "summary": info.summary, "house": true, "wins": 0}

func gap() -> float:
	var a := rm.position_of(0); var b := rm.position_of(1)
	return INF if a == Vector3.INF or b == Vector3.INF else Vector2(a.x - b.x, a.z - b.z).length()

func setup() -> void:
	rig.park_local(Vector3(20, 20, 20))
	rig.sun(38.0, 25.0)
	await rig.wait(0.5)
	rm = RobotMatch.create(rig.w, entry("rammer", "Rammer"), entry("hunter", "Hunter"), 900)
	await rig.wait(1.0)
	print("[d7] robots at ", rm.position_of(0), rm.position_of(1))

var _calls := 0
var _rang := false

## The bell rings 24 frames into the settling, so the charge lands about 0.9 s into the cut (the robots meet 2.1 s after the bell).
func frame(t: float, _dt: float) -> void:
	if rm == null or _rang: return
	_calls += 1
	if _calls >= 24:
		_rang = true; rm.start(); print("[d7] bell, recording ", rig.recording)

func camera() -> void:
	cam = rig.path().dolly(Vector3(CX - 3.0, G + 0.9, CZ + 6.5), Vector3(CX + 0.5, G + 0.9, CZ + 6.5)).look_path(Vector3(CX - 2.5, G + 0.7, CZ), Vector3(CX + 2.0, G + 0.7, CZ)).lens(42.0, 36.0)
