class_name ZooBuilder
extends RefCounted
## Team V1, idea 80 "Machine Zoo". A small kit for writing a machine as a blueprint: props by tag, welds, hinges and wires by tag.
## Positions are metres from the machine's middle on the floor (y = 0 is the floor); `floor_prop` and `top_prop` put a prop's bottom on
## the floor or on another prop, so nothing is written as a raw height. The result is an ordinary blueprint (Blueprint.normalize), so it pastes,
## copies, shares and saves like anything a player made.
const TABLE := "proto_table_medium_long"   ## 2.25 m long (the first zoo had the 1.5 m table: the machines were lost on their plots)
const SPREAD := 1.5                          ## what stands on the table is spread along it by this much, to use its length

var props: Array = []
var cons: Array = []
var wires: Array = []
var tags := {}                      ## tag -> index
var tops := {}                      ## tag -> y of the top face
var sx := 1.0                        ## factor on the x of what is put on the table (set by table())

static func size_of(def: String) -> Vector3: return Registry.prop_size(def)

## A prop with its middle at `pos`. o: yaw, pitch, roll (degrees), frozen, tint, cfg (gadget settings), code (chip).
func add(tag: String, def: String, pos: Vector3, o := {}) -> int:
	var q := Quaternion.from_euler(Vector3(deg_to_rad(float(o.get("pitch", 0.0))), deg_to_rad(float(o.get("yaw", 0.0))), deg_to_rad(float(o.get("roll", 0.0)))))
	var e := {"d": def, "x": [pos.x, pos.y, pos.z, q.x, q.y, q.z, q.w], "f": 1 if o.get("frozen", false) else 0, "t": int(o.get("tint", 0))}
	if o.has("code"): e["l"] = {"cfg": o.get("cfg", {}), "code": str(o.code), "running": true}
	elif o.has("cfg"): e["l"] = {"cfg": o.cfg}
	props.append(e)
	var i := props.size() - 1
	tags[tag] = i
	var s := size_of(def)
	var rot := Basis(q)
	var ext := (rot * Vector3(s.x * 0.5, 0, 0)).abs() + (rot * Vector3(0, s.y * 0.5, 0)).abs() + (rot * Vector3(0, 0, s.z * 0.5)).abs()
	tops[tag] = pos.y + ext.y
	return i

## On the floor at (x, z).
func floor_prop(tag: String, def: String, x: float, z: float, o := {}) -> int:
	var s := size_of(def)
	var rot := Basis.from_euler(Vector3(deg_to_rad(float(o.get("pitch", 0.0))), deg_to_rad(float(o.get("yaw", 0.0))), deg_to_rad(float(o.get("roll", 0.0)))))
	var h := ((rot * Vector3(s.x * 0.5, 0, 0)).abs() + (rot * Vector3(0, s.y * 0.5, 0)).abs() + (rot * Vector3(0, 0, s.z * 0.5)).abs()).y
	return add(tag, def, Vector3(x, h, z), o)

## On top of another prop, at (x, z) from the machine's middle.
func top_prop(tag: String, def: String, base: String, x: float, z: float, o := {}) -> int:
	var s := size_of(def)
	var rot := Basis.from_euler(Vector3(deg_to_rad(float(o.get("pitch", 0.0))), deg_to_rad(float(o.get("yaw", 0.0))), deg_to_rad(float(o.get("roll", 0.0)))))
	var h := ((rot * Vector3(s.x * 0.5, 0, 0)).abs() + (rot * Vector3(0, s.y * 0.5, 0)).abs() + (rot * Vector3(0, 0, s.z * 0.5)).abs()).y
	return add(tag, def, Vector3(x, float(tops[base]) + h, z), o)

func table() -> void:
	floor_prop("table", TABLE, 0.0, 0.0, {"frozen": true})
	sx = SPREAD

func pos_of(tag: String) -> Vector3:
	var x: Array = props[tags[tag]].x
	return Vector3(x[0], x[1], x[2])

func weld(a: String, b: String, at := Vector3(INF, INF, INF)) -> void:
	var p := (pos_of(a) + pos_of(b)) * 0.5 if at.x == INF else at
	cons.append({"k": "weld", "a": tags[a], "b": tags[b], "p": {"pos": [p.x, p.y, p.z]}})

func hinge(a: String, b: String, at: Vector3, axis: Vector3, limit := 0.0) -> void:
	var p := {"pos": [at.x, at.y, at.z], "axis": [axis.x, axis.y, axis.z]}
	if limit > 0.0: p["limit"] = limit
	cons.append({"k": "axis", "a": tags[a], "b": tags[b], "p": p})

## A drive wheel (axle along X) hinged to `body`.
func wheel(tag: String, body: String, x: float, z: float, y := 0.3) -> void:
	add(tag, "gadget_wheel", Vector3(x, y, z))
	hinge(tag, body, Vector3(x, y, z), Vector3.RIGHT)

func wire(src: String, out: String, dst: String, inn: String) -> void:
	wires.append([tags[src], out, tags[dst], inn])

func build(name: String) -> Dictionary:
	var r := Blueprint.normalize({"v": Blueprint.FORMAT, "name": name, "author": "Machine Zoo", "abs": false, "props": props, "cons": cons, "wires": wires})
	if not r.ok: push_error("zoo machine %s: %s" % [name, r.error]); return {}
	return r.bp
