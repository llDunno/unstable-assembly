class_name SKineticView
extends Node
## Team V6 (Kinetic Courses). Carries the moving pieces of one stage along their motion (SMotion). While the local player runs this
## stage, the clock is the run's own stage clock, so what is drawn is what the simulation collides with. Everywhere else (other
## stages, the Sandbox ramp lab, a spectator) the pieces run on a free clock so a course always shows its rhythm.
var _holder: Node3D
var _stage := 0
var _free := 0

func setup(holder: Node3D, stage: int) -> void:
	_holder = holder; _stage = stage
	_place(0)

func _physics_process(_dt: float) -> void:
	_free += 1
	_place(clock())

## The clock to draw with: the player's stage clock when they run this stage, else the free clock.
func clock() -> int:
	var w := Game.world
	if w != null and w.mode != null and w.mode.has_method("validate_move"):    # Slipstream (it has no class name)
		var cl: Variant = w.mode.get("client")
		if cl is SClient and (cl as SClient).driver != null and (cl as SClient).driver.sim.stage == _stage: return (cl as SClient).driver.sim.kinetic_clock()
	return _free

func _place(t: int) -> void:
	for n in _holder.get_children():
		if n is Node3D and n.has_meta("mv"): (n as Node3D).transform = SMotion.transform_at(n.get_meta("mv"), t)
