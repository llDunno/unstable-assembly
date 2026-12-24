class_name FactoryLedger
extends RefCounted
## Production statistics for the monitor panel and the chip calls (docs/FACTORY.md section 6, "Records"): per item what the whole factory makes and
## uses a minute (from the machines' own measured rates), what sits in storage, how the machines are doing, the power nets and a history of the
## output. Server only; computed when asked.
const HIST_EVERY := 10.0
const HIST_LEN := 60

var fm: FactoryManager
var hist: Array[float] = []        ## total items made a minute, every HIST_EVERY seconds, oldest first
var _t := 0.0
var best_rate := 0.0               ## the highest total output seen

func _init(m: FactoryManager) -> void: fm = m

## Machines whose output counts as production (the others only move things).
static func makes(m: FMachine) -> bool: return m.logic == "drill" or m.logic == "recipe"

func total_rate() -> float:
	var r := 0.0
	for m: FMachine in fm.machines.values(): if makes(m): r += m.rate_out_total()
	return r

func tick(dt: float) -> void:
	_t += dt
	if _t < HIST_EVERY: return
	_t = 0.0
	var r := total_rate()
	best_rate = maxf(best_rate, r)
	hist.append(snappedf(r, 0.1))
	if hist.size() > HIST_LEN: hist.remove_at(0)

## Items in every store (bins, silos) and vehicle cargo.
func stock() -> Dictionary:
	var s := {}
	for m: FMachine in fm.machines.values():
		if m.logic == "store": for i: String in m.outbuf: s[i] = int(s.get(i, 0)) + int(m.outbuf[i])
	for pid: int in fm.cargo.cargo: for i: String in fm.cargo.cargo[pid]: s[i] = int(s.get(i, 0)) + int(fm.cargo.cargo[pid][i])
	return s

## Everything the monitor panel shows.
func report() -> Dictionary:
	var made := {}
	var used := {}
	var states := {"working": 0, "idle": 0, "off": 0, "power": 0, "full": 0, "input": 0, "fuel": 0, "other": 0}
	var count := 0
	for m: FMachine in fm.machines.values():
		if m.logic in ["pylon", "monitor", "board"]: continue
		count += 1
		if makes(m) or m.logic == "generator":
			for i: String in m.rate_out: made[i] = float(made.get(i, 0.0)) + float(m.rate_out[i])
			if m.logic == "recipe":   # what the finished products took: ingredients waiting in a buffer are not used yet
				for o: String in m.rate_out:
					for r: Dictionary in Recipes.for_machine(m.kind):
						if not (r.out as Dictionary).has(o): continue
						for i: String in r["in"]: used[i] = float(used.get(i, 0.0)) + float(m.rate_out[o]) / float(r.out[o]) * float(r["in"][i])
						break
		if not m.enabled: states.off += 1
		elif m.problem == FMachine.P_POWER: states.power += 1
		elif m.problem == FMachine.P_FULL: states.full += 1
		elif m.problem == FMachine.P_INPUT: states.input += 1
		elif m.problem == FMachine.P_FUEL: states.fuel += 1
		elif m.problem != 0: states.other += 1
		elif m.working: states.working += 1
		else: states.idle += 1
	var st := stock()
	var rows: Array = []
	var seen := {}
	for d: Dictionary in [made, used, st]: for i: String in d: seen[i] = true
	for i: String in FactoryItems.ids():
		if not seen.has(i): continue
		rows.append({"item": i, "made": snappedf(float(made.get(i, 0.0)), 0.1), "used": snappedf(float(used.get(i, 0.0)), 0.1), "stock": int(st.get(i, 0))})
	var supply := 0.0
	var demand := 0.0
	var seen_net := {}
	for d: Dictionary in fm.power.info.values():
		if seen_net.has(d.net): continue
		seen_net[d.net] = true
		supply += float(d.supply); demand += float(d.demand)
	return {"rows": rows, "total": snappedf(total_rate(), 0.1), "best": snappedf(best_rate, 0.1), "hist": hist.duplicate(), "machines": count, "states": states,
		"nets": seen_net.size(), "supply": snappedf(supply, 0.1), "demand": snappedf(demand, 0.1), "belts": fm.sim.belt_count(),
		"orders_done": fm.orders.delivered_total}
