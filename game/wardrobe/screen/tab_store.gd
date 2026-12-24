class_name WTabStore
extends ScrollContainer
## Store tab (nothing is sold or hosted): what you made or kept, what players on this server wear, and the controls for how other
## players' custom looks are drawn for you. Looking at a player (key G) opens it with their pieces ready to try on or keep.
var s: WardrobeScreen
var _box: VBoxContainer
var _focus := 0              ## peer being looked at, 0 for none
var _tried := false          ## the player tried a piece on: the preview goes back to their own draft

func _init(screen: WardrobeScreen) -> void:
	s = screen
	_box = UIKit.vbox(10)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_box)

func look_at(peer: int) -> void: _focus = peer; _tried = false

func refresh() -> void:
	for c in _box.get_children(): c.queue_free()
	_box.add_child(UIKit.muted("Everything is free. Items are never uploaded to a catalogue: you get them from a server you are on, from a file, or from a text code."))
	var open_store := UIKit.button("Open the Store (%s): starter items, this server's shelf, files and codes" % KeyNames.action("store"), "", func(): s.open_store.emit())
	open_store.custom_minimum_size = Vector2(0, 52)
	_box.add_child(open_store)
	if _focus != 0 and Game.players.has(_focus): _focus_section()
	_mine_section()
	_seen_section()
	_controls()

func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8); f.add_theme_constant_override("v_separation", 8)
	_box.add_child(f)
	return f

func _focus_section() -> void:
	var p: PlayerInfo = Game.players[_focus]
	_box.add_child(UIKit.caps("Looking at %s" % p.name))
	if not _tried and s.preview != null and WardrobeHub.looks.has(_focus):
		s.preview.show_look(WardrobeHub.view(_focus).outfit)     ## the character on the left is the one you are looking at
		_box.add_child(UIKit.muted("The character on the left wears %s's look. Try on a piece to see it on yours." % p.name))
	var o: Outfit = WardrobeHub.looks[_focus].outfit if WardrobeHub.looks.has(_focus) else null
	if o == null or o.acc.is_empty():
		_box.add_child(UIKit.muted("%s wears no accessories." % p.name)); return
	var flow := _flow()
	for a in o.acc:
		var it := WardrobeSource.resolve(a)
		if it.is_empty(): continue
		flow.add_child(_card(it, a, "worn by %s" % p.name))
	var row := UIKit.hbox(8)
	var all := UIKit.button("Try on everything", "Primary", func(): _try_all(o)); all.custom_minimum_size = Vector2(0, 48)
	var keep := UIKit.button("Keep every made item", "", func(): _keep_all(o)); keep.custom_minimum_size = Vector2(0, 48)
	row.add_child(all); row.add_child(keep)
	_box.add_child(row)

func _card(it: Dictionary, a: Outfit.Acc, note: String) -> ItemCard:
	var custom := a.is_custom()
	var actions: Array = [["try", "Try on"]]
	if custom:
		actions.append(["keep" if not WardrobeStore.kept_ids().has(str(it.id)) else "kept", "Keep" if not WardrobeStore.kept_ids().has(str(it.id)) else "Kept"])
		actions.append(["hide", "Hide"])
	var card := ItemCard.new().setup(it, actions, note)
	if custom and card.button("kept") != null: card.button("kept").disabled = true
	card.acted.connect(func(act: String): _act(act, it, a))
	return card

func _act(act: String, it: Dictionary, a: Outfit.Acc) -> void:
	match act:
		"try":
			_tried = true
			s.add_accessory(a.point, a.key, a.id)
			s.say("Trying on %s. Press Wear to keep it on." % str(it.name))
		"keep":
			if Wardrobe.keep(WardrobeStore.item_of(str(it.id)), "kept").size() == 32: s.say("Kept %s. It is in your items." % str(it.name))
			refresh()
		"hide":
			WardrobeStore.set_item_hidden(str(it.id), true)
			s.say("%s is hidden for you everywhere." % str(it.name)); refresh()

func _try_all(o: Outfit) -> void:
	var n := 0
	_tried = true
	for a in o.acc: if s.add_accessory(a.point, a.key, a.id): n += 1
	s.say("Added %d piece(s) to what you are trying on." % n)

func _keep_all(o: Outfit) -> void:
	var n := 0
	for k in o.custom_keys(): if Wardrobe.keep(WardrobeStore.item_of(k), "kept").size() == 32: n += 1
	s.say("Kept %d item(s)." % n)
	refresh()

func _mine_section() -> void:
	_box.add_child(UIKit.caps("Mine"))
	var ids := WardrobeStore.kept_ids()
	if ids.is_empty():
		_box.add_child(UIKit.muted("Items you make in the Forge or keep from other players appear here.")); return
	var flow := _flow()
	for hex in ids:
		var it := WardrobeStore.baked(hex)
		if it.is_empty(): continue
		var card := ItemCard.new().setup(it, [["try", "Try on"], ["forget", "Delete"]])
		card.acted.connect(func(act: String):
			if act == "try": s.add_accessory(Wardrobe.POINTS.find(str(it.point)), hex.hex_decode(), 0)
			else: WardrobeStore.forget_item(hex); refresh())
		flow.add_child(card)

func _seen_section() -> void:
	_box.add_child(UIKit.caps("Worn on this server"))
	var shown := 0
	for peer: int in WardrobeHub.looks.keys():
		if peer == Net.my_id() or peer == _focus: continue
		var o: Outfit = WardrobeHub.looks[peer].outfit
		var made := o.custom_keys()
		if made.is_empty(): continue
		var p: PlayerInfo = Game.players.get(peer)
		if p == null: continue
		shown += 1
		var head := UIKit.hbox(8)
		head.add_child(UIKit.label(p.name, 22))
		head.add_child(UIKit.spacer())
		var hidden := WardrobeStore.is_player_hidden(p.alias)
		var hb := UIKit.button("Show their look" if hidden else "Hide their look", "", func(): WardrobeStore.set_player_hidden(p.alias, not hidden); refresh())
		hb.custom_minimum_size = Vector2(190, 46)
		head.add_child(hb)
		_box.add_child(head)
		var flow := _flow()
		for a in o.acc:
			if not a.is_custom(): continue
			var it := WardrobeSource.resolve(a)
			if not it.is_empty(): flow.add_child(_card(it, a, "worn by %s" % p.name))
	if shown == 0: _box.add_child(UIKit.muted("Nobody here wears made items right now."))

func _controls() -> void:
	_box.add_child(UIKit.caps("Other players' looks"))
	var row := UIKit.hbox(10)
	row.add_child(UIKit.label("Show made items", 20))
	var opt := UIKit.option(["Everyone's", "Nobody's"], 0 if Wardrobe.show_custom() == "everyone" else 1)
	opt.item_selected.connect(func(i: int): Config.set_setting("looks_show", "everyone" if i == 0 else "nobody"); WardrobeStore.rev += 1)
	row.add_child(opt)
	_box.add_child(row)
	var simple := UIKit.toggle("Simple looks (other players show without accessories)", Wardrobe.simple_looks())
	simple.toggled.connect(func(on: bool): Config.set_setting("simple_looks", on); WardrobeStore.rev += 1)
	_box.add_child(simple)
	if WardrobeStore.hidden_count() > 0:
		var show_all := UIKit.button("Show everything I hid (%d)" % WardrobeStore.hidden_count(), "", func(): WardrobeStore.clear_hidden(); refresh())
		show_all.custom_minimum_size = Vector2(0, 48)
		_box.add_child(show_all)
