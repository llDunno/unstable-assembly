extends Node
## Prints the material kinds of every prop, character and vehicle model.
func _ready() -> void:
	var seen := {}
	for id in Registry.props.keys():
		var v := Registry.prop_visual(id)
		for mi in v.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = (mi as MeshInstance3D).mesh
			for s in m.get_surface_count():
				var mat := m.surface_get_material(s) as BaseMaterial3D
				if mat == null: print(id, " null mat"); continue
				var key := "%s|%s|%s|r%.2f m%.2f|%s" % ["", (mat.albedo_texture.resource_path.get_file() if mat.albedo_texture else "-"), mat.albedo_color.to_html(), mat.roughness, mat.metallic, str(mat.transparency)]
				if not seen.has(key): seen[key] = id
	for k in seen: print(seen[k], "  ", k)
	print("props: ", Registry.props.size())
	get_tree().quit()
