class_name WTabClothing
extends ScrollContainer
## Clothing tab: built-in parts per slot (face, hair, top, bottom, shoes, gloves, outerwear). These parts belong to the adult
## builds; a classic body keeps its own clothes and the tab says so.
var s: WardrobeScreen
var _box: VBoxContainer

func _init(screen: WardrobeScreen) -> void:
	s = screen
	_box = UIKit.vbox(10)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_box)

func refresh() -> void:
	for c in _box.get_children(): c.queue_free()
	var any := false
	if s.draft.body < Wardrobe.CLASSIC:
		_box.add_child(UIKit.caps("Clothing"))
		_box.add_child(UIKit.muted("The classic characters keep their own clothes. Pick Build A or Build B in the Body tab to choose a face, hair, top, bottom, shoes, gloves and a coat."))
		return
	for slot_i in Wardrobe.SLOTS.size():
		var ids := WardrobeSource.part_ids(Wardrobe.SLOTS[slot_i])
		if ids.is_empty(): continue
		any = true
		_box.add_child(UIKit.caps(Wardrobe.SLOTS[slot_i]))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8); flow.add_theme_constant_override("v_separation", 8)
		_box.add_child(flow)
		var none := UIKit.button("None", "Chip", func(): s.edit(func(o: Outfit): o.parts[slot_i].id = 0))
		none.custom_minimum_size = Vector2(90, 48)
		flow.add_child(none)
		for id in ids:
			var it := WardrobeSource.item(id)
			var card := ItemCard.new().setup(it, [["wear", "Try on"]])
			card.set_active(int(s.draft.parts[slot_i].id) == id)
			card.acted.connect(func(_a: String): s.edit(func(o: Outfit): o.parts[slot_i].id = id))
			flow.add_child(card)
	if not any:
		_box.add_child(UIKit.caps("Clothing"))
		_box.add_child(UIKit.muted("Tops, bottoms, shoes, gloves, hair and faces are made for the new Build A and Build B bodies, which are not in this version yet. Until then every classic body keeps its own clothes; accessories, colours and movement work now."))
