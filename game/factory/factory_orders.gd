class_name FactoryOrders
extends RefCounted
## Orders and contracts (docs/FACTORY.md section 6). The board posts three orders at a time, sized by the players online to the power 0.7, each with
## a deadline; any player can post a contract (goods wanted, marks paid, deadline). Marks are a currency of this world only, kept by player identity.
## Delivery is physical: goods reach an order board by belt, hopper or crate, and a player presses Deliver on an order. System orders pay the player who
## delivers; a contract pays the deliverer from the poster's escrow and the goods wait for the poster in `claims` to collect at a board. Server only.
const OPEN_ORDERS := 3
const ORDER_SECS := 1200.0
const MAX_CONTRACTS := 30
const MAX_PER_PLAYER := 5
const START_MARKS := 100
const MAX_N := 500
const MAX_REWARD := 10000

var fm: FactoryManager
var open: Array[Dictionary] = []   ## {id, contract, item, n, got, reward, paid, left, by (key), by_name}
var marks := {}                    ## player key -> marks
var claims := {}                   ## player key -> {item -> count}
var names := {}                    ## player key -> last name seen
var next_id := 1
var delivered_total := 0
var _t := 0.0
var _values := {}
var _rng := RandomNumberGenerator.new()

func _init(m: FactoryManager) -> void:
	fm = m
	_rng.randomize()

static func key_of(p: PlayerInfo) -> String: return p.uid if p.uid != "" else "name:" + p.name

func balance_of(key: String) -> int:
	if not marks.has(key): marks[key] = START_MARKS
	return int(marks[key])

func balance(p: PlayerInfo) -> int:
	names[key_of(p)] = p.name
	return balance_of(key_of(p))

func _pay(key: String, n: int) -> void: marks[key] = balance_of(key) + n

# --- what things are worth ---------------------------------------------------------------------------------------------------------

## Marks per unit: raw items 1, made items the sum of their ingredients plus a little for the time. Cached.
func value_of(item: String, depth := 0) -> float:
	if _values.has(item): return _values[item]
	var v := 1.0
	if depth < 6:
		for r: Dictionary in Recipes.recipes.values():
			if (r.out as Dictionary).has(item):
				var sum := float(r.time) * 0.15
				for i: String in r["in"]: sum += value_of(i, depth + 1) * float(r["in"][i])
				v = sum / float(r.out[item])
				break
	_values[item] = v
	return v

func reward_for(item: String, n: int) -> int: return maxi(1, ceili(float(n) * value_of(item) * 1.5))

## Items the board can ask for: everything a recipe makes.
func catalogue() -> Array[String]:
	var out: Array[String] = []
	for id: String in Recipes.recipes:
		for o: String in Recipes.recipes[id].out: if o not in out and FactoryItems.has(o): out.append(o)
	return out

func players_online() -> int:
	var n := 0
	for p: PlayerInfo in Game.players.values():
		if p.ready and (p.id != 1 or not Net.is_dedicated()): n += 1
	return maxi(1, n)

func order_size(item: String, players := 0) -> int:
	var base := clampf(round(60.0 / value_of(item)), 4.0, 40.0)
	return maxi(1, roundi(base * pow(float(players if players > 0 else players_online()), 0.7)))

# --- the board ------------------------------------------------------------------------------------------------------------------------

## True while some order or contract still wants this item (a board only takes what is asked for).
func wants(item: String) -> bool:
	for o: Dictionary in open: if o.item == item and int(o.got) < int(o.n): return true
	return false

func boards() -> int:
	var n := 0
	for m: FMachine in fm.machines.values(): if m.logic == "board": n += 1
	return n

func _new_order() -> void:
	var pool := catalogue()
	if pool.is_empty(): return
	var have := {}
	for o: Dictionary in open: if not o.contract: have[o.item] = true
	var fresh: Array[String] = []
	for i in pool: if not have.has(i): fresh.append(i)
	if fresh.is_empty(): fresh = pool
	var item: String = fresh[_rng.randi() % fresh.size()]
	var n := order_size(item)
	open.append({"id": next_id, "contract": false, "item": item, "n": n, "got": 0, "reward": reward_for(item, n), "paid": 0, "left": ORDER_SECS, "by": "", "by_name": "Board"})
	next_id += 1

## Once a second: counts the deadlines down, refunds what ran out, posts new orders while a board stands.
func tick(dt: float) -> void:
	_t += dt
	if _t < 1.0: return
	var step := _t
	_t = 0.0
	var i := open.size() - 1
	while i >= 0:
		var o: Dictionary = open[i]
		o.left = float(o.left) - step
		if float(o.left) <= 0.0:
			_close(o, "ran out of time")
			open.remove_at(i)
		i -= 1
	if boards() > 0:
		var sys := 0
		for o: Dictionary in open: if not o.contract: sys += 1
		while sys < OPEN_ORDERS: _new_order(); sys += 1

func _close(o: Dictionary, why: String) -> void:
	if o.contract:
		var back := int(o.reward) - int(o.paid)
		if back > 0: _pay(str(o.by), back)
		var p := _player_of(str(o.by))
		if p != null: fm.world.ping.notify(p.id, "Your contract for %d %s %s: %d marks returned" % [int(o.n), FactoryItems.name_of(o.item), why, back])

func _player_of(key: String) -> PlayerInfo:
	for p: PlayerInfo in Game.players.values(): if key_of(p) == key: return p
	return null

func order_by_id(id: int) -> Dictionary:
	for o: Dictionary in open: if int(o.id) == id: return o
	return {}

## A player presses Deliver at a board: what the board holds of the item goes to the order, the player is paid.
func deliver(p: PlayerInfo, id: int, board: FMachine) -> String:
	var o := order_by_id(id)
	if o.is_empty(): return "That order is gone"
	var item: String = o.item
	var have := int(board.inbuf.get(item, 0))
	var take := mini(have, int(o.n) - int(o.got))
	if take <= 0: return "The board holds no %s yet" % FactoryItems.name_of(item).to_lower()
	board._take(board.inbuf, item, take)
	o.got = int(o.got) + take
	var done := int(o.got) >= int(o.n)
	var pay := int(o.reward) - int(o.paid) if done else int(floor(float(o.reward) * float(o.got) / float(o.n))) - int(o.paid)
	o.paid = int(o.paid) + pay
	delivered_total += take
	names[key_of(p)] = p.name
	_pay(key_of(p), pay)
	if o.contract:
		var c: Dictionary = claims.get_or_add(str(o.by), {})
		c[item] = int(c.get(item, 0)) + take
		var buyer := _player_of(str(o.by))
		if buyer != null and buyer.id != p.id:
			fm.world.ping.notify(buyer.id, "%s delivered %d %s for your contract" % [p.name, take, FactoryItems.name_of(item)])
	if done: open.erase(o)
	return "Delivered %d %s, %d marks" % [take, FactoryItems.name_of(item), pay]

## Posts a contract: the reward leaves the poster's marks and waits in the order.
func post(p: PlayerInfo, item: String, n: int, reward: int, minutes: int) -> String:
	if not FactoryItems.has(item): return "Unknown item"
	if n < 1 or n > MAX_N or reward < 1 or reward > MAX_REWARD or minutes < 1 or minutes > 180: return "That contract is out of range"
	var mine := 0
	var all := 0
	for o: Dictionary in open:
		if o.contract:
			all += 1
			if o.by == key_of(p): mine += 1
	if all >= MAX_CONTRACTS: return "The board is full of contracts"
	if mine >= MAX_PER_PLAYER: return "You already have %d open contracts" % MAX_PER_PLAYER
	if balance(p) < reward: return "You have only %d marks" % balance(p)
	_pay(key_of(p), -reward)
	open.append({"id": next_id, "contract": true, "item": item, "n": n, "got": 0, "reward": reward, "paid": 0, "left": float(minutes) * 60.0, "by": key_of(p), "by_name": p.name})
	next_id += 1
	return "Contract posted: %d %s for %d marks" % [n, FactoryItems.name_of(item), reward]

func cancel(p: PlayerInfo, id: int, is_admin: bool) -> String:
	var o := order_by_id(id)
	if o.is_empty() or not o.contract: return "That contract is gone"
	if o.by != key_of(p) and not is_admin: return "Only the poster can cancel it"
	_close(o, "was cancelled")
	open.erase(o)
	return "Contract cancelled, %d marks returned" % (int(o.reward) - int(o.paid))

## Crates of goods bought through contracts leave the board at the board.
func collect(p: PlayerInfo, item: String, board: FMachine) -> String:
	var c: Dictionary = claims.get(key_of(p), {})
	var n := int(c.get(item, 0))
	if n <= 0: return "Nothing to collect"
	var pr := fm.world.props.get_prop(board.pid)
	if pr == null: return ""
	var made := fm.spill({item: mini(n, FactoryItems.crate_size)}, pr.global_position + Vector3(0, 0.9, 0), p.id)
	if int(made.crates) + int(made.heaps) == 0: return "No room for crates"
	var got := mini(n, FactoryItems.crate_size)
	if got >= n: c.erase(item)
	else: c[item] = n - got
	return "%d %s collected" % [got, FactoryItems.name_of(item)]

# --- reading ------------------------------------------------------------------------------------------------------------------------------

## The list a panel or a chip shows: id, contract, item, n, got, reward, secs left (rounded to 5), by, mine.
func list(for_key := "") -> Array:
	var out: Array = []
	for o: Dictionary in open:
		out.append({"id": o.id, "contract": o.contract, "item": o.item, "n": o.n, "got": o.got, "reward": int(o.reward) - int(o.paid), "secs": int(ceil(float(o.left) / 5.0)) * 5,
			"by": o.by_name, "mine": for_key != "" and o.by == for_key})
	return out

func claims_of(key: String) -> Dictionary: return (claims.get(key, {}) as Dictionary).duplicate()

# --- saving ---------------------------------------------------------------------------------------------------------------------------------

func save() -> Dictionary:
	return {"open": open.duplicate(true), "marks": marks.duplicate(), "claims": claims.duplicate(true), "names": names.duplicate(), "next": next_id, "done": delivered_total}

func load_data(d: Dictionary) -> void:
	open.clear()
	for o: Variant in d.get("open", []):
		if o is Dictionary and FactoryItems.has(str(o.get("item", ""))):
			var e := {"id": int(o.get("id", 0)), "contract": bool(o.get("contract", false)), "item": str(o.item), "n": maxi(1, int(o.get("n", 1))), "got": maxi(0, int(o.get("got", 0))),
				"reward": maxi(0, int(o.get("reward", 0))), "paid": maxi(0, int(o.get("paid", 0))), "left": float(o.get("left", 60.0)), "by": str(o.get("by", "")), "by_name": str(o.get("by_name", "Board"))}
			open.append(e)
	for pair: Array in [["marks", marks], ["claims", claims], ["names", names]]:
		var src: Variant = d.get(pair[0], {})
		if src is Dictionary: for k: String in src: (pair[1] as Dictionary)[k] = src[k] if pair[0] != "marks" else int(src[k])
	next_id = maxi(next_id, int(d.get("next", 1)))
	delivered_total = int(d.get("done", 0))
