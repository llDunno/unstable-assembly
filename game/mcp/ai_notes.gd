class_name AiNotes
extends Node
## Team V1, idea 149 "Explain This Machine". Notes an AI assistant pins on parts of a machine: local labels on this player's screen, nothing more. They are never sent
## to the server or to other players, never saved, always start with "AI:" and are drawn in a different colour from the game's own labels. They go away when the player clears
## them, when the part is removed, or when the world changes.
const MAX_NOTES := 24
const MAX_PER_PROP := 3
const MAX_TEXT := 160

var notes: Array[Dictionary] = []     ## [{pid, text, label}]
var _session := -1
var _stack := {}

## An error text, or "" when the note was pinned.
func pin(pid: int, text: String) -> String:
	var w := Game.world
	if w == null: return "you are not in a game"
	var prop := w.props.get_prop(pid)
	if prop == null: return "there is no object %d" % pid
	var t := McpText.clean(text.strip_edges().replace("\n", " "), MAX_TEXT)
	if t.strip_edges() == "": return "the note is empty"
	var on_prop := notes.filter(func(n: Dictionary) -> bool: return n.pid == pid).size()
	if on_prop >= MAX_PER_PROP: return "object %d already has %d notes: clear it first" % [pid, MAX_PER_PROP]
	if notes.size() >= MAX_NOTES: return "there are already %d notes on the screen: clear some first" % MAX_NOTES
	var label := _make_label("AI: " + t)
	label.position = Vector3(0, prop.size.y * 0.5 + 0.5 + (notes.size() % 4) * 0.7, 0)   # notes on neighbouring parts take different heights
	prop.add_child(label)
	WorldLabels.adopt(label, WorldLabels.NOTE)   # drawn by one layout on the screen, not on top of its neighbours (ui/world_labels.gd)
	notes.append({"pid": pid, "text": t, "label": label})
	return ""

func clear(pid := 0) -> int:
	var n := 0
	for e: Dictionary in notes.duplicate():
		if pid == 0 or e.pid == pid:
			if is_instance_valid(e.label): e.label.queue_free()
			notes.erase(e); n += 1
	return n

func list() -> Array:
	return notes.map(func(n: Dictionary) -> Dictionary: return {"id": n.pid, "text": n.text})

func _make_label(text: String) -> Label3D:
	var l := Label3D.new()
	l.name = "AiNote"
	l.text = text; l.font_size = 36; l.pixel_size = 0.0026; l.width = 560.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true; l.fixed_size = false; l.shaded = false
	l.modulate = Color(BYTheme.AMBER)
	l.outline_size = 12; l.outline_modulate = Color(BYTheme.INK)
	l.render_priority = 5
	return l

func _process(_dt: float) -> void:
	if notes.is_empty(): return
	var w := Game.world
	if w == null or (_session != -1 and w.session != _session): clear(); return
	_session = w.session
	for e: Dictionary in notes.duplicate():
		if not is_instance_valid(e.label):
			notes.erase(e)
