class_name InterfaceClient
extends Node
## Client part of the interface layer, created by `world.ping` on everything that is not a dedicated server. Builds the 2D
## views on a canvas layer below the menus (markers, chat bubbles, notices, the Alt panel), the 3D flashlights, plays horns
## on their vehicles, gives every body a Footsteps node, hides name tags behind cover, and turns the actions of
## ExtraInput into requests. All input goes through InputMap actions; the mouse must be captured (no menu open).
const HORN_REACH := 100.0
var world: World
var voices: Voices
var tags: TagCover
var notices: NoticeView
var inspect: InspectView
var ping_view: PingView
var chat_heads: ChatHeads
var flash: FlashView
var headlights: HeadlightView
var badges: StateBadges
var captions: Captions
var wheel: EmoteWheel
var spectate: Spectate
var _layer := CanvasLayer.new()
var _root := Control.new()
var _horn_down := false
var _last_ping := -10.0
var _attach_t := 0.0
var _horns := {}   ## vehicle pid -> true while its horn loop (Sfx key horn_<pid>) sounds

func _ready() -> void:
	voices = Voices.new(); add_child(voices)
	tags = TagCover.new(); tags.world = world; add_child(tags)
	flash = FlashView.new(); flash.world = world; add_child(flash)
	headlights = HeadlightView.new(); headlights.world = world; headlights.lights = world.ping.headlights; add_child(headlights)
	_layer.layer = 9
	add_child(_layer)
	_root.theme = BYTheme.build()
	UIKit.full_rect(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_root)
	ping_view = PingView.new(); ping_view.world = world; ping_view.voices = voices
	chat_heads = ChatHeads.new(); chat_heads.world = world; chat_heads.tags = tags
	notices = NoticeView.new(); notices.world = world
	inspect = InspectView.new(); inspect.world = world
	badges = StateBadges.new(); badges.world = world
	captions = Captions.new(); captions.world = world
	wheel = EmoteWheel.new(); wheel.world = world
	spectate = Spectate.new(); spectate.world = world
	for v: Control in [ping_view, chat_heads, inspect, notices, badges, captions, spectate, wheel]: _root.add_child(v)

## True while the local player is in the game with the mouse captured (no menu, chat or overlay open).
func playing() -> bool:
	var l := world.players.local
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and l != null and l.alive and Game.is_ready(Net.my_id())

func _process(dt: float) -> void:
	_attach_t -= dt
	if _attach_t <= 0.0:
		_attach_t = 0.5
		_attach_footsteps()
	_horn_views()
	badges.visible = not wheel.visible; captions.visible = not wheel.visible   # the wheel is drawn over nothing else
	if not playing():
		if _horn_down: _horn_down = false; world.ping.horns.press(false)
		return
	if Input.is_action_just_pressed("ping"): ping_here()
	if Input.is_action_just_pressed("flashlight"): world.ping.lights.request(not world.ping.lights.is_on(Net.my_id()))
	if Input.is_action_just_pressed("pick"): PickItem.pick(world)
	if Input.is_action_just_pressed("headlights") and world.vehicles.my_pid() != 0 and world.vehicles.my_seat() == 0:
		world.ping.headlights.request(not world.ping.headlights.is_on(world.vehicles.my_pid()))
	if Input.is_action_just_pressed("emote") and wheel.can_open():
		if world.players.local != null and world.players.local.can_emote(): wheel.open()
		else: world.ping.local_notice("You cannot emote right now")
	var driving: bool = world.vehicles.my_pid() != 0 and world.vehicles.my_seat() == 0
	var want := driving and Input.is_action_pressed("horn")
	if want != _horn_down:
		_horn_down = want
		world.ping.horns.press(want)

## Point at what the crosshair rests on (at most once a second).
func ping_here() -> void:
	var hit: Dictionary = (world.players.local_aim() as Dictionary).get("hit", {})
	var now := Time.get_ticks_msec() / 1000.0
	if hit.is_empty():
		world.ping.local_notice("Nothing to point at there"); return
	if now - _last_ping < 1.0:
		world.ping.local_notice("Wait a moment before pinging again"); return
	_last_ping = now
	world.ping.request(hit.pos)

# --- footsteps -------------------------------------------------------------------------------------------------------

## Every body that walks gets one Footsteps child (the local controller, each remote player).
func _attach_footsteps() -> void:
	var bodies: Array[Node] = []
	if world.players.local != null: bodies.append(world.players.local)
	for peer: int in Game.players.keys():
		if peer != Net.my_id() and world.players.node_of(peer) != null: bodies.append(world.players.node_of(peer))
	for b: Node in bodies:
		if b.get_node_or_null("Footsteps") == null:
			var f := Footsteps.new(); f.name = "Footsteps"; f.world = world; f.voices = voices
			b.add_child(f)

# --- horns -------------------------------------------------------------------------------------------------------------

## One looping voice per sounding horn, on its vehicle so it moves with it.
func _horn_views() -> void:
	var on: Dictionary = world.ping.horns.playing
	for pid: int in _horns.keys():
		var prop := world.props.get_prop(pid)
		if not on.has(pid) or prop == null or not Sfx.has_loop("horn_%d" % pid):
			Sfx.stop_loop("horn_%d" % pid, 0.12); _horns.erase(pid)
		else: Sfx.set_loop("horn_%d" % pid, 2.0, 1.0 + 0.045 * float(pid % 5 - 2), prop.global_position)   # the horn rides with the vehicle
	for pid: int in on.keys():
		if _horns.has(pid): continue
		var prop := world.props.get_prop(pid)
		if prop == null: continue
		# the recorded two-tone horn (assets/sounds/horn_loop.wav, whole cycles), pooled and capped with the other loops of Sfx
		if Sfx.start_loop("horn_%d" % pid, "horn_loop", prop.global_position, 2.0, 1.0 + 0.045 * float(pid % 5 - 2), 14.0, HORN_REACH) != null:
			SoundTable.heard("horn", prop.global_position)
			_horns[pid] = true
