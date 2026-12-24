class_name SSpace
extends RefCounted
## OWNER S. The solid geometry of one stage as a list of brushes; the surf mover traces against it.
var brushes: Array[SBrush] = []
var movers: Array[SMover] = []   ## moving pieces (Kinetic Courses): they are where SMotion puts them at `clock`
var clock := 0                   ## ticks of the run's stage clock; SSim sets it before every step

func add(b: SBrush) -> void: brushes.append(b)
func add_mover(m: SMover) -> void: movers.append(m)

## Sweep the feet point a -> b. Returns [fraction, normal, allsolid]; fraction 1 = nothing hit.
func trace(a: Vector3, b: Vector3) -> Array:
	var best := 1.0
	var normal := Vector3.UP
	var solid := false
	for br in brushes:
		if not br.overlaps(a, b): continue
		var r: Array = br.trace(a, b, best)
		if r[2]: solid = true
		if r[0] < best: best = r[0]; normal = r[1]
	for m in movers:
		if not m.overlaps(a, b): continue
		var pr: Array = m.pose(clock)
		var off: Vector3 = pr[1]
		for br: SBrush in pr[0]:
			if not br.overlaps(a - off, b - off): continue
			var r: Array = br.trace(a - off, b - off, best)
			if r[2]: solid = true
			if r[0] < best: best = r[0]; normal = r[1]
	return [best, normal, solid]

## Lifts a feet point that sank into the skin of a surface (or inside a solid) back to the resting distance.
func settle(p: Vector3) -> Vector3:
	for pass_i in 4:
		var moved := false
		for br in brushes:
			if p.x < br.lo.x or p.x > br.hi.x or p.y < br.lo.y or p.y > br.hi.y or p.z < br.lo.z or p.z > br.hi.z: continue
			var o := br.push_out(p)
			if o != Vector3.ZERO: p += o; moved = true
		for m in movers:
			var pr: Array = m.pose(clock)
			var off: Vector3 = pr[1]
			for br: SBrush in pr[0]:
				var q := p - off
				if q.x < br.lo.x or q.x > br.hi.x or q.y < br.lo.y or q.y > br.hi.y or q.z < br.lo.z or q.z > br.hi.z: continue
				var o := br.push_out(q)
				if o != Vector3.ZERO: p += o; moved = true
		if not moved: break
	return p
