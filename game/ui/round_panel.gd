class_name RoundPanel
extends PanelContainer
## Vote options (state.vote = {options: [[map, mode, label]], counts: [int]}) and the round result (state.result). It lives in the "end"
## slot of the GameScreen (the middle, between the banner and the hint line), so it never covers the hotbar, the hint or the top lines.
## Non-modal: the mouse stays captured until the player presses the vote key, then the options can be clicked.
var interactive := false
var _title: Label
var _text: Label
var _winners: Label
var _opts: VBoxContainer
var _hint: Label
var _sig := ""
var _my_twist := -1   ## twist the local player has picked, -1 = none yet
var _my_vote := 0     ## option the local player has picked; the Rematch (0) is selected until they choose otherwise
var _voted := false   ## the local player has pressed an option (until then the counts of the rematch are the default)

func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	custom_minimum_size = Vector2(560, 0)
	var v := UIKit.vbox(10)
	add_child(v)
	_title = UIKit.label("", 54, BYTheme.TEXT, "Outlined")
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text = UIKit.label("", 26)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_winners = UIKit.label("", 22, BYTheme.AMBER)
	_winners.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_opts = UIKit.vbox(8)
	_hint = UIKit.muted("", 17)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for n in [_title, _text, _winners, _opts, _hint]: v.add_child(n)
	Game.mode_state_changed.connect(update_state)
	visibility_changed.connect(func() -> void: var s := GameScreen.current; if s != null: s.set_end_visible(visible))
	Motion.watch(self, true)

## "Ada, Bolt wins" is "Ada, Bolt win": a title that names several people (a comma, "and" or "&" before the verb) takes the plural verb.
static func fix_title(t: String) -> String:
	for end in ["wins!", "wins.", "wins"]:
		if t.ends_with(" " + end):
			var subject := t.left(t.length() - end.length() - 1)
			if subject.contains(", ") or subject.contains(" and ") or subject.contains(" & "): return subject + " win" + end.trim_prefix("wins")
			break
	return t

## "1 vote", "3 votes"; none says nothing.
static func vote_text(n: int) -> String:
	return "" if n <= 0 else ("1 vote" if n == 1 else "%d votes" % n)

var _last := {}

func update_state(s: Dictionary) -> void:
	_last = s
	var res: Dictionary = s.get("result", {})
	var vote: Dictionary = s.get("vote", {})
	var want: bool = (int(s.get("phase", 0)) == GameMode.Phase.END and not res.is_empty()) or not vote.get("options", []).is_empty()
	visible = want
	if not want: interactive = false; _my_vote = 0; _my_twist = -1; _voted = false; return
	_title.visible = not res.is_empty(); _text.visible = not res.is_empty()
	_title.text = fix_title(str(res.get("title", ""))); _text.text = str(res.get("text", ""))
	var names := []
	for id in res.get("winners", []): if Game.players.has(id): names.append(Game.players[id].name)
	_winners.text = "Winner%s: %s" % ["s" if names.size() > 1 else "", ", ".join(names)] if not names.is_empty() else ""
	_winners.visible = not names.is_empty() and not _title.text.begins_with(RoundMode.wins_title(names))   # a title that names them says it already
	var sig := str(vote) + "|" + str(_my_vote) + "|" + str(_my_twist)
	if sig == _sig: return
	_sig = sig
	for c in _opts.get_children(): c.queue_free()
	var options: Array = vote.get("options", [])
	var counts: Array = vote.get("counts", [])
	if not options.is_empty():
		var h := UIKit.label("Next game: the rematch starts unless you pick another", 24, BYTheme.TEXT)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_opts.add_child(h)
	var total := 0
	for c in counts: total += int(c)
	var flow := _flow()
	_opts.add_child(flow)
	for i in options.size():
		var o: Array = options[i]
		var label: String = o[2] if o.size() > 2 else "%s / %s" % [o[0], o[1]]
		var n := int(counts[i]) if i < counts.size() else 0
		# nobody has chosen yet: everybody counts for the rematch, which is a default and not a vote
		var tag := "default" if i == 0 and n == total and not _voted else vote_text(n)
		var b := UIKit.button("%s%s%s" % ["> " if i == _my_vote else "", label, ("     " + tag) if tag != "" else ""], "Primary" if i == _my_vote else "", _vote.bind(i))
		b.custom_minimum_size.x = maxf(_btn_w(), custom_minimum_size.x - 48.0) if i == 0 and not _compact else _btn_w()   # the rematch has a row of its own, unless the window is short
		_size_button(b)
		_fit_label(b, "%s%s" % ["> " if i == _my_vote else "", label] + (("     " + tag) if tag != "" else ""), label)
		flow.add_child(b)
	var twists: Dictionary = vote.get("mutators", {})
	if not twists.is_empty():
		# what the server would do now (RoundMode._twist_winner): the one choice with the most votes wins; nobody voting or a tie means the normal rules
		var tcounts: Array = twists.counts
		var tbest := 0; var ttop := 0; var top_i := -1
		for c in tcounts: tbest = maxi(tbest, int(c))
		for i in tcounts.size(): if int(tcounts[i]) == tbest: ttop += 1; top_i = i
		var normal_rules: bool = tbest <= 0 or ttop > 1 or str((twists.options[top_i] as Array)[0]) == ""
		var th := UIKit.label("Twist for the next round" + ("   (a tie: no twist)" if tbest > 0 and ttop > 1 else ""), 22, BYTheme.AMBER)
		th.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_opts.add_child(th)
		var tflow := _flow()
		_opts.add_child(tflow)
		for i in (twists.options as Array).size():
			var t: Array = twists.options[i]
			var vt := vote_text(int(twists.counts[i]))
			if str(t[0]) == "" and normal_rules and int(twists.counts[i]) == 0: vt = "default"   # nobody has chosen, or a tie: the rules stay normal
			var tb := UIKit.button("%s%s%s" % ["> " if i == _my_twist else "", t[1], ("     " + vt) if vt != "" else ""], "Primary" if i == _my_twist else "", _vote_twist.bind(i))
			tb.tooltip_text = str(t[2]); tb.custom_minimum_size.x = _btn_w()
			_size_button(tb)
			var tt := tb.tooltip_text
			_fit_label(tb, tb.text, str(t[1]))
			if tt != "": tb.tooltip_text = "%s\n%s" % [t[1], tt]   # a twist tooltip explains the twist and keeps its full name
			tflow.add_child(tb)
	_hint.text = "Press %s to point the mouse at the options." % KeyNames.key(int(Config.setting("bind_vote", InputSetup.KEYS.vote))) if not options.is_empty() else ""

## Options sit two to a row when the panel is wide enough, so the vote stays short.
func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8); f.add_theme_constant_override("v_separation", 4 if _compact else 8)
	f.alignment = FlowContainer.ALIGNMENT_CENTER
	f.mouse_filter = Control.MOUSE_FILTER_PASS
	return f

var _compact := false
var _full_need := 0.0   ## the height the panel needed at full size when it last had to shrink

func _process(_dt: float) -> void:
	if not visible: return
	var s := GameScreen.current
	if s == null: return
	custom_minimum_size.x = clampf(minf(s.size.x * GameScreen.CENTER - 24.0, s.center_room()), 240.0, 720.0)   # as wide as the middle allows (rails that are wider than their share take theirs)
	# not enough height in the middle: smaller type and tighter rows before the panel has to scroll
	var avail := s.end_rect().size.y
	var need := get_combined_minimum_size().y
	if not _compact and need > avail - 6.0: _full_need = need; _set_compact(true)
	elif _compact and avail > _full_need + 8.0: _set_compact(false)   # back to full size only when the full size would fit (no flicker between the two)

## A vote label that does not fit its half row never ends in an ellipsis: in a short window it wraps to two lines in the half row (smaller type),
## otherwise it takes the whole row, and wraps there when even that is too short. The full label is also the tooltip.
func _fit_label(b: Button, shown: String, full: String) -> void:
	b.tooltip_text = full
	var font := b.get_theme_font("font")
	var fs := b.get_theme_font_size("font_size")
	var pad := b.get_theme_stylebox("normal").get_minimum_size().x + 6.0   # the button's own margins
	var row := maxf(_btn_w(), custom_minimum_size.x - 48.0)
	if font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + pad <= b.custom_minimum_size.x: return
	if _compact and b.custom_minimum_size.x < row:
		var small := 15
		var h := font.get_multiline_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, b.custom_minimum_size.x - pad, small, -1, TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y
		if h <= font.get_height(small) * 2.0 + 1.0:
			b.add_theme_font_size_override("font_size", small)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, h + 14.0)
			return
	b.custom_minimum_size.x = row
	if font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + pad <= row: return
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var lines := font.get_multiline_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, row - pad, fs, -1, TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y
	b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, lines + 16.0)

## A vote button is 320 px wide, or what the panel has when the window is narrow.
func _btn_w() -> float: return clampf(custom_minimum_size.x - 48.0, 192.0, 320.0)

func _size_button(b: Button) -> void:
	b.add_theme_font_size_override("font_size", 17 if _compact else 20)
	b.custom_minimum_size.y = 38.0 if _compact else 0.0

func _set_compact(on: bool) -> void:
	_compact = on
	_sig = ""   # the buttons are built again at the new size
	if visible and not _last.is_empty(): update_state(_last)
	_title.add_theme_font_size_override("font_size", 32 if on else 54)
	_text.add_theme_font_size_override("font_size", 20 if on else 26)
	_winners.add_theme_font_size_override("font_size", 18 if on else 22)
	_opts.add_theme_constant_override("separation", 4 if on else 8)
	_hint.add_theme_font_size_override("font_size", 15 if on else 17)
	(get_child(0) as VBoxContainer).add_theme_constant_override("separation", 4 if on else 10)

func _vote_twist(i: int) -> void:
	_my_twist = i
	_sig = ""
	if Game.world and Game.world.mode: Game.world.mode.client_mutator_vote(i)

func _vote(i: int) -> void:
	_my_vote = i
	_voted = true
	_sig = ""
	if Game.world and Game.world.mode: Game.world.mode.client_vote(i)

func toggle_interactive() -> void:
	if visible and _opts.get_child_count() > 0: interactive = not interactive
