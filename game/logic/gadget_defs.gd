class_name GadgetDefs
extends RefCounted
## Static description of every gadget kind: ports, replicated values, config fields. Used by server and clients.
## Port = [name, type]; type is "number", "string" or "vector" (a Vector3 on the wire, a {x,y,z} table in scripts).
## vis: which side is replicated to clients for visuals ("in", "out" or "none").
## cfg field = [key, type, default, label].
const KINDS := {
	"chip": {"name": "Chip", "ins": [], "outs": [], "vis": "none", "cfg": [], "desc": "Runs a BlockLua script. RMB with the wire tool opens the editor."},
	"button": {"name": "Button", "ins": [], "outs": [["Out", "number"]], "vis": "out", "desc": "{use} presses it: Out = 1 for the press time.",
		"cfg": [["duration", "number", 0.5, "Press time (s)"]]},
	"toggle": {"name": "Toggle switch", "ins": [], "outs": [["Out", "number"]], "vis": "out", "desc": "{use} flips Out between 0 and 1.", "cfg": []},
	"keypad": {"name": "Keypad", "ins": [], "outs": [["Out", "number"], ["Code", "number"]], "vis": "none", "desc": "{use} opens a number pad. The right code sets Out = 1 for the press time.",
		"cfg": [["code", "string", "1234", "Code"], ["duration", "number", 0.5, "Press time (s)"]]},
	"lamp": {"name": "Lamp", "ins": [["On", "number"], ["Color", "vector"]], "outs": [], "vis": "in", "desc": "Glows while On is not 0. Color is r,g,b from 0 to 1.", "cfg": []},
	"screen": {"name": "Screen", "ins": [["Text", "string"], ["Value", "number"]], "vis": "in", "desc": "Shows Text, or Value while Text is empty.", "cfg": []},
	"speaker": {"name": "Speaker", "ins": [["Play", "number"], ["Sound", "string"], ["Volume", "number"]], "outs": [], "vis": "none",
		"desc": "Plays a sound when Play goes from 0 to 1. Sound overrides the configured name.", "cfg": [["sound", "string", "click", "Sound name"]]},
	"thruster": {"name": "Wire thruster", "ins": [["Force", "number"]], "outs": [], "vis": "in", "desc": "Pushes along its up axis: Force from -1000 to 1000 (x10 N).", "cfg": []},
	"motor": {"name": "Motor", "ins": [["Speed", "number"]], "outs": [], "vis": "in", "desc": "Spins around its up axis at Speed rad/s. Axis it to a base and weld a rotor on.", "cfg": []},
	"timer": {"name": "Timer", "ins": [["Enable", "number"]], "outs": [["Out", "number"], ["Count", "number"]], "vis": "none",
		"desc": "Pulses Out for one logic step every interval while Enable is not 0 (default on).", "cfg": [["interval", "number", 1.0, "Interval (s)"]]},
	"ranger": {"name": "Ranger", "ins": [], "outs": [["Distance", "number"], ["Hit", "number"]], "vis": "none", "desc": "Casts a ray along its front (-Z) and reports the distance.",
		"cfg": [["range", "number", 20.0, "Range (m)"]]},
	"proximity": {"name": "Proximity sensor", "ins": [], "outs": [["Distance", "number"], ["Near", "number"]], "vis": "none", "desc": "Distance to the nearest living player.",
		"cfg": [["radius", "number", 5.0, "Near radius (m)"]]},
	"plate": {"name": "Pressure plate", "ins": [], "outs": [["Pressed", "number"], ["Count", "number"]], "vis": "out", "desc": "Pressed = 1 while a player stands on it.", "cfg": []},
	"door": {"name": "Door", "ins": [["Open", "number"]], "outs": [], "vis": "none", "desc": "Slides sideways by distance x Open (0 to 1).",
		"cfg": [["distance", "number", 1.8, "Distance (m)"], ["speed", "number", 3.0, "Speed (m/s)"]]},
	"piston": {"name": "Piston", "ins": [["Extend", "number"]], "outs": [], "vis": "none", "desc": "Moves up by distance x Extend (0 to 1).",
		"cfg": [["distance", "number", 2.0, "Distance (m)"], ["speed", "number", 4.0, "Speed (m/s)"]]},
	"blockreader": {"name": "Block reader", "ins": [], "outs": [["Block", "string"], ["Solid", "number"]], "vis": "none", "desc": "Reads the block at an offset from the gadget.",
		"cfg": [["ox", "number", 0.0, "Offset X"], ["oy", "number", 1.0, "Offset Y"], ["oz", "number", 0.0, "Offset Z"]]},
	"blockwriter": {"name": "Block writer", "ins": [["Place", "number"], ["Block", "string"]], "outs": [], "vis": "none",
		"desc": "Place 1 sets the block at the offset, 0 removes it. Block overrides the configured block.",
		"cfg": [["ox", "number", 0.0, "Offset X"], ["oy", "number", 1.0, "Offset Y"], ["oz", "number", 0.0, "Offset Z"], ["block", "string", "stone", "Block"]]},
	"spark": {"name": "Spark", "ins": [["Enable", "number"]], "outs": [["Live", "number"], ["Power", "number"], ["Load", "number"], ["Tripped", "number"]], "vis": "in",
		"desc": "Makes the metal and water it touches live (sim/sim_electric.gd). Power = supply of its net in W, Load = what the machines on it ask for, Tripped = 1 while the net is off.",
		"cfg": [["watts", "number", 300.0, "Supply (W)"], ["safe", "number", 0.0, "1 = trips when water touches the net"]]},
	"probe": {"name": "Probe", "ins": [], "outs": [["Live", "number"], ["Power", "number"], ["Load", "number"], ["Cells", "number"], ["Tripped", "number"], ["Wet", "number"]], "vis": "none",
		"desc": "Reads the net it touches: Live, supply and load in W, size in cells, Tripped, Wet. A readout floats over it.", "cfg": []},
	"breaker": {"name": "Breaker", "ins": [["Closed", "number"]], "outs": [["Live", "number"]], "vis": "in",
		"desc": "A metal switch: while Closed is not 0 it joins what touches its two ends, otherwise it cuts the line.", "cfg": []},
}

## The table of a kind: this file's own, then the arcade layer's, the robot parts' (arcade/arcade_kinds.gd, robots/robot_kinds.gd) and the factory machines' (data/recipes.json).
static func def_of(kind: String) -> Dictionary:
	if KINDS.has(kind): return KINDS[kind]
	if ArcadeKinds.KINDS.has(kind): return ArcadeKinds.KINDS[kind]
	if GateKinds.KINDS.has(kind): return GateKinds.KINDS[kind]
	if RobotKinds.KINDS.has(kind): return RobotKinds.KINDS[kind]
	if PartKinds.KINDS.has(kind): return PartKinds.KINDS[kind]
	if LbKinds.KINDS.has(kind): return LbKinds.KINDS[kind]
	return FactoryKinds.kind_def(kind)

static func has_kind(kind: String) -> bool: return not def_of(kind).is_empty()
static func kind_name(kind: String) -> String: return def_of(kind).get("name", kind)
static func ins_of(kind: String) -> Array: return def_of(kind).get("ins", [])
static func outs_of(kind: String) -> Array: return def_of(kind).get("outs", [])
static func cfg_of(kind: String) -> Array: return def_of(kind).get("cfg", [])
static func vis_of(kind: String) -> String: return def_of(kind).get("vis", "none")

static func default_for(type: String) -> Variant:
	match type:
		"string": return ""
		"vector": return Vector3.ZERO
	return 0.0

static func default_cfg(kind: String) -> Dictionary:
	var d := {}
	for f in cfg_of(kind): d[f[0]] = f[2]
	return d

## Value of the right type for a port, from anything a script or the network may hand over.
static func coerce(v: Variant, type: String) -> Variant:
	match type:
		"string":
			match typeof(v):
				TYPE_STRING: return v
				TYPE_FLOAT, TYPE_INT: return BLVm.fmt_num(float(v))
				TYPE_BOOL: return "true" if v else "false"
			return ""
		"vector":
			if v is Vector3: return v
			return Vector3.ZERO
	match typeof(v):
		TYPE_FLOAT: return v if is_finite(v) else 0.0
		TYPE_INT: return float(v)
		TYPE_BOOL: return 1.0 if v else 0.0
		TYPE_STRING:
			var n: Variant = BLVm.str_to_num(v)
			return n if n != null else 0.0
	return 0.0

static func compatible(from_type: String, to_type: String) -> bool:
	return from_type == to_type or (from_type != "vector" and to_type != "vector")

static func same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b

## "A:number,B:string;Out:number" for the chip port popup.
static func ports_string(ins: Array, outs: Array) -> String:
	var a: PackedStringArray = []
	for p in ins: a.append("%s:%s" % [p[0], p[1]])
	var b: PackedStringArray = []
	for p in outs: b.append("%s:%s" % [p[0], p[1]])
	return ",".join(a) + ";" + ",".join(b)

static func parse_ports_string(s: String) -> Array:
	var parts := s.split(";")
	var res: Array = [[], []]
	for i in mini(2, parts.size()):
		for tok in parts[i].split(","):
			if tok == "": continue
			var kv := tok.split(":")
			res[i].append([kv[0], kv[1] if kv.size() > 1 else "number"])
	return res

## Reads `--@inputs A B:number Name:string` and `--@outputs ...` header comments. Returns {ins, outs, error}.
static func parse_header(code: String) -> Dictionary:
	var res := {"ins": [], "outs": [], "error": ""}
	var n := 0
	for raw in code.split("\n"):
		var line := raw.strip_edges()
		if not line.begins_with("--@"): continue
		n += 1
		var key := ""
		if line.begins_with("--@inputs"): key = "ins"
		elif line.begins_with("--@outputs"): key = "outs"
		else: continue
		var rest := line.substr(line.find(" ") + 1) if line.contains(" ") else ""
		for tok in rest.split(" ", false):
			var kv := tok.split(":")
			var nm := kv[0]
			var ty := kv[1] if kv.size() > 1 else "number"
			if not nm.is_valid_identifier() or ty not in ["number", "string", "vector"]:
				res.error = "bad port declaration '%s' (use Name or Name:number|string|vector)" % tok; return res
			for p in res[key]:
				if p[0] == nm: res.error = "port '%s' declared twice" % nm; return res
			res[key].append([nm, ty])
	if res.ins.size() > 16 or res.outs.size() > 16: res.error = "at most 16 inputs and 16 outputs"
	return res
