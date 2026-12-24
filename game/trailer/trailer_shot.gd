class_name TrailerShot
extends RefCounted
## Film rig: the base of one shot. A shot file in trailer/takes/<id>.gd extends this and fills in:
##   setup()   coroutine, runs on the simulation clock before the camera rolls: place props, puppets, time of day, start holds.
##             Use `await rig.wait(seconds)` for sim time that must pass before the cut (belts filling, fire spreading).
##   play()    coroutine, started on the first recorded frame (shot time -0.5): events inside the cut. `await rig.until(t)` waits
##             for shot time t (t = 0 is the first frame of the cut proper).
##   camera()  builds `cam` (a CamPath) once, after setup().
##   frame(t, dt)  optional per-frame hook (focus pulls, follow targets).
var rig: TrailerRig
var seconds := 2.0
var cam: CamPath

func setup() -> void: pass
func play() -> void: pass
func camera() -> void: cam = rig.path().at(Vector3(64, 18, 80)).look_at(Vector3(64, 18, 60))
func frame(_t: float, _dt: float) -> void: pass
