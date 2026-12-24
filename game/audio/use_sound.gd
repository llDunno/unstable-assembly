class_name UseSound
extends Node
## Client listener (a child of the Sfx autoload): the small sounds of choosing and sitting that no handler plays. Choosing a slot of the hotbar
## ticks (a tool with its own click, a block or prop with a lighter one; guns have their own equip sound), pitched by slot. Sitting down
## or getting up goes by the replicated seat of the local player: a vehicle has its door, a chair the soft knock of its own material.
## Pressing E with something under the crosshair answers at once (a tick; a lower one when the prompt is dimmed), before the server's answer.
const GAP := 120               ## msec: two choices closer than this make one sound
var _last_item := ""
var _last_ms := 0
var _seat := 0
var _hooked := false

func _process(_dt: float) -> void:
	if not _hooked:
		if Game == null or not Game.has_signal("selected_changed"): return
		Game.selected_changed.connect(_on_select); _hooked = true
		_last_item = Game.item()
	var w: World = Game.world
	var lc: LocalController = w.players.local if w != null and w.players != null else null
	var seat := lc.seat_pid if lc != null else 0
	if seat == _seat: return
	if w == null or w.props == null: _seat = seat; return   # the session is gone (left, kicked, connection lost) while seated: nothing to look up
	var prop: Prop = w.props.get_prop(seat if seat != 0 else _seat)
	if prop != null and is_instance_valid(prop):
		if bool(prop.def.get("vehicle", false)): Sfx.play("veh_enter" if seat != 0 else "veh_exit")
		else: MatSound.play("hit", prop.mat, prop.global_position, 0.5 if seat != 0 else 0.3, maxf(prop.mass, 8.0))
	_seat = seat

## E went down with something under the crosshair: the answer is a tick now, whatever the server does later.
func _input(ev: InputEvent) -> void:
	if not ev.is_action_pressed("use") or ev.is_echo() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return
	var w: World = Game.world
	if w == null or w.verbs == null or w.verbs.prompt == null: return
	var v: Dictionary = w.verbs.prompt.verb
	if v.is_empty():   # the prompt reads the ray once per physics frame (a prop that just stopped, a turn this frame): ask the same ray now
		var lc: LocalController = w.players.local if w.players != null else null
		if lc == null or not lc.alive: return
		v = w.verbs.verb_for(w.aim(lc.eye_pos(), lc.look_dir(), 7.0, Layers.WORLD | Layers.PROPS, lc.exclude_rids()))
		if v.is_empty(): return
	var dim := bool(v.get("dim", false))
	var fb: ToolFeedback = w.tools.feedback if w.tools != null else null
	if dim or fb == null: Sfx.play("deny" if dim else "toggle", null, -3.0, 0.8 if dim else 1.3)
	else: fb.sound.play("toggle", "use", 1.3, -3.0)   # toggle.ogg is 8 ms long: with the soft ring-out of the tool cues it is long enough to be heard, and to be seen by the response gate

func _on_select(slot: int) -> void:
	var item := Game.item()
	var now := Time.get_ticks_msec()
	if item == "" or item == _last_item or now - _last_ms < GAP: _last_item = item; return
	_last_item = item; _last_ms = now
	if item.begins_with("weapon:"): return   # the gun plays its own equip sound
	var pitch := 0.92 + 0.03 * float(slot)
	if item.begins_with("tool:"): Sfx.play("tool", null, 0.0, pitch)
	else: Sfx.play("toggle", null, -4.0, pitch)
