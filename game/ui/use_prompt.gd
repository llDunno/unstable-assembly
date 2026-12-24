class_name UsePrompt
extends CanvasLayer
## The crosshair prompt of docs/DEPTH.md item 202: what E does on the thing in front of you ("E  Sit", "E  Open"), what
## holding E does ("Hold E  Carry", with a ring that fills), what you can do while carrying or sitting, and short messages
## from the server ("+10 HP", "Locked"). Client only; reads UseVerbs.verb_for with the same ray the server uses for E.
const OFFSET_Y := 74.0
const FADE := 12.0
const GAP := 16.0            ## px between the card and the thing it names
const TOP_KEEP := 84.0       ## the objective banner
const BOTTOM_KEEP := 170.0   ## hotbar and its hints
const SLIDE := 16.0          ## 1/s: how fast the card glides to a new place (reduced motion: at once)

var verbs: UseVerbs
var world: World
var hit := {}               ## the E ray of the last physics frame: World.aim result
var verb := {}              ## UseVerbs.verb_for result for it
var _root: Control
var _card: PanelContainer
var _box: VBoxContainer
var _pill: PanelContainer
var _key: Label
var _main: Label
var _noun: Label
var _extra: Label
var _ring: Control
var _flash: Label
var _flash_t := 0.0
var _shown := ""
var _alpha := 0.0
var _flash_tween: Tween
var _target := Vector2.ZERO   ## where the card wants to be (top left, px)
var _at := Vector2.ZERO
var _first := true

func _init() -> void:
	layer = 8

func _ready() -> void:
	_root = Control.new()
	_root.theme = BYTheme.build()
	UIKit.full_rect(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_card = UIKit.panel("Hud")
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE)
	_root.add_child(_card)
	_box = UIKit.vbox(2)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_box)
	var row := UIKit.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill = UIKit.panel()
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.add_theme_stylebox_override("panel", BYTheme.box(Color(0.05, 0.06, 0.08, 0.9), 5, 2, BYTheme.AMBER, Vector4(11, 1, 11, 1)))
	_key = UIKit.label("E", 24, BYTheme.AMBER, "Display")
	_pill.add_child(_key)
	_ring = Control.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	_pill.add_child(_ring)
	_main = UIKit.label("", 30, BYTheme.TEXT, "Display")
	_main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_pill); row.add_child(_main)
	_box.add_child(row)
	_noun = UIKit.label("", 19, BYTheme.MUTED)
	_noun.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_noun.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_noun)
	_extra = UIKit.label("", 19, BYTheme.TEXT)
	_extra.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_extra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_extra)
	_flash = UIKit.label("", 34, Color.WHITE, "Outlined")
	_flash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_flash.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_flash.modulate.a = 0.0
	_root.add_child(_flash)
	_card.modulate.a = 0.0

## "E", "LMB", "Ctrl+E"... the first binding of an InputMap action.
static func key_text(action: String) -> String:
	if not InputMap.has_action(action): return "?"
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return KeyNames.event(e)   # the one naming of keys, with the keyboard layout (ui/key_names.gd)
		if e is InputEventMouseButton:
			match (e as InputEventMouseButton).button_index:
				MOUSE_BUTTON_LEFT: return "LMB"
				MOUSE_BUTTON_RIGHT: return "RMB"
				MOUSE_BUTTON_MIDDLE: return "MMB"
	return "?"

## Floating message near the crosshair: kind 0 plain, 1 refused (red), 2 good (green).
func flash(text: String, kind := 0) -> void:
	_flash.text = text
	var col := [Color.WHITE, Color("e66a62"), Color("9ed17d")][clampi(kind, 0, 2)] as Color
	_flash.add_theme_color_override("font_color", col)
	if _flash_tween: _flash_tween.kill()
	_flash.modulate.a = 1.0
	_flash.offset_top = -78.0; _flash.offset_bottom = -78.0 + _flash.size.y
	_flash_tween = create_tween().set_parallel(true)
	if Comfort.reduced_motion():   # the line stays where it is and only fades
		_flash.offset_top = -128.0; _flash.offset_bottom = -128.0 + _flash.size.y
	else:
		_flash_tween.tween_property(_flash, "offset_top", -128.0, 1.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_flash_tween.tween_property(_flash, "offset_bottom", -128.0 + _flash.size.y, 1.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tween.chain().tween_property(_flash, "modulate:a", 0.0, 0.35).set_delay(0.7)
	if kind == 1: Sfx.play("error", null, -6.0)

func _physics_process(_dt: float) -> void:
	var lc: LocalController = world.players.local if world != null and world.players != null else null
	hit = {}; verb = {}
	if lc == null or not lc.alive or Game.world != world: return
	var ex := lc.exclude_rids()
	hit = world.aim(lc.eye_pos(), lc.look_dir(), 7.0, Layers.WORLD | Layers.PROPS, ex)
	verb = verbs.verb_for(hit)
	if verb.is_empty(): verb = LbHints.verb(world, hit)   # signal blocks (blocklogic/)

func _process(dt: float) -> void:
	var lc: LocalController = world.players.local if world != null and world.players != null else null
	var live := lc != null and lc.alive and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Game.world == world
	var lines := _compose(lc) if live else {}
	var sig := str(lines)
	if sig != _shown:
		_shown = sig
		_apply(lines)
	var want := 1.0 if not lines.is_empty() else 0.0
	if not lines.is_empty(): _card.reset_size()
	_alpha = move_toward(_alpha, want, dt * FADE)
	_card.modulate.a = _alpha
	if not lines.is_empty(): _target = place(_card.size, _root.size, _thing_rect(lc), _kind_of(lines))
	if _first or Comfort.reduced_motion(): _at = _target; _first = false
	else: _at = _at.lerp(_target, minf(1.0, dt * SLIDE))
	_card.position = _at + Vector2(0.0, (1.0 - _alpha) * 8.0)
	var prog := verbs.carry.hold_progress if verbs != null else 0.0
	if prog > 0.0 or _ring.get_meta("p", 0.0) > 0.0:
		_ring.set_meta("p", prog); _ring.queue_redraw()

## "seated", "carrying" or "aimed": what the card is about, which decides where it may stand.
func _kind_of(lines: Dictionary) -> String:
	if lines.get("main", "") in ["Stand up", "Get out"]: return "seated"
	if verbs != null and (verbs.carry.carrying != 0 or verbs.carry.is_turning()): return "carrying"
	return "aimed"

## The screen rectangle of the thing the crosshair is on (a prop's box or a block's cube), an empty Rect2 when there is none.
func _thing_rect(lc: LocalController) -> Rect2:
	var cam := world.players.camera() if world != null and world.players != null else null
	if cam == null or hit.is_empty(): return Rect2()
	var box := AABB()
	match str(hit.get("kind", "")):
		"prop":
			var pr := world.props.get_prop(int(hit.ref))
			if pr == null or not is_instance_valid(pr): return Rect2()
			box = pr.global_transform * AABB(-pr.size * 0.5, pr.size)
		"block": box = AABB(Vector3(hit.cell), Vector3.ONE)
		_: return Rect2()
	return screen_rect(cam, box)

## Bounding rectangle on the screen of the eight corners of a world box; empty when a corner is behind the camera.
static func screen_rect(cam: Camera3D, box: AABB) -> Rect2:
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	for i in 8:
		var c := box.get_endpoint(i)
		if cam.is_position_behind(c): return Rect2()
		var q := cam.unproject_position(c)
		lo = lo.min(q); hi = hi.max(q)
	return Rect2(lo, hi - lo)

## Where the card (size `card`) goes on a screen of size `screen`, top left corner. `thing` is the screen rectangle of what it names.
## Seated: at the right edge, away from the driver in the middle of the picture. Carrying: low in the middle, under the carried thing.
## Aimed at something: beside it, below, above, to the right or to the left, whichever fits the screen and is nearest the crosshair; the
## card never covers the thing nor the crosshair. When the thing fills the screen the card goes where a hint line would, above the hotbar.
static func place(card: Vector2, screen: Vector2, thing: Rect2, kind: String) -> Vector2:
	var mid := screen * 0.5
	var low := Vector2(mid.x - card.x * 0.5, screen.y - BOTTOM_KEEP - card.y)
	if kind == "seated": return Vector2(screen.x - card.x - 28.0, screen.y * 0.62)
	if kind == "carrying" or thing.size == Vector2.ZERO: return low if kind == "carrying" else Vector2(mid.x - card.x * 0.5, mid.y + OFFSET_Y)
	var keep := Rect2(mid - Vector2(26, 26), Vector2(52, 52))   # the crosshair
	var avoid := thing.grow(GAP * 0.5)
	var cands: Array[Vector2] = [
		Vector2(mid.x - card.x * 0.5, thing.end.y + GAP), Vector2(mid.x - card.x * 0.5, thing.position.y - GAP - card.y),
		Vector2(thing.end.x + GAP, mid.y - card.y * 0.5), Vector2(thing.position.x - GAP - card.x, mid.y - card.y * 0.5),
		Vector2(thing.end.x + GAP, thing.position.y), Vector2(thing.end.x + GAP, thing.end.y - card.y),   # a thing too tall for a beside-place at the middle:
		Vector2(thing.position.x - GAP - card.x, thing.position.y), Vector2(thing.position.x - GAP - card.x, thing.end.y - card.y),   # the card at its top or its foot
		Vector2(thing.position.x, thing.end.y + GAP), Vector2(thing.end.x - card.x, thing.end.y + GAP)]
	var best := low; var best_d := INF
	var field := Rect2(Vector2(12, TOP_KEEP), screen - Vector2(24, TOP_KEEP + BOTTOM_KEEP * 0.55))
	for c in cands:
		var r := Rect2(c, card)
		if not field.encloses(r) or r.intersects(avoid) or r.intersects(keep): continue
		var d := (r.get_center() - mid).length()
		if d < best_d: best_d = d; best = c
	return best

## {key, main, noun, extra, dim}: the text for the current situation.
func _compose(lc: LocalController) -> Dictionary:
	var carry := verbs.carry
	var ek := key_text("use")
	if carry.carrying != 0:
		return {"key": ek, "main": "Put down", "noun": "", "extra": "%s  Throw   Release %s on a container to store it" % [key_text("primary"), ek], "dim": false}
	if carry.is_turning():
		return {"key": key_text("reload"), "main": "Turn", "noun": "Move the mouse", "extra": "%s  snaps to 45 degrees" % key_text("sprint"), "dim": false}
	if lc.seat != null and not lc.noclip:
		var wheel := "%s  Take the wheel" % key_text("reload") if world.vehicles != null and world.vehicles.can_take_wheel() else ""   # a passenger of a car nobody drives
		return {"key": ek, "main": "Get out" if Registry.prop(lc.seat.def_id).get("vehicle", false) else "Stand up", "noun": "", "extra": wheel, "dim": false}
	if verb.is_empty(): return {}
	var extra := ""
	for x: Dictionary in verb.get("extra", []):
		extra += ("%s%s  %s" % ["Hold " if x.get("hold", false) else "", x.get("key_text", ek), x.label]) + "    "
	return {"key": ek, "main": verb.label, "noun": verb.get("noun", ""), "extra": extra.strip_edges(), "dim": verb.get("dim", false), "why": verb.get("why", "")}

func _apply(l: Dictionary) -> void:
	if l.is_empty(): return
	_key.text = l.key
	_main.text = l.main if not l.get("dim", false) else l.get("why", l.main)
	var col: Color = BYTheme.MUTED if l.get("dim", false) else BYTheme.TEXT
	_main.add_theme_color_override("font_color", col)
	_pill.modulate = Color(1, 1, 1, 0.45) if l.get("dim", false) else Color.WHITE
	_noun.text = l.noun; _noun.visible = l.noun != ""
	_extra.text = l.extra; _extra.visible = l.extra != ""
	_ring.custom_minimum_size = Vector2.ZERO

func _draw_ring() -> void:
	var p: float = _ring.get_meta("p", 0.0)
	if p <= 0.0: return
	var r := Rect2(Vector2.ZERO, _pill.size)
	var c := _ring.size * 0.5
	_ring.draw_arc(c, maxf(r.size.x, r.size.y) * 0.62, -PI / 2.0, -PI / 2.0 + TAU * p, 40, BYTheme.AMBER, 4.0, true)
