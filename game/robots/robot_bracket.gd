class_name RobotBracket
extends RefCounted
## OWNER P3. A single-elimination bracket. Competitors are small integers (entry ids). Byes go to the first seeds. Rounds are
## lists of matches {a, b, winner}; a = -1 or b = -1 is a bye, which is decided at once.
var rounds: Array = []       ## Array of Array of {a, b, winner}
var name := ""

static func make(ids: Array, label := "") -> RobotBracket:
	var br := RobotBracket.new()
	br.name = label
	var n := 2
	while n < ids.size(): n *= 2
	var slots: Array = ids.duplicate()
	# byes go to the first seeds: slots are laid out so that seed i meets the last seeds in round one
	var order := _seed_order(n)
	var first: Array = []
	for i in n / 2:
		var a: int = order[i * 2]; var b: int = order[i * 2 + 1]
		first.append({"a": slots[a] if a < slots.size() else -1, "b": slots[b] if b < slots.size() else -1, "winner": -2})
	br.rounds.append(first)
	var m := n / 4
	while m >= 1:
		var r: Array = []
		for i in m: r.append({"a": -2, "b": -2, "winner": -2})
		br.rounds.append(r); m /= 2
	br._advance()
	return br

## Seed positions of a bracket of n slots so that strong seeds meet late (1 v n, 2 v n-1 ...).
static func _seed_order(n: int) -> Array:
	var order := [0]
	var size := 1
	while size < n:
		var next: Array = []
		for s: int in order:
			next.append(s); next.append(size * 2 - 1 - s)
		order = next; size *= 2
	return order

## Settles byes and fills the next round with the winners.
func _advance() -> void:
	for r in rounds.size():
		for i in rounds[r].size():
			var m: Dictionary = rounds[r][i]
			if r > 0:
				var prev: Array = rounds[r - 1]
				m.a = prev[i * 2].winner; m.b = prev[i * 2 + 1].winner
			if m.winner == -2:
				if m.a == -1 and m.b >= 0: m.winner = m.b
				elif m.b == -1 and m.a >= 0: m.winner = m.a
				elif m.a == -1 and m.b == -1: m.winner = -1

## The next match that can be fought: both competitors known, no winner. Empty when there is none.
func next_match() -> Dictionary:
	for r in rounds.size():
		for i in rounds[r].size():
			var m: Dictionary = rounds[r][i]
			if m.winner == -2 and m.a >= 0 and m.b >= 0: return {"round": r, "index": i, "a": m.a, "b": m.b}
	return {}

func report(round_: int, index: int, winner: int) -> void:
	var m: Dictionary = rounds[round_][index]
	if winner != m.a and winner != m.b: return
	m.winner = winner
	_advance()

func champion() -> int:
	var last: Dictionary = rounds[-1][0]
	return int(last.winner) if last.winner >= 0 else -1

func is_done() -> bool: return rounds[-1][0].winner != -2

func round_name(r: int) -> String:
	var left := rounds.size() - r
	match left:
		1: return "Final"
		2: return "Semi-final"
		3: return "Quarter-final"
	return "Round %d" % (r + 1)

## For clients: rounds of [a, b, winner] with -1 for "nobody" and -2 for "not decided".
func to_state() -> Array:
	var out: Array = []
	for r: Array in rounds: out.append(r.map(func(m: Dictionary) -> Array: return [m.a, m.b, m.winner]))
	return out
