class_name MatterHurt
extends RefCounted
## What props do to players that is not a throw: a cactus pricks whoever touches it (DEPTH item 245, 2 hit points a second), a vehicle
## that loses more than CRASH_MIN m/s in one step hurts the people inside it (item 251): (loss - 8) x 3, at most 60, and throws sparks.
## Both go through Combat.damage, so the mode and the host decide whether they hurt (Sandbox: only with sandbox_damage). Server only.
const PRICK := 2
const PRICK_GAP := 1.0
const CRASH_MIN := 8.0
const CRASH_PER := 3.0
const CRASH_CAP := 60
const CRASH_GAP := 0.5
const STEP := 0.5

var m: PropMatter
var _cacti := {}             ## pid -> true
var _pricked := {}           ## peer -> clock of the last prick
var _crash := {}             ## vehicle pid -> clock of the last crash
var _t := 0.0
var _clock := 0.0

func _init(matter: PropMatter) -> void: m = matter

func note(p: Prop) -> void:
	if "cactus" in p.def_id.split("_"): _cacti[p.pid] = true
	else: _cacti.erase(p.pid)

func forget(pid: int) -> void: _cacti.erase(pid); _crash.erase(pid)

func player_left(peer: int) -> void: _pricked.erase(peer)

## Every physics step with the slow step's time passed in `dt`.
func step(dt: float) -> void:
	_clock += dt; _t += dt
	if _t < STEP or _cacti.is_empty(): return
	_t = 0.0
	for pl: PlayerInfo in Game.players.values():
		if not pl.ready or not pl.alive or pl.noclip or pl.vehicle != 0: continue
		if _clock - float(_pricked.get(pl.id, -9.0)) < PRICK_GAP: continue
		for pid: int in _cacti:
			var c: Prop = m.world.props.get_prop(pid)
			if c == null or not m.live(c) or not _touches(c, pl): continue
			_pricked[pl.id] = _clock
			var away := (pl.position - c.global_position) * Vector3(1, 0, 1)
			m.world.combat.damage(pl, PRICK, null, "cactus", away.normalized() if away.length() > 0.01 else Vector3.ZERO)
			break

## True when the body of `pl` (three points up its height, 0.35 m wide) touches the box of cactus `c`.
func _touches(c: Prop, pl: PlayerInfo) -> bool:
	var box := AABB(-c.size * 0.5, c.size).grow(0.45)
	for h: float in [0.2, 0.9, 1.5]:
		if box.has_point(c.to_local(pl.position + Vector3.UP * h)): return true
	return false

## A prop lost `dv` m/s in a step: when it is a vehicle with people in it, they are hurt.
func crash(p: Prop, dv: float) -> void:
	if dv <= CRASH_MIN or not p.def.get("vehicle", false): return
	if _clock - float(_crash.get(p.pid, -9.0)) < CRASH_GAP: return
	var hurt := false
	var amount := mini(CRASH_CAP, roundi((dv - CRASH_MIN) * CRASH_PER))
	for pl: PlayerInfo in Game.players.values():
		if pl.vehicle != p.pid or not pl.alive: continue
		hurt = true
		m.world.combat.damage(pl, amount, Game.players.get(p.last_toucher), "crash", Vector3.ZERO)
	if hurt or dv > CRASH_MIN * 1.5:
		_crash[p.pid] = _clock
		m.cut_effect(p.global_position, true)
