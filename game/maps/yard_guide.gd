class_name YardGuide
extends Node
## Server side of the Yard: three one-sentence goals that complete by doing (docs/LOOP_AND_CLIPS.md A6), and the
## suggestions at minute 6 (a solo Sky Stack par run, offered on a Screen next to a Button at the spawn) and minute 9
## (host this world for a friend: the same screen runs the router check when the player presses its button).
## Clients show the goals through YardPrompts (ui/yard_prompts.gd), message YARD.
const YARD := 248            ## server -> client [json bytes] {done: [bool x3], texts: [..]}
const GOALS := ["Fire the catapult", "Blow a hole in the brick shed", "Weld two things and drive them off the ramp"]   ## in rising order; the miswired door is no job: it has its own sign (the Wiring lesson shows how)
const SHED_HOLE := 5         ## wall blocks of the shed gone (by a blast, a gun or the remover) that make "a hole": a grenade thrown from the patch takes 7 to 11
const TIP_SKYSTACK := 360.0
const TIP_HOST := 540.0
const LAND_X := 86.0         ## a car beyond this x has left the ramp
var tags := {}
var done: Array[bool] = [false, false, false]
var _t := 0.0
var _sent := ""
var _every := 0.0
var _push_t := 0.0
var _tip := 0
var _board_screen := 0
var _board_button := 0
var _asked_reach := false

func _ready() -> void:
	set_physics_process(Net.is_server())

func _lm() -> LogicManager: return (get_parent() as World).logic

func w_voxels() -> VoxelWorld: return (get_parent() as World).voxels

func _gadget(tag: String) -> Gadget: return _lm().gadgets.get(tags.get(tag, 0))

func _physics_process(dt: float) -> void:
	_t += dt; _every += dt
	if _every >= 0.25:
		_every = 0.0
		_check()
		_tips()
		_board_buttons()
	_push_t += dt
	if _push_t >= 2.0: _push_t = 0.0; _push(true)   # late joiners catch up

func _check() -> void:
	var before := done.duplicate()
	var piston := _gadget("piston")
	if piston != null and float(piston.ins.get("Extend", 0.0)) > 0.5: done[0] = true
	if not done[1] and Yard.shed_wall_cells(w_voxels()) <= Yard.SHED_WALL_FULL - SHED_HOLE: done[1] = true
	var w: World = get_parent()
	var car: Prop = w.props.get_prop(tags.get("car", 0))
	if car != null and car.global_position.x > LAND_X and w.constraints.connected_props(car.pid).size() > 1: done[2] = true
	if before != done: _push(true)

func _push(force := false) -> void:
	var n := done.count(true)   # the hint names the spawn menu once: the banner no longer does (modes/sandbox.gd)
	var s := JSON.stringify({"done": done, "goals": GOALS, "hint": "%d of %d done  -  {spawn_menu} opens the spawn menu" % [n, GOALS.size()] if n < GOALS.size() else ""})
	if s == _sent and not force: return
	_sent = s
	Net.broadcast(YARD, [s.to_utf8_buffer()])

## Minute 6 and 9: build the offer on a pedestal at the spawn.
func _tips() -> void:
	if _tip == 0 and _t >= TIP_SKYSTACK * Config.rule_scale:
		_tip = 1
		_build_board()
		_screen_text("Sky Stack par run\n2:30, par %.1f m\nPress the button" % 6.0)
		Game.announce("Ready for a challenge? A Sky Stack run is waiting at the spawn.", Color(1.0, 0.85, 0.4), 4.0)
	elif _tip == 1 and _t >= TIP_HOST * Config.rule_scale:
		_tip = 2
		if _board_screen == 0: _build_board()
		_screen_text("Host this world for a friend\nPress the button to check\nwhether they can reach you")
		Game.announce("Want a friend to join? Press the button at the spawn.", Color(1.0, 0.85, 0.4), 4.0)

func _build_board() -> void:
	if _board_screen != 0: return
	var w: World = get_parent()
	var at := _board_at(w)
	# A world that was saved and continued has the board already (props are saved with the world): use it, do not build a second one on top.
	var ped := _prop_at("proto_primitive_cube_small", at)
	var old_scr := _prop_at("gadget_screen", at + Vector3(0, 1.5, 0.0)); var old_btn := _prop_at("gadget_button", at + BUTTON_OFFSET)
	if old_btn == null: old_btn = _prop_at("gadget_button", at + OLD_BUTTON)
	if ped == null: ped = w.props.spawn("proto_primitive_cube_small", MapUtil.prop_xf("proto_primitive_cube_small", at), 0, true)
	var scr := old_scr if old_scr != null else w.props.spawn("gadget_screen", MapUtil.prop_xf("gadget_screen", at + Vector3(0, 1.5, 0.0), 0.0), 0, true)
	var btn := old_btn if old_btn != null else w.props.spawn("gadget_button", MapUtil.prop_xf("gadget_button", at + BUTTON_OFFSET, 0.0), 0, true)
	if ped != null and scr != null and btn != null: _board_screen = scr.pid; _board_button = btn.pid

## Where the offer stands: west of the spawn ring. The records sign settles east of it (RecordBoard takes the first free spot around the middle, east first), so
## the offer used to stand in front of it. A world saved with the offer at its old place (5.5 m east) keeps it there: it is found, not built twice.
const BOARD_OFFSET := Vector3(-6.5, 0.0, 1.0)
const OLD_OFFSET := Vector3(5.5, 0.0, 0.0)
const BUTTON_OFFSET := Vector3(1.7, 1.5, 0.0)   ## beside the text, not in front of it (it stood 0.9 m in front of the screen and hid the middle of the last line from the front)
const OLD_BUTTON := Vector3(0.0, 1.5, 0.9)      ## where a saved board of an earlier build has it
func _board_at(w: World) -> Vector3:
	var spot: Vector3 = w.map.board_spot()
	if _prop_at("gadget_screen", spot + OLD_OFFSET + Vector3(0, 1.5, 0.0)) != null: return spot + OLD_OFFSET
	return spot + BOARD_OFFSET

## A prop of this kind within half a metre of a place (the saved board of an earlier visit), or null.
func _prop_at(id: String, base: Vector3) -> Prop:
	var spot := MapUtil.prop_xf(id, base).origin
	for p: Prop in (get_parent() as World).props.props.values():
		if p.def_id == id and p.global_position.distance_to(spot) < 0.6: return p
	return null

func _screen_text(text: String) -> void:
	var g: Gadget = _lm().gadgets.get(_board_screen)
	if g != null: _lm().deliver(g, "Text", text, "string", 0)

var _btn_was := 0.0
func _board_buttons() -> void:
	var g: Gadget = _lm().gadgets.get(_board_button)
	if g == null: return
	var v := float(g.outs.get("Out", 0.0))
	if v > 0.5 and _btn_was <= 0.5: _pressed()
	_btn_was = v

func _pressed() -> void:
	if _tip == 1:
		if Game.players.size() > 1:
			_screen_text("A solo run is for when\nyou are alone.\nTry /mode skystack"); return
		Game.services.system_message("Starting a solo Sky Stack run.")
		Game.switch_session.call_deferred("stackpads", "skystack")
	elif _tip == 2 and not _asked_reach:
		_asked_reach = true
		Game.services.start_reach_check()
		Game.services.join_info_changed.connect(_reach_update)
		_reach_update()

func _reach_update() -> void:
	_screen_text(share_text())

## What the sign says to a friend: the address while no relay is configured (a short code could not work), else the join code.
static func share_text() -> String:
	return "%s  %s\n%s" % [JoinShare.word().capitalize(), JoinShare.text(), JoinShare.note()]
