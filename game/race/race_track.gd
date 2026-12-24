class_name RaceTrack
extends RefCounted
## Team P2. One race track: the ribbon (race_ribbon.gd), its gates, the start grid and the pit bays. A map builds one from its
## own data (`MapDef.track()` of the race maps); the mode and the client read the same object. Gate 0 is the start and finish line
## of a circuit; a point-to-point track starts behind gate 0 and finishes at the last gate.
var title := "Track"
var closed := true
var ctrl: Array = []
var gate_ctrl: Array = []            ## control point index of every gate, in driving order
var half_extra := 3.0                ## gates are this much wider than the road on each side
var grid_rows := 6
var grid_gap := 8.0                ## metres between grid rows: with 5.5 the car behind stood in the chase camera of the one in front (its lamps filled the foot of the picture)
var par_lap := 60.0                  ## seconds a decent lap takes; splits are shown against it before you have a lap of your own
var pits: Array[Vector3] = []        ## centre of every pit bay, at floor height
var kill_y := 0.0                    ## below this a car has fallen off the track
var accent := Color(1.0, 0.7, 0.2)
var palette := {"road": Color(0.15, 0.16, 0.18), "road2": Color(0.2, 0.21, 0.23), "line": Color(0.92, 0.92, 0.9), "kerb_a": Color(0.75, 0.08, 0.06),
	"kerb_b": Color(0.95, 0.95, 0.95), "wall_a": Color(0.62, 0.08, 0.06), "wall_b": Color(0.93, 0.93, 0.92), "skirt": Color(0.27, 0.27, 0.29)}
var samples: Array[RaceRibbon.Sample] = []
var gates: Array[Dictionary] = []    ## {pos, dir, half}
var length := 0.0
var _start_s := 0.0

func setup() -> RaceTrack:
	samples = RaceRibbon.samples(ctrl, closed)
	var n := samples.size()
	length = samples[n - 1].s + (samples[n - 1].pos.distance_to(samples[0].pos) if closed else 0.0)
	gates.clear()
	for ci: int in gate_ctrl:
		for sm: RaceRibbon.Sample in samples:
			if sm.seg == ci:
				var d := sm.tan; d.y = 0.0
				gates.append({"pos": sm.pos, "dir": d.normalized(), "half": sm.width * 0.5 + half_extra, "s": sm.s}); break
	_start_s = float(gates[0].s) if not gates.is_empty() else 0.0
	return self

func gate_count() -> int: return gates.size()

## Metres along the track of a sample index, counted from gate 0 (negative before it on a point-to-point track).
func rel(si: int) -> float:
	var d := samples[si].s - _start_s
	return fposmod(d, length) if closed else d

## Index of the sample nearest to `p`, searching around `hint` (or everywhere when hint < 0).
func nearest(p: Vector3, hint := -1) -> int:
	var n := samples.size()
	var best := 0; var bd := INF
	var from := 0; var count := n
	if hint >= 0: from = hint - 24; count = 49
	for k in count:
		var i := posmod(from + k, n) if closed else clampi(from + k, 0, n - 1)
		var d := samples[i].pos.distance_squared_to(p)
		if d < bd: bd = d; best = i
	return best

## True when moving from `a` to `b` crosses gate `i` forwards inside its width.
func crossed(i: int, a: Vector3, b: Vector3) -> bool:
	var g: Dictionary = gates[i]
	var d0: float = (a - g.pos).dot(g.dir); var d1: float = (b - g.pos).dot(g.dir)
	if d0 >= 0.0 or d1 < 0.0: return false
	var side := Vector3(-g.dir.z, 0.0, g.dir.x)
	var at: Vector3 = b - g.pos
	return absf(at.dot(side)) <= float(g.half) and absf(at.y) < 9.0

## Transform of the car for a place `back` metres behind gate `i` and `lat` to the side: the car's +Z points along the road.
func slot(i: int, back: float, lat: float, lift := 1.0) -> Transform3D:
	var g: Dictionary = gates[i]
	var si := nearest(g.pos)
	var sm := samples[posmod(si - roundi(back / RaceRibbon.STEP), samples.size())] if closed else samples[clampi(si - roundi(back / RaceRibbon.STEP), 0, samples.size() - 1)]
	var side := Vector3(-sm.tan.z, 0.0, sm.tan.x).normalized()
	var fwd := Vector3(sm.tan.x, 0.0, sm.tan.z).normalized()
	return Transform3D(Basis.looking_at(-fwd, Vector3.UP), sm.pos + side * lat + Vector3.UP * lift)

func grid_slot(k: int) -> Transform3D:
	return slot(0, grid_gap * float(k / 2 + 1), -2.6 if k % 2 == 0 else 2.6)

## Arches over the gates (client): posts, a beam, a banner, and a pane that lights up when the gate is the next one.
func build_gates(parent: Node3D) -> Array[MeshInstance3D]:
	var panes: Array[MeshInstance3D] = []
	for i in gates.size():
		var g: Dictionary = gates[i]
		var root := Node3D.new(); root.name = "Gate%d" % i
		root.transform = Transform3D(Basis.looking_at(-g.dir, Vector3.UP), g.pos)
		var col := accent if i > 0 else Color(0.95, 0.95, 0.95)
		for s: float in [-1.0, 1.0]:
			root.add_child(_box(Vector3(0.6, 6.0, 0.6), Vector3(float(g.half) * s, 3.0, 0.0), Color(0.18, 0.18, 0.2)))
		root.add_child(_box(Vector3(float(g.half) * 2.0 + 0.6, 1.1, 0.5), Vector3(0.0, 6.0, 0.0), col))
		if i == 0 and closed or (i == gates.size() - 1 and not closed): root.add_child(_checker(float(g.half) * 2.0, 6.0))
		var pane := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(float(g.half) * 2.0, 5.2)
		pane.mesh = q; pane.position = Vector3(0, 2.6, 0); pane.name = "Pane"
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(col, 0.0); m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.no_depth_test = false
		pane.material_override = m
		root.add_child(pane)
		parent.add_child(root)
		panes.append(pane)
	return panes

static func _box(size: Vector3, at: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size; mi.mesh = b; mi.position = at
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = 0.7; mi.material_override = m
	return mi

static func _checker(width: float, y: float) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := maxi(6, int(width / 1.1)); var cw := width / float(cols)
	for r in 2:
		for c in cols:
			var x0 := -width * 0.5 + cw * c; var y0 := y - 0.5 + 0.5 * r
			st.set_color(Color.BLACK if (r + c) % 2 == 0 else Color.WHITE)
			for zz: float in [0.27, -0.27]:   # on both faces of the banner
				for v: Vector3 in [Vector3(x0, y0, zz), Vector3(x0 + cw, y0, zz), Vector3(x0 + cw, y0 + 0.5, zz), Vector3(x0, y0, zz), Vector3(x0 + cw, y0 + 0.5, zz), Vector3(x0, y0 + 0.5, zz)]: st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new(); mi.mesh = st.commit()
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.cull_mode = BaseMaterial3D.CULL_DISABLED; mi.material_override = m
	return mi
