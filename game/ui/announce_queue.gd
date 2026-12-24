class_name AnnounceQueue
extends RefCounted
## The rules of the big centre message, with no nodes in it so a test can run them with a made-up clock. ONE message is up at a
## time. Each has a priority (0 flavour, 1 normal, 2 important: a round starts or ends, 3 must be seen). The same text, or the
## same key, is one message: it is not shown twice in a row and not queued twice. A message that waited longer than its priority
## allows is stale and dropped. A better message pushes the one on screen away; when others wait, the one on screen is shortened.
const WAIT := [1.5, 3.0, 6.0, 10.0]   ## seconds a message of priority 0..3 may wait before it is stale
const MAX_QUEUE := 4
const GAP := 0.18                     ## pause between two messages
const MIN_HOLD := 0.9                 ## a message is never shorter than this
var current := {}                     ## {text, color, secs, prio, key, born, shown, until}
var queue: Array[Dictionary] = []
var _gap_until := 0.0
var dropped := 0                      ## stale or crowded out, for tests

## A new message. `now` is the clock in seconds.
func push(text: String, color: Color, secs: float, prio: int, now: float, key := "") -> void:
	if text.strip_edges() == "": return
	prio = clampi(prio, 0, 3)
	var e := {"text": text, "color": color, "secs": maxf(0.3, secs), "prio": prio, "key": key, "born": now}
	if not current.is_empty() and _same(current, e):
		current.until = maxf(float(current.until), now + minf(float(e.secs), 1.0))   # the same line again: it stays a moment longer, it does not replay
		return
	for i in queue.size():
		if _same(queue[i], e): e.born = queue[i].born; queue[i] = e; return   # merged into the waiting one
	queue.append(e)
	while queue.size() > MAX_QUEUE:
		var worst := 0
		for i in queue.size(): if int(queue[i].prio) < int(queue[worst].prio): worst = i
		queue.remove_at(worst); dropped += 1
	if not current.is_empty():
		if prio >= 2 and prio > int(current.prio): current.until = now   # a more important message takes the place now
		else: current.until = minf(float(current.until), float(current.shown) + maxf(MIN_HOLD, float(current.secs) * 0.6))

static func _same(a: Dictionary, b: Dictionary) -> bool:
	return str(a.text) == str(b.text) or (str(a.key) != "" and str(a.key) == str(b.key))

## Advances the clock. Returns "show" when a new message just went up, "hide" when the one on screen ended and nothing follows,
## "" otherwise (read `current` for the text).
func tick(now: float) -> String:
	var kept: Array[Dictionary] = []
	for e in queue:
		if now - float(e.born) > float(WAIT[int(e.prio)]): dropped += 1
		else: kept.append(e)
	queue = kept
	var ended := false
	if not current.is_empty() and now >= float(current.until):
		current = {}; _gap_until = now + GAP; ended = true
	if current.is_empty() and not queue.is_empty() and now >= _gap_until:
		var best := 0
		for i in queue.size(): if int(queue[i].prio) > int(queue[best].prio): best = i   # the first of the highest priority
		current = queue[best]; queue.remove_at(best)
		current.shown = now
		var hold := float(current.secs) if queue.is_empty() else maxf(MIN_HOLD, float(current.secs) * 0.6)
		current.until = now + hold
		return "show"
	return "hide" if ended and current.is_empty() else ""

## True while nothing is up and nothing waits.
func idle() -> bool: return current.is_empty() and queue.is_empty()

func clear() -> void: current = {}; queue.clear()
