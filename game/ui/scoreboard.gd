class_name Scoreboard
extends Control
## Tab screen: server name, join code with a Copy button and its note, the Tonight line, the records of this map and
## all players by team. Each other player has plain buttons: Mute, Block, Kick (vote) and Report; rows are kept between
## refreshes so a tap is never lost to a rebuild.
var _box: VBoxContainer
var _tap_note: Label
var _code_word: Label
var _code: Label
var _note: Label
var _copy: Button
var _title: Label
var _sub: Label
var _rows: VBoxContainer
var _tonight: Label
var _records: Label
var _vote: Label
var _sig := ""
var _cells := {}   ## peer id -> {name, tonight, score, kills, deaths, ping, mute, block, kick, report}
var _vote_state := [0, 0, 0]

func _init() -> void:
	UIKit.full_rect(self)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(1180, 0)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	UIKit.centered(self, p)
	_box = UIKit.vbox(10)
	p.add_child(_box)
	_title = UIKit.label("", 38, BYTheme.TEXT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub = UIKit.label("", 20, BYTheme.MUTED)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(_title); _box.add_child(_sub)
	_title.add_child(RecIcon.new())   # H: camera icon while recording is allowed
	var card := UIKit.panel("Card")
	var h := UIKit.hbox(16)
	card.add_child(h)
	var lv := UIKit.vbox(2)
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := UIKit.hbox(14)
	_code_word = UIKit.label("Join code", 20, BYTheme.MUTED)
	row.add_child(_code_word)
	_code = UIKit.label("", 34, BYTheme.AMBER)
	row.add_child(_code)
	lv.add_child(row)
	_note = UIKit.muted("", 17)
	lv.add_child(_note)
	h.add_child(lv)
	_copy = UIKit.button("Copy", "Primary", _on_copy)
	_copy.custom_minimum_size = Vector2(120, 54)
	h.add_child(_copy)
	_box.add_child(card)
	_tonight = UIKit.label("", 20, BYTheme.AMBER)
	_tonight.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(_tonight)
	_records = UIKit.muted("", 18)
	_box.add_child(_records)
	_vote = UIKit.label("", 20, BYTheme.ORANGE)
	_box.add_child(_vote)
	_rows = UIKit.vbox(6)
	_box.add_child(_rows)
	Game.services.vote_state_changed.connect(func(t: int, y: int, n: int): _vote_state = [t, y, n]; if visible: refresh())
	Game.services.social.changed.connect(func(): if visible: refresh())
	Game.services.records.changed.connect(func(): if visible: refresh())
	_tap_note = UIKit.muted("", 16)
	_box.add_child(_tap_note)

func _on_copy() -> void:
	DisplayServer.clipboard_set(JoinShare.text())
	_copy.text = "Copied!"
	get_tree().create_timer(1.5).timeout.connect(func(): _copy.text = "Copy")

func refresh() -> void:
	_tap_note.text = KeyNames.apply("Tap {scoreboard} to keep this open and tap the buttons; hold {scoreboard} to peek.")   # the key the player has bound
	_title.text = Game.server_name
	_sub.text = "%s  -  %s  -  %d/%d players" % [UIKit.map_title(Game.map_id), UIKit.mode_title(Game.mode_id), Game.players.size(), Game.max_players]
	_code_word.text = JoinShare.word().capitalize() if JoinShare.by_address() else "Join code"
	var code := JoinShare.text()
	_code.text = code if code != "" else "-----  -----"
	_note.text = JoinShare.note()
	var me := Game.me()
	_records.text = _records_text(me.name if me else "")
	_records.visible = _records.text != ""
	var groups: Array = Game.mode_state.get("tab_groups", [])   # a mode with no score chips can still group the list: [[team, heading], ...]
	var teams: bool = bool(Game.mode_state.get("uses_teams", false)) or not groups.is_empty()
	var all: Array = Game.players.values()
	all.sort_custom(func(a: PlayerInfo, b: PlayerInfo): return a.score > b.score or (a.score == b.score and a.kills > b.kills))
	var sig := str(teams) + str(groups) + "|" + ",".join(all.map(func(p: PlayerInfo): return "%d:%d" % [p.id, p.team]))
	if sig != _sig:
		_sig = sig
		_build(all, teams)
	var tn := []
	for p: PlayerInfo in all:
		if _cells.has(p.id): _update(p, _cells[p.id])
		var w: Array = Game.services.records.tonight.get(p.alias, [])
		if p != me and not w.is_empty() and (int(w[0]) > 0 or int(w[1]) > 0): tn.append("%s %d-%d" % [p.name, w[0], w[1]])
	_tonight.text = "Tonight (you - them):  " + "   ".join(tn) if not tn.is_empty() else ""
	_tonight.visible = not tn.is_empty()
	var vt: PlayerInfo = Game.players.get(_vote_state[0])
	_vote.text = "Vote to kick %s: %d of %d needed" % [vt.name, _vote_state[1], _vote_state[2]] if vt != null else ""
	_vote.visible = vt != null

func _records_text(my_name: String) -> String:
	var lines: Array = Game.services.records.lines_for(Game.map_id, my_name)
	if lines.is_empty(): return ""
	return "Records here:  " + "    ".join(lines.slice(0, 4).map(func(l: Array): return "%s  %s  %s" % [l[0], l[2], l[1]]))

func _build(all: Array, teams: bool) -> void:
	for c in _rows.get_children(): c.queue_free()
	_cells.clear()
	var heads := {}
	for h: Array in Game.mode_state.get("tab_groups", []): heads[int(h[0])] = str(h[1])
	var groups: Array = [[1, "Red"], [2, "Blue"]] if teams else [[-1, ""]]
	_rows.add_child(_header())
	for g in groups:
		if teams:
			var t := UIKit.label(heads.get(g[0], "%s team   %d" % [g[1], int(Game.mode_state.get("teams", [0, 0, 0])[g[0]])]), 24, Palette.team(g[0]))
			var hb := UIKit.hbox(8); hb.add_child(Marks.team_icon(g[0], Palette.team(g[0]), 22)); hb.add_child(t)   # the team's shape as well as its colour
			_rows.add_child(hb)
		for p: PlayerInfo in all:
			if g[0] < 0 or p.team == g[0]: _rows.add_child(_row(p))

func _cell(text: String, w: int, color := BYTheme.TEXT, align := HORIZONTAL_ALIGNMENT_RIGHT) -> Label:
	var l := UIKit.label(text, 22, color)
	l.custom_minimum_size.x = w
	l.horizontal_alignment = align
	return l

func _header() -> Control:
	var h := UIKit.hbox(8)
	var n := _cell("Player", 0, BYTheme.MUTED, HORIZONTAL_ALIGNMENT_LEFT); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(n)
	for c in [["Tonight", 90], ["Score", 80], ["Kills", 70], ["Deaths", 80], ["Ping", 80]]: h.add_child(_cell(c[0], c[1], BYTheme.MUTED))
	h.add_child(_gap())
	return UIKit.pad(h, 0)

func _row(p: PlayerInfo) -> Control:
	var r := UIKit.panel("RowMe" if p.id == Net.my_id() else "Row")
	var h := UIKit.hbox(8)
	r.add_child(h)
	var c := {}
	c.name = _cell("", 0, BYTheme.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	c.name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.name.clip_text = true
	c.tonight = _cell("", 90, BYTheme.AMBER); c.score = _cell("", 80, BYTheme.YELLOW); c.kills = _cell("", 70); c.deaths = _cell("", 80); c.ping = _cell("", 80)
	for k in ["name", "tonight", "score", "kills", "deaths", "ping"]: h.add_child(c[k])
	var peer := p.id
	if p.id == Net.my_id():
		h.add_child(_gap())
	else:
		var box := UIKit.hbox(4)
		c.mute = _action("Mute", func(): _toggle(peer, false))
		c.block = _action("Block", func(): _toggle(peer, true))
		c.kick = _action("Kick", func(): Game.services.say("/votekick %d" % peer))
		c.report = _action("Report", func(): Game.services.say("/report %d from the scoreboard" % peer))
		for k in ["mute", "block", "kick", "report"]: box.add_child(c[k])
		h.add_child(box)
	_cells[p.id] = c
	return r

## Keeps columns aligned on rows that have no action buttons.
func _gap() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(4 * 84 + 12, 0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _action(text: String, cb: Callable) -> Button:
	var b := UIKit.button(text, "", cb)
	b.custom_minimum_size = Vector2(80, 44)
	b.add_theme_font_size_override("font_size", 18)
	return b

func _toggle(peer: int, block: bool) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null: return
	var sc := Game.services.social
	if block:
		sc.set_block(p.alias, p.name, not sc.is_blocked(p.alias))
		WardrobeHub.refresh_looks()   # a blocked player's outfit items are drawn plain, an unblocked one's come back
	else: sc.set_mute(p.alias, p.name, not (sc.is_muted(p.alias) and not sc.is_blocked(p.alias)))

func _update(p: PlayerInfo, c: Dictionary) -> void:
	var col := BYTheme.TEXT if p.alive or not p.ready else Color(1, 1, 1, 0.45)
	var sc := Game.services.social
	var tags := ""
	if p.admin: tags += "  [admin]"
	tags += AiAccess.tag_of(p.id)
	if sc.is_blocked(p.alias): tags += "  [blocked]"
	elif sc.is_muted(p.alias): tags += "  [muted]"
	(c.name as Label).text = p.name + tags
	(c.name as Label).add_theme_color_override("font_color", col)
	var w: Array = Game.services.records.tonight.get(p.alias, [])
	(c.tonight as Label).text = "%d-%d" % [w[0], w[1]] if not w.is_empty() and p.id != Net.my_id() else ""
	(c.score as Label).text = str(p.score); (c.kills as Label).text = str(p.kills); (c.deaths as Label).text = str(p.deaths)
	for k in ["kills", "deaths"]: (c[k] as Label).add_theme_color_override("font_color", col)
	var ping: Label = c.ping
	ping.text = "%d ms" % p.ping if p.id != 1 else "host"
	ping.add_theme_color_override("font_color", BYTheme.GREEN if p.ping < 80 else (BYTheme.ORANGE if p.ping < 160 else BYTheme.RED))
	if c.has("mute"):
		(c.mute as Button).text = "Unmute" if sc.is_muted(p.alias) and not sc.is_blocked(p.alias) else "Mute"
		(c.mute as Button).disabled = sc.is_blocked(p.alias)
		(c.block as Button).text = "Unblock" if sc.is_blocked(p.alias) else "Block"
		var kickable := not p.admin and p.id != 1
		(c.kick as Button).disabled = not kickable
		(c.kick as Button).text = "Kick %d/%d" % [_vote_state[1], _vote_state[2]] if _vote_state[0] == p.id else "Kick"
