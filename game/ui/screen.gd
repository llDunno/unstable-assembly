class_name GameScreen
extends Control
## OWNER ui. THE ONE SCREEN. Every message a mode puts on the screen goes into one of these slots, and the slots are containers, so two
## of them can never overlap: they push each other, they do not stack. Nothing else positions text at a fixed place any more.
##
##   left rail 22 %      centre column 56 %                         right rail 22 %
##   toast               banner   mode name, phase, timer, objective
##   left                score    one line of score or progress      feed   kill feed
##   left_low            card     rule, role, step (cards stack)     right
##                       announce the big message (a queue, one at a time)
##                       end      result and vote (leaves the rest free)    right_low
##                       warn     warnings, refusals
##   lower row:  [health]  hint (keys of the item)  hotbar  [ammo]
##
## Slots are named; `slot(name)` returns the container to add a Control to. Slots with nothing visible take no room.
## It scales with the interface size (75 to 150 %) because the window's content scale does: sizes are in logical pixels.
## Modes use: GameScreen.current.card(key, head, lines), .say(text, color, seconds, priority), .warn(key, text), .slot("score").add_child(...).
## Script panels (scriptui/) sit in a room of their own at the end of a rail slot, `script_room(slot)`: two to a rail, a script card counts toward
## CARD_MAX, and when the window is too short they are the first thing to go, before any card or warning of the game.
static var current: GameScreen
const CENTER := 0.56            ## share of the width the centre column may take (text wraps inside it)
const RAIL := 0.22              ## share of the width of each rail
const TEXT_SHARE := 0.5         ## wrapped text in the centre column takes at most this much of the width (the rest is for the rails)
const MARGIN := Vector4(14, 12, 14, 14)
const CARD_MAX := 2             ## cards on screen at once; a third pushes the oldest away
const WARN_MAX := 3
const HOTBAR_MIN := 730.0       ## nine slots of the hotbar
const PLATE_WORST := Color(0.133, 0.133, 0.133)   ## the announcement plate over a white sky: INK at 86 % over white
signal level_changed(level: int)
signal cards_changed   ## a card came, changed or went (the banner objective yields to a card that says the same)
var queue := AnnounceQueue.new()
var level := 0                  ## how much had to give way for the height of this window: 0 roomy, 1 one warning, 2 one card, 3 short texts (see _adapt)
var _rows: VBoxContainer
var _before := [0.0, 0.0, 0.0, 0.0, 0.0]   ## the height the content needed before each step up, to know when stepping back is safe
var _frame := MarginContainer.new()
var _slots := {}
var _cards := {}                ## key -> card panel
var _warns := {}                ## key -> panel
var _plate: PanelContainer
var _say: Label
var _say_tween: Tween
var _upper: HBoxContainer
var _rail_l: Control
var _rail_r: Control
var _lower: HBoxContainer
var _low_left: VBoxContainer     ## the cell left of the hotbar
var _low_center: VBoxContainer
var _end_scroll: ScrollContainer
var _end_host: CenterContainer
var _end_up := false
var menu_open := false
var _fit: Array[Label] = []
var _fit_w := -1.0
var _low_item: Control           ## the one control that sits in the lower-left cell when there is room (the health bar)
var _low_item_w := 300.0
var _low_right: VBoxContainer    ## the cell right of the hotbar
var _right_item: Control         ## the one control in it when there is room (the ammo)
var _right_item_w := 200.0
var _rooms := {}                 ## slot name -> the VBoxContainer script panels go into
var _probing := false             ## a script panel has not been laid out yet: its height is not known, so nothing is decided from it
var _probe_size := Vector2.ZERO
var _script_off := false         ## the script rooms are hidden because the window is too short; they come back when the content with them fits again
var _time := 0.0
var last_text := ""              ## the text of the latest announcement shown (tests)

func _init() -> void:
	name = "GameScreen"
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()

func _enter_tree() -> void: current = self
func _exit_tree() -> void: if current == self: current = null

func _vbox(sep: int, align := BoxContainer.ALIGNMENT_BEGIN) -> VBoxContainer:
	var v := UIKit.vbox(sep)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = align
	return v

func _build() -> void:
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.full_rect(_frame)
	_frame.add_theme_constant_override("margin_left", int(MARGIN.x)); _frame.add_theme_constant_override("margin_top", int(MARGIN.y))
	_frame.add_theme_constant_override("margin_right", int(MARGIN.z)); _frame.add_theme_constant_override("margin_bottom", int(MARGIN.w))
	add_child(_frame)
	var rows := _vbox(6)
	_rows = rows
	_frame.add_child(rows)
	_upper = HBoxContainer.new(); _upper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_upper.add_theme_constant_override("separation", 12); _upper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(_upper)
	# left rail
	var left := _vbox(8); left.size_flags_horizontal = Control.SIZE_EXPAND_FILL; left.size_flags_stretch_ratio = 22.0
	_upper.add_child(left); _rail_l = left
	_slots["toast"] = _slot(left, 8)
	_slots["left"] = _slot(left, 8, BoxContainer.ALIGNMENT_CENTER); _slots["left"].size_flags_vertical = Control.SIZE_EXPAND_FILL
	_slots["left_low"] = _slot(left, 6, BoxContainer.ALIGNMENT_END)
	# centre column
	var center := _vbox(6); center.size_flags_horizontal = Control.SIZE_EXPAND_FILL; center.size_flags_stretch_ratio = 56.0
	_upper.add_child(center)
	for n in ["banner", "score", "card", "announce"]: _slots[n] = _slot(center, 6)
	var mid := Control.new(); mid.mouse_filter = Control.MOUSE_FILTER_IGNORE; mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.clip_contents = true; mid.custom_minimum_size.y = 0
	center.add_child(mid)
	_end_scroll = ScrollContainer.new(); _end_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_end_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE; UIKit.full_rect(_end_scroll); mid.add_child(_end_scroll)
	_end_host = CenterContainer.new(); _end_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _end_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_end_scroll.add_child(_end_host)
	_slots["end"] = _end_host
	_slots["warn"] = _slot(center, 6, BoxContainer.ALIGNMENT_END)
	# right rail
	var right := _vbox(8); right.size_flags_horizontal = Control.SIZE_EXPAND_FILL; right.size_flags_stretch_ratio = 22.0
	_upper.add_child(right); _rail_r = right
	_slots["feed"] = _slot(right, 6)
	_slots["right"] = _slot(right, 8, BoxContainer.ALIGNMENT_CENTER); _slots["right"].size_flags_vertical = Control.SIZE_EXPAND_FILL
	_slots["right_low"] = _slot(right, 6, BoxContainer.ALIGNMENT_END)
	# lower row: [cell] [hint, hotbar] [cell]
	_lower = HBoxContainer.new(); _lower.mouse_filter = Control.MOUSE_FILTER_IGNORE; _lower.add_theme_constant_override("separation", 12)
	rows.add_child(_lower)
	_low_left = _vbox(0, BoxContainer.ALIGNMENT_END); _low_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_low_center = _vbox(4, BoxContainer.ALIGNMENT_END)
	var low_right := _vbox(0, BoxContainer.ALIGNMENT_END); low_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lower.add_child(_low_left); _lower.add_child(_low_center); _lower.add_child(low_right)
	_slots["hint"] = _slot(_low_center, 4); _slots["hotbar"] = _slot(_low_center, 0)
	_slots["low_right"] = low_right; _low_right = low_right
	_build_say()

func _slot(parent: Control, sep: int, align := BoxContainer.ALIGNMENT_BEGIN) -> VBoxContainer:
	var v := _vbox(sep, align)
	parent.add_child(v)
	return v

func _build_say() -> void:
	_plate = UIKit.panel("Plate")
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_plate.visible = false
	_say = UIKit.label("", 76, Color.WHITE, "Outlined")
	_say.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_say.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.resized.connect(func() -> void: _plate.pivot_offset = _plate.size / 2.0)
	_plate.add_child(_say)
	_slots["announce"].add_child(_plate)

## The container of a slot (see the table above); add Controls to it. Controls that are wider than the column should wrap.
func slot(slot_name: String) -> Control:
	return _slots[slot_name]

## Puts `c` into a slot, shrink-centred in the column slots and aligned to the rail in the rails.
func adopt(slot_name: String, c: Control) -> void:
	var s: Control = _slots[slot_name]
	if c.get_parent() != null: c.get_parent().remove_child(c)
	if slot_name in ["banner", "score", "card", "warn", "hint", "announce"]: c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	s.add_child(c)

# --- the end panel ---------------------------------------------------------------------------------------------
## The room of a slot for script panels (docs/plans/SCRIPT_UI.md): a container at the end of the slot, after everything the game puts there, so a
## script can never push a mode's own panel aside. In the low slots it sits above the health bar and the ammo. Made on first use.
func script_room(slot_name: String) -> VBoxContainer:
	var r: VBoxContainer = _rooms.get(slot_name)
	if r != null and is_instance_valid(r): return r
	r = _vbox(6)
	r.name = "ScriptRoom"
	var s: Control = _slots[slot_name]
	s.add_child(r)
	if slot_name in ["left_low", "right_low"]: s.move_child(r, 0)
	_rooms[slot_name] = r
	return r

## The result and vote panel lives in the middle: below the banner and the card, above the warnings, the hint line and the hotbar.
func adopt_end(c: Control) -> void:
	if c.get_parent() != null: c.get_parent().remove_child(c)
	_end_host.add_child(c)

func set_end_visible(on: bool) -> void:
	_end_up = on

func end_rect() -> Rect2: return _end_scroll.get_global_rect()

## The screen rectangles of everything that is drawn in the slots now (panels, banner, cards, hotbar, health and ammo cells; not the result panel): a world mark that must not stand under the
## HUD (the price tags of Last Stand) keeps clear of these. Read from the real controls, so it follows the interface size and the window.
func hud_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var hosts: Array = []
	for n: String in _slots: if n != "end": hosts.append(_slots[n])
	hosts.append(_low_left)
	for h: Control in hosts:
		if not h.is_visible_in_tree(): continue
		for c in h.get_children():
			var cc := c as Control
			if cc == null or not cc.is_visible_in_tree(): continue
			var r := cc.get_global_rect()
			if r.size.x > 2.0 and r.size.y > 2.0: out.append(r)
	return out

## The screen rectangles of what stands in the top-centre stack now (banner, score, cards, the big message) and of the result panel: places the labels
## of the world keep clear (WorldLabels).
func top_stack_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for n in ["banner", "score", "card", "announce"]:
		var s := _slots[n] as Control
		if not s.is_visible_in_tree(): continue
		for c in s.get_children():
			if c is Control and (c as Control).is_visible_in_tree():
				var r := (c as Control).get_global_rect()
				if r.has_area(): out.append(r)
	if _end_up and end_rect().has_area(): out.append(end_rect())
	return out

## True when a screen point lies under the top-centre stack (banner, score, cards, the big message) or the result panel: a world mark that sits there
## (the Beacon's name and diamond) hides itself instead of showing through. `pad` grows each rectangle (a label is wider than the point it hangs from).
func top_stack_covers(p: Vector2, pad := Vector2(90, 30)) -> bool:
	for n in ["banner", "score", "card", "announce"]:
		var s := _slots[n] as Control
		if not s.is_visible_in_tree(): continue
		for c in s.get_children():
			if c is Control and (c as Control).is_visible_in_tree() and (c as Control).get_global_rect().grow_individual(pad.x, pad.y, pad.x, pad.y).has_point(p): return true
	return _end_up and end_rect().grow_individual(pad.x, pad.y, pad.x, pad.y).has_point(p)

# --- the big message -------------------------------------------------------------------------------------------
## Puts a message on the queue: one at a time, the same text once, stale ones dropped. `prio` -1 reads it from the time asked for.
func say(text: String, color := Color.WHITE, seconds := 3.0, prio := -1, key := "") -> void:
	if prio < 0: prio = 2 if seconds >= 2.5 else (1 if seconds >= 1.8 else 0)
	queue.push(text, color, seconds, prio, _time, key)

## `ink` is `c` made light enough to read on the dark plate whatever the sky is behind it (4.5 to 1 against the worst case).
static func legible(c: Color) -> Color:
	var out := Color(c, 1.0)
	for i in 12:
		if contrast(out, PLATE_WORST) >= 4.5: break
		out = out.lerp(Color.WHITE, 0.15)
	return out

static func luminance(c: Color) -> float:
	var f := func(v: float) -> float: return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * f.call(c.r) + 0.7152 * f.call(c.g) + 0.0722 * f.call(c.b)

static func contrast(a: Color, b: Color) -> float:
	var la := luminance(a); var lb := luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

func _show_say(e: Dictionary) -> void:
	var text: String = e.text
	last_text = text
	_say.text = text
	_say.add_theme_color_override("font_color", legible(e.color))
	_plate.visible = true
	_say.set_meta("fit_pad", 64.0)   # the plate's own padding
	_size_say()
	if _say_tween: _say_tween.kill()
	var pop := not Motion.calm()
	_plate.scale = Vector2(1.18, 1.18) if pop else Vector2.ONE
	_plate.modulate.a = 0.0
	_say_tween = create_tween().set_parallel(true)
	if pop: _say_tween.tween_property(_plate, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_say_tween.tween_property(_plate, "modulate:a", 1.0, 0.12)

## The type of the big message: by its length, and smaller the less room the window leaves (level 0 to 4); a level change resizes the one on screen.
func _size_say() -> void:
	var text := _say.text
	var big := 76 if text.length() <= 24 else (52 if text.length() <= 48 else 38)
	_say.add_theme_font_size_override("font_size", mini(big, [76, 52, 38, 30, 24][clampi(level, 0, 4)]))
	_fit_label(_say)

func _hide_say() -> void:
	if _say_tween: _say_tween.kill()
	_say_tween = create_tween()
	_say_tween.tween_property(_plate, "modulate:a", 0.0, 0.25)
	_say_tween.tween_callback(func() -> void: _plate.visible = false)

## Text now on the big line, "" when none (tests).
func shown() -> String: return str(queue.current.get("text", "")) if not queue.current.is_empty() else ""

# --- cards -----------------------------------------------------------------------------------------------------
## A card under the banner: `head` large, `lines` below it. One card per key: the same key again updates it in place, so a mode's
## "GET READY" turns into "ROUND 1" instead of a second card. `seconds` > 0 removes it later. Returns the card.
func card(key: String, head: String, lines: Array = [], col := BYTheme.AMBER, seconds := 0.0) -> PanelContainer:
	# one voice: the rule card is the quietest, so it never stands beside a mode's own card (and goes when one arrives)
	if key == "rule" and _cards.keys().any(func(k: String) -> bool: return k != "rule" and has_card(k)): return null
	if key != "rule": card_clear("rule")
	var p: PanelContainer = _cards.get(key)
	var fresh := p == null or not is_instance_valid(p)
	if fresh:
		while _cards.size() >= CARD_MAX: card_clear(_cards.keys()[0])
		p = UIKit.panel("Hud")
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		p.add_child(UIKit.vbox(2))
		_cards[key] = p
		_slots["card"].add_child(p)
	var v: VBoxContainer = p.get_child(0)
	for c in v.get_children(): v.remove_child(c); c.queue_free()
	if head != "":
		var h := UIKit.label(head, 34, col, "Display"); h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(h); h.set_meta("fit_pad", 28.0); _fit_label(h)
	for line: Variant in lines:
		var mark := -1
		if line is Array: mark = int(line[1]); line = line[0]   # [text, Marks.Kind]: the line gets the mark in front
		var s := str(line)
		if s == "": continue
		var l := UIKit.label(YardPrompts.keys(s), 21, BYTheme.TEXT); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if mark < 0: v.add_child(l)
		else:
			var row := UIKit.hbox(8); row.alignment = BoxContainer.ALIGNMENT_CENTER; row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(Marks.icon(mark, 22)); row.add_child(l); v.add_child(row)
		l.set_meta("fit_pad", 28.0); _fit_label(l)
	if fresh: Motion.open(p, false)
	p.set_meta("until", _time + seconds if seconds > 0.0 else -1.0)
	p.set_meta("words", _words(" ".join(PackedStringArray([head] + lines.map(func(l: Variant) -> String: return str(l[0] if l is Array else l))))))
	cards_changed.emit()
	return p

func card_clear(key: String) -> void:
	var p: PanelContainer = _cards.get(key)
	_cards.erase(key)
	if p != null and is_instance_valid(p): p.get_parent().remove_child(p); p.queue_free()
	if p != null: cards_changed.emit()

## The lower-case words of a text (letters and digits), for comparing what two places say.
static func _words(t: String) -> Array:
	var out := []
	for w: String in t.to_lower().split(" ", false):
		var c := ""
		for ch in w: if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"): c += ch
		if c.length() > 1: out.append(c)
	return out

## Does a card on screen already say `text` (at least 60 % of its words)? Then the place that would repeat it keeps quiet.
func card_says(text: String) -> bool:
	var w := _words(text)
	if w.is_empty(): return false
	for k: String in _cards:
		if not has_card(k): continue
		var cw: Array = _cards[k].get_meta("words", [])
		var hit := 0
		for x in w: if x in cw: hit += 1
		if float(hit) >= 0.6 * w.size(): return true
	return false

func has_card(key: String) -> bool:
	return _cards.has(key) and is_instance_valid(_cards[key])

## How many of the screen's own cards are up (a card of a place that is not asked by key, like the round variant card, is not counted).
func cards_up() -> int:
	return _cards.keys().filter(func(k: String) -> bool: return has_card(k)).size()

# --- warnings --------------------------------------------------------------------------------------------------
## A warning above the hint line (a refused action, low ammo, "power off"). The same key updates the same line; the newest WARN_MAX stay.
## `seconds` 0 keeps it until warn_clear(key).
func warn(key: String, text: String, seconds := 3.0, col := BYTheme.AMBER, kind := Marks.Kind.DANGER) -> void:
	var p: PanelContainer = _warns.get(key)
	if p == null or not is_instance_valid(p):
		while _warns.size() >= WARN_MAX: warn_clear(_warns.keys()[0])
		p = UIKit.panel("Hud"); p.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var h := UIKit.hbox(8); h.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.add_child(h)
		h.add_child(Marks.icon(kind, 24))
		var l := UIKit.label("", 22, col, "OutlinedBody"); l.mouse_filter = Control.MOUSE_FILTER_IGNORE; h.add_child(l)
		_warns[key] = p
		_slots["warn"].add_child(p)
		Motion.open(p, false)
	var lab: Label = (p.get_child(0) as HBoxContainer).get_child(1)
	lab.text = YardPrompts.keys(text); lab.add_theme_color_override("font_color", legible(col))
	lab.set_meta("fit_pad", 70.0)   # the mark and the panel padding
	_fit_label(lab)
	p.set_meta("until", _time + seconds if seconds > 0.0 else -1.0)   # no time given: it stays until warn_clear

func warn_clear(key: String) -> void:
	var p: PanelContainer = _warns.get(key)
	_warns.erase(key)
	if p != null and is_instance_valid(p): p.get_parent().remove_child(p); p.queue_free()

# --- wrapping --------------------------------------------------------------------------------------------------
## Width a line of text may take in the centre column.
func column_width() -> float: return maxf(160.0, minf(size.x * TEXT_SHARE - 24.0, center_room()))

## What the centre column can have when the rails are wider than their share (a team panel in a narrow window): the rest of the width.
func center_room() -> float:
	if _rail_l == null: return size.x
	return size.x - MARGIN.x - MARGIN.z - 24.0 - _rail_l.get_combined_minimum_size().x - _rail_r.get_combined_minimum_size().x

## Wraps `l` inside the column: as wide as its text, at most the column. (A wrapping label inside a shrinking panel would otherwise
## collapse to one word per line.)
func _fit_label(l: Label) -> void:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not _fit.has(l): _fit.append(l)
	var font := l.get_theme_font("font")
	var fs := l.get_theme_font_size("font_size")
	var w := 0.0
	for part in l.text.split("\n"): w = maxf(w, font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	l.custom_minimum_size.x = minf(ceilf(w * 1.03) + 8.0, column_width() - float(l.get_meta("fit_pad", 0.0)))   # a little slack: the outline is wider than the measure

## Anything a mode puts in a column slot that wraps should be passed through here once.
func fit(l: Label, pad := 28.0) -> void:
	l.set_meta("fit_pad", pad)
	_fit_label(l)

# --- the lower-left cell -------------------------------------------------------------------------------------------
## `c` (the health bar) sits left of the hotbar when there is room, and above the hint line in the left rail when there is not.
func place_low_left(c: Control, min_w: float) -> void:
	_low_item = c; _low_item_w = min_w
	_place_low()

## `c` (the ammo) sits right of the hotbar when there is room, and at the foot of the right rail when there is not.
func place_low_right(c: Control, min_w: float) -> void:
	_right_item = c; _right_item_w = min_w
	_place_low()

func _place_low() -> void:
	_place_cell(_low_item, _low_item_w, _low_left, _slots["left_low"])
	_place_cell(_right_item, _right_item_w, _low_right, _slots["right_low"])

func _place_cell(c: Control, min_w: float, cell: Control, rail: Control) -> void:
	if c == null: return
	var room := (size.x - MARGIN.x - MARGIN.z - maxf(HOTBAR_MIN, _low_center.get_combined_minimum_size().x) - 24.0) / 2.0
	var want: Control = cell if room >= min_w + 6.0 else rail
	if c.get_parent() != want:
		if c.get_parent() != null: c.get_parent().remove_child(c)
		want.add_child(c)   # last in the rail: at its foot

## True while `c` sits in the cell next to the hotbar (and not squeezed into the left rail).
func in_low_cell(c: Control) -> bool: return c.get_parent() == _low_left

# --- frame ---------------------------------------------------------------------------------------------------------
func _process(dt: float) -> void:
	_time += dt
	for k in _cards.keys():
		var p: PanelContainer = _cards[k]
		if not is_instance_valid(p): _cards.erase(k); continue
		var u := float(p.get_meta("until", -1.0))
		if u > 0.0 and _time >= u: _fade_out(p, func() -> void:
			if _cards.get(k) == p: _cards.erase(k); cards_changed.emit())
	for k in _warns.keys():
		var p: PanelContainer = _warns[k]
		if not is_instance_valid(p): _warns.erase(k); continue
		var wu := float(p.get_meta("until", 0.0))
		if wu > 0.0 and _time >= wu: _fade_out(p, func() -> void: if _warns.get(k) == p: _warns.erase(k))
	# the big message: paused while a menu or the end panel is over the middle
	if not (menu_open or _end_up):
		match queue.tick(_time):
			"show": _show_say(queue.current)
			"hide": _hide_say()
	elif _plate.visible and queue.current.is_empty() == false:
		queue.current.until = float(queue.current.until) + dt   # the message waits out the menu instead of being lost
		_plate.visible = false
	if not _plate.visible and not queue.current.is_empty() and not (menu_open or _end_up): _plate.visible = true
	# slots with nothing visible take no room
	_adapt()
	var cards: Array = _cards.values()
	for i in cards.size():   # a short window shows the newest card only; while the result is up there are no cards (they are about the round that is over)
		if is_instance_valid(cards[i]): (cards[i] as Control).visible = not _end_up and (level < 2 or (i == cards.size() - 1 and level < 4))
	var wl: Array = _warns.values()
	for i in wl.size(): if is_instance_valid(wl[i]): (wl[i] as Control).visible = not _end_up and (level < 1 or i == wl.size() - 1)
	_script_rooms()
	for n: String in _slots:
		var s: Control = _slots[n]
		if s is VBoxContainer and n not in ["left", "right", "low_right"]: s.visible = s.get_children().any(func(c: Node) -> bool: return c is Control and (c as Control).visible)
	for h in _slots["hotbar"].get_children(): if h is Hotbar: (h as Hotbar).fit(size.x - MARGIN.x - MARGIN.z - 24.0, level)   # a no-op while the width is the same
	if absf(column_width() - _fit_w) > 0.5:
		_fit_w = column_width()
		var live: Array[Label] = []
		for l in _fit: if is_instance_valid(l): live.append(l)
		_fit = live
		for l in _fit: _fit_label(l)
		_place_low()

## A window that is too short for everything at once gives way in steps, never by overlapping: 1 only the newest warning, 2 only the newest
## card, 3 the announcement shrinks and the hint line and the objective go, 4 no cards and no score line (Hud listens to level_changed).
## It steps back when the content fits again.
func _adapt() -> void:
	if _rows == null: return
	var need := _rows.get_combined_minimum_size().y
	if size.y < 1.0: return
	# a moment of too much content (a banner, an announcement and a toast arriving together) stretches the frame past the screen and it
	# stays stretched when the content shrinks again (the hotbar then sits below the screen): put it back as soon as the content fits
	var fm := _frame.get_combined_minimum_size()
	if (_frame.size.y > size.y + 0.5 and fm.y <= size.y) or (_frame.size.x > size.x + 0.5 and fm.x <= size.x): UIKit.full_rect(_frame)
	if _script_step(need) or _probing: return
	if need > _avail(level) and level < 4:
		_before[level + 1] = need
		_set_level(level + 1)
	elif level > 0 and (float(_before[level]) <= _avail(level - 1) or need < _avail(level) * 0.5):   # measured at the roomier margins it would have
		_set_level(level - 1)

## The height the content may have at a level: the last level also takes less margin and less space between the rows.
func _avail(l: int) -> float:
	return size.y - (MARGIN.y + MARGIN.w if l < 4 else 12.0)

func _set_level(l: int) -> void:
	level = l
	var tight := l >= 4
	_frame.add_theme_constant_override("margin_top", 6 if tight else int(MARGIN.y)); _frame.add_theme_constant_override("margin_bottom", 6 if tight else int(MARGIN.w))
	_rows.add_theme_constant_override("separation", 2 if tight else 6)
	if _say != null and _say.text != "": _size_say()
	level_changed.emit(l)

func _fade_out(p: Control, done: Callable) -> void:
	p.set_meta("until", -1.0)
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 0.0, 0.3)
	tw.tween_callback(func() -> void:
		done.call()
		if is_instance_valid(p): p.get_parent().remove_child(p); p.queue_free())

# --- script panels ---------------------------------------------------------------------------------------------------
## Which script panels show: two to a rail, a script card only where the game's own cards leave room (a mode's card always pushes it out), and
## none at all while the window is too short (`_script_step`). Rooms with nothing visible take no room.
func _script_rooms() -> void:
	var window_up := Engine.get_meta("ui_modal", false) is int and int(Engine.get_meta("ui_modal", false)) == 2   # a script window is open: it covers the left rooms and leaves a strip of them, so all rooms go until it closes
	var resized := size != _probe_size
	_probe_size = size
	_probing = false
	var probe_rooms := {}
	for n: String in _rooms:
		var r: VBoxContainer = _rooms[n]
		if not is_instance_valid(r): continue
		var cap := 2
		if n == "card": cap = maxi(0, CARD_MAX - cards_up())
		elif n == "score": cap = 1
		var shown := 0
		var unmeasured := false
		for c in r.get_children():
			var p := c as Control
			if p == null: continue
			var over := shown >= cap
			p.set_meta("script_over", over)
			if not over and p.visible:
				shown += 1
				if resized and not r.visible: p.remove_meta("laid_at")   # a room kept hidden measured its texts at the old width
				if not _laid_out(p): unmeasured = true
		if unmeasured and shown > 0 and not window_up: probe_rooms[n] = true; _probing = true
	var card_clash := false if _probing else _card_room_on_crosshair()
	for n: String in _rooms:
		var r: VBoxContainer = _rooms[n]
		if not is_instance_valid(r): continue
		var shown2 := 0
		for c in r.get_children(): if c is Control and (c as Control).visible and not bool(c.get_meta("script_over", false)): shown2 += 1
		# A room whose panels have not been laid out yet shows (invisibly) for a moment, even where it would stay hidden: a wrapped text measured
		# before it has a width is far too tall, and a hidden container is never laid out, so the wrong height would stay for good.
		r.modulate.a = 0.0 if probe_rooms.has(n) else 1.0
		r.visible = probe_rooms.has(n) or (not _script_off and not window_up and not (n == "card" and card_clash) and shown2 > 0)

## True once `p` has stood laid out and visible for two frames (its wrapped texts then have their real width and height).
func _laid_out(p: Control) -> bool:
	var f := Engine.get_process_frames()
	if not p.has_meta("laid_at"):
		if p.is_visible_in_tree() and p.size.x > 1.0 and p.get_parent() is Control and (p.get_parent() as Control).size.x > 1.0: p.set_meta("laid_at", f)
		return false
	return f - int(p.get_meta("laid_at")) >= 2

## True when the room of script cards, where it would stand under the banner, the score line and the game's own cards, reaches the crosshair in the middle of the
## screen (a small window at 150 %). Worked out from the minimum sizes of what stands above it, so it does not flicker with the room being shown or hidden.
func _card_room_on_crosshair() -> bool:
	var r: VBoxContainer = _rooms.get("card")
	if r == null or not is_instance_valid(r) or _upper == null or size.y < 1.0: return false
	var center := _upper.get_child(1) as Control
	var y := center.global_position.y
	for n: String in ["banner", "score"]:
		var sl: Control = _slots[n]
		if sl.visible: y += sl.get_combined_minimum_size().y + 6.0
	for c in (_slots["card"] as Control).get_children():
		var cc := c as Control
		if cc != null and cc != r and cc.visible: y += cc.get_combined_minimum_size().y + 6.0
	var h := r.get_combined_minimum_size().y
	var mid_y := global_position.y + size.y / 2.0
	var pad := Crosshair.RING_R + 8.0
	return h > 0.0 and y < mid_y + pad and y + h > mid_y - pad

## The first thing a short window gives up: the script rooms, all at once, before level 1 (which would cost the player a warning). They come back
## when the content would fit with them again (`_content_with_scripts`). Returns true on the frame it changes something (the layout is measured
## again next frame).
func _script_step(need: float) -> bool:
	if _probing: return false   # a panel's height is not known yet
	if _script_off:
		if level == 0 and _content_with_scripts() <= _avail(0) - 4.0:
			_script_off = false
			return true
		return false
	if need <= _avail(level) or level > 0: return false
	var any := false
	for n: String in _rooms:
		var r: VBoxContainer = _rooms[n]
		if is_instance_valid(r) and r.visible: any = true
	if not any: return false
	_script_off = true
	for n: String in _rooms: (_rooms[n] as Control).visible = false
	return true

## The height the content would have if the script rooms were shown: each of the three columns grows by its rooms, the tallest one decides.
func _content_with_scripts() -> float:
	var cols := [_rail_l, _upper.get_child(1), _rail_r]
	var by := [["left", "left_low"], ["score", "card"], ["right", "right_low"]]
	var without := 0.0
	var with := 0.0
	for i in 3:
		var base: float = (cols[i] as Control).get_combined_minimum_size().y
		var add := 0.0
		for n: String in by[i]:
			var r: VBoxContainer = _rooms.get(n)
			if r != null and is_instance_valid(r) and r.get_combined_minimum_size().y > 0.0: add += r.get_combined_minimum_size().y + 6.0
		without = maxf(without, base); with = maxf(with, base + add)
	return _rows.get_combined_minimum_size().y - without + with

func scripts_hidden() -> bool: return _script_off
