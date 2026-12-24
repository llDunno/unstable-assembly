class_name ZTune
extends RefCounted
## OWNER Z. The Barricade tuning table (data/barricade_tuning.json) and the formulas of docs/BARRICADE.md that use it.
## An instance holds a private copy, so a script (or a test) can change a key without touching other matches;
## `modified` turns true as soon as anything is changed.
const PATH := "res://data/barricade_tuning.json"
static var _base := {}
var v := {}
var modified := false

static func base() -> Dictionary:
	if _base.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary: _base = parsed
		else: push_error("Could not read " + PATH)
	return _base

func _init() -> void:
	v = base().duplicate(true)

func f(key: String) -> float: return float(v.get(key, 0.0))
func i(key: String) -> int: return int(v.get(key, 0))

func set_key(key: String, value: Variant) -> bool:
	if not v.has(key): return false
	v[key] = value; modified = true
	return true

## docs/BARRICADE.md section 1: zombies in a wave.
func wave_count(w: int, p: int) -> int:
	return roundi((f("count_base") + f("count_per_wave") * w) * (f("player_base") + f("player_per") * p))

func alive_cap(p: int) -> int: return mini(i("alive_base") + i("alive_per") * p, i("alive_max"))

## Hit points multiplier of wave w for p players (endless waves past `win_wave` add more).
func hp_mult(w: int, p: int, win_wave := 0) -> float:
	var m := (1.0 + f("hp_per_wave") * (w - 1)) * (1.0 + f("hp_per_player_over") * maxi(0, p - i("hp_over_players")))
	if win_wave > 0 and w > win_wave: m *= pow(1.0 + f("endless_hp_per_wave"), w - win_wave)
	return m

func beacon_hp(p: int) -> int: return i("beacon_hp_base") + i("beacon_hp_per") * p

func kind(k: String) -> Dictionary: return v.kinds.get(k, v.kinds.walker)

func zombie_hp(k: String, w: int, p: int, win_wave := 0) -> float:
	return float(kind(k).hp) * hp_mult(w, p, win_wave) * f("enemy_stat_scale")

func wrecker_hp(p: int, prime: bool) -> float:
	var wr: Dictionary = v.wrecker
	var base_hp := float(wr.hp) * (float(wr.hp_player_base) + float(wr.hp_player_per) * p)
	return base_hp * (float(wr.prime_hp_mult) if prime else float(wr.mini_hp_mult))

func gates_active(w: int) -> int: return i("gates_per_wave_late") if w >= i("late_wave") else i("gates_per_wave")

func sealed_extra(w: int) -> int: return i("sealed_penalty_base") + w / i("sealed_penalty_per_waves")

func income_cap(w: int) -> float: return f("income_cap_base") + f("income_cap_per") * w

func wave_pay(w: int) -> int: return i("wave_pay_base") + i("wave_pay_per") * w

func break_seconds(next_wave: int, solo: bool) -> float:
	for w in v.long_break_before: if int(w) == next_wave - 1: return f("long_break_s")
	return f("solo_break_s") if solo else f("break_s")

## Prop class of a mass: {name, hp, points, price}.
func prop_class(mass: float) -> Dictionary:
	for n: String in ["light", "medium", "heavy"]:
		var c: Dictionary = v.prop_classes[n]
		if mass < float(c.max_mass) or n == "heavy": return {"name": n, "hp": float(c.hp), "points": int(c.points), "price": int(c.price)}
	return {}

## The wave plan: how many of each kind. Walkers fill the rest; brutes floor(w/3) * ceil(p/4); climbers 10% from wave 5.
func wave_plan(w: int, p: int) -> Dictionary:
	var total := wave_count(w, p)
	var plan := {}
	var left := total
	var order := ["brute", "runner", "crawler", "climber"]
	for k: String in order:
		if w < int(v.mix_from[k]): continue
		var n := 0
		if k == "brute": n = (w / 3) * ceili(p / 4.0)
		else: n = roundi(total * float(v.mix[k]))
		n = mini(n, left)
		if n > 0: plan[k] = n; left -= n
	if left > 0: plan["walker"] = left
	return plan
