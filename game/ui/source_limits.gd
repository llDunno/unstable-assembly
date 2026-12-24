class_name SourceLimits
extends RefCounted
## Per-source rate limits and distance caps (docs/DEPTH.md item 280): sixteen players with a horn, a speaker gadget and
## a ping key each must not be able to drown the others. A source is whatever makes the noise: a peer, a vehicle pid, a
## speaker pid. `take` is a token bucket per kind and source, `in_range` the distance cap of the kind. Server side only;
## pure data, so it runs on a dedicated server and in tests (pass `now` to control the clock).
const KINDS := {
	"horn": {"rate": 4.0, "burst": 3.0, "range": 90.0},
	"ping": {"rate": 1.0, "burst": 1.0, "range": IMsg.PING_RANGE},
	"speaker": {"rate": 6.0, "burst": 6.0, "range": 80.0},
	"flash": {"rate": 3.0, "burst": 3.0, "range": 200.0},
	"emote": {"rate": 1.5, "burst": 3.0, "range": 200.0},
}
const MAX_BUCKETS := 512

var _buckets := {}   ## "kind|source" -> [tokens, last time]

func _now() -> float: return Time.get_ticks_msec() / 1000.0

## True when `source` may make a `kind` sound or marker now; spends one token.
func take(kind: String, source: int, now := -1.0) -> bool:
	var k: Dictionary = KINDS.get(kind, {})
	if k.is_empty(): return false
	if now < 0.0: now = _now()
	var key := "%s|%d" % [kind, source]
	if _buckets.size() > MAX_BUCKETS: _prune(now)
	var t: Array = _buckets.get_or_add(key, [float(k.burst), now])
	t[0] = minf(float(k.burst), float(t[0]) + (now - float(t[1])) * float(k.rate)); t[1] = now
	if float(t[0]) < 1.0: return false
	t[0] = float(t[0]) - 1.0
	return true

## True when a listener at `listener` is inside the distance cap of `kind` for a source at `source`.
func in_range(kind: String, source: Vector3, listener: Vector3) -> bool:
	var k: Dictionary = KINDS.get(kind, {})
	return not k.is_empty() and source.distance_to(listener) <= float(k.range)

## Forget everything about a source (a player left, a prop was removed).
func forget(source: int) -> void:
	for key: String in _buckets.keys():
		if key.ends_with("|%d" % source): _buckets.erase(key)

func _prune(now: float) -> void:
	for key: String in _buckets.keys():
		if now - float((_buckets[key] as Array)[1]) > 30.0: _buckets.erase(key)
