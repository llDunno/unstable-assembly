class_name SVerify
extends RefCounted
## OWNER S. Server side re-simulation of a submitted input log. Feed it a few ticks per frame with run(); when done() the
## result says whether the log reaches the gate (stage log) or the finish (map log) and in how many ticks.
const MAX_POS_ERR := 0.05

var kind := 0
var stage := 0
var peer := 0
var uid := ""
var name := ""
var claim_ticks := 0
var claim_pos := Vector3.ZERO
var packed := PackedByteArray()
var log := PackedByteArray()
var sim: SSim
var i := 0
var ok := false
var ticks := 0
var why := ""
var _done := false

func _init(c: SCourse, k: int, st: int, lg: PackedByteArray) -> void:
	kind = k; stage = st; log = lg
	sim = SSim.new(c, 0 if k == 0 else st)

func done() -> bool: return _done

## Simulates up to `budget` ticks.
func run(budget: int) -> void:
	var n := SLog.count(log)
	var end := mini(n, i + budget)
	while i < end and not _done:
		var ev := sim.tick(SLog.keys_at(log, i), SLog.yaw_q_at(log, i))
		i += 1
		for e in ev:
			if kind == 0 and e.k == SSim.FINISH: _finish(int(e.map_ticks), i == n)
			elif kind == 1 and e.stage == stage and (e.k == SSim.GATE or e.k == SSim.FINISH): _finish(int(e.stage_ticks), i == n)
			if _done: return
	if i >= n and not _done:
		_done = true; why = "the log never reaches the %s" % ("finish" if kind == 0 else "gate")

func _finish(t: int, last: bool) -> void:
	_done = true; ticks = t
	if not last: why = "extra inputs after the finish"; return
	if sim.st.pos.distance_to(claim_pos) > MAX_POS_ERR and kind == 0:
		why = "end position differs by %.2f m" % sim.st.pos.distance_to(claim_pos); return
	if absi(t - claim_ticks) > 1: why = "time differs: claimed %d, replay %d" % [claim_ticks, t]; return
	ok = true
