class_name ZEcon
extends RefCounted
## OWNER Z. Barricade money (docs/BARRICADE.md section 4): personal wallets, the per-wave income caps, the team pot.
## Pure data and arithmetic with no world access, so the balance simulation uses exactly the code the mode uses.
var tune: ZTune
var wallet := {}      ## peer -> float coins (fractions accumulate)
var contrib := {}     ## peer -> float contribution points (everything earned except the wave pay)
var by_cat := {}      ## peer -> {category: float earned over the whole match}
var capped := {}      ## peer -> {category: float earned this wave} for the capped categories
var pot := 0.0
var wave := 1

func _init(t: ZTune) -> void: tune = t

func join(peer: int, coins := -1.0) -> void:
	if wallet.has(peer): return
	wallet[peer] = tune.f("start_coins") if coins < 0.0 else coins
	contrib[peer] = 0.0; by_cat[peer] = {}; capped[peer] = {}

func leave(peer: int) -> void:
	wallet.erase(peer); contrib.erase(peer); by_cat.erase(peer); capped.erase(peer)

func coins(peer: int) -> int: return floori(wallet.get(peer, 0.0))

func new_wave(w: int) -> void:
	wave = w
	for p: int in capped: capped[p] = {}

## Add income. `cap_cat` ("absorb", "taken") limits that category to the per-wave cap. Returns what was paid.
func earn(peer: int, amount: float, cat: String, cap_cat := "") -> float:
	if not wallet.has(peer) or amount <= 0.0: return 0.0
	if cap_cat != "":
		var got: float = capped[peer].get(cap_cat, 0.0)
		amount = minf(amount, maxf(0.0, tune.income_cap(wave) - got))
		if amount <= 0.0: return 0.0
		capped[peer][cap_cat] = got + amount
	wallet[peer] += amount
	contrib[peer] += amount
	by_cat[peer][cat] = by_cat[peer].get(cat, 0.0) + amount
	pot += amount * tune.f("pot_share")
	return amount

## The wave pay is not contribution and does not feed the pot.
func pay_wave(peer: int, w: int) -> void:
	if wallet.has(peer): wallet[peer] += tune.wave_pay(w)

func can_afford(peer: int, price: int) -> bool: return wallet.has(peer) and wallet[peer] >= price

func spend(peer: int, price: int) -> bool:
	if not can_afford(peer, price): return false
	wallet[peer] -= price
	return true

func refund(peer: int, coins_back: float) -> void:
	if wallet.has(peer): wallet[peer] += coins_back

func spend_pot(price: int) -> bool:
	if pot < price: return false
	pot -= price
	return true

func total_contrib() -> float:
	var s := 0.0
	for v: float in contrib.values(): s += v
	return s
