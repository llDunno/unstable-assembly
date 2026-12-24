class_name AuthGuard
extends RefCounted
## Server side: counts wrong passwords (server password and admin password) per address and per identity, across
## reconnects. After FREE_TRIES wrong answers a key is locked out for LOCK_BASE seconds, doubling with every further
## failure up to LOCK_MAX. A right answer clears the keys it was given. Keys are strings like "ip:1.2.3.4" or "uid:...".
const FREE_TRIES := 5
const LOCK_BASE := 30.0
const LOCK_MAX := 3600.0
const FORGET_AFTER := 3600.0     ## a quiet key starts again from zero
const MAX_KEYS := 2000
var clock_offset := 0.0          ## tests move the clock forward with this
var _fails := {}                 ## key -> {n, until, last}

func now() -> float: return Time.get_ticks_msec() / 1000.0 + clock_offset

## Seconds until every given key may try again; 0 when none is locked.
func locked_for(keys: Array) -> float:
	var worst := 0.0
	for k: String in keys:
		if k != "" and _fails.has(k): worst = maxf(worst, float(_fails[k].until) - now())
	return maxf(worst, 0.0)

## A wrong answer. Returns the lock time (seconds) when a key is now locked, else 0.
func fail(keys: Array) -> float:
	var lock := 0.0
	var t := now()
	for k: String in keys:
		if k == "": continue
		var e: Dictionary = _fails.get(k, {"n": 0, "until": 0.0, "last": t})
		if t - float(e.last) > FORGET_AFTER and float(e.until) < t: e.n = 0
		e.n = int(e.n) + 1; e.last = t
		if e.n >= FREE_TRIES:
			e.until = t + minf(LOCK_BASE * pow(2.0, e.n - FREE_TRIES), LOCK_MAX)
			lock = maxf(lock, float(e.until) - t)
		_fails[k] = e
	_prune()
	return lock

func succeed(keys: Array) -> void:
	for k: String in keys: _fails.erase(k)

func _prune() -> void:
	if _fails.size() <= MAX_KEYS: return
	var t := now()
	for k: String in _fails.keys():
		if t - float(_fails[k].last) > FORGET_AFTER and float(_fails[k].until) < t: _fails.erase(k)
	while _fails.size() > MAX_KEYS: _fails.erase(_fails.keys()[0])

## The keys for one connection: its address and, once known, its identity, under a scope ("join" or "admin").
static func keys_for(scope: String, peer: int, uid := "") -> Array:
	var ip := Net.address_of(peer)
	return [scope + ":ip:" + ip if ip != "" else "", scope + ":uid:" + uid if uid != "" else ""]
