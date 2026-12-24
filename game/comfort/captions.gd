class_name Captions
extends Control
## Client: optional captions for sounds (docs/DEPTH.md item 270). Every sound the game plays reports itself to SoundTable; when
## the setting "captions" is on, the ones that reach the player show a line with the caption of the sound table, an arrow that
## points to where it came from (up = ahead, right = right, down = behind) and the distance. The same sound again within a
## moment moves its line instead of adding one. Louder sounds are drawn bigger. `direction` and `wanted` are pure (tests call them).
const MAX_LINES := 4
const LIFE := 2.6
const MERGE := 1.4
var world: World
var _box := UIKit.vbox(4)
var _lines := {}   ## caption text -> {node, end, arrow}

func _init() -> void:
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.alignment = BoxContainer.ALIGNMENT_END
	_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH; _box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_box.position.y = -125.0   # above the hotbar, below the crosshair badges
	add_child(_box)

func _ready() -> void:
	SoundTable.bus.heard.connect(_on_heard)

func _exit_tree() -> void:
	if SoundTable.bus.heard.is_connected(_on_heard): SoundTable.bus.heard.disconnect(_on_heard)

## Angle in radians from straight ahead of `cam` to `pos`, clockwise seen from above: 0 ahead, PI/2 right, PI behind, -PI/2 left.
static func direction(cam: Transform3D, pos: Vector3) -> float:
	var d := cam.affine_inverse() * pos
	return atan2(d.x, -d.z)

## Does this sound show a caption for a listener at `listener`? Positional sounds inside their reach, flat sounds that say so.
static func wanted(name: String, pos: Variant, listener: Vector3, scale := 1.0) -> bool:
	var r := SoundTable.row(name)
	if r.is_empty() or str(r.get("text", "")) == "": return false
	if not pos is Vector3: return bool(r.get("flat", false))
	return listener.distance_to(pos) <= float(r.get("loud", 0.0)) * scale

func _on_heard(name: String, pos: Variant, scale: float) -> void:
	if not Comfort.captions_on() or not is_inside_tree(): return
	var cam := get_viewport().get_camera_3d()
	if cam == null or not wanted(name, pos, cam.global_position, scale): return
	show_caption(SoundTable.caption(name), SoundTable.loudness(name), pos, cam.global_transform)

## Draws or refreshes the line of `text`. `pos` null = no arrow. Public so tests and replays can drive it.
func show_caption(text: String, loud: float, pos: Variant, cam: Transform3D) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var ang := direction(cam, pos) if pos is Vector3 else 0.0
	var dist := cam.origin.distance_to(pos) if pos is Vector3 else 0.0
	var line: Dictionary = _lines.get(text, {})
	if line.is_empty() or not is_instance_valid(line.node):
		var row := UIKit.panel("Dark")
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var h := UIKit.hbox(8)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var holder := Control.new()   # a container would reset the rotation of its children, so the arrow turns inside a plain control
		holder.custom_minimum_size = Vector2(28, 28); holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.visible = pos is Vector3
		var arrow := Palette.icon("arrow", BYTheme.AMBER, 24)
		arrow.position = Vector2(2, 2); arrow.size = Vector2(24, 24); arrow.pivot_offset = Vector2(12, 12)
		holder.add_child(arrow)
		h.add_child(holder)
		var lab := UIKit.label(text, 24 if loud >= 60.0 else 20, BYTheme.TEXT, "OutlinedBody")
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(lab)
		var far := UIKit.label("", 17, BYTheme.MUTED)
		far.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(far)
		row.add_child(h)
		_box.add_child(row)
		line = {"node": row, "arrow": arrow, "holder": holder, "far": far, "end": 0.0}
		_lines[text] = line
		while _box.get_child_count() > MAX_LINES: _drop(_box.get_child(0))
	line.end = now + LIFE
	line["pos"] = pos
	(line.arrow as Control).rotation = ang
	(line.holder as Control).visible = pos is Vector3
	(line.far as Label).text = "%d m" % roundi(dist) if pos is Vector3 else ""
	(line.node as Control).modulate.a = 1.0

func _drop(n: Node) -> void:
	for k: String in _lines.keys(): if _lines[k].node == n: _lines.erase(k)
	_box.remove_child(n); n.queue_free()

func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var cam := get_viewport().get_camera_3d()
	for k: String in _lines.keys():
		var l: Dictionary = _lines[k]
		if not is_instance_valid(l.node): _lines.erase(k); continue
		if cam != null and l.get("pos") is Vector3:   # the arrow keeps pointing at the place while the player turns
			(l.arrow as Control).rotation = direction(cam.global_transform, l.pos)
			(l.far as Label).text = "%d m" % roundi(cam.global_position.distance_to(l.pos))
		var left: float = float(l.end) - now
		if left <= 0.0: _drop(l.node)
		elif left < 0.4: (l.node as Control).modulate.a = left / 0.4

## The lines on screen as caption texts, for tests.
func texts() -> Array[String]:
	var out: Array[String] = []
	for k: String in _lines: out.append(k)
	return out
