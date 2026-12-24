extends Node
## Dev tool: builds data/vehicles.json from the vehicle models (sizes, wheel positions, hulls).
## Run: ./gd run -- --no-ui --test=res://vehicles/gen_vehicles.gd
const SPECS := [
	{"id": "vehicle_truck_red", "name": "Truck Red", "path": "res://assets/vehicles/vehicle-truck-red.glb", "scale": 1.5, "mass": 1500, "power": 18000, "top": 24.0},
	{"id": "vehicle_truck_green", "name": "Truck Green", "path": "res://assets/vehicles/vehicle-truck-green.glb", "scale": 1.5, "mass": 1500, "power": 18000, "top": 24.0},
	{"id": "vehicle_truck_purple", "name": "Truck Purple", "path": "res://assets/vehicles/vehicle-truck-purple.glb", "scale": 1.5, "mass": 1500, "power": 18000, "top": 24.0},
	{"id": "vehicle_truck_yellow", "name": "Truck Yellow", "path": "res://assets/vehicles/vehicle-truck-yellow.glb", "scale": 1.5, "mass": 1500, "power": 18000, "top": 24.0},
	{"id": "vehicle_motorcycle", "name": "Motorcycle", "path": "res://assets/vehicles/vehicle-motorcycle.glb", "scale": 1.5, "mass": 320, "power": 5200, "top": 30.0, "balance": 1.0, "hull_w": 0.45, "steer": 0.45},
	{"id": "vehicle_car_sedan", "name": "Sedan", "path": "res://assets/models/city/car_sedan.gltf", "scale": 4.0, "mass": 1250, "power": 15500, "top": 30.0},
	{"id": "vehicle_car_police", "name": "Police Car", "path": "res://assets/models/city/car_police.gltf", "scale": 4.0, "mass": 1300, "power": 17000, "top": 33.0},
	{"id": "vehicle_car_taxi", "name": "Taxi", "path": "res://assets/models/city/car_taxi.gltf", "scale": 4.0, "mass": 1250, "power": 15500, "top": 29.0},
	{"id": "vehicle_car_hatchback", "name": "Hatchback", "path": "res://assets/models/city/car_hatchback.gltf", "scale": 4.0, "mass": 1000, "power": 13500, "top": 29.0},
	{"id": "vehicle_car_stationwagon", "name": "Station Wagon", "path": "res://assets/models/city/car_stationwagon.gltf", "scale": 4.0, "mass": 1350, "power": 16000, "top": 28.0},
	{"id": "vehicle_spacetruck", "name": "Space Truck", "path": "res://assets/models/space/spacetruck.gltf", "scale": 4.0, "mass": 1800, "power": 21000, "top": 26.0},
	{"id": "vehicle_spacetruck_large", "name": "Large Space Truck", "path": "res://assets/models/space/spacetruck_large.gltf", "scale": 4.0, "mass": 2600, "power": 29000, "top": 22.0},
]

func _ready() -> void:
	var out := {}
	for s: Dictionary in SPECS: out[s.id] = _build(s)
	var f := FileAccess.open("res://data/vehicles.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t", true)); f.close()
	print("[gen_vehicles] wrote ", out.size(), " vehicles")
	get_tree().quit()

func _r(v: float) -> float: return snappedf(v, 0.001)
func _v(v: Vector3) -> Array: return [_r(v.x), _r(v.y), _r(v.z)]

func _build(s: Dictionary) -> Dictionary:
	var root: Node3D = (load(s.path) as PackedScene).instantiate()
	add_child(root)
	var sc: float = s.scale
	var all := _bounds(root, Transform3D.IDENTITY, false)
	var body := _bounds(root, Transform3D.IDENTITY, true)
	var center := (all.position + all.size * 0.5) * sc
	var wheels := []
	_wheels(root, Transform3D.IDENTITY, sc, center, wheels)
	root.queue_free()
	var axle := 0.0
	for w: Dictionary in wheels: axle += w.pos[1]
	axle /= wheels.size()
	var r0: float = wheels[0].radius
	var hb := axle + 0.15 * r0
	var top := (body.position.y + body.size.y) * sc - center.y
	var bw: float = body.size.x * sc
	if s.has("hull_w"): bw = float(s.hull_w) * sc
	var bl := body.size.z * sc
	var zc := (body.position.z + body.size.z * 0.5) * sc - center.z
	var mid := hb + (top - hb) * 0.5
	var hulls := [_box(-bw * 0.49, bw * 0.49, hb, mid, zc - bl * 0.49, zc + bl * 0.49),
		_box(-bw * 0.4, bw * 0.4, mid, top, zc - bl * 0.3, zc + bl * 0.2)]
	var size := all.size * sc
	var d := {"name": s.name, "cat": "Vehicles", "path": s.path, "scale": sc, "center": _v(center), "size": _v(size),
		"mass": float(s.mass), "hulls": hulls, "vehicle": true, "wheels": wheels,
		"seat": _v(Vector3(bw * 0.2 if not s.has("balance") else 0.0, hb + 0.05, zc + bl * 0.05)),
		"power": float(s.power) * 1.8, "top_speed": float(s.top), "max_steer": float(s.get("steer", 0.38)), "balance": float(s.get("balance", 0.0))}
	return d

func _box(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> Array:
	var out := []
	for x in [x0, x1]: for y in [y0, y1]: for z in [z1, z0]: out.append_array([_r(x), _r(y), _r(z)])
	return out

## Bounds in model space. only_body skips wheel nodes.
func _bounds(n: Node, xf: Transform3D, only_body: bool) -> AABB:
	var out := AABB(); var first := true
	if n is MeshInstance3D and not (only_body and "wheel" in String(n.name)):
		out = xf * (n as MeshInstance3D).get_aabb(); first = false
	for c in n.get_children():
		if c is Node3D and not (only_body and "wheel" in String(c.name)):
			var b := _bounds(c, xf * (c as Node3D).transform, only_body)
			if b.size != Vector3.ZERO:
				out = b if first else out.merge(b); first = false
	return out

func _wheels(n: Node, xf: Transform3D, sc: float, center: Vector3, out: Array) -> void:
	for c in n.get_children():
		if not c is Node3D: continue
		var cx := xf * (c as Node3D).transform
		if "wheel" in String(c.name) and c is MeshInstance3D:
			var a := (c as MeshInstance3D).get_aabb()
			var pos := cx.origin * sc - center
			var nm := String(c.name)
			out.append({"node": nm, "pos": _v(pos), "radius": _r(maxf(a.size.y, a.size.z) * 0.5 * sc), "front": "front" in nm, "drive": true})
		else:
			_wheels(c, cx, sc, center, out)
