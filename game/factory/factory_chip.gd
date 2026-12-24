class_name FactoryChip
extends RefCounted
## The `factory` table of BlockLua chips (docs/FACTORY.md section 5): four read-only calls, open to every chip (they change nothing).
##   factory.count(depot, item?)     items a bin, silo, hopper, board, crate, heap or vehicle holds (item name; none = all), nil if it is none of those
##   factory.rate(machine, item?)    items a minute the machine made over the last minute (that item, or all), nil if it is no machine
##   factory.net_power(gadget?)      {supply, demand, share, live, tripped} in kW for the power net a machine or gadget is on (default: the chip itself), nil if on none (a gadget needs the electric backend)
##   factory.orders()                the open orders and contracts: {id, item, n, got, reward, secs, contract, by}
## `depot`, `machine` and `gadget` are prop ids (a number, or a table with an id field).
var lm: LogicManager
var g: Gadget
var vm: BLVm

static func attach(manager: LogicManager, gadget: Gadget, machine: BLVm) -> void:
	var f := FactoryChip.new()
	f.lm = manager; f.g = gadget; f.vm = machine
	machine.keep.append(f)
	var t := machine.new_table()
	for pair in [["count", f.f_count], ["rate", f.f_rate], ["net_power", f.f_net_power], ["orders", f.f_orders]]:
		t.hash[pair[0]] = machine.new_native("factory." + pair[0], pair[1])
	machine.globals["factory"] = t

func _fm() -> FactoryManager: return lm.world.factory if lm != null and lm.world != null else null

func _pid(a: Array, i: int) -> int:
	var v: Variant = a[i] if i < a.size() else null
	if v is BLTable: v = (v as BLTable).hash.get("id")
	var n: Variant = BLVm.to_num(v)
	return int(n) if n != null else 0

func _item(a: Array, i: int) -> String:
	return a[i] if i < a.size() and typeof(a[i]) == TYPE_STRING else ""

func f_count(a: Array) -> Array:
	var fm := _fm()
	if fm == null or not fm.world.props.props.has(_pid(a, 0)): return [null]
	var pid := _pid(a, 0)
	var item := _item(a, 1)
	var m: FMachine = fm.machines.get(pid)
	if m != null:
		var buf: Dictionary = m.inbuf if m.logic == "board" else m.outbuf
		return [float(m.total(buf)) if item == "" else float(buf.get(item, 0))]
	if fm.crates.has(pid): return [float(fm.crates[pid][1]) if item == "" or fm.crates[pid][0] == item else 0.0]
	if fm.cargo.cap(pid) > 0: return [float(fm.cargo.count(pid, item))]
	return [null]

func f_rate(a: Array) -> Array:
	var fm := _fm()
	var m: FMachine = fm.machines.get(_pid(a, 0)) if fm != null else null
	if m == null: return [null]
	var item := _item(a, 1)
	return [float(m.rate_out.get(item, 0.0)) if item != "" else m.rate_out_total()]

func f_net_power(a: Array) -> Array:
	var fm := _fm()
	if fm == null: return [null]
	var pid := _pid(a, 0) if not a.is_empty() and a[0] != null else g.pid
	var d: Dictionary = fm.power.info_of(pid)
	if d.is_empty():
		d = _backend_net(fm, pid)   # a plain gadget (a lamp, the chip itself) on the electric backend's nets
		if d.is_empty(): return [null]
	var t := vm.new_table()
	t.hash["supply"] = float(d.supply); t.hash["demand"] = float(d.demand); t.hash["share"] = float(d.share)
	t.hash["live"] = bool(d.get("live", false)); t.hash["tripped"] = bool(d.get("tripped", false))
	return [t]

func _backend_net(fm: FactoryManager, pid: int) -> Dictionary:
	var el := fm.power.electric()
	if el == null or not el.has_method("net_of"): return {}
	var net := int(el.call("net_of", pid))
	if net == 0: return {}
	var st: Dictionary = el.call("net_stats", net)
	if st.is_empty(): return {}
	return {"supply": float(st.get("supply", 0.0)) / 1000.0, "demand": float(st.get("demand", 0.0)) / 1000.0,
		"share": clampf(float(st.get("factor", 0.0)), 0.0, 1.0), "live": bool(st.get("live", false)), "tripped": bool(st.get("tripped", false))}

func f_orders(_a: Array) -> Array:
	var fm := _fm()
	var t := vm.new_table()
	if fm == null or fm.orders == null: return [t]
	for o: Dictionary in fm.orders.list():
		var e := vm.new_table()
		for k: String in ["id", "item", "n", "got", "reward", "secs", "contract", "by"]: e.hash[k] = float(o[k]) if typeof(o[k]) == TYPE_INT else o[k]
		t.set_v(float(t.arr.size() + 1), e)
	return [t]
