class_name RaceCircuit
extends RaceMode
## Team P2. Contraption Circuit: build a car, then race laps on a closed track (option race_laps, default 3). First across the line
## after the last lap wins; the others have FINISH_WINDOW seconds after the first finisher. Best lap and the winner's time are records.
func title() -> String: return "Contraption Circuit"
func description() -> String: return "Build a car from a chassis and parts, then race laps around the circuit. Checkpoints, splits, records."
func variant() -> String: return "circuit"
func laps() -> int: return int(Config.sv("race_laps", 3))
func play_seconds() -> float: return 120.0 + 75.0 * float(laps())
func _go_text() -> String: return "Race: %d lap%s" % [laps(), "" if laps() == 1 else "s"]

func _on_lap(p: PlayerInfo, r: Dictionary, _t: float) -> void:
	if int(r.lap) >= laps(): _finish(p, race_t + float(r.pen))

func _records(_ms: Array) -> void:
	if solo and not _is_finished(_ms[0]): return
	submit_best("race_lap", "best_lap")
	var winner: PlayerInfo = _ms[0]
	if _is_finished(winner): Game.services.submit_record("race_total", [winner], float(rs(winner).fin))
