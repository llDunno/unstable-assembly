class_name LessonSign
extends RefCounted
## A wooden sign board on two posts, readable from both sides. Client side only: the text is a Label3D, so a sign on a
## dedicated server costs nothing (callers skip it there).

## `pos` is the middle of the board, `ground` the height of the floor the posts stand on.
static func make(parent: Node3D, text_raw: String, pos: Vector3, yaw: float, w: float, h: float, ground: float, posts := true, text_px := 0.0, fade_at := 0.0) -> Node3D:   # posts false: the board hangs free (the lobby's, whose posts stood across the task signs)
	var text := KeyNames.apply(text_raw)   # {use} and the like: the keys this player has bound
	var holder := Node3D.new()
	holder.position = pos; holder.rotation.y = yaw
	var wood := StandardMaterial3D.new(); wood.albedo_color = Color(0.27, 0.2, 0.15); wood.roughness = 0.8   # was 0.16: the side away from the sun read black in daylight
	var rim_mat := StandardMaterial3D.new(); rim_mat.albedo_color = Color(0.85, 0.62, 0.2); rim_mat.roughness = 0.6
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(w, h, 0.08)
	back.mesh = bm; back.material_override = wood
	holder.add_child(back)
	var rim := MeshInstance3D.new()
	var rm := BoxMesh.new(); rm.size = Vector3(w + 0.14, h + 0.14, 0.05)
	rim.mesh = rm; rim.material_override = rim_mat; rim.position.z = -0.012
	holder.add_child(rim)
	var lines := text.split("\n")
	var chars := 1
	for l in lines: chars = maxi(chars, l.length())
	var font := 48
	var px := minf(w * 0.9 / (chars * font * 0.5), h * 0.82 / (lines.size() * font * 1.2))
	if text_px > 0.0: px = minf(px, text_px)   # one size of letter for a whole set of signs (the board is made to fit: see ZooSigns)
	for side in [1.0, -1.0]:
		var l := Label3D.new()
		l.text = text; l.font_size = font; l.pixel_size = px
		l.font = BYTheme.font(BYTheme.FONT_BODY_BOLD)   # Barlow, as the rest of the game and the Yard's signs
		l.modulate = Color(1.0, 0.97, 0.88); l.outline_size = 8; l.outline_modulate = Color(0.1, 0.07, 0.05)
		l.position.z = 0.05 * side; l.rotation.y = 0.0 if side > 0 else PI
		l.double_sided = false; l.shaded = false
		holder.add_child(l)
	var drop := pos.y - h * 0.5 - ground
	if drop > 0.1 and posts:
		for sx in [-0.42, 0.42]:
			var post := MeshInstance3D.new()
			var pm := BoxMesh.new(); pm.size = Vector3(0.12, drop, 0.12)
			post.mesh = pm; post.material_override = wood
			post.position = Vector3(sx * w, -h * 0.5 - drop * 0.5 + 0.02, 0.0)
			holder.add_child(post)
	holder.set_meta("label_board", Vector2(minf(w, chars * font * 0.5 * px), minf(h, lines.size() * font * 1.2 * px))); holder.add_to_group("label_boards")   # the block of text: world labels (ui/world_labels.gd) keep off it
	if fade_at > 0.0:   # far boards fade out: a field of signs (the Machine Zoo) shows the ones near you, not forty at once
		for c in holder.find_children("*", "GeometryInstance3D", true, false):
			var g := c as GeometryInstance3D
			g.visibility_range_end = fade_at; g.visibility_range_end_margin = fade_at * 0.2; g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(holder)
	return holder
