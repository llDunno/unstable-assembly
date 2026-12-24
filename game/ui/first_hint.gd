class_name FirstHint
extends PanelContainer
## First launch only: ONE line of help at a time, four steps that follow what the player does (docs/POLISH_PLAN.md 5.1, 7):
## 1 grab something with the physgun (also names Esc), 2 carry it and let go, 3 the car, 4 the grenade at the brick shed (only while the hotbar
## has a grenade, only while the player is out of the car, gone with the first throw or when the shed has its hole). Every key is read from the real bindings (the
## text changes when the player rebinds). A step ends when the player did it, or after STEP_MAX seconds so it never nags; the whole
## line is gone after MAX_SECONDS. The goal list of the Yard (YardPrompts) takes the corner when this is done.
## It also keeps the sandbox hotbar choice between visits (the item in hand when the player left comes back on Continue; the physgun
## when there is none): see _on_loadout and _remember.
signal done
const MAX_SECONDS := 120.0
const STEP_MAX := [45.0, 12.0, 25.0, 60.0]   ## seconds a step may wait: grab, carry, car, grenade (counted only while its line is up)
const SETTLE := 6.0                    ## seconds after the first loadout in which the item in hand is chosen for the player
const REMEMBER_AFTER := 1.5            ## the choice is written to the settings when it has stayed this long (the wheel does not write per tick)
var _label: Label
var _live := false
var _t := 0.0
var _step := 0
var _step_t := 0.0
var _held := false
var _waiting := false   ## the last line is due but the player sits in the car: nothing is shown until they climb out
var _settle := -1.0   ## seconds since the first loadout of this session (-1: none yet); a loadout inside the window decides the item in hand
var _own := false     ## the player picked a slot themselves
var _cur := -1        ## the slot we put in hand
var _want := ""
var _want_t := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	theme_type_variation = "Hud"   # sits in the card slot of the GameScreen: under the mode banner, clear of the tool in hand
	_label = UIKit.label("", 24, BYTheme.TEXT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_label)
	Game.hotbar_changed.connect(_on_loadout)
	Game.selected_changed.connect(_remember)
	Game.session_started.connect(func() -> void: _settle = -1.0; _own = false; _cur = -1)

## The first sentence, with the keys the player really has.
static func text() -> String:
	return step_text(0)

static func step_text(i: int) -> String:
	var verb := "Click" if HoldToggle.is_toggle("grab") else "Hold"
	var pg := Game.hotbar.find("tool:physgun")
	if i < 2 and pg >= 0 and Game.item() != "tool:physgun":   # something else in hand: the click would throw or break, so name the physgun first
		return YardPrompts.keys("Press %s for the physgun, then %s {primary}." % [KeyNames.action("slot_%d" % (pg + 1)), verb.to_lower()])
	match i:
		0: return YardPrompts.keys("%s {primary} to grab a crate.  {menu}: menu" % verb)   # short: one row at 1280 wide (tests/p2y_hint.gd)
		1: return YardPrompts.keys("Move to carry.  %s {primary} to drop." % ("Click" if verb == "Click" else "Let go of"))
		2: return YardPrompts.keys("Now the car: walk up to it and press {use} to drive.")
		_:
			var slot := Game.hotbar.find("weapon:grenade")
			if slot < 0: return ""   # nothing to throw: no line (an old hotbar, or the player moved it away)
			if Game.item() == "weapon:grenade": return YardPrompts.keys("{primary} throws it. Aim low at the shed.")
			return YardPrompts.keys("Press %s for the grenade. Hit the brick shed on the left." % KeyNames.action("slot_%d" % (slot + 1)))

func begin() -> void:
	_t = 0.0; _step = 0; _step_t = 0.0; _held = false; _waiting = false; _live = true; visible = true
	_label.text = step_text(0)
	if GameScreen.current != null: GameScreen.current.fit(_label)
	modulate.a = 1.0

func is_live() -> bool: return _live

## A line is on screen (not just due): the goal list gives way to it.
func line_up() -> bool: return _live and not _waiting

## Still on screen (live, or fading out).
func showing() -> bool: return _live or modulate.a > 0.01

## The session ended: gone at once.
func end() -> void:
	_live = false; modulate.a = 0.0

func _process(dt: float) -> void:
	if _settle >= 0.0: _settle += dt
	if _want != "":   # the settings are written once the choice has rested, not on every wheel tick
		_want_t += dt
		if _want_t >= REMEMBER_AFTER: Config.set_setting("last_item", _want); _want = ""
	if not _live: return
	var w: World = Game.world
	var holding := w != null and w.tools != null and w.tools.local_hold != 0
	var seated := w != null and w.players != null and w.players.local != null and w.players.local.seat != null
	_t += dt
	if _step < 3 or not _waiting: _step_t += dt
	if _step < 3 and seated:   # in the car: the line has done its work; the last one waits until they climb out
		_goto_last(); return
	if _step < 3 and _t > MAX_SECONDS: _goto_last(); return
	if _step == 3:
		_waiting = seated
		modulate.a = 0.0 if _waiting else 1.0
		if _waiting: return
		var shed := w != null and w.has_node("YardGuide") and bool((w.get_node("YardGuide") as YardGuide).done[1])
		var thrown: bool = Game.item() == "weapon:grenade" and Input.is_action_just_pressed("primary") and not Engine.get_meta("ui_modal", false)
		if shed or thrown or _step_t > float(STEP_MAX[3]) or FirstHint.step_text(3) == "": _finish(); return
		_label.text = step_text(3)
		if GameScreen.current != null: GameScreen.current.fit(_label)
		return
	var next := _step
	match _step:
		0: if holding: next = 1
		1:
			if holding: _held = true
			elif _held and _step_t > 1.0: next = 2   # let go: on to the car
		_: pass
	if _step_t > float(STEP_MAX[_step]):
		if _step >= 2: _goto_last(); return
		next = 2 if _step == 0 else _step + 1   # nothing was ever grabbed: "Move to carry" would be untrue, go on to the car
	if next != _step:
		_step = next; _step_t = 0.0; _held = holding
		Sfx.play("hover", null, -3.0)   # a quiet tick: the next thing
	_label.text = step_text(_step)   # follows a rebind at once
	if GameScreen.current != null: GameScreen.current.fit(_label)

## After the car: the grenade line when there is a grenade to throw and the shed is still whole, else the help is done.
func _goto_last() -> void:
	var w: World = Game.world
	var shed := w != null and w.has_node("YardGuide") and bool((w.get_node("YardGuide") as YardGuide).done[1])
	if shed or step_text(3) == "": _finish(); return
	_step = 3; _step_t = 0.0; _waiting = false
	Sfx.play("hover", null, -3.0)

func _finish() -> void:
	_live = false
	create_tween().tween_property(self, "modulate:a", 0.0, 0.6)
	done.emit()

# --- the hotbar choice between visits ---------------------------------------------------------------
## The loadout of a sandbox arrives: the item that was in hand last time comes back (the physgun when it is gone or never chosen). A first
## launch has none, and the interface picks the physgun for it anyway. Only in the Sandbox (other modes give their own loadout), and only
## until the player picks a slot themselves: a lesson's kit follows the Sandbox's loadout a moment later and is sorted out the same way.
func _on_loadout() -> void:
	if not _sandbox(): return
	for it: Variant in Game.hotbar:
		if str(it) != "": _settle = maxf(_settle, 0.0)
	if _settle < 0.0 or _settle > SETTLE or _own: return
	var last := str(Config.setting("last_item", ""))
	var slot := Game.hotbar.find(last) if last != "" else -1   # (find("") would answer the first empty slot)
	if slot < 0: slot = Game.hotbar.find("tool:physgun")
	if slot < 0 or Lessons.is_lesson_map(Game.map_id): slot = 0   # a lesson's kit lists the tool it starts with first
	_cur = slot
	if slot != Game.selected: Game.select(slot)

func _remember(slot: int) -> void:
	if not _sandbox() or _settle < 0.0: return
	if _settle <= SETTLE and not _own:
		if slot == _cur: return   # ours, or the loadout asking for the slot again
		_own = true
	var it := str(Game.hotbar[slot])
	if it != "" and it != str(Config.setting("last_item", "")): _want = it; _want_t = 0.0

func _sandbox() -> bool: return Game.world != null and Game.world.mode != null and Game.world.mode.id == "sandbox"
