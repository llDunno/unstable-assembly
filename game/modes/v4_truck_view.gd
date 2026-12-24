class_name V4TruckView
extends Node3D
## Client side of Barricade's Rolling Fortress: a small line under the wave banner (rolling or halted, metres travelled) and the sounds of the truck
## (a horn when it sets off, a thump for every pothole). The truck itself, the Beacon on it and the props on its deck are ordinary props and the
## Beacon of ZView; this only reads state.bar.truck.
var mode: Node
var _root: Control
var _scr: GameScreen
var _panel: PanelContainer
var _label: Label
var _truck := {}

func _ready() -> void:
	name = "V4TruckView"
	Net.on_client(V4Msg.TRUCK, _cl_truck)
	Game.mode_state_changed.connect(_on_state)
	if PUtil.no_visuals(): return
	_root = PUtil.ui_layer(self)
	_scr = GameScreen.current
	if _scr == null: _scr = GameScreen.new(); _root.add_child(_scr)   # no interface (a headless test): a private screen
	_panel = UIKit.panel("Hud"); _panel.mouse_filter = Control.MOUSE_FILTER_IGNORE; _panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_scr.adopt("right", _panel)   # the right rail, under the kill feed
	_label = UIKit.label("", 20, BYTheme.AMBER, "Display"); _panel.add_child(_label)
	_panel.visible = false
	if not Game.mode_state.is_empty(): _on_state(Game.mode_state)

func _exit_tree() -> void:
	Net.on_client(V4Msg.TRUCK, func(_d: Array): pass)
	if _panel != null and is_instance_valid(_panel): _panel.queue_free()

func _cl_truck(d: Array) -> void:
	if Net.is_server() or mode == null or mode.world == null or d[0] != mode.world.session: return
	match d[1]:
		"jolt": Sfx.play("impact", d[2], -2.0)
		"go": Sfx.play("horn", d[2], -2.0)

func _on_state(s: Dictionary) -> void:
	_truck = (s.get("bar", {}) as Dictionary).get("truck", {})
	if _panel == null: return
	_panel.visible = not _truck.is_empty()
	if _truck.is_empty(): return
	_label.text = "FORTRESS  %s\n%d m on the road" % ["rolling %.1f m/s" % _truck.speed if _truck.moving else "halted", _truck.travelled]
