class_name YHud
extends CanvasLayer
## OWNER Y. The overlay of Deadlands and Last Zone: survival bars, objective list, compass strip, minimap with zone
## circles and markers, squad list, the craft panel and the spectator camera. Client only. It asks its mode for
## `hud_info()` (a dictionary, see Deadlands and LastZone) and draws what it gets; panels are plain buttons and every key
## is an InputMap action ("y_craft", plus the existing primary / secondary / use for spectating).
const MAP := 128.0
const MINI := 176.0
const RECIPES := {
	"campfire": {"name": "Campfire", "cost": {"mat:plank": 4}, "text": "Burns 3 minutes: light, and it heals you slowly"},
	"bandage": {"name": "2 Bandages", "cost": {"mat:scrap": 2}, "text": "Stops bleeding"},
	"noisemaker": {"name": "Noisemaker", "cost": {"mat:scrap": 2, "food:can": 1}, "text": "Placed at your feet: loud for 18 seconds, draws the dead"},
	"weld": {"name": "Weld tool", "cost": {"mat:scrap": 3}, "text": "Fix props together to lock a doorway"},
}
var mode: RoundMode
var kind := "deadlands"
var info := {}
var _root: Control
var _scr: GameScreen              ## the slots of the screen (ui/screen.gd); a private one when there is no interface (tests)
var _adopted: Array[Control] = []
var _mini: Control
var _compass: Control
var _tex: ImageTexture
var _org := Vector2.ZERO          ## where the pass being scanned starts
var _org_shown := Vector2.ZERO    ## where the finished picture starts
var _img: Image
var _row := 0
var _tex_done := false
var _tex_age := 0.0
var _bars: Control
var _lines_box: PanelContainer
var _lines_col: VBoxContainer
var _lines_sig := ""
var _craft: PanelContainer
var _craft_list: VBoxContainer
var _spec_box: PanelContainer
var _spec_label: Label
var _squad_box: PanelContainer
var _squad_col: VBoxContainer
var _zone_box: PanelContainer
var _zone_label: Label
var _hint: Label
var _hint_box: PanelContainer
var _cam: Camera3D
var _spec_peer := 0
var _spec_t := 0.0
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _refresh := 0.0

func _init(m: RoundMode, k: String) -> void:
	mode = m; kind = k; layer = 21; name = "YHud"

static func ensure_actions() -> void:
	if not InputMap.has_action("y_craft"):
		InputMap.add_action("y_craft")
		var e := InputEventKey.new(); e.physical_keycode = KEY_X; InputMap.action_add_event("y_craft", e)

## Everything sits in a slot of the screen: the compass and the clock line under the banner, the objective list and the squad on the
## left, the survival bars low left, the minimap low right, status words as warnings. Nothing is placed by anchors, so nothing overlaps.
func _ready() -> void:
	ensure_actions()
	_root = Control.new(); _root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = BYTheme.build(); add_child(_root)
	_scr = GameScreen.current
	if _scr == null: _scr = GameScreen.new(); _root.add_child(_scr)
	_compass = Compass.new(); _compass.hud = self; _compass.custom_minimum_size = Vector2(520, 34); _put("score", _compass)
	_zone_box = UIKit.panel("Hud"); _zone_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zone_label = UIKit.label("", 26, Color.WHITE, "Display"); _zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _zone_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zone_box.add_child(_zone_label); _zone_box.visible = false; _put("score", _zone_box)
	_lines_box = UIKit.panel("Hud"); _lines_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; _lines_box.visible = false
	_lines_col = UIKit.vbox(3); _lines_col.mouse_filter = Control.MOUSE_FILTER_IGNORE; _lines_box.add_child(_lines_col); _put("left", _lines_box)
	_squad_box = UIKit.panel("Hud"); _squad_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; _squad_box.visible = false
	_squad_col = UIKit.vbox(3); _squad_col.mouse_filter = Control.MOUSE_FILTER_IGNORE; _squad_box.add_child(_squad_col); _put("left", _squad_box)
	_bars = Bars.new(); _bars.hud = self; _bars.custom_minimum_size = Vector2(260, 0); _bars.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; _put("left_low", _bars)
	_hint_box = UIKit.panel("Hud"); _hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; _hint_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	_hint = UIKit.label("", 19, BYTheme.TEXT); _hint.mouse_filter = Control.MOUSE_FILTER_IGNORE; _hint_box.add_child(_hint); _put("right_low", _hint_box)
	_mini = Mini.new(); _mini.hud = self; _mini.custom_minimum_size = Vector2(MINI, MINI); _mini.clip_contents = true   # the zone rings run off the map: cut at its edge
	_mini.size_flags_horizontal = Control.SIZE_SHRINK_END; _put("right_low", _mini)
	_build_craft()
	_build_spec()
	_cam = Camera3D.new(); _cam.far = 600.0; _cam.fov = 70.0; _cam.name = "SpecCam"; add_child(_cam)
	_img = Image.create(128, 128, false, Image.FORMAT_RGBA8); _img.fill(Color(0.1, 0.1, 0.1, 1.0))
	_tex = ImageTexture.create_from_image(_img)

func _put(slot_name: String, c: Control) -> void:
	_scr.adopt(slot_name, c); _adopted.append(c)

func _build_craft() -> void:
	_craft = UIKit.panel(); _craft.visible = false
	_craft.custom_minimum_size = Vector2(560, 0)
	var vb := UIKit.vbox(8); _craft.add_child(vb)
	var head := UIKit.hbox(8); vb.add_child(head)
	var t := UIKit.label("Craft", 30); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; head.add_child(t)
	var close := UIKit.button("Close", "", close_craft); close.custom_minimum_size = Vector2(90, 42); head.add_child(close)
	_craft_list = UIKit.vbox(6); vb.add_child(_craft_list)
	_scr.adopt_end(_craft); _adopted.append(_craft)

func _build_spec() -> void:
	_spec_box = UIKit.panel("Hud"); _spec_box.visible = false
	var h := UIKit.hbox(12)
	h.add_child(UIKit.button("<", "", func(): _cycle(-1)))
	_spec_label = UIKit.label("", 24); _spec_label.custom_minimum_size = Vector2(380, 0); _spec_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; h.add_child(_spec_label)
	h.add_child(UIKit.button(">", "", func(): _cycle(1)))
	_spec_box.add_child(h)
	_scr.adopt("warn", _spec_box); _adopted.append(_spec_box)

# --- craft panel ------------------------------------------------------------------------------------------------------
func open_craft() -> void:
	if _craft.visible or kind != "deadlands" or not _alive(): return
	_prev_mouse = Input.mouse_mode; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Engine.set_meta("ui_modal", true); _craft.visible = true; _rebuild_craft()

func close_craft() -> void:
	if not _craft.visible: return
	_craft.visible = false; Engine.set_meta("ui_modal", false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _prev_mouse == Input.MOUSE_MODE_CAPTURED else Input.mouse_mode

func _exit_tree() -> void:
	if _craft != null and _craft.visible: Engine.set_meta("ui_modal", false)
	for c in _adopted: if is_instance_valid(c): c.queue_free()
	if _scr != null and is_instance_valid(_scr): _scr.warn_clear("ystatus"); _scr.warn_clear("yzone")

func craft_open() -> bool: return _craft.visible

func _have(item: String) -> int:
	var w := Game.world
	return int(w.items.my_inventory().get(item, 0)) if w != null else 0

func can_craft(id: String) -> bool:
	for item: String in RECIPES[id].cost: if _have(item) < int(RECIPES[id].cost[item]): return false
	return true

func _rebuild_craft() -> void:
	for c in _craft_list.get_children(): c.queue_free()
	for id: String in RECIPES:
		var r: Dictionary = RECIPES[id]
		var row := UIKit.hbox(10)
		var col := UIKit.vbox(0); col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(UIKit.label(r.name, 24))
		var cost := []
		for item: String in r.cost: cost.append("%s %d/%d" % [ItemDefs.display_name(item), _have(item), r.cost[item]])
		col.add_child(UIKit.muted("%s   (%s)" % [r.text, ", ".join(cost)], 17))
		row.add_child(col)
		var b := UIKit.button("Craft", "", func(): Net.to_server(YMsg.CMD, ["craft", id]); _rebuild_craft.call_deferred())
		b.custom_minimum_size = Vector2(96, 48); b.disabled = not can_craft(id)
		row.add_child(b)
		_craft_list.add_child(row)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("y_craft") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not Engine.get_meta("ui_modal", false): open_craft(); get_viewport().set_input_as_handled(); return
	if _craft.visible and (e.is_action_pressed("y_craft") or (e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE)):
		close_craft(); get_viewport().set_input_as_handled(); return
	if _spec_box.visible and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if e.is_action_pressed("primary") or e.is_action_pressed("use"): _cycle(1)
		elif e.is_action_pressed("secondary"): _cycle(-1)

# --- spectating --------------------------------------------------------------------------------------------------------------
func _alive() -> bool:
	var me := Game.me()
	return me != null and me.alive

func _cycle(dir: int) -> void:
	Net.to_server(YMsg.CMD, ["spec", str(dir)])

func set_spectate(peer: int) -> void:
	_spec_peer = peer

func _spectating() -> bool:
	return kind == "lastzone" and not _alive() and Game.me() != null and mode.phase == GameMode.Phase.PLAY and bool(info.get("started", false))

# --- minimap -------------------------------------------------------------------------------------------------------------------
## World position of texel (0, 0): zero in a default world (the map is the whole 128 x 128 world), a 128 m window around the player
## in a streamed world, scanned again every few seconds.
func origin() -> Vector2: return _org_shown

func _scan_row() -> void:
	var w := Game.world
	if w == null or w.voxels == null or not w.voxels.is_idle(): return
	var z := _row
	if z == 0 and w.voxels.streaming and w.players.local != null:
		_org = Vector2(snappedf(w.players.local.global_position.x - 64.0, 8.0), snappedf(w.players.local.global_position.z - 64.0, 8.0))
	var ox := int(_org.x); var oz := int(_org.y)
	for x in 128:
		var wx := ox + x; var wz := oz + z
		if w.voxels.streaming and not w.voxels.is_loaded(Vector3i(wx, 0, wz)):
			_img.set_pixel(x, z, Color(0.1, 0.1, 0.1))
			continue
		var y := w.voxels.height_at(wx, wz)
		var id := w.voxels.get_block(Vector3i(wx, maxi(y - 1, 0), wz))
		var c := Color(Registry.block(id).color) if id != 0 else Color(0.2, 0.2, 0.2)
		var up := w.voxels.height_at(wx, maxi(wz - 1, 0))
		var shade := clampf(1.0 + (y - up) * 0.09, 0.7, 1.25)
		c = Color(minf(c.r * shade, 1.0) * 0.85, minf(c.g * shade, 1.0) * 0.85, minf(c.b * shade, 1.0) * 0.85, 1.0)
		if y <= (w.voxels.sea if w.voxels.sea > 0 else 14): c = c.darkened(0.3)
		_img.set_pixel(x, z, c)
	_row += 1
	if _row >= 128:
		_row = 0; _tex_done = true; _tex_age = 0.0; _org_shown = _org
	_tex.update(_img)

func texture() -> ImageTexture: return _tex

# --- frame ------------------------------------------------------------------------------------------------------------------------
var over := false   ## the round has ended (the HUD pieces of the round are hidden)

func _process(dt: float) -> void:
	_refresh -= dt
	if _refresh <= 0.0:
		_refresh = 0.12
		over = mode.phase == GameMode.Phase.END   # the round is over: the result panel is the message, the zone text, compass, bars, map and checklist go
		info = {} if over else mode.hud_info()
		_apply_info()
		_compass.visible = _compass.visible and not over
		_bars.visible = not over; _mini.visible = not over
	if not _tex_done: for i in 4: _scan_row()
	else:
		_tex_age += dt
		if _tex_age > (3.0 if Game.world != null and Game.world.voxels.streaming else 25.0): _tex_done = false
	_spec_frame(dt)
	_mini.queue_redraw(); _compass.queue_redraw(); _bars.queue_redraw()

func _apply_info() -> void:
	_fill_lines(info.get("lines", []))
	var st := str(info.get("status", ""))
	if st != "": _scr.warn("ystatus", st, 0.0, BYTheme.RED)   # stays until it is gone
	else: _scr.warn_clear("ystatus")
	var zw := str(info.get("zone_warn", ""))   # outside the closing zone: what it does and where to go (a triangle, as every danger)
	if zw != "": _scr.warn("yzone", zw, 0.0, Color(1.0, 0.6, 0.35))
	else: _scr.warn_clear("yzone")
	var zt := str(info.get("zone_text", ""))
	_zone_label.text = zt; _zone_box.visible = zt != ""
	_zone_label.add_theme_color_override("font_color", GameScreen.legible(info.get("zone_color", Color.WHITE)))
	_compass.visible = bool(info.get("started", false)) or kind == "deadlands"
	_hint.text = "" if over else YardPrompts.keys("%s craft   {use} use / doors" % KeyNames.action("y_craft")) if kind == "deadlands" else (YardPrompts.keys("{use} open crate") if _alive() and bool(info.get("crate_hint", true)) else "")
	_hint_box.visible = _hint.text != ""
	var squad: Array = info.get("squad", [])
	var sig := str(squad)
	for peer: int in squad: sig += "|%s|%d|%d" % [peer, (Game.players.get(peer) as PlayerInfo).health if Game.players.has(peer) else 0, 1 if Game.players.has(peer) and (Game.players[peer] as PlayerInfo).alive else 0]
	_squad_box.visible = not squad.is_empty()
	if _squad_col.has_meta("sig") and _squad_col.get_meta("sig") == sig: return
	_squad_col.set_meta("sig", sig)
	for c in _squad_col.get_children(): c.queue_free()
	_squad_col.add_child(UIKit.caps("Your squad"))
	for peer: int in squad:
		var p: PlayerInfo = Game.players.get(peer)
		var row := UIKit.hbox(8); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var alive := p != null and p.alive
		row.add_child(Marks.icon(Marks.Kind.TEAMMATE if alive else Marks.Kind.DANGER, 18))
		var l := UIKit.label("%s   %s" % [p.name.substr(0, 12) if p else "?", ("%d" % p.health) if alive else "down"], 20, Color(0.65, 0.95, 0.6) if alive else Color(0.95, 0.5, 0.5))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.add_child(l); _squad_col.add_child(row)
	if _craft.visible and Engine.get_frames_drawn() % 20 == 0: _rebuild_craft()

## The objective list: a heading is {"h": text}, an item {"t": text, "ok": bool} with a hollow diamond that fills when it is done (shape as well as
## colour), a plain string is one line. Rebuilt only when it changed.
func _fill_lines(lines: Array) -> void:
	_lines_box.visible = not lines.is_empty()
	var tall := _scr.size.y >= 640.0   # the "where to look" lines need the room: a short window (or a big interface size) keeps the plain list
	var sig := str(lines) + str(tall)
	if sig == _lines_sig: return
	_lines_sig = sig
	for c in _lines_col.get_children(): c.queue_free()
	for ln: Variant in lines:
		if ln is Dictionary and (ln as Dictionary).has("h"): _lines_col.add_child(UIKit.caps(str(ln.h)))
		elif ln is Dictionary:
			var ok := bool(ln.get("ok", false))
			var row := UIKit.hbox(8); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(Marks.icon(Marks.Kind.GOAL, 18, ok, true))
			var l := UIKit.label(str(ln.t), 20, BYTheme.GREEN if ok else BYTheme.TEXT); l.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.add_child(l)
			if tall and not ok and str(ln.get("sub", "")) != "":   # where to look, until it is found
				var col := UIKit.vbox(0); col.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var sub := UIKit.muted(str(ln.sub), 15); sub.autowrap_mode = TextServer.AUTOWRAP_OFF; sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
				row.remove_child(l); col.add_child(l); col.add_child(sub); row.add_child(col)
			_lines_col.add_child(row)
		else:
			var l2 := UIKit.label(str(ln), 20, BYTheme.TEXT); l2.mouse_filter = Control.MOUSE_FILTER_IGNORE; _lines_col.add_child(l2)

func _spec_frame(dt: float) -> void:
	var on := _spectating()
	_spec_box.visible = on
	if not on:
		if _cam.current:
			_cam.current = false
			var w := Game.world
			if w != null and w.players.local != null and is_instance_valid(w.players.local.cam): w.players.local.cam.make_current()
		return
	var w := Game.world
	var n: Node3D = w.players.node_of(_spec_peer) if _spec_peer != 0 else null
	var p: PlayerInfo = Game.players.get(_spec_peer)
	if n == null or p == null or not p.alive:
		_spec_label.text = "Waiting for a player to follow..."
		return
	_spec_t += dt
	_spec_label.text = YardPrompts.keys("Watching %s   %d HP\nLMB next   RMB previous" % [p.name, p.health])
	var centre := n.global_position + Vector3(0, 1.4, 0)
	var off := Vector3(sin(_spec_t * 0.35) * 4.8, 1.8, cos(_spec_t * 0.35) * 4.8)
	_cam.global_position = centre + off
	_cam.look_at(centre)
	if not _cam.current: _cam.make_current()

# --- the drawing controls -----------------------------------------------------------------------------------------------------------
class Mini extends Control:
	var hud: YHud
	func _draw() -> void:
		var inf := hud.info
		draw_rect(Rect2(Vector2.ZERO, size).grow(3), Color(0, 0, 0, 0.6))
		draw_texture_rect(hud.texture(), Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, 0.92))
		var k := size.x / MAP
		var org := hud.origin()
		for z: Dictionary in inf.get("zones", []):
			var c: Vector2 = (z.c - org) * k
			draw_arc(c, float(z.r) * k, 0.0, TAU, 64, z.col, 2.0)
		for mk: Dictionary in inf.get("markers", []):
			var p := (Vector2(mk.p.x, mk.p.z) - org) * k
			if p.x < -4.0 or p.y < -4.0 or p.x > size.x + 4.0 or p.y > size.y + 4.0: continue
			var col: Color = mk.c
			match mk.k:
				"square": Marks.draw_shape(self, Marks.Shape.DIAMOND, col, p, 4.0)   # a goal is a diamond (Marks), the colour says which
				"ring": draw_arc(p, 5.0, 0.0, TAU, 14, col, 2.0)
				_: draw_circle(p, 3.0, col)
		var w := Game.world
		var me := Game.me()
		if w != null and w.players.local != null:
			for peer: int in inf.get("squad", []):
				var n: Node3D = w.players.node_of(peer)
				if n != null and peer != Net.my_id() and (Game.players.get(peer) as PlayerInfo).alive: draw_circle((Vector2(n.global_position.x, n.global_position.z) - org) * k, 3.5, Color(0.5, 1.0, 0.5))
			if me != null and me.alive:
				var l := w.players.local
				var p := (Vector2(l.global_position.x, l.global_position.z) - org) * k
				var f := Vector2(-sin(l.yaw), -cos(l.yaw))
				var s := Vector2(f.y, -f.x)
				draw_colored_polygon(PackedVector2Array([p + f * 7.0, p - f * 4.0 + s * 4.5, p - f * 2.0, p - f * 4.0 - s * 4.5]), Color(1, 0.95, 0.4))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.9, 0.9, 0.9, 0.7), false, 1.5)

class Compass extends Control:
	var hud: YHud
	## Where the names go (left edge of each): at the marker, side by side where they would sit on each other, never outside the frame. -1 = no room (the shape stays).
	static func place_names(xs: Array, tws: Array, width: float) -> Array[float]:
		var txs: Array[float] = []
		var free_x := 0.0
		for i in xs.size():
			var tx := maxf(float(xs[i]) - float(tws[i]) * 0.5, free_x); free_x = tx + float(tws[i]) + 8.0
			txs.append(tx)
		var right := width - 4.0   # then back from the right: a name that would hang out of the frame moves in; the ones that then no longer fit on the left are left out
		for i in range(xs.size() - 1, -1, -1):
			txs[i] = minf(txs[i], right - float(tws[i])); right = txs[i] - 8.0
			if txs[i] < 0.0: txs[i] = -1.0
		return txs

	func _draw() -> void:
		var w := Game.world
		if w == null or w.players.local == null: return
		var l := w.players.local
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.08, 0.1, 0.8))
		var heading := atan2(-sin(l.yaw), -cos(l.yaw))
		var font := get_theme_font("font", "Label")
		var span := deg_to_rad(90.0)
		for d in range(0, 360, 15):
			var rel := wrapf(deg_to_rad(d) - heading, -PI, PI)
			if absf(rel) > span: continue
			var x := size.x * 0.5 + rel / span * size.x * 0.5
			var big := d % 90 == 0
			draw_line(Vector2(x, size.y - (14.0 if big else 7.0)), Vector2(x, size.y - 2.0), Color(1, 1, 1, 0.8 if big else 0.4), 1.5)
			if big: draw_string(font, Vector2(x - 6, 16), ["N", "E", "S", "W"][d / 90], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1, 0.95, 0.7))
		var seen: Array = []   # [x, marker, distance]: left to right, so that two names that would sit on each other are set side by side
		for mk: Dictionary in hud.info.get("markers", []):
			if not mk.get("compass", false): continue
			var d: Vector3 = mk.p - l.global_position
			var rel := wrapf(atan2(d.x, -d.z) - heading, -PI, PI)
			if absf(rel) > span: continue
			seen.append([size.x * 0.5 + rel / span * size.x * 0.5, mk, d.length()])
		seen.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var tags: Array[String] = []; var tws: Array[float] = []; var xs: Array[float] = []
		for e: Array in seen:
			var mk: Dictionary = e[1]
			var tag := "%s %dm" % [mk.get("name", ""), int(e[2])] if mk.get("name", "") != "" else "%dm" % int(e[2])   # a name as well as a colour
			tags.append(tag); tws.append(font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x); xs.append(e[0])
		var txs := place_names(xs, tws, size.x)
		for i in seen.size():
			var mk: Dictionary = seen[i][1]
			Marks.draw_shape(self, Marks.Shape.TRIANGLE if mk.get("danger", false) else Marks.Shape.DIAMOND, mk.c, Vector2(seen[i][0], 14), 6.5)   # goal = diamond, danger = triangle
			if txs[i] < 0.0: continue
			draw_string_outline(font, Vector2(txs[i], 32), tags[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.9))
			draw_string(font, Vector2(txs[i], 32), tags[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, mk.c)
		draw_line(Vector2(size.x * 0.5, 0), Vector2(size.x * 0.5, 8), Color(1, 0.4, 0.2), 2.0)

class Bars extends Control:
	var hud: YHud
	const ROW := 30.0
	func _process(_dt: float) -> void:
		var n := (hud.info.get("bars", []) as Array).size()
		if custom_minimum_size.y != n * ROW: custom_minimum_size.y = n * ROW
	func _draw() -> void:
		var bars: Array = hud.info.get("bars", [])
		var font := get_theme_font("font", "Label")
		for i in bars.size():
			var b: Array = bars[i]
			var y := i * ROW
			draw_rect(Rect2(0, y, size.x, 26), Color(0.07, 0.08, 0.1, 0.9))
			draw_rect(Rect2(2, y + 2, (size.x - 4) * clampf(float(b[1]), 0.0, 1.0), 22), b[2])
			var txt := "%s  %d" % [b[0], roundi(clampf(float(b[1]), 0.0, 1.0) * 100.0)]
			draw_string_outline(font, Vector2(8, y + 20), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0, 0, 0, 0.9))
			draw_string(font, Vector2(8, y + 20), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
