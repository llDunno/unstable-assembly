class_name MlModels
extends RefCounted
## Procedural models of the machines of tiers 1 to 4 that Millrace adds: depot, assembler, mill, oven, foundry, press, Anchor and the orders board.
## Same conventions as FactoryModels (one cell, origin in the middle, front = -Z). Baked into assets/factory/models by tools_dev/gen_factory.gd.
static func model(kind: String) -> Node3D:
	match kind:
		"depot": return _depot()
		"assembler": return _assembler()
		"mill": return _mill()
		"oven": return _oven()
		"foundry": return _foundry()
		"press": return _press()
		"anchor": return _anchor()
		"board": return _board()
	return null

static func _b(size: Vector3, pos: Vector3, mat: Material, r: Node3D, rot := Vector3.ZERO) -> void: FactoryModels._box(size, pos, mat, r, rot)
static func _c(rt: float, rb: float, h: float, pos: Vector3, mat: Material, r: Node3D, seg := 18, rot := Vector3.ZERO) -> void: FactoryModels._cyl(rt, rb, h, pos, mat, r, seg, rot)

static func _depot() -> Node3D:
	var r := FactoryModels.root("depot")
	var gal := FactoryModels.galvanised()
	var amber := FactoryModels.paint(Color(0.95, 0.7, 0.1))
	var dark := FactoryModels.steel(Color(0.3, 0.32, 0.36))
	_b(Vector3(0.98, 0.1, 0.98), Vector3(0, -0.45, 0), dark, r)
	_b(Vector3(0.94, 0.86, 0.94), Vector3(0, -0.02, 0), gal, r)
	for y in [-0.25, 0.05, 0.3]:
		_b(Vector3(0.97, 0.035, 0.97), Vector3(0, y, 0), FactoryModels.steel(Color(0.5, 0.53, 0.58)), r)
	_b(Vector3(1.0, 0.07, 1.0), Vector3(0, 0.44, 0), amber, r)
	_b(Vector3(0.5, 0.5, 0.04), Vector3(0, -0.1, -0.48), FactoryModels.paint(Color(0.2, 0.45, 0.7)), r)
	_b(Vector3(0.4, 0.06, 0.05), Vector3(0, 0.14, -0.5), amber, r)
	for sx in [-1.0, 1.0]: _c(0.05, 0.05, 0.1, Vector3(sx * 0.2, -0.28, -0.5), dark, r, 10, Vector3(90, 0, 0))
	return r

static func _assembler() -> Node3D:
	var r := FactoryModels.root("assembler")
	var dark := FactoryModels.steel(Color(0.25, 0.27, 0.31))
	var body := FactoryModels.paint(Color(0.28, 0.5, 0.62))
	var arm := FactoryModels.paint(Color(0.95, 0.6, 0.12))
	_b(Vector3(0.96, 0.12, 0.96), Vector3(0, -0.44, 0), dark, r)
	_b(Vector3(0.84, 0.46, 0.84), Vector3(0, -0.15, 0), body, r)
	_b(Vector3(0.9, 0.05, 0.9), Vector3(0, 0.1, 0), dark, r)
	_b(Vector3(0.6, 0.04, 0.6), Vector3(0, 0.13, 0), FactoryModels.plain(Color(0.1, 0.1, 0.12), 0.3, 0.5), r)
	_c(0.09, 0.11, 0.22, Vector3(-0.3, 0.25, -0.3), dark, r, 14)
	_b(Vector3(0.07, 0.4, 0.07), Vector3(-0.3, 0.38, -0.3), arm, r, Vector3(0, 0, -25))
	_b(Vector3(0.5, 0.07, 0.07), Vector3(-0.1, 0.55, -0.3), arm, r, Vector3(0, 0, 0))
	_c(0.04, 0.04, 0.2, Vector3(0.14, 0.45, -0.3), dark, r, 8)
	_b(Vector3(0.9, 0.06, 0.06), Vector3(0, 0.45, 0.42), dark, r)
	return r

static func _mill() -> Node3D:
	var r := FactoryModels.root("mill")
	var wood := FactoryModels.plain(Color(0.5, 0.34, 0.2), 0.0, 0.85)
	var dark_wood := FactoryModels.plain(Color(0.36, 0.24, 0.14), 0.0, 0.9)
	var stone := FactoryModels.concrete()
	_b(Vector3(0.7, 0.1, 0.94), Vector3(-0.12, -0.45, 0), stone, r)
	_b(Vector3(0.62, 0.7, 0.8), Vector3(-0.12, -0.05, 0), wood, r)
	_b(Vector3(0.7, 0.08, 0.9), Vector3(-0.12, 0.34, 0), dark_wood, r)
	_b(Vector3(0.36, 0.2, 0.5), Vector3(-0.12, 0.45, 0), dark_wood, r)
	var wheel := Node3D.new(); wheel.name = "wheel"; wheel.position = Vector3(0.38, -0.05, 0); r.add_child(wheel)   # MachineView turns it while the mill works
	_c(0.34, 0.34, 0.06, Vector3.ZERO, dark_wood, wheel, 20, Vector3(0, 0, 90))
	for i in 8:
		var a := float(i) * TAU / 8.0
		_b(Vector3(0.05, 0.16, 0.22), Vector3(0.02, sin(a) * 0.36, cos(a) * 0.36), wood, wheel, Vector3(rad_to_deg(a), 0, 0))
	_c(0.04, 0.04, 0.1, Vector3.ZERO, FactoryModels.steel(), wheel, 8, Vector3(0, 0, 90))
	_c(0.2, 0.22, 0.1, Vector3(-0.12, 0.1, -0.41), stone, r, 16, Vector3(90, 0, 0))
	return r

static func _oven() -> Node3D:
	var r := FactoryModels.root("oven")
	var dark := FactoryModels.steel(Color(0.2, 0.22, 0.26))
	_b(Vector3(0.96, 0.12, 0.96), Vector3(0, -0.44, 0), FactoryModels.concrete(), r)
	_b(Vector3(0.88, 0.6, 0.88), Vector3(0, -0.08, 0), FactoryModels.brick(Color(0.9, 0.68, 0.55)), r)
	_c(0.46, 0.46, 0.3, Vector3(0, 0.35, 0), FactoryModels.brick(Color(0.82, 0.6, 0.5)), r, 4, Vector3(0, 45, 90))
	_b(Vector3(0.44, 0.34, 0.05), Vector3(0, -0.1, -0.45), FactoryModels.plain(Color(0.02, 0.02, 0.03)), r)
	_b(Vector3(0.5, 0.06, 0.08), Vector3(0, 0.1, -0.46), dark, r)
	_c(0.09, 0.11, 0.3, Vector3(0.28, 0.58, 0.28), dark, r, 12)
	for sx in [-1.0, 1.0]: _c(0.04, 0.04, 0.08, Vector3(sx * 0.2, -0.32, -0.47), FactoryModels.plain(Color(0.9, 0.7, 0.2), 0.3, 0.5), r, 8, Vector3(90, 0, 0))
	return r

static func _foundry() -> Node3D:
	var r := FactoryModels.root("foundry")
	var dark := FactoryModels.steel(Color(0.2, 0.22, 0.26))
	_b(Vector3(0.98, 0.14, 0.98), Vector3(0, -0.43, 0), FactoryModels.concrete(), r)
	_c(0.42, 0.46, 0.7, Vector3(0, -0.02, 0), FactoryModels.steel(Color(0.45, 0.35, 0.3)), r, 20)
	_c(0.46, 0.46, 0.06, Vector3(0, 0.34, 0), dark, r, 20)
	_c(0.3, 0.3, 0.04, Vector3(0, 0.38, 0), FactoryModels.plain(Color(1.0, 0.45, 0.1), 0.0, 0.5, 1.4), r, 18)
	_b(Vector3(0.4, 0.3, 0.05), Vector3(0, -0.2, -0.45), FactoryModels.plain(Color(0.03, 0.03, 0.035)), r)
	_c(0.1, 0.12, 0.34, Vector3(0.3, 0.52, 0.3), dark, r, 12)
	_b(Vector3(0.9, 0.05, 0.05), Vector3(0, 0.1, -0.46), FactoryModels.paint(Color(0.95, 0.55, 0.1)), r)
	return r

static func _press() -> Node3D:
	var r := FactoryModels.root("press")
	var dark := FactoryModels.steel(Color(0.25, 0.27, 0.31))
	var blue := FactoryModels.paint(Color(0.3, 0.42, 0.7))
	_b(Vector3(0.98, 0.16, 0.98), Vector3(0, -0.42, 0), dark, r)
	_b(Vector3(0.6, 0.12, 0.6), Vector3(0, -0.28, 0), FactoryModels.steel(Color(0.5, 0.53, 0.58)), r)
	for sx in [-1.0, 1.0]: _b(Vector3(0.12, 0.84, 0.5), Vector3(sx * 0.4, 0.0, 0), blue, r)
	_b(Vector3(0.92, 0.2, 0.56), Vector3(0, 0.35, 0), blue, r)
	_c(0.12, 0.12, 0.1, Vector3(0, 0.27, 0), FactoryModels.steel(Color(0.5, 0.53, 0.58)), r, 14)   # the sleeve the ram slides in
	var ram := Node3D.new(); ram.name = "ram"; r.add_child(ram)   # MachineView drives it down and up while the press works
	_c(0.09, 0.09, 0.44, Vector3(0, 0.17, 0), FactoryModels.steel(Color(0.75, 0.78, 0.82)), ram, 12)
	_b(Vector3(0.44, 0.1, 0.44), Vector3(0, -0.06, 0), dark, ram)
	_b(Vector3(0.46, 0.02, 0.46), Vector3(0, -0.12, 0), FactoryModels.plain(Color(0.95, 0.75, 0.1)), ram)   # a hazard-yellow edge on the head so the stroke reads
	return r

## The chunk loader: a stone plinth, a lantern tower with a green-glass lamp (the MachineView makes it glow while the area is awake).
static func _anchor() -> Node3D:
	var r := FactoryModels.root("anchor")
	var dark := FactoryModels.steel(Color(0.22, 0.24, 0.28))
	_b(Vector3(0.98, 0.14, 0.98), Vector3(0, -0.43, 0), FactoryModels.concrete(), r)
	_c(0.34, 0.42, 0.34, Vector3(0, -0.2, 0), FactoryModels.concrete(), r, 8)
	_c(0.2, 0.28, 0.36, Vector3(0, 0.14, 0), FactoryModels.steel(Color(0.5, 0.54, 0.6)), r, 8)
	_c(0.3, 0.3, 0.05, Vector3(0, 0.34, 0), dark, r, 8)
	_c(0.16, 0.16, 0.22, Vector3(0, 0.47, 0), FactoryModels.plain(Color(0.4, 0.9, 0.7, 0.8), 0.0, 0.1, 0.6), r, 10)
	_c(0.0, 0.2, 0.12, Vector3(0, 0.64, 0), dark, r, 8)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]: _b(Vector3(0.05, 0.3, 0.05), Vector3(sx * 0.42, -0.25, sz * 0.42), dark, r)
	return r

static func _board() -> Node3D:
	var r := FactoryModels.root("board")
	var wood := FactoryModels.plain(Color(0.46, 0.31, 0.18), 0.0, 0.85)
	var paper := FactoryModels.plain(Color(0.92, 0.88, 0.76), 0.0, 0.9)
	for sx in [-1.0, 1.0]: _b(Vector3(0.1, 1.0, 0.1), Vector3(sx * 0.42, 0.0, 0), wood, r)
	_b(Vector3(0.98, 0.62, 0.06), Vector3(0, 0.12, 0), wood, r)
	_b(Vector3(0.84, 0.48, 0.02), Vector3(0, 0.12, -0.04), paper, r)
	for i in 3:
		_b(Vector3(0.22, 0.28, 0.01), Vector3(-0.27 + float(i) * 0.27, 0.12, -0.055), FactoryModels.plain(Color(0.95, 0.95, 0.9)), r, Vector3(0, 0, float(i - 1) * 4.0))
		_b(Vector3(0.04, 0.04, 0.02), Vector3(-0.27 + float(i) * 0.27, 0.25, -0.065), FactoryModels.plain(Color(0.85, 0.2, 0.15)), r)
	_b(Vector3(1.0, 0.07, 0.14), Vector3(0, 0.5, 0), wood, r)
	_b(Vector3(0.9, 0.05, 0.12), Vector3(0, -0.2, -0.05), wood, r)
	return r
