extends Node
## Dev helper: prints node trees and bounds of models. --test=res://tests/e_inspect.gd -- --paths=a,b
func _ready() -> void:
	for p in str(Config.args.get("paths", "")).split(","):
		var s: PackedScene = load(p)
		var n: Node3D = s.instantiate()
		add_child(n)
		print("== ", p)
		_dump(n, 0)
		var box := _bounds(n, Transform3D.IDENTITY)
		print("AABB pos=", box.position, " size=", box.size)
	get_tree().quit()

func _dump(n: Node, d: int) -> void:
	var extra := ""
	if n is Node3D: extra = " pos=%s" % (n as Node3D).position
	if n is MeshInstance3D: extra += " mesh aabb=%s" % (n as MeshInstance3D).get_aabb()
	print("  ".repeat(d), n.name, " (", n.get_class(), ")", extra)
	for c in n.get_children(): _dump(c, d + 1)

func _bounds(n: Node, xf: Transform3D) -> AABB:
	var out := AABB(); var first := true
	if n is MeshInstance3D:
		out = xf * (n as MeshInstance3D).get_aabb(); first = false
	for c in n.get_children():
		if c is Node3D:
			var b := _bounds(c, xf * (c as Node3D).transform)
			if b.size != Vector3.ZERO:
				out = b if first else out.merge(b); first = false
	return out
