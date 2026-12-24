class_name WardrobeScreen
extends Control
## The wardrobe: a live character on the left, tabs on the right (Body, Clothing, Accessories, Colours, Movement, Outfits, Store),
## a cost bar and the Wear button. Everything edits a draft that only the preview shows; Wear sends it (WardrobeHub.wear).
## Other modules add tabs with WardrobeScreen.add_tab(name, control).
signal closed
signal open_store      ## the Store tab asks for the full Store screen
const TABS := ["Body", "Clothing", "Accessories", "Colours", "Movement", "Outfits", "Store"]
static var _current: WardrobeScreen
static var _extra: Array[Array] = []

var worn: Outfit                     ## what is being worn (and was last sent)
var draft: Outfit                    ## what the preview shows
var preview: WardrobePreview
var wear_panel: WWearPanel
var _pages := {}
var _tab_buttons := {}
var _page_box: Control
var _cost_acc: ProgressBar
var _cost_tris: ProgressBar
var _cost_acc_l: Label
var _cost_tris_l: Label
var _status: Label
var _wear_btn: Button
var _revert_btn: Button
var _title: Label
var _tab := "Body"
var _cool := 0.0
var _unworn_kept := false           ## the window was closed with a draft that was not worn

static func current() -> WardrobeScreen: return _current if is_instance_valid(_current) else null

## Adds a tab to every wardrobe screen (the sharing code uses this). `control` is built once and owned by the screen.
static func add_tab(tab_name: String, control: Control) -> void:
	_extra.append([tab_name, control])
	var s := current()
	if s != null: s._add_page(tab_name, control)

func _init() -> void:
	_current = self
	UIKit.full_rect(self)
	visible = false
	var dim := ColorRect.new(); dim.color = Color(0, 0.02, 0.06, 0.62); UIKit.full_rect(dim)
	add_child(dim)
	var panel := UIKit.panel()
	panel.custom_minimum_size = Vector2(1360, 800)
	UIKit.centered(self, panel)
	var root := UIKit.vbox(10)
	panel.add_child(root)
	root.add_child(_top_bar())
	var body := UIKit.hbox(18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	body.add_child(_left())
	body.add_child(_right())
	root.add_child(_bottom_bar())
	_build_pages()
	for e in _extra: _add_page(e[0], e[1])
	WardrobeHub.denied.connect(func(reasons: Array): say("The server changed your look: %s" % "; ".join(reasons.map(func(r): return str(r))), true))
	visibility_changed.connect(func(): if visible: _on_open())

func _exit_tree() -> void:
	if _current == self: _current = null

# --- building ------------------------------------------------------------------------------------------------------
func _top_bar() -> Control:
	var h := UIKit.hbox(12)
	_title = UIKit.label("Wardrobe", 40, BYTheme.TEXT, "Display")
	h.add_child(_title)
	var sub := UIKit.label("Free, and nothing is hosted: look at a player to copy what they wear", 17, BYTheme.MUTED)
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sub.clip_text = true; sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	h.add_child(sub)
	h.add_child(_big("Shuffle", "", func(): shuffle()))
	h.add_child(_big("Close", "Primary", func(): close()))
	return h

func _big(text: String, variation: String, fn: Callable) -> Button:
	var b := UIKit.button(text, variation, fn)
	b.custom_minimum_size = Vector2(130, 52)
	return b

func _left() -> Control:
	var v := UIKit.vbox(8)
	preview = WardrobePreview.new()
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(preview)
	var row := UIKit.hbox(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_icon_btn("<", func(): preview.turn(-0.6)))
	var full := UIKit.button("Full", "Chip", func(): preview.set_close_up(false)); full.toggle_mode = true; full.button_pressed = true
	var head := UIKit.button("Head", "Chip", func(): preview.set_close_up(true)); head.toggle_mode = true
	var group := ButtonGroup.new(); full.button_group = group; head.button_group = group
	for b: Button in [full, head]: b.custom_minimum_size = Vector2(90, 48); row.add_child(b)
	row.add_child(_icon_btn(">", func(): preview.turn(0.6)))
	v.add_child(row)
	return v

func _icon_btn(text: String, fn: Callable) -> Button:
	var b := UIKit.button(text, "", fn)
	b.custom_minimum_size = Vector2(56, 48)
	return b

func _right() -> Control:
	var v := UIKit.vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.custom_minimum_size.x = 760
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 4)
	v.add_child(tabs)
	var group := ButtonGroup.new()
	for t in TABS: tabs.add_child(_tab_button(t, group))
	_tab_box = tabs
	_page_box = Control.new()
	_page_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_box.clip_contents = true
	v.add_child(_page_box)
	return v

var _tab_box: HFlowContainer

func _tab_button(t: String, group: ButtonGroup) -> Button:
	var b := UIKit.button(t, "Chip", func(): show_tab(t))
	b.toggle_mode = true; b.button_group = group
	b.custom_minimum_size = Vector2(0, 48)
	_tab_buttons[t] = b
	return b

func _build_pages() -> void:
	_add_page("Body", WTabBody.new(self))
	_add_page("Clothing", WTabClothing.new(self))
	_add_page("Accessories", WTabAccessories.new(self))
	_add_page("Colours", WTabColours.new(self))
	_add_page("Movement", WTabMovement.new(self))
	_add_page("Outfits", WTabOutfits.new(self))
	_add_page("Store", WTabStore.new(self))
	wear_panel = WWearPanel.new(self)
	wear_panel.finished.connect(_wear_finished)
	_add_page("Wear", wear_panel)
	show_tab("Body")

func _add_page(tab_name: String, c: Control) -> void:
	if c.get_parent(): c.get_parent().remove_child(c)
	UIKit.full_rect(c)
	c.visible = false
	_page_box.add_child(c)
	_pages[tab_name] = c
	if not _tab_buttons.has(tab_name) and tab_name != "Wear":
		var b := _tab_button(tab_name, _tab_buttons["Body"].button_group)
		_tab_box.add_child(b)

func _bottom_bar() -> Control:
	var h := UIKit.hbox(14)
	var costs := UIKit.vbox(4)
	costs.custom_minimum_size.x = 520
	costs.add_child(_bar("Accessories", Wardrobe.MAX_ACC, true))
	costs.add_child(_bar("Triangles", Wardrobe.PLAYER_TRIS, false))
	h.add_child(costs)
	_status = UIKit.label("", 18, BYTheme.MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_status)
	_revert_btn = UIKit.button("Revert", "", func(): revert())
	_revert_btn.custom_minimum_size = Vector2(130, 56)
	h.add_child(_revert_btn)
	_wear_btn = UIKit.button("Wear", "Primary", func(): wear())
	_wear_btn.custom_minimum_size = Vector2(200, 56)
	_wear_btn.add_theme_font_size_override("font_size", 26)
	h.add_child(_wear_btn)
	return h

func _bar(title: String, maximum: int, accessory: bool) -> Control:
	var h := UIKit.hbox(10)
	var l := UIKit.label(title, 17, BYTheme.MUTED)
	l.custom_minimum_size.x = 110
	h.add_child(l)
	var pb := ProgressBar.new()
	pb.max_value = maximum; pb.show_percentage = false
	pb.custom_minimum_size = Vector2(250, 14); pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(pb)
	var v := UIKit.label("", 17, BYTheme.TEXT)
	h.add_child(v)
	if accessory: _cost_acc = pb; _cost_acc_l = v
	else: _cost_tris = pb; _cost_tris_l = v
	return h

# --- state ---------------------------------------------------------------------------------------------------------------
func _on_open() -> void:
	if _pages.has("Store"): (_pages["Store"] as WTabStore).look_at(0)
	var kept := draft if _unworn_kept and draft != null and not draft.same(WardrobeHub.mine()) else null   # closed with changes nobody put on: they are still here
	worn = WardrobeHub.mine()
	draft = kept if kept != null else worn.copy()
	_unworn_kept = false
	say("Your changes from before are still here. Press Wear to put them on, or Revert." if kept != null else "")
	changed()
	show_tab(_tab if _tab != "Wear" else "Body")

func open(tab := "") -> void:
	visible = true
	if tab != "" and _pages.has(tab): show_tab(tab)

## Closing with changes that were not worn: they are kept for the next time, and the player is told so (the window used to drop them without a word).
func close() -> void:
	if visible and draft != null and worn != null and not draft.same(worn):
		_unworn_kept = true
		var w := Game.world
		if w != null and w.ping != null: w.ping.local_notice("Your new look is not worn yet. Open the wardrobe (%s) and press Wear." % KeyNames.action("wardrobe"))
	visible = false
	closed.emit()

func show_tab(t: String) -> void:
	_tab = t
	for k: String in _pages: (_pages[k] as Control).visible = k == t
	if _tab_buttons.has(t): (_tab_buttons[t] as Button).button_pressed = true
	var p: Control = _pages[t]
	if draft != null and p.has_method("refresh"): p.call("refresh")

## Call after changing `draft`: refreshes the preview, the cost bar and the open tab.
func changed() -> void:
	if draft == null: return
	preview.show_look(draft, _team_color())
	var n := draft.acc.size()
	var tris := OutfitCheck.triangles(draft)
	_cost_acc.value = n; _cost_acc_l.text = "%d of %d" % [n, Wardrobe.MAX_ACC]
	_cost_tris.value = tris; _cost_tris_l.text = "%s of %s" % [_thousands(tris), _thousands(int(WardrobeHub.policy.max_tris))]
	_cost_tris.max_value = int(WardrobeHub.policy.max_tris)
	var dirty := not draft.same(worn)
	_wear_btn.disabled = not dirty
	_revert_btn.disabled = not dirty
	var p: Control = _pages.get(_tab)
	if p != null and p.has_method("refresh"): p.call("refresh")

func _thousands(n: int) -> String: return str(n).insert(maxi(0, str(n).length() - 3), ",") if n >= 1000 else str(n)

func _team_color() -> Color:
	var me := Game.me()
	if me != null and str(WardrobeHub.policy.uniform) != "none" and me.team > 0: return Palette.team(me.team)
	return Color(0, 0, 0, 0)

func say(text: String, warn := false) -> void:
	if _status == null: return
	_status.text = text
	_status.add_theme_color_override("font_color", BYTheme.AMBER if warn else BYTheme.MUTED)

## Changes the draft with `fn(draft)` and refreshes everything.
func edit(fn: Callable) -> void:
	fn.call(draft)
	changed()

func wear() -> void:
	var res := OutfitCheck.sanitize(draft, {"max_acc": int(WardrobeHub.policy.max_acc), "max_tris": int(WardrobeHub.policy.max_tris), "custom": func(_h: String) -> String: return ""})
	if not (res.denials as Array).is_empty():
		say("Not worn yet: %s" % "; ".join(res.denials), true); return
	if not WardrobeHub.wear(draft):
		WardrobeHub.queue_wear(draft)   # a second Wear within the change cooldown is not refused: it goes on by itself when the cooldown ends
		worn = draft.copy()
		say("It goes on in %.0f s (one change every %d seconds)." % [ceilf(WardrobeHub.seconds_until_change()), int(Wardrobe.CHANGE_COOLDOWN)])
		changed(); return
	worn = draft.copy()
	var shared := draft.custom_keys().size() > 0 and Net.active
	var lc: LocalController = Game.world.players.local if Game.world != null and Game.world.players != null else null
	var see := "  Press %s to see yourself." % KeyNames.action("camera") if lc != null and not lc.is_third() else ""   # in the first person view nobody sees their own look
	say("You are wearing it." + see + (" Players on this server can copy the items you made." if shared else ""))
	changed()

func revert() -> void:
	draft = worn.copy()
	say(""); changed()

func shuffle() -> void:
	var rng := RandomNumberGenerator.new(); rng.randomize()
	var o := Outfit.random(rng)
	o.body = draft.body
	draft = o
	say("A new random look. Wear it or press Shuffle again.")
	changed()

## Previews a player-made item (adds it to the draft at its point). Returns false when it cannot be added.
func try_on_item(item: Dictionary) -> bool:
	var clean := WardrobeItem.sanitize(item)
	if clean.is_empty() or draft == null: return false
	var id := WardrobeItem.id_of(clean)
	WardrobeStore.bank[Wardrobe.hex(id)] = clean
	return add_accessory(Wardrobe.POINTS.find(clean.point), id, 0)

## Adds an accessory to the draft. `key` is the 32-byte id of a made item, or empty with `id` for a built-in piece.
func add_accessory(point: int, key: PackedByteArray, id: int) -> bool:
	if draft.acc.size() >= Wardrobe.MAX_ACC and draft.acc_at(point).size() < Wardrobe.per_point(point):
		say("You can wear %d accessories: take one off first." % Wardrobe.MAX_ACC, true); return false
	var room := Wardrobe.per_point(point)
	if draft.acc_at(point).size() >= room and room == 1:   # one hat on a head: the new piece takes the place of the old one
		for old: Outfit.Acc in draft.acc_at(point): draft.acc.erase(old)   # a look saved before this rule may have several on one head: all make room
		say("It replaces the piece you had on the %s." % Wardrobe.POINT_TITLES[Wardrobe.POINTS[point]].to_lower())
	elif draft.acc_at(point).size() >= room:
		say("At most %d pieces on %s." % [room, Wardrobe.POINT_TITLES[Wardrobe.POINTS[point]].to_lower()], true); return false
	var a := Outfit.Acc.new(); a.id = id; a.key = key; a.point = point
	draft.acc.append(a)
	changed()
	return true

func _process(dt: float) -> void:
	if not visible: return
	_cool -= dt
	if _cool > 0.0: return
	_cool = 0.25
	var wait := WardrobeHub.seconds_until_change()
	if wait > 0.0 and _wear_btn != null and not _wear_btn.disabled: _wear_btn.text = "Wear (%.0f)" % ceilf(wait)
	elif _wear_btn != null: _wear_btn.text = "Wear"

# --- other modules -------------------------------------------------------------------------------------------------------
## The Forge calls this from its Wear button with a finished recipe; the screen opens at the placement panel.
func wear_recipe(recipe: Dictionary, item_name := "Forged item", point := "head_top", opts := {}) -> void:
	visible = true
	if draft == null: _on_open()
	wear_panel.begin(recipe, item_name, point, opts)
	show_tab("Wear")

## The Wear panel is done: the saved item joins what is being tried on, and "Wear this" sends the look.
func _wear_finished(action: String, id: PackedByteArray) -> void:
	if action != "cancel":
		var item := WardrobeStore.item_of(Wardrobe.hex(id))
		var a := Outfit.Acc.new(); a.key = id; a.point = Wardrobe.POINTS.find(str(item.get("point", "head_top")))
		for old in draft.acc_at(a.point).slice(0, maxi(0, draft.acc_at(a.point).size() - Wardrobe.PER_POINT + 1)): draft.acc.erase(old)
		if draft.acc.size() < Wardrobe.MAX_ACC: draft.acc.append(a)
		if action == "worn": wear()
		else: say("Saved \"%s\" to your items and added it to what you are trying on. Press Wear to put it on." % str(item.get("name", "the item")))
	show_tab("Accessories")
	changed()

## Shows what `peer` wears with Try on and Keep (key G).
func inspect(peer: int) -> void:
	visible = true
	if draft == null: _on_open()
	(_pages["Store"] as WTabStore).look_at(peer)
	show_tab("Store")
