class_name ForgeSchema
extends RefCounted
## The recipe format: which feature types exist, their parameters, defaults and limits. Everything a client sends goes through
## sanitize_feature() / sanitize_recipe(), which build a clean copy from the schema and drop everything else, so a malicious
## recipe can never carry unexpected keys, NaN, huge numbers or oversized arrays into the kernel.
const VERSION := 1
const MAX_FEATURES := 80
const MAX_RECIPE_BYTES := 65536
const MAX_PATTERN := 64
const MAX_SKETCH_PTS := 400
const MAX_SKETCH_ENTS := 200
const MAX_SKETCH_CONS := 400
const MAX_COORD := 64.0
const MAX_SIZE := 16.0
const MIN_SIZE := 0.004
const MAX_NAME := 32
const MATERIALS := [
	{"key": "foam", "name": "Foam", "density": 60.0, "color": Color("e0c97e"), "rough": 0.95, "metal": 0.0},
	{"key": "wood", "name": "Wood", "density": 600.0, "color": Color("9a6f45"), "rough": 0.8, "metal": 0.0},
	{"key": "plastic", "name": "Plastic", "density": 950.0, "color": Color("8f98a6"), "rough": 0.45, "metal": 0.0},
	{"key": "rubber", "name": "Rubber", "density": 1100.0, "color": Color("2f3033"), "rough": 0.9, "metal": 0.0},
	{"key": "glass", "name": "Glass", "density": 2500.0, "color": Color("9fd0dc"), "rough": 0.1, "metal": 0.0},
	{"key": "stone", "name": "Stone", "density": 2400.0, "color": Color("7b7f85"), "rough": 0.9, "metal": 0.0},
	{"key": "aluminium", "name": "Aluminium", "density": 2700.0, "color": Color("b0b5bb"), "rough": 0.35, "metal": 0.9},
	{"key": "steel", "name": "Steel", "density": 7800.0, "color": Color("6f7680"), "rough": 0.4, "metal": 1.0}]

const PALETTE: Array[Color] = [
	Color("e53935"), Color("fb8c00"), Color("fdd835"), Color("7cb342"), Color("2e7d32"), Color("00acc1"), Color("1e88e5"), Color("3949ab"),
	Color("8e24aa"), Color("ec407a"), Color("6d4c41"), Color("ffffff"), Color("bdbdbd"), Color("616161"), Color("212121"), Color("f5deb3")]  ## same as Prop.PALETTE
const PRIM := ["box", "cylinder", "cone", "sphere", "torus", "wedge"]
const OPS := ["add", "cut", "and"]
## kind: n number-or-expression, v3, i int, b bool, e enum, ref face/edge reference, ids, refs, cs color 0..16
const SPECS := {
	"box": {"pos": ["v3", [0, 0, 0]], "rot": ["v3", [0, 0, 0]], "size": ["v3", [0.5, 0.5, 0.5], MIN_SIZE, MAX_SIZE], "op": ["e", "add", OPS]},
	"cylinder": {"pos": ["v3", [0, 0, 0]], "rot": ["v3", [0, 0, 0]], "size": ["v3", [0.5, 0.5, 0.5], MIN_SIZE, MAX_SIZE], "taper": ["n", 1.0, 0.0, 2.0],
		"seg": ["i", 32, 6, 96], "op": ["e", "add", OPS]},
	"cone": {"pos": ["v3", [0, 0, 0]], "rot": ["v3", [0, 0, 0]], "size": ["v3", [0.5, 0.5, 0.5], MIN_SIZE, MAX_SIZE], "seg": ["i", 32, 6, 96], "op": ["e", "add", OPS]},
	"sphere": {"pos": ["v3", [0, 0, 0]], "rot": ["v3", [0, 0, 0]], "size": ["v3", [0.5, 0.5, 0.5], MIN_SIZE, MAX_SIZE], "seg": ["i", 32, 8, 96], "op": ["e", "add", OPS]},
	"torus": {"pos": ["v3", [0, 0, 0]], "rot": ["v3", [0, 0, 0]], "size": ["v3", [0.6, 0.15, 0.6], MIN_SIZE, MAX_SIZE], "seg": ["i", 40, 8, 96], "op": ["e", "add", OPS]},
	"wedge": {"pos": ["v3", [0, 0, 0]], "rot": ["v3", [0, 0, 0]], "size": ["v3", [0.5, 0.5, 0.5], MIN_SIZE, MAX_SIZE], "op": ["e", "add", OPS]},
	"sketch": {},  # special: see sanitize_sketch
	"extrude": {"sketch": ["id", 0], "h": ["n", 0.3, -MAX_SIZE, MAX_SIZE], "h2": ["n", 0.0, -MAX_SIZE, MAX_SIZE], "taper": ["n", 0.0, -45.0, 45.0],
		"sym": ["b", false], "op": ["e", "add", OPS]},
	"revolve": {"sketch": ["id", 0], "axis": ["e", "y", ["x", "y"]], "angle": ["n", 360.0, 1.0, 360.0], "seg": ["i", 48, 6, 96], "op": ["e", "add", OPS]},
	"sweep": {"sketch": ["id", 0], "path": ["id", 0], "seg": ["i", 24, 4, 96], "twist": ["n", 0.0, -720.0, 720.0], "op": ["e", "add", OPS]},
	"loft": {"sketches": ["ids", []], "closed": ["b", false], "op": ["e", "add", OPS]},
	"hole": {"pos": ["v3", [0, 0, 0]], "dir": ["v3", [0, 1, 0]], "d": ["n", 0.1, 0.004, MAX_SIZE], "depth": ["n", 0.3, 0.004, MAX_SIZE],
		"kind": ["e", "simple", ["simple", "cbore", "csink"]], "d2": ["n", 0.2, 0.004, MAX_SIZE], "depth2": ["n", 0.05, 0.002, MAX_SIZE]},
	"mirror": {"plane": ["e", "x", ["x", "y", "z"]], "offset": ["n", 0.0, -MAX_COORD, MAX_COORD]},
	"pattern": {"src": ["id", 0], "kind": ["e", "linear", ["linear", "circular"]], "count": ["i", 3, 2, MAX_PATTERN], "step": ["v3", [0.2, 0, 0]],
		"center": ["v3", [0, 0, 0]], "axis": ["e", "y", ["x", "y", "z"]], "angle": ["n", 360.0, -360.0, 360.0]},
	"round": {"r": ["n", 0.03, 0.002, 0.5], "mode": ["e", "convex", ["convex", "concave", "both", "ball"]], "edges": ["refs", []], "seg": ["i", 10, 4, 24]},
	"bevel": {"w": ["n", 0.03, 0.002, 0.5], "edges": ["refs", []]},
	"shell": {"t": ["n", 0.03, 0.004, 1.0], "open": ["refs", []]},
	"offset": {"d": ["n", 0.02, -0.5, 0.5]},
	"move": {"pos": ["v3", [0, 0, 0]], "rot": ["v3", [0, 0, 0]], "scale": ["v3", [1, 1, 1], 0.05, 20.0]},
	"push_pull": {"face": ["ref", {}], "d": ["n", 0.1, -MAX_SIZE, MAX_SIZE]},
	"paint": {"face": ["ref", {}], "c": ["cs", 1]},
	"tag": {"face": ["ref", {}], "kind": ["e", "axle", ["axle", "lever"]]},   # a face that makes the baked prop a wheel or a lever (forge_parts.gd)
	"cage": {"verts": ["pts3", []], "faces": ["faces", []], "creases": ["creases", []], "levels": ["i", 2, 0, 4], "op": ["e", "add", OPS]},
	"thicken": {"src": ["id", 0], "t": ["n", 0.02, 0.004, 0.5], "dir": ["e", "both", ["in", "out", "both"]]},
	"patch": {"loop": ["pts3", []], "op": ["e", "add", OPS]},
}
const FEATURE_NAMES := {"box": "Box", "cylinder": "Cylinder", "cone": "Cone", "sphere": "Sphere", "torus": "Torus", "wedge": "Wedge",
	"sketch": "Sketch", "extrude": "Extrude", "revolve": "Revolve", "sweep": "Sweep", "loft": "Loft", "hole": "Hole", "mirror": "Mirror",
	"pattern": "Pattern", "round": "Round", "bevel": "Bevel", "shell": "Shell", "offset": "Offset", "move": "Move", "push_pull": "Push/Pull",
	"paint": "Paint", "tag": "Part tag", "cage": "Subdivision cage", "thicken": "Thicken", "patch": "Patch"}

static func truthy(v: Variant) -> bool: return v is bool and v

static func is_type(t: Variant) -> bool: return t is String and SPECS.has(t)

static func default_feature(type: String) -> Dictionary:
	var p := {}
	var spec: Dictionary = SPECS.get(type, {})
	for k: String in spec: p[k] = _dup(spec[k][1])
	var f := {"id": 0, "type": type, "name": FEATURE_NAMES.get(type, type), "p": p, "sup": false}
	if type == "sketch": f.p = default_sketch()
	return f

static func _dup(v: Variant) -> Variant:
	return v.duplicate(true) if (v is Array or v is Dictionary) else v

static func default_sketch() -> Dictionary:
	return {"plane": {"k": "xz", "off": 0.0}, "pts": [], "ents": [], "cons": []}

# --- sanitising ---------------------------------------------------------------------------------
static func num(v: Variant, lo: float, hi: float, fallback: Variant) -> Variant:
	if v is int or v is float:
		var f := float(v)
		if not is_finite(f): return fallback
		return clampf(f, lo, hi)
	if v is String:
		var s: String = v
		if s.length() > ForgeExpr.MAX_LEN or s.is_empty(): return fallback
		return s   # evaluated (and clamped) later, with the variables
	return fallback

static func _v3(v: Variant, lo: float, hi: float, fallback: Array) -> Array:
	if not (v is Array) or (v as Array).size() != 3: return _dup(fallback)
	var out := []
	for i in 3: out.append(num(v[i], lo, hi, fallback[i]))
	return out

static func _ref(v: Variant) -> Dictionary:
	if not (v is Dictionary): return {}
	var d: Dictionary = v
	var out := {}
	for key in ["n", "c", "a", "b"]:
		if d.has(key) and d[key] is Array and (d[key] as Array).size() == 3:
			var a := []
			for i in 3:
				var x: Variant = d[key][i]
				if not (x is float or x is int) or not is_finite(float(x)): return {}
				a.append(clampf(float(x), -MAX_COORD, MAX_COORD))
			out[key] = a
	if d.has("d") and (d.d is float or d.d is int) and is_finite(float(d.d)): out["d"] = clampf(float(d.d), -MAX_COORD * 2, MAX_COORD * 2)
	if ForgeSchema.truthy(d.get("p")): out["p"] = true
	if d.has("ar") and (d.ar is float or d.ar is int) and is_finite(float(d.ar)) and float(d.ar) > 0.0: out["ar"] = minf(float(d.ar), 1000.0)
	return out if (out.has("n") or out.has("a")) else {}

static func sanitize_feature(f: Variant) -> Dictionary:
	if not (f is Dictionary): return {}
	var d: Dictionary = f
	var type: Variant = d.get("type")
	if not is_type(type): return {}
	var out := default_feature(type)
	out.id = clampi(int(d.get("id", 0)) if (d.get("id") is int or d.get("id") is float) else 0, 0, 1 << 30)
	var nm: Variant = d.get("name", out.name)
	out.name = (nm as String).substr(0, MAX_NAME).strip_edges() if nm is String and not (nm as String).strip_edges().is_empty() else out.name
	out.sup = truthy(d.get("sup"))
	var p: Variant = d.get("p", {})
	if not (p is Dictionary): return out
	if type == "sketch": out.p = sanitize_sketch(p); return out
	var spec: Dictionary = SPECS[type]
	for k: String in spec:
		if not (p as Dictionary).has(k): continue
		out.p[k] = clean_param(spec[k], p[k], out.p[k])
	return out

static func clean_param(s: Array, v: Variant, fallback: Variant) -> Variant:
	match s[0]:
		"n": return num(v, s[2], s[3], fallback) if s.size() > 3 else num(v, -MAX_COORD, MAX_COORD, fallback)
		"v3":
			if s.size() > 3: return _v3(v, s[2], s[3], fallback)
			return _v3(v, -MAX_COORD, MAX_COORD, fallback)
		"i": return clampi(int(v), s[2], s[3]) if (v is int or v is float) and is_finite(float(v)) else fallback
		"b": return truthy(v)
		"e": return v if (v is String and v in s[2]) else fallback
		"ref": return _ref(v)
		"refs":
			var out := []
			if v is Array:
				for r in (v as Array).slice(0, 64):
					var c := _ref(r)
					if not c.is_empty(): out.append(c)
			return out
		"id": return clampi(int(v), 0, 1 << 30) if (v is int or v is float) and is_finite(float(v)) else 0
		"ids":
			var out2 := []
			if v is Array: for x in (v as Array).slice(0, 12): if (x is int or x is float) and is_finite(float(x)): out2.append(clampi(int(x), 0, 1 << 30))
			return out2
		"cs": return clampi(int(v), 0, 16) if (v is int or v is float) and is_finite(float(v)) else fallback
		"pts3":
			var out3 := []
			if v is Array:
				for pt in (v as Array).slice(0, 2000):
					var q := _v3(pt, -MAX_COORD, MAX_COORD, [0, 0, 0])
					if q.all(func(x): return x is float or x is int): out3.append(q)
			return out3
		"faces":
			var out4 := []
			if v is Array:
				for fc in (v as Array).slice(0, 2000):
					if fc is Array and (fc as Array).size() >= 3 and (fc as Array).size() <= 8:
						out4.append((fc as Array).map(func(x): return clampi(int(x), 0, 1999) if (x is int or x is float) and is_finite(float(x)) else 0))
			return out4
		"creases":
			var out5 := []
			if v is Array:
				for c in (v as Array).slice(0, 4000):
					if c is Array and (c as Array).size() == 3 and (c[0] is int or c[0] is float) and (c[1] is int or c[1] is float) and (c[2] is int or c[2] is float) and is_finite(float(c[2])):
						out5.append([clampi(int(c[0]), 0, 1999), clampi(int(c[1]), 0, 1999), clampf(float(c[2]), 0.0, 6.0)])
			return out5
	return fallback

const CON_TYPES := {"coincident": [2, 0], "horizontal": [0, 1], "vertical": [0, 1], "horizontal2": [2, 0], "vertical2": [2, 0], "parallel": [0, 2], "perpendicular": [0, 2],
	"equal": [0, 2], "tangent": [0, 2], "pt_on": [1, 1], "midpoint": [1, 1], "symmetric": [2, 1], "fixed": [1, 0],
	"distance": [2, 0], "distance_e": [0, 1], "hdist": [2, 0], "vdist": [2, 0], "radius": [0, 1], "diameter": [0, 1], "angle": [0, 2], "angle_x": [0, 1], "pt_line_dist": [1, 1]}
const DIM_TYPES := ["distance", "distance_e", "hdist", "vdist", "radius", "diameter", "angle", "angle_x", "pt_line_dist"]

static func sanitize_sketch(s: Dictionary) -> Dictionary:
	var out := default_sketch()
	var pl: Variant = s.get("plane", {})
	if pl is Dictionary:
		var pd: Dictionary = pl
		var k: Variant = pd.get("k", "xz")
		var plane := {"k": k if (k is String and k in ["xy", "xz", "yz", "face", "custom"]) else "xz", "off": num(pd.get("off", 0.0), -MAX_COORD, MAX_COORD, 0.0)}
		if plane.k in ["face", "custom"]:
			plane["o"] = _v3(pd.get("o"), -MAX_COORD, MAX_COORD, [0, 0, 0]); plane["x"] = _v3(pd.get("x"), -1.0, 1.0, [1, 0, 0]); plane["n"] = _v3(pd.get("n"), -1.0, 1.0, [0, 1, 0])
			for key in ["o", "x", "n"]: plane[key] = (plane[key] as Array).map(func(x): return float(x) if (x is float or x is int) else 0.0)
			if pd.has("ref"): plane["ref"] = _ref(pd.ref)
		out.plane = plane
	var pts: Variant = s.get("pts", [])
	if pts is Array:
		for q in (pts as Array).slice(0, MAX_SKETCH_PTS):
			if q is Array and (q as Array).size() == 2 and (q[0] is float or q[0] is int) and (q[1] is float or q[1] is int) and is_finite(float(q[0])) and is_finite(float(q[1])):
				out.pts.append([clampf(float(q[0]), -MAX_COORD, MAX_COORD), clampf(float(q[1]), -MAX_COORD, MAX_COORD)])
	var np: int = out.pts.size()
	var ents: Variant = s.get("ents", [])
	if ents is Array:
		for e in (ents as Array).slice(0, MAX_SKETCH_ENTS):
			if not (e is Dictionary): continue
			var t: Variant = e.get("t")
			var c := 1 if str(e.get("c", 0)) in ["1", "true"] else 0
			match t:
				"line", "arc":
					var a := _pid(e.get("a"), np); var b := _pid(e.get("b"), np)
					if a < 0 or b < 0 or a == b: continue
					var ent := {"t": t, "a": a, "b": b, "c": c}
					if t == "arc":
						var cc := _pid(e.get("m"), np)
						if cc < 0 or cc == a or cc == b: continue
						ent["m"] = cc
						ent["r"] = clampf(float(e.get("r", 0.1)) if (e.get("r") is float or e.get("r") is int) and is_finite(float(e.get("r"))) else 0.1, 0.0005, MAX_COORD)
					out.ents.append(ent)
				"circle":
					var cc2 := _pid(e.get("m"), np)
					if cc2 < 0: continue
					var r: Variant = e.get("r", 0.1)
					out.ents.append({"t": "circle", "m": cc2, "r": clampf(float(r) if (r is float or r is int) and is_finite(float(r)) else 0.1, 0.0005, MAX_COORD), "c": c})
				"spline":
					var ids := []
					if e.get("pts") is Array:
						for i in (e.pts as Array).slice(0, 40):
							var pid := _pid(i, np)
							if pid >= 0: ids.append(pid)
					if ids.size() >= 3: out.ents.append({"t": "spline", "pts": ids, "c": c})
	var ne: int = out.ents.size()
	var cons: Variant = s.get("cons", [])
	if cons is Array:
		for c in (cons as Array).slice(0, MAX_SKETCH_CONS):
			if not (c is Dictionary) or not CON_TYPES.has(c.get("t")): continue
			var spec: Array = CON_TYPES[c.t]
			var pp: Array = c.get("p", []) if c.get("p") is Array else []
			var ee: Array = c.get("e", []) if c.get("e") is Array else []
			var cp := []
			var ce := []
			var okc := true
			for i in pp.slice(0, 4):
				var q2 := _pid(i, np)
				if q2 < 0: okc = false; break
				cp.append(q2)
			for i in ee.slice(0, 3):
				var q3 := _pid(i, ne)
				if q3 < 0: okc = false; break
				ce.append(q3)
			if not okc or cp.size() != spec[0] or ce.size() != spec[1]: continue
			var con := {"t": c.t, "p": cp, "e": ce}
			if c.t in DIM_TYPES: con["v"] = num(c.get("v", 0.1), -MAX_COORD, MAX_COORD, 0.1)
			out.cons.append(con)
	return out

static func _pid(v: Variant, count: int) -> int:
	if not (v is int or v is float) or not is_finite(float(v)): return -1
	var i := int(v)
	return i if i >= 0 and i < count else -1

## Clean copy of a whole recipe, or {} when it is unusable.
static func sanitize_recipe(r: Variant) -> Dictionary:
	if not (r is Dictionary): return {}
	var out := {"v": VERSION, "vars": {}, "mat": 2, "base": 0, "coll": "auto", "features": []}
	var rd: Dictionary = r
	var vars: Variant = rd.get("vars", {})
	if vars is Dictionary:
		for k: Variant in (vars as Dictionary).keys():
			if out.vars.size() >= ForgeExpr.MAX_VARS: break
			if k is String and ForgeExpr.valid_name(k):
				var x: Variant = vars[k]
				if x is String and (x as String).length() <= ForgeExpr.MAX_LEN: out.vars[k] = x
				elif (x is float or x is int) and is_finite(float(x)): out.vars[k] = str(snappedf(clampf(float(x), -1e6, 1e6), 0.0000001))
	out.mat = clampi(int(rd.get("mat", 2)), 0, MATERIALS.size() - 1) if (rd.get("mat") is int or rd.get("mat") is float) else 2
	out.base = clampi(int(rd.get("base", 0)), 0, 16) if (rd.get("base") is int or rd.get("base") is float) else 0
	out.coll = rd.get("coll") if (rd.get("coll") is String and rd.get("coll") in ["auto", "box", "sphere", "cylinder"]) else "auto"
	var fs: Variant = rd.get("features", [])
	if not (fs is Array) or (fs as Array).size() > MAX_FEATURES: return {}
	var seen := {}
	var next_id := 1
	for f in fs:
		var c := sanitize_feature(f)
		if c.is_empty(): return {}
		if c.id <= 0 or seen.has(c.id): c.id = next_id
		next_id = maxi(next_id, c.id) + 1
		seen[c.id] = true
		out.features.append(c)
	if JSON.stringify(out).length() > MAX_RECIPE_BYTES: return {}
	return out
