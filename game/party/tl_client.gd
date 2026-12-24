class_name TlClient
extends Node
## Team V5, Time Loop Co-op, client: receives the recordings, owns the ghost drawing and the HUD, turns the two actions into votes.
## `loop_skip` ends the loop now, `loop_clear` restarts the room; both are rebindable (player/extra_input.gd) and the HUD boxes can be tapped.
var mode: TimeLoopMode
var ghosts: TlGhosts

static func attach(m: TimeLoopMode) -> void:
	var c := TlClient.new(); c.mode = m; c.name = "TlClient"
	m.world.add_child(c)

func _ready() -> void:
	Net.on_client(PartyMsg.TL_GHOSTS, _on_ghosts)
	if PUtil.no_visuals(): return
	ghosts = TlGhosts.new(); ghosts.name = "Ghosts"; mode.world.add_child(ghosts)
	var marks := TlMarks.new(); marks.name = "Marks"; marks.mode = mode; mode.world.add_child(marks)
	var h := TlHud.new(); h.mode = mode; h.name = "TlHud"; add_child(h)

func _on_ghosts(d: Array) -> void:
	if mode.world == null or d[0] != mode.world.session: return
	mode.client_loop = int(d[1]); mode.client_rows = d[3]
	if ghosts != null: ghosts.set_ghosts(d[3], float(d[2]))

func _unhandled_input(e: InputEvent) -> void:
	if Engine.has_meta("ui_modal") and bool(Engine.get_meta("ui_modal")): return
	if e.is_action_pressed("loop_skip"): mode.ask("skip")
	elif e.is_action_pressed("loop_clear"): mode.ask("clear")
