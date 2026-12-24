class_name FactoryClient
extends Node
## Client side of the factory: steps the belt rule at the server's rate (the listen host's sim is the server's own), draws belts and items
## (BeltView), the machine lights (MachineView), the belt collision, the build tool and the machine panel. Created by FactoryManager on every
## client, including a listen host.
const FAR := 90.0

var fm: FactoryManager
var belts: BeltView
var panel: MachinePanel
var handler: FactoryHandler
var _acc := 0.0
var _views := {}
var _near_t := 0.0
var _outline: AnchorOutline

func setup(m: FactoryManager) -> void:
	fm = m
	if not Net.is_dedicated():
		belts = BeltView.new(); belts.name = "Belts"; add_child(belts); belts.setup(fm)
		panel = MachinePanel.new(); panel.name = "Panel"; add_child(panel); panel.setup(fm)
		handler = FactoryHandler.new(); handler.fm = fm; handler.world = fm.world
		fm.world.add_handler(handler)
		fm.world.handlers.erase(handler); fm.world.handlers.push_front(handler)
		fm.world.props.prop_added.connect(_on_prop)
		fm.world.props.prop_removed.connect(func(p: Prop) -> void: _views.erase(p.pid))
		for p: Prop in fm.world.props.props.values(): _on_prop(p)
		if not Net.is_server(): fm.sim.active_fn = _near

func _on_prop(p: Prop) -> void:
	if not p.def.get("factory", false) or _views.has(p.pid): return
	var v := MachineView.new(); v.name = "MachineView"
	p.add_child(v); v.setup(fm, p, str(p.def.machine))
	_views[p.pid] = v

## The outline of an Anchor's area, parented to the world.
static func make_outline(world: World) -> AnchorOutline:
	var o := AnchorOutline.new()
	o.build(float(world.factory.zone_px if not Net.is_server() else world.factory.anchors.zone_size()), float(world.voxels.size.y))
	world.add_child(o)
	return o

func _process(_dt: float) -> void:
	if fm.world.players == null or Net.is_dedicated(): return
	var aim: Dictionary = fm.world.players.local_aim()
	var hit: Dictionary = aim.get("hit", {}) if not aim.is_empty() else {}
	var p: Prop = fm.world.props.get_prop(int(hit.get("ref", 0))) if hit.get("kind", "") == "prop" else null
	if p != null and str(p.def.get("machine", "")) == "anchor" and float(hit.get("dist", 99.0)) < 14.0:
		if _outline == null: _outline = make_outline(fm.world)
		var st := 1
		var v: Array = fm.world.logic.vis.get(p.pid, [])
		if v.size() > FactoryKinds.ANCHOR_STATE: st = clampi(int(v[FactoryKinds.ANCHOR_STATE]), 0, 3)
		_outline.show_at(Vector3i(p.global_position.floor()), 0.0, AnchorOutline.COLORS[st])
	elif _outline != null: _outline.visible = false

func _near(cell: Vector3i) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return true
	var c := cam.global_position
	return absf(cell.x - c.x) < FAR and absf(cell.z - c.z) < FAR

func _physics_process(dt: float) -> void:
	if Net.is_server(): return   # the host's world steps its own sim
	_acc += dt
	var n := 0
	while _acc >= BeltSim.STEP and n < 3:
		_acc -= BeltSim.STEP; n += 1
		fm.sim.step()
	if n == 3: _acc = 0.0
	_near_t += dt
	if _near_t >= 1.0:
		_near_t = 0.0; fm.sim.refresh_active()

func open_panel(pid: int, info: Dictionary) -> void:
	if panel != null: panel.show_info(pid, info)
