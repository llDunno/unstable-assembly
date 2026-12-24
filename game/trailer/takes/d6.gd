extends TrailerShot
## D6 (3 s): the Bunker (Turncoat). The long central hall is lit; four players walk towards the camera, the camera backs away down the hall at eye level. From
## 1.2 s the lights of the hall go out one after another from the far end towards the lens (the glowing lamp blocks swap to their dead twins in four groups, the
## way the base's own blackout does it for a whole room, and the ceiling lamp gadgets are switched off with the game's logic call); in the last half second
## the players' flashlights (the game's own light state, drawn by FlashView) snap on. Cut before it gets muddy.
const HALL_Z := 64.0
const OUT_AT := [1.2, 1.6, 2.0, 2.4]      ## far end first
const LIGHTS_AT := 2.5
var crew: Array[TrailerPuppet] = []
var lamps: Array[Prop] = []
var lit: Array = []        ## [{c, off, x}] glowing blocks of the hall, east to west
var _out := 0
var _torches := false

func setup() -> void:
	FlashView._beam_mesh = ArrayMesh.new()     # the faint visible beam is a flat wedge up close and flashes grey for its first frames: only the light is wanted
	rig.park_local(Vector3(64.0, 10.0, 76.0))
	var all: Array[Prop] = []
	for pr: Prop in rig.w.props.props.values():
		if pr.def_id == "gadget_lamp" and absf(pr.global_position.z - HALL_Z) < 1.5: all.append(pr)
	all.sort_custom(func(a: Prop, b: Prop) -> bool: return a.global_position.x > b.global_position.x)    # far (east) first
	lamps = all
	var ids := {}
	for k: String in ["lamp", "neon_pink", "neon_cyan"]: ids[Registry.block_id(k)] = Registry.block_id(k + "_off")
	for z in range(58, 70):
		for x in range(40, 88):
			for y in range(9, 19):
				var b := rig.w.voxels.get_block(Vector3i(x, y, z))
				if b != 0 and ids.has(b) and int(ids[b]) > 0: lit.append({"c": Vector3i(x, y, z), "off": int(ids[b]), "x": float(x) + 0.5})
	lit.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.x > b.x)
	var starts := [Vector3(66.0, 10.0, 62.3), Vector3(64.6, 10.0, 65.6), Vector3(68.4, 10.0, 65.0), Vector3(70.4, 10.0, 62.6)]
	var presets := [3, 0, 7, 1]
	var guns := ["smg", "shotgun", "repeater", "rifle"]
	for i in 4:
		var p := rig.puppet(i + 1, starts[i], PI * 0.5, presets[i])
		p.hold(guns[i])
		p.walk([Vector3(40.0, 10.0, starts[i].z)], 1.25)
		crew.append(p)
	for l: Prop in lamps:
		var g: Gadget = rig.w.logic.gadgets.get(l.pid)
		if g != null: rig.w.logic.deliver(g, "On", 1.0, "number", 0)
	await rig.wait(1.0)
	print("[d6] lamps ", lamps.size(), " lit blocks ", lit.size(), " x from ", lit[0].x if lit.size() > 0 else -1, " to ", lit[lit.size() - 1].x if lit.size() > 0 else -1)

func camera() -> void:
	cam = rig.path().dolly(Vector3(57.0, 11.55, 63.9), Vector3(53.2, 11.55, 63.9)).look_path(Vector3(75.0, 11.3, 64.0), Vector3(75.0, 11.4, 64.0)).lens(60.0, 60.0)

func frame(t: float, _dt: float) -> void:
	if not rig.recording: return
	while _out < OUT_AT.size() and t >= float(OUT_AT[_out]):
		var n := lit.size()
		for i in range(n * _out / 4, n * (_out + 1) / 4): rig.w.voxels.set_block(lit[i].c, lit[i].off, 0)
		if _out < lamps.size():
			var g: Gadget = rig.w.logic.gadgets.get(lamps[_out].pid)
			if g != null: rig.w.logic.deliver(g, "On", 0.0, "number", 0)
		_out += 1
	if not _torches and t >= LIGHTS_AT:
		_torches = true
		for p in crew: rig.w.ping.lights._put(p.info.id, true)
		crew[0].face(Vector3(56.0, 11.0, 58.0)); crew[1].face(Vector3(52.0, 11.0, 69.0)); crew[2].face(Vector3(50.0, 11.5, 63.5)); crew[3].face(Vector3(60.0, 11.0, 58.5))
	if _torches:
		for fv: Node in rig.get_tree().root.find_children("*", "FlashView", true, false):      # the faint visible beam is drawn as a big flat wedge up close: leave only the light
			for k: Variant in (fv as FlashView)._rigs.values(): ((k as Dictionary).beam as MeshInstance3D).mesh = null
