class_name SkinPicker
extends VBoxContainer
## Live preview of the character you wear (the same Avatar as the wardrobe) with previous / next buttons. The grown bodies come first (Man, Woman,
## then the adult builds A and B); the small characters stay selectable after them. Wearing goes through WardrobeHub, so a saved outfit keeps working.
signal changed(body: int)
const ORDER: Array[int] = [7, 8, 5, 6, 0, 1, 2, 3, 4]   ## outfit body ids in the order the buttons walk
var index := 0                ## place in ORDER of the worn body
var compact := false
var _name: Label
var _view: WardrobePreview
var _t := 0.0
var _shown := PackedByteArray()   ## the worn look (WardrobeHub.my_bytes) the preview was made from: the Wardrobe, the Store and the other picker change it too

func _init(is_compact := false) -> void:
	compact = is_compact
	alignment = BoxContainer.ALIGNMENT_CENTER
	_view = WardrobePreview.new()
	_view.custom_minimum_size = Vector2(130, 190) if compact else Vector2(340, 300)
	add_child(_view)
	var row := UIKit.hbox(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var prev := UIKit.button("<", "", func(): _step(-1))
	var next := UIKit.button(">", "", func(): _step(1))
	_name = UIKit.label("", 18 if compact else 24, BYTheme.TEXT)
	_name.custom_minimum_size.x = 80 if compact else 150
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(prev); row.add_child(_name); row.add_child(next)
	add_child(row)

func _ready() -> void:
	_show()   # the preview's Avatar needs the tree (its label is made in _ready)
	visibility_changed.connect(func(): if is_visible_in_tree(): _show())

## The body worn now; a body that is not in ORDER (a future one) counts as the first.
static func worn_body() -> int: return WardrobeHub.mine().body

func _step(d: int) -> void:
	var cur := ORDER.find(worn_body())
	var next := ORDER[posmod((cur if cur >= 0 else 0) + d, ORDER.size())]
	var o := WardrobeHub.mine().copy()
	o.set_body(next)
	if not WardrobeHub.wear(o):
		# inside the change cooldown: nothing was sent or saved, so the picker stays on the character that is worn
		_name.text = "Wait %d s" % ceili(WardrobeHub.seconds_until_change())
		get_tree().create_timer(1.0).timeout.connect(func(): if is_instance_valid(self): _show())
		return
	_show(); changed.emit(next)

func _show() -> void:
	_shown = WardrobeHub.my_bytes
	var o := WardrobeHub.mine()
	var i := ORDER.find(o.body)
	index = maxi(i, 0)
	_name.text = Wardrobe.BODY_NAMES[clampi(o.body, 0, Wardrobe.BODY_NAMES.size() - 1)]
	_view.show_look(o)

func _process(dt: float) -> void:
	if is_visible_in_tree():
		if WardrobeHub.my_bytes != _shown: _show()   # something else changed the outfit (cheap: a hundred bytes)
		if not Comfort.reduced_motion(): _t += dt
		_view.yaw = PI + sin(_t * 0.8) * 0.5   # sways in front of the viewer, never turns its back (reduced motion: stands still)
