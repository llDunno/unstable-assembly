class_name SurfLab
extends Node
## OWNER S. The Sandbox ramp lab: holds the course program everybody edits, replicates it, and draws it. The "tool:ramp" item
## (SurfLabTool) edits it; a test run in Slipstream is one key away. Attached to a world by SurfLab.attach(); it costs nothing
## until somebody places a piece.
const MAX_EDITS_PER_SEC := 5.0

var world: World
var program := SLab.new_program()
var tool: SurfLabTool
var root: Node3D
var _synced := {}
var _last_send := 0.0

static func attach(w: World) -> void:
	if w.get_node_or_null("SurfLab") != null: return
	var n := SurfLab.new(); n.name = "SurfLab"; n.world = w
	w.add_child(n)

func _ready() -> void:
	Net.on_server(SurfMsg.LAB, _sv_edit, [Proto.BYTES], 8.0)
	Net.on_client(SurfMsg.LAB_SYNC, _cl_sync)
	if not Net.is_dedicated():
		tool = SurfLabTool.new(); tool.lab = self; tool.world = world
		world.add_handler(tool)
	if Net.is_server(): Game.player_changed.connect(_on_player)

# --- editing --------------------------------------------------------------------------------------
## Client: ask for `prog` to become the shared program.
func request(prog: Dictionary) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_send < 1.0 / MAX_EDITS_PER_SEC: return
	_last_send = now
	Net.to_server(SurfMsg.LAB, [SLab.encode(prog)])

func _sv_edit(peer: int, d: Array) -> void:
	var prog := SLab.decode(d[0])
	if prog.is_empty(): return
	var p: PlayerInfo = Game.players.get(peer)
	if p != null: print("[lab] %s edits: %d items" % [p.name, prog.items.size()])
	program = prog
	_apply()
	Net.broadcast(SurfMsg.LAB_SYNC, [d[0]])

func _cl_sync(d: Array) -> void:
	if Net.is_server(): return          # the host already applied it in _sv_edit
	var prog := SLab.decode(d[0])
	if prog.is_empty(): return
	program = prog
	_apply()

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _synced.has(p.id) or p.id == 1: return
	_synced[p.id] = true
	if not (program.items as Array).is_empty(): Net.send(p.id, SurfMsg.LAB_SYNC, [SLab.encode(program)])

func _apply() -> void:
	if is_instance_valid(root): root.queue_free()
	var c := SLab.display_course(program)
	root = null
	if c != null:
		c.accent = Color(0.55, 0.9, 0.5)
		root = SCourseView.build(world, c, false)
		root.name = "LabCourse"
	if tool != null: tool.changed()

## The course the program finishes (stages that end in a gate), for a test run.
func playable() -> SCourse: return SLab.build(program)
