class_name TlMarks
extends Node3D
## Time Loop Co-op, client: what the room asks for, drawn in the room. An open ring over every plate and pad (what a body or an echo stands on:
## "Plate", "Plate x2" when two bodies are needed, "Pad" for the ones that open a door for a few seconds, "Switch" for the ones that stay on), and
## an amber diamond over the exit (Marks: usable is a ring, a goal is a diamond). The hint card says what to do; these say where.
## Fixed size on the screen and seen through walls, so a plate behind a door can be found from the start pad. Rebuilt when the room changes.
const EXIT_UP := 3.2    ## the height over the floor of the mark of the exit and of a plate; the edge arrow of TlHud points at the same spot, so a target is marked in 3D or as an arrow, never both
const PLATE_UP := 2.6
var mode: TimeLoopMode
var _room := -1

func _process(_dt: float) -> void:
	var s: Dictionary = mode.cs
	var on := not s.is_empty() and int(Game.mode_state.get("phase", 0)) == GameMode.Phase.PLAY
	visible = on
	if on and int(s.room) != _room: _build(int(s.room))

func _build(room: int) -> void:
	_room = room
	for c in get_children(): c.queue_free()
	var r := TlRooms.room(room)
	for id: String in r.controls:
		var c: Dictionary = r.controls[id]
		var at := TlRooms.world_pos(room, Vector2(float(c.pos[0]), float(c.pos[1])))
		var word := "Plate"
		match str(c.kind):
			"pulse": word = "Pad"
			"latch": word = "Switch"
			_: if int(c.get("need", 1)) > 1: word = "Plate x%d" % int(c.need)
		add_child(_mark(Marks.Kind.USABLE, word, at + Vector3(0, PLATE_UP, 0)))
	var e := TlRooms.exit_box(room)
	var ex := TlRooms.world_pos(room, e.get_center())
	add_child(_mark(Marks.Kind.GOAL, "Exit", ex + Vector3(0, EXIT_UP, 0)))

func _mark(kind: int, text: String, pos: Vector3) -> Sprite3D:
	var s := Sprite3D.new(); s.texture = Marks.texture(kind); s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.fixed_size = true; s.pixel_size = 0.0022 if kind == Marks.Kind.GOAL else 0.0018; s.position = pos; s.no_depth_test = true; s.render_priority = 8
	var l := Label3D.new(); l.text = text; l.modulate = Marks.color(kind); l.outline_modulate = Color(0, 0, 0, 0.9); l.outline_size = 10
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.fixed_size = true; l.pixel_size = 0.0011; l.font_size = 64; l.no_depth_test = true; l.render_priority = 9
	l.offset = Vector2(0, -95 if kind == Marks.Kind.GOAL else -85)   # below the mark, in label pixels (both are fixed size)
	s.add_child(l)
	return s
