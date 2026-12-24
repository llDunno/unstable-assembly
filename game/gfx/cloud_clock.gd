class_name CloudClock
extends RefCounted
## The clock of the drifting clouds in gfx/sky.gdshader. It is a global shader parameter, because a sky shader that reads TIME makes the
## engine rebuild the sky's whole lighting map every frame; the clouds are left out of that map, so the rebuild was pure waste.
## Whoever shows a sky calls CloudClock.update(delta) once per frame from _process (GfxEnv, MenuScene).
## The clock is the sum of the frame steps, not wall time: a clip or trailer film rendered with --fixed-fps then moves the clouds at film speed,
## and Engine.time_scale (slow motion) slows them like everything else. This is what the shader's own TIME did.
const PARAM := "cloud_time"
static var fixed := -1.0   ## tests: a value of 0 or more freezes the clouds there (pictures that must repeat exactly)
static var seconds := 0.0  ## the clock itself (sum of the frame steps)
static var value := 0.0    ## last value given to the shader (the engine cannot read a global parameter back outside the editor)
static var _frame := -1

static func update(dt: float) -> void:
	var f := Engine.get_process_frames()
	if f != _frame:   # two callers in one frame (menu and game scene) count the step once
		_frame = f
		seconds += dt
	value = fixed if fixed >= 0.0 else seconds
	RenderingServer.global_shader_parameter_set(PARAM, value)
