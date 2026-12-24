class_name SimView
extends Node3D
## Client side of the simulation: flames and light of burning cells, falling cubes, splashes and shards, the screen
## effect under water. Everything here is cosmetic; nothing reads it back. Not created on a dedicated server.
var sim: CellSim
var fire: FireView
var fall: FallView
var fx: SimFx
var under: UnderwaterView
var queue: Array = []              ## [kind, payload] of messages not drawn yet

func _ready() -> void:
	fire = FireView.new(); fire.name = "Fire"; fire.world = sim.world; add_child(fire)
	fall = FallView.new(); fall.name = "Falling"; fall.world = sim.world; add_child(fall)
	fx = SimFx.new(); fx.name = "Fx"; fx.world = sim.world; add_child(fx)
	under = UnderwaterView.new(); under.name = "Under"; under.world = sim.world; add_child(under)
	add_child(sim.electric.view)

func _exit_tree() -> void:
	WaterLook.clear_cache(); FireView.clear_cache(); SimFx.clear_cache(); FallView.clear_cache(); ElectricView.clear_cache()

## Draws queued messages, at most 3 ms per frame; the rest waits for the next one.
func _process(_dt: float) -> void:
	if queue.is_empty(): return
	var t0 := Time.get_ticks_usec()
	while not queue.is_empty() and Time.get_ticks_usec() - t0 < 3000:
		var e: Array = queue.pop_front()
		var d: Array = e[1]
		match e[0]:
			"fall": fall.start(d[0], d[1], d[2], d[3])
			"fire": fire.apply(d[0], d[1])
			"burn": fire.set_burning(d[0], d[1])
			"shards": fx.shards(d[0])
			"water": fx.water(d[0], d[1])
