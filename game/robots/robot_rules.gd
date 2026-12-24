class_name RobotRules
extends RefCounted
## OWNER P3. What a machine must be to enter the robot league (docs/VISION.md moonshot 7): the weight classes, the parts that
## are allowed, the size, and the fixed script budget every chip gets. `inspect` reads a blueprint (props/blueprint.gd) and
## says what is wrong with it, in words the builder can act on.
const CLASSES := [
	{"id": "feather", "name": "Feather", "max": 70.0},
	{"id": "middle", "name": "Middle", "max": 140.0},
	{"id": "heavy", "name": "Heavy", "max": 260.0}]
const MAX_PARTS := 40
const MAX_CHIPS := 2
const MAX_BOX := Vector3(3.2, 2.0, 3.2)      ## metres, the box round the whole machine
const MAX_PART_MASS := 60.0
const MIN_ENTRY := 2                         ## a class (or the open class) needs this many robots to be fought
## Every chip gets the same: instructions per event and per second, and no wall-clock limit, so a slow server never decides a fight.
const CHIP_OPS_EVENT := 4000
const CHIP_OPS_SECOND := 60000
const ALLOWED_GADGETS := ["chip", "wheel", "gyro", "radar", "ranger", "motor", "piston", "timer", "lamp"]
const ALLOWED_JOINTS := ["weld", "axis", "rope"]

static func class_of(mass: float) -> Dictionary:
	for c: Dictionary in CLASSES: if mass <= float(c.max): return c
	return {}

static func class_index(id: String) -> int:
	for i in CLASSES.size(): if CLASSES[i].id == id: return i
	return 0

## Whether a prop definition may be spawned in a garage.
static func part_allowed(def_id: String) -> bool:
	var d := Registry.prop(def_id)
	if d.is_empty() or d.get("vehicle", false): return false
	if d.has("gadget"): return str(d.gadget) in ALLOWED_GADGETS
	return float(d.get("mass", 10.0)) <= MAX_PART_MASS

## {ok, problems: [String], mass, klass: Dictionary, parts, box: Vector3, chips, wheels, summary}.
static func inspect(bp: Dictionary) -> Dictionary:
	var problems: Array[String] = []
	var props: Array = bp.get("props", [])
	var mass := 0.0
	var chips := 0
	var wheels := 0
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for e: Dictionary in props:
		var id := str(e.d)
		var def := Registry.prop(id)
		if not part_allowed(id):
			var why := "is not a robot part" if def.has("gadget") else ("is too heavy for a part (%d kg)" % int(def.get("mass", 0)))
			problems.append("%s %s." % [str(def.get("name", id)), why])
		mass += float(def.get("mass", 10.0))
		if def.get("gadget", "") == "wheel": wheels += 1
		if e.has("l") and (e.l as Dictionary).has("code"):
			chips += 1
			var code: String = e.l.code
			var vm := BLVm.new()
			var err := vm.load_source(code)
			vm.dispose()
			if err != "": problems.append("The chip does not compile: %s" % err)
			var hdr := GadgetDefs.parse_header(code)
			if hdr.error != "": problems.append("The chip header is wrong: %s" % hdr.error)
		var x: Array = e.x
		var b := Basis(Quaternion(x[3], x[4], x[5], x[6]).normalized())
		var half := Registry.prop_size(id) * 0.5
		var ext := Vector3(absf(b.x.x) * half.x + absf(b.y.x) * half.y + absf(b.z.x) * half.z,
			absf(b.x.y) * half.x + absf(b.y.y) * half.y + absf(b.z.y) * half.z,
			absf(b.x.z) * half.x + absf(b.y.z) * half.y + absf(b.z.z) * half.z)
		var c := Vector3(x[0], x[1], x[2])
		lo = lo.min(c - ext); hi = hi.max(c + ext)
	var box := (hi - lo) if not props.is_empty() else Vector3.ZERO
	if props.size() > MAX_PARTS: problems.append("%d parts: at most %d." % [props.size(), MAX_PARTS])
	if chips == 0: problems.append("It needs a chip with a program: a robot is driven by nothing else.")
	elif chips > MAX_CHIPS: problems.append("%d chips: at most %d." % [chips, MAX_CHIPS])
	if wheels == 0: problems.append("It needs at least one drive wheel to move.")
	if box.x > MAX_BOX.x or box.y > MAX_BOX.y or box.z > MAX_BOX.z:
		problems.append("It is %.1f x %.1f x %.1f m: the box is %.1f x %.1f x %.1f m." % [box.x, box.y, box.z, MAX_BOX.x, MAX_BOX.y, MAX_BOX.z])
	for c: Dictionary in bp.get("cons", []):
		if str(c.k) not in ALLOWED_JOINTS: problems.append("A %s is not allowed on a robot." % str(c.k)); break
		if int(c.b) < 0: problems.append("Everything must hang together: a joint is fixed to the ground."); break
	if not _connected(props.size(), bp.get("cons", [])): problems.append("It is in pieces: weld or hinge every part to the machine.")
	var klass := class_of(mass)
	if klass.is_empty(): problems.append("%d kg is too heavy: the Heavy class ends at %d kg." % [int(mass), int(CLASSES[-1].max)])
	var summary := "%s, %d kg, %d parts" % [str(klass.get("name", "over weight")), int(mass), props.size()]
	return {"ok": problems.is_empty(), "problems": problems, "mass": mass, "klass": klass, "parts": props.size(), "box": box, "chips": chips, "wheels": wheels, "summary": summary}

## True when the joints link every part into one machine.
static func _connected(n: int, cons: Array) -> bool:
	if n <= 1: return true
	var seen := {0: true}
	var stack := [0]
	while not stack.is_empty():
		var cur: int = stack.pop_back()
		for c: Dictionary in cons:
			var o := -1
			if int(c.a) == cur: o = int(c.b)
			elif int(c.b) == cur: o = int(c.a)
			if o >= 0 and not seen.has(o): seen[o] = true; stack.append(o)
	return seen.size() == n

## Groups entries into fighting pools by class. A pool of fewer than MIN_ENTRY robots joins the next heavier one (the heaviest joins the one
## below), so every pool can hold a bracket. Entries are dictionaries with a "klass" id. Returns [{name, entries: Array}].
static func pools(entries: Array) -> Array:
	var by: Array = []
	for c in CLASSES: by.append([])
	for e: Dictionary in entries: by[class_index(str(e.klass))].append(e)
	var changed := true
	while changed:
		changed = false
		for i in by.size():
			var list: Array = by[i]
			if list.is_empty() or list.size() >= MIN_ENTRY: continue
			var target := -1
			for j in range(i + 1, by.size()):
				if not by[j].is_empty(): target = j; break
			if target < 0:
				for j in range(i - 1, -1, -1):
					if not by[j].is_empty(): target = j; break
			if target < 0: continue
			by[target].append_array(list); by[i] = []; changed = true; break
	var out: Array = []
	for i in by.size():
		if by[i].is_empty(): continue
		var names: Array[String] = []
		var all_same := true
		for e: Dictionary in by[i]: if class_index(str(e.klass)) != i: all_same = false
		out.append({"name": CLASSES[i].name + (" class" if all_same else " class, open to lighter robots"), "entries": by[i]})
	return out
