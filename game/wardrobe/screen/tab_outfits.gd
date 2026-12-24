class_name WTabOutfits
extends VBoxContainer
## Outfits tab: save the draft under a name (50 kept), try a saved outfit, or start from one of the ready outfits.
var s: WardrobeScreen
var _name: LineEdit
var _list: VBoxContainer
var _ready_flow: HFlowContainer
var _offer: Button

func _init(screen: WardrobeScreen) -> void:
	s = screen
	add_theme_constant_override("separation", 10)
	add_child(UIKit.caps("Save what you see"))
	var row := UIKit.hbox(8)
	_name = UIKit.line_edit("Outfit name", "", 24)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_name)
	var save := UIKit.button("Save outfit", "Primary", func(): _save())
	save.custom_minimum_size = Vector2(170, 48)
	row.add_child(save)
	add_child(row)
	_offer = UIKit.button("Offer this look to my team as its kit for this round", "", func(): _offer_kit())
	_offer.custom_minimum_size.y = 48
	add_child(_offer)
	add_child(UIKit.caps("Your outfits"))
	var sc := ScrollContainer.new(); sc.custom_minimum_size.y = 190
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list = UIKit.vbox(6); _list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_list)
	add_child(sc)
	add_child(UIKit.caps("Ready outfits"))
	var sc2 := ScrollContainer.new(); sc2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc2.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_ready_flow = HFlowContainer.new(); _ready_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ready_flow.add_theme_constant_override("h_separation", 8); _ready_flow.add_theme_constant_override("v_separation", 8)
	sc2.add_child(_ready_flow)
	add_child(sc2)

func _offer_kit() -> void:
	var me := Game.me()
	var n := WardrobeHub.offer_kit(me.team, s.draft, me.name)
	s.say("Offered to %d player(s). Accepting wears it for this map and mode only." % n)

func refresh() -> void:
	var me := Game.me()
	_offer.visible = Net.is_server() and me != null and me.team > 0 and str(WardrobeHub.policy.uniform) != "none"
	for c in _list.get_children(): c.queue_free()
	var names := WardrobeStore.outfit_names()
	if names.is_empty(): _list.add_child(UIKit.muted("No saved outfits yet."))
	for n in names:
		var p := UIKit.panel("Row")
		var h := UIKit.hbox(8)
		p.add_child(h)
		var l := UIKit.label(n, 21); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var tr := UIKit.button("Try on", "", func(): _load(n)); tr.custom_minimum_size = Vector2(110, 46)
		var del := UIKit.button("Delete", "Danger", func(): WardrobeStore.delete_outfit(n); refresh()); del.custom_minimum_size = Vector2(110, 46)
		h.add_child(tr); h.add_child(del)
		_list.add_child(p)
	for c in _ready_flow.get_children(): c.queue_free()
	for d in WardrobeSource.presets():
		var b := UIKit.button(str(d.name), "Tile", func(): _preset(d.outfit))
		b.custom_minimum_size = Vector2(160, 64); b.add_theme_font_size_override("font_size", 19)
		_ready_flow.add_child(b)

func _save() -> void:
	var err := WardrobeStore.save_outfit(_name.text, s.draft)
	if err != "": s.say(err, true); return
	s.say("Saved \"%s\" with everything you are trying on." % WardrobeItem.clean_name(_name.text))
	_name.text = ""
	refresh()

func _load(n: String) -> void:
	var o := WardrobeStore.load_outfit(n)
	if o == null: s.say("That outfit could not be read.", true); return
	var missing := 0
	for k in o.custom_keys(): if not WardrobeStore.bank.has(k): missing += 1
	s.draft = o
	s.say("Trying \"%s\"." % n + ("" if missing == 0 else " %d made item(s) are not on this computer and will not show." % missing), missing > 0)
	s.changed()

func _preset(o: Outfit) -> void:
	var keep := s.draft.body
	s.draft = o.copy()
	if not WardrobeSource.body_available(s.draft.body): s.draft.body = keep
	s.say("Trying a ready outfit.")
	s.changed()
