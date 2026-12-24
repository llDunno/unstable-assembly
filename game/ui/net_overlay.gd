class_name NetOverlay
extends PanelContainer
## F3: fps, frame time, ping, players, props, memory.
var _label := UIKit.label("", 18, Color.WHITE)
var _t := 0.0

func _init() -> void:
	theme_type_variation = "Hud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_child(_label)
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 10)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	position.y += 120

func _process(dt: float) -> void:
	_t -= dt
	if not visible or _t > 0.0: return
	_t = 0.25
	var me := Game.me()
	var props := 0
	if Game.world and Game.world.props: props = Game.world.props.props.size()
	var sim_line := Game.world.sim.load_text() if Game.world and Game.world.sim else ""
	var deb: String = Game.world.debris.load_text() if Game.world and Game.world.debris else ""
	if deb != "": sim_line += "\n" + deb
	if Net.is_server() and Game.world and Game.world.factory: sim_line += ("\n" + Game.world.factory.anchors.load_text()).rstrip("\n")
	_label.text = sim_line + "\n%d FPS   %.1f ms\nping %s   players %d\nprops %d   objects %d\nvideo mem %.0f MB   mem %.0f MB\n%s" % [
		Engine.get_frames_per_second(), 1000.0 / maxf(1.0, Engine.get_frames_per_second()),
		"host" if Net.is_server() else (str(me.ping) + " ms" if me else "-"), Game.players.size(), props,
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, "listen server" if Net.is_server() else "client"]
