class_name ZWaves
extends RefCounted
## OWNER Z. The shared wave director of the survival modes: holds the zombies of one wave as a queue, releases them in
## small bursts while fewer than `cap` are alive, and knows when the wave is over. The mode decides what a queue entry is
## ({kind, hp, speed, damage, pos, target: "point" | "players", point}) and where it appears.
var world: World
var queue: Array[Dictionary] = []
var cap := 16
var total := 0
var spawned := 0
var killed := 0
var age := 0.0
var mine := {}            ## nid -> true, the zombies of this wave that are alive
var _gap := 0.0
var _burst := 3
var _gap_s := 0.5
var enraged := false
var enrage_mult := 1.5
var on_spawn: Callable    ## fn(npc: Npc, entry: Dictionary)

func _init(w: World, burst := 3, gap_s := 0.5) -> void:
	world = w; _burst = burst; _gap_s = gap_s

func begin(entries: Array[Dictionary], alive_cap: int) -> void:
	queue = entries.duplicate()
	queue.shuffle()
	cap = alive_cap; total = queue.size(); spawned = 0; killed = 0; age = 0.0; _gap = 0.5; enraged = false

func clear() -> void:
	queue.clear(); mine.clear(); total = 0; spawned = 0; killed = 0

## Zombies still to beat: waiting plus alive.
func remaining() -> int: return queue.size() + mine.size()
func done() -> bool: return queue.is_empty() and mine.is_empty()

func npc_died(n: Npc) -> bool:
	if not mine.has(n.nid): return false
	mine.erase(n.nid); killed += 1
	return true

func tick(dt: float) -> void:
	age += dt
	_gap -= dt
	if queue.is_empty() or _gap > 0.0: return
	_gap = _gap_s
	var made := 0
	while made < _burst and not queue.is_empty() and mine.size() < cap:
		var e: Dictionary = queue.pop_back()
		var opts := {"hp": e.hp, "speed": e.speed, "damage": e.damage, "breaks": true, "target": e.get("target", "point"), "point": e.get("point", Vector3.ZERO)}
		var n := world.npcs.spawn(e.kind, e.pos, opts)
		if n == null:
			queue.append(e); _gap = 1.0   # the manager is full: try again later
			return
		n.meta["struct"] = e.get("struct", 20.0)
		n.meta["base_speed"] = n.speed
		n.meta["entry"] = e
		mine[n.nid] = true; spawned += 1; made += 1
		if on_spawn.is_valid(): on_spawn.call(n, e)

## After the soft cap the rest enrage: faster by `enrage_mult`.
func enrage() -> void:
	if enraged: return
	enraged = true
	for n: Npc in world.npcs.list():
		if mine.has(n.nid):
			n.speed *= enrage_mult; n.meta["base_speed"] = float(n.meta.get("base_speed", n.speed)) * enrage_mult
	for e in queue: e["speed"] = float(e.speed) * enrage_mult
