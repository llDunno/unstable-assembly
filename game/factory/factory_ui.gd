class_name FactoryUI
extends RefCounted
## The extra windows of the wave 2 machines, drawn into the machine panel's body: the order board (orders, contracts, marks, goods to collect),
## the factory monitor (production statistics), power, vehicle cargo. Every control is a button or a drop-down, so all of it works by tap.
const AMOUNTS := [5, 10, 20, 50, 100, 200]
const REWARDS := [10, 25, 50, 100, 250, 500, 1000]
const MINUTES := [5, 10, 20, 60, 120]

## What the board's contract form has selected, kept across the panel's refreshes.
static var sel := {"item": 0, "n": 2, "reward": 3, "mins": 2}

static func secs_text(s: int) -> String:
	return "%d:%02d" % [s / 60, s % 60]

static func swatch(item: String) -> ColorRect:
	var sw := ColorRect.new(); sw.color = FactoryItems.color_of(item); sw.custom_minimum_size = Vector2(14, 14)
	return sw

## The wording of one problem for the world sign, from the port value (see FactoryKinds): "NO POWER", "NEEDS IRON PLATE" ...
static func sign_text(code: int) -> String:
	var kind := code % 16
	if kind == FMachine.P_INPUT:
		var idx := code / 16 - 1
		return "NEEDS " + FactoryItems.name_of(FactoryItems.id_of(idx)).to_upper() if idx >= 0 else "MISSING INPUT"
	return str(FMachine.PROBLEMS[kind]).to_upper() if kind < FMachine.PROBLEMS.size() else ""

static func sign_color(kind: int) -> Color:
	match kind:
		FMachine.P_POWER: return Color(0.4, 0.65, 1.0)
		FMachine.P_FULL: return Color(1.0, 0.4, 0.3)
		FMachine.P_NONE: return Color(0.3, 1.0, 0.45)
	return Color(1.0, 0.8, 0.3)

# --- power, problems, vehicle ---------------------------------------------------------------------------------------------------

static func problem_line(body: Container, info: Dictionary) -> void:
	if int(info.get("problem", 0)) == 0: return
	var kind := int(info.problem)
	body.add_child(UIKit.label("Problem: " + str(info.problem_text), 17, sign_color(kind)))

static func power_lines(body: Container, info: Dictionary) -> void:
	var pw: Dictionary = info.get("pw", {})
	if info.logic == "generator":
		body.add_child(UIKit.muted("Offers %.0f kW while it has fuel, burns fuel only when the net asks for power" % float(info.cap_kw)))
	if pw.is_empty():
		if info.get("needs_power", false) or info.logic == "generator":
			body.add_child(UIKit.label("Not on a power net: put a generator and a pylon within range, or touch a machine on one", 16, Color(0.95, 0.75, 0.35)))
		return
	var share := int(round(float(pw.share) * 100.0))
	body.add_child(UIKit.muted("Power net: %.0f kW offered, %.0f kW asked, machines get %d%%" % [float(pw.supply), float(pw.demand), share]))
	if pw.get("tripped", false): body.add_child(UIKit.label("The net has tripped: it is off until the fault is gone", 16, Color(1.0, 0.45, 0.35)))

static func vehicle_lines(panel: MachinePanel, body: Container, info: Dictionary) -> void:
	var v: Dictionary = info.get("vehicle", {})
	if v.is_empty(): return
	body.add_child(UIKit.caps("Vehicle: %s, cargo %d / %d" % [str(v.name), int(v.total), int(v.cap)]))
	for item: String in v["items"]:
		var r := UIKit.hbox(8)
		r.add_child(swatch(item))
		var l := UIKit.label("%s  x %d" % [FactoryItems.name_of(item), int(v["items"][item])], 17); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(l)
		r.add_child(UIKit.button("Take crate", "Chip", func() -> void: panel._act("take_cargo", item)))
		body.add_child(r)

# --- the splitter's ratio ---------------------------------------------------------------------------------------------------------

static func ratio_row(panel: MachinePanel, body: Container, info: Dictionary) -> void:
	var o := UIKit.option(["All to the first exit (100%)", "75% first, 25% second", "Even (50%)", "25% first, 75% second", "All to the second exit (0%)"], 2)
	var vals := [1.0, 0.75, 0.5, 0.25, 0.0]
	var at := 2
	for i in vals.size(): if absf(vals[i] - float(info.ratio)) < 0.13: at = i
	o.select(at)
	o.item_selected.connect(func(i: int) -> void: panel._act("ratio", str(vals[i])))
	body.add_child(panel._row("Split", o))
	body.add_child(UIKit.muted("Exits in order: left, front, right (only where a belt or machine waits)"))

# --- the order board ----------------------------------------------------------------------------------------------------------------

static func board(panel: MachinePanel, body: Container, info: Dictionary) -> void:
	body.add_child(UIKit.label("Your marks: %d" % int(info.marks), 19, Color(1.0, 0.85, 0.4)))
	var stock: Dictionary = info["in"]
	if stock.is_empty(): body.add_child(UIKit.muted("The board holds no goods. Belts, hoppers and crates dropped on it feed it."))
	else: panel._section("On the board", stock, true)
	var orders: Array = info.orders
	var sys: Array = orders.filter(func(o: Dictionary) -> bool: return not o.contract)
	var con: Array = orders.filter(func(o: Dictionary) -> bool: return o.contract)
	body.add_child(UIKit.caps("Orders"))
	if sys.is_empty(): body.add_child(UIKit.muted("No open orders"))
	for o: Dictionary in sys: body.add_child(_order_row(panel, o, int(stock.get(o.item, 0))))
	body.add_child(UIKit.caps("Contracts"))
	if con.is_empty(): body.add_child(UIKit.muted("No open contracts. Post one below."))
	for o: Dictionary in con: body.add_child(_order_row(panel, o, int(stock.get(o.item, 0))))
	var claims: Dictionary = info.claims
	if not claims.is_empty():
		body.add_child(UIKit.caps("Goods bought for you"))
		for item: String in claims:
			var r := UIKit.hbox(8)
			r.add_child(swatch(item))
			var l := UIKit.label("%s  x %d" % [FactoryItems.name_of(item), int(claims[item])], 17); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r.add_child(l)
			r.add_child(UIKit.button("Collect crate", "Chip", func() -> void: panel._act("collect", item)))
			body.add_child(r)
	_post_form(panel, body, info)

static func _order_row(panel: MachinePanel, o: Dictionary, have: int) -> Control:
	var r := UIKit.hbox(8)
	r.add_child(swatch(o.item))
	var left := int(o.n) - int(o.got)
	var who := "" if not o.contract else ("  (yours)" if o.mine else "  by " + str(o.by))
	var l := UIKit.label("%d x %s   %d/%d   %d marks   %s%s" % [int(o.n), FactoryItems.name_of(o.item), int(o.got), int(o.n), int(o.reward), secs_text(int(o.secs)), who], 16)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(l)
	var id := int(o.id)
	var b := UIKit.button("Deliver %d" % mini(have, left) if have > 0 else "Deliver", "Chip", func() -> void: panel._act("deliver", str(id)))
	b.disabled = have <= 0
	r.add_child(b)
	if o.mine: r.add_child(UIKit.button("Cancel", "Chip", func() -> void: panel._act("cancel", str(id))))
	return r

static func _post_form(panel: MachinePanel, body: Container, info: Dictionary) -> void:
	body.add_child(UIKit.caps("Post a contract"))
	var cat: Array = info.catalogue
	if cat.is_empty(): return
	var names: Array = []
	for i: String in cat: names.append(FactoryItems.name_of(i))
	var o_item := UIKit.option(names, clampi(int(sel.item), 0, names.size() - 1))
	var o_n := UIKit.option(AMOUNTS.map(func(n: int) -> String: return "%d pieces" % n), int(sel.n))
	var o_rw := UIKit.option(REWARDS.map(func(n: int) -> String: return "pay %d marks" % n), int(sel.reward))
	var o_t := UIKit.option(MINUTES.map(func(n: int) -> String: return "%d min" % n), int(sel.mins))
	o_item.item_selected.connect(func(i: int) -> void: sel.item = i)
	o_n.item_selected.connect(func(i: int) -> void: sel.n = i)
	o_rw.item_selected.connect(func(i: int) -> void: sel.reward = i)
	o_t.item_selected.connect(func(i: int) -> void: sel.mins = i)
	var row1 := UIKit.hbox(6)
	for c: Control in [o_item, o_n]: c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row1.add_child(c)
	var row2 := UIKit.hbox(6)
	for c: Control in [o_rw, o_t]: c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row2.add_child(c)
	body.add_child(row1); body.add_child(row2)
	body.add_child(UIKit.button("Post contract", "", func() -> void:
		var item: String = cat[clampi(int(sel.item), 0, cat.size() - 1)]
		panel._act("post", "%s|%d|%d|%d" % [item, AMOUNTS[int(sel.n)], REWARDS[int(sel.reward)], MINUTES[int(sel.mins)]])))
	body.add_child(UIKit.muted("The pay leaves your marks now and goes to whoever delivers. Goods wait here for you."))

# --- the monitor ------------------------------------------------------------------------------------------------------------------------

## A line graph: values are scaled to the highest one.
class Spark extends Control:
	var values: Array = []
	func _init() -> void: custom_minimum_size = Vector2(0, 64)
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.25))
		if values.size() < 2: return
		var hi := 1.0
		for v: float in values: hi = maxf(hi, v)
		var pts := PackedVector2Array()
		for i in values.size():
			pts.append(Vector2(4.0 + (size.x - 8.0) * float(i) / float(values.size() - 1), size.y - 4.0 - (size.y - 8.0) * float(values[i]) / hi))
		draw_polyline(pts, Color(0.4, 0.95, 0.55), 2.0, true)
		draw_string(ThemeDB.fallback_font, Vector2(6, 14), "%.0f / min" % hi, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.8, 0.85, 0.9))

static func monitor(body: Container, info: Dictionary) -> void:
	var r: Dictionary = info.report
	body.add_child(UIKit.label("Making %.1f items a minute (best %.1f)" % [float(r.total), float(r.best)], 19, Color(0.5, 0.95, 0.6)))
	var sp := Spark.new(); sp.values = r.hist; body.add_child(sp)
	body.add_child(UIKit.muted("Output history, %d min" % maxi(1, int(r.hist.size() / 6.0))))
	var s: Dictionary = r.states
	body.add_child(UIKit.caps("Machines: %d" % int(r.machines)))
	body.add_child(UIKit.muted("%d working, %d idle, %d switched off" % [int(s.working), int(s.idle), int(s.off)]))
	for e: Array in [["power", "waiting for power", Color(0.4, 0.65, 1.0)], ["full", "output full", Color(1.0, 0.4, 0.3)], ["input", "missing an ingredient", Color(1.0, 0.8, 0.3)], ["fuel", "out of fuel", Color(1.0, 0.8, 0.3)], ["other", "other trouble", Color(1.0, 0.8, 0.3)]]:
		if int(s[e[0]]) > 0: body.add_child(UIKit.label("%d %s" % [int(s[e[0]]), e[1]], 16, e[2]))
	if int(r.nets) > 0 or float(r.supply) > 0.0: body.add_child(UIKit.muted("Power: %d net(s), %.0f kW offered, %.0f kW asked" % [int(r.nets), float(r.supply), float(r.demand)]))
	body.add_child(UIKit.caps("Items a minute"))
	if r.rows.is_empty(): body.add_child(UIKit.muted("Nothing is being made yet"))
	else:
		var head := UIKit.hbox(8)
		for t: Array in [["Item", 3], ["Made", 1], ["Used", 1], ["Stored", 1]]:
			var l := UIKit.label(t[0], 15, BYTheme.MUTED); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.size_flags_stretch_ratio = t[1]; head.add_child(l)
		body.add_child(head)
	for row: Dictionary in r.rows:
		var h := UIKit.hbox(8)
		var name_box := UIKit.hbox(6); name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; name_box.size_flags_stretch_ratio = 3.0
		name_box.add_child(swatch(row.item)); name_box.add_child(UIKit.label(FactoryItems.name_of(row.item), 16))
		h.add_child(name_box)
		for t: String in ["%.1f" % float(row.made), "%.1f" % float(row.used), str(int(row.stock))]:
			var l := UIKit.label(t, 16); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(l)
		body.add_child(h)
	body.add_child(UIKit.muted("%d belts, %d order items delivered in this world" % [int(r.belts), int(r.orders_done)]))
