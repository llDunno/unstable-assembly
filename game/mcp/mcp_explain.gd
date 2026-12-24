class_name McpExplain
extends RefCounted
## Team V1, idea 149 "Explain This Machine". Three tools for an AI assistant that is asked what a contraption does: machine_explain reads a machine (its parts, joints, wires,
## the chips' code) and lists what looks wrong; note_pin and note_clear put short labels on its parts, on this player's screen only (AiNotes). Nothing here changes the world,
## so nothing goes to the server except the chip reads, which are the existing chip_read operation with its existing rules: the chips area must be ticked, and
## a server that forbids AI access refuses them as it always did.
const MAX_PROPS := 60
const MAX_CHIPS := 6
const NOTE_GAP := 0.1
const CODE_LIMIT := 6000

var a: AiAccess

static func register(access: AiAccess) -> void:
	var t := McpExplain.new()
	t.a = access
	access.set_meta("mcp_explain", t)   # the tool callables do not keep it alive
	if access.notes == null:
		access.notes = AiNotes.new(); access.notes.name = "Notes"; access.add_child(access.notes)
	access.reg.add({"name": "machine_explain", "title": "Read a machine", "area": "read", "read_only": true, "untrusted": true, "fn": t._explain, "gap": 0.2,
		"description": "Everything about the contraption around one object (any part of it): its props, the welds and hinges that hold it together, the gadgets with their ports, the wires, and each chip's code when the chips area is ticked. Also a list of findings: inputs nobody drives, outputs that go nowhere, wires a chip's code never reads. Use it to explain what the machine does, then pin short notes with note_pin.",
		"schema": {"type": "object", "properties": {"id": {"type": "integer", "description": "an object id from world_look or selection_get"}}, "required": ["id"], "additionalProperties": false}})
	access.reg.add({"name": "note_pin", "title": "Pin a note on a part", "area": "read", "read_only": true, "fn": t._pin, "gap": NOTE_GAP,
		"description": "Pins a short note (at most %d characters) on an object as a label that only this player sees, starting with \"AI:\". Up to %d notes in all and %d per object. Nothing is sent to the server or the other players, and nothing is saved. It changes only what this player sees, so it is not counted as a change of the world." % [AiNotes.MAX_TEXT, AiNotes.MAX_NOTES, AiNotes.MAX_PER_PROP],
		"schema": {"type": "object", "properties": {"id": {"type": "integer"}, "text": {"type": "string", "minLength": 1, "maxLength": 400}}, "required": ["id", "text"], "additionalProperties": false}})
	access.reg.add({"name": "note_clear", "title": "Remove notes", "area": "read", "read_only": true, "fn": t._clear, "gap": NOTE_GAP,
		"description": "Removes the notes pinned through note_pin: those on one object, or all of them when no id is given.",
		"schema": {"type": "object", "properties": {"id": {"type": "integer"}}, "additionalProperties": false}})

func _w() -> World: return Game.world

func _pin(args: Dictionary) -> Dictionary:
	var err := a.notes.pin(int(args.id), str(args.text))
	if err != "": return {"ok": false, "message": err}
	return {"ok": true, "message": "pinned (only you can see it)", "notes": a.notes.list()}

func _clear(args: Dictionary) -> Dictionary:
	var n := a.notes.clear(int(args.get("id", 0)))
	return {"ok": true, "message": "%d note(s) removed" % n, "notes": a.notes.list()}

## The props of the machine around `root`: everything joined to it by welds, hinges and ropes, plus the gadgets its wires reach and what those are joined to.
func machine_of(root: int) -> Array[int]:
	var w := _w()
	var seen := {}
	var order: Array[int] = []
	var queue: Array[int] = [root]
	while not queue.is_empty() and order.size() < MAX_PROPS:
		var cur: int = queue.pop_front()
		if seen.has(cur) or w.props.get_prop(cur) == null: continue
		for pid: int in w.constraints.connected_props(cur):
			if not seen.has(pid) and order.size() < MAX_PROPS:
				seen[pid] = true; order.append(pid); queue.append(pid)
		for wr: Array in w.logic.wires:
			if wr[0] in seen and not seen.has(wr[2]): queue.append(wr[2])
			elif wr[2] in seen and not seen.has(wr[0]): queue.append(wr[0])
	return order

func _explain(args: Dictionary) -> Dictionary:
	var w := _w()
	var root := int(args.id)
	if w == null or w.props.get_prop(root) == null: return {"ok": false, "message": "there is no object %d" % root}
	var pids := machine_of(root)
	var lm := w.logic
	var in_machine := {}
	for pid in pids: in_machine[pid] = true
	var props: Array = []
	var gadgets: Array = []
	var kinds := {}
	var chips: Array[int] = []
	for pid in pids:
		var p := w.props.get_prop(pid)
		var kind := lm.kind_of_prop(p)
		if kind == "":
			props.append({"id": pid, "def": p.def_id, "name": McpText.untrusted(str(p.def.get("name", p.def_id)), 60), "pos": McpJson.vec(p.global_position), "frozen": p.user_frozen})
			continue
		var g := {"id": pid, "kind": kind, "name": GadgetDefs.kind_name(kind), "pos": McpJson.vec(p.global_position), "inputs": lm.ports_of(pid, false), "outputs": lm.ports_of(pid, true)}
		if lm.vis.has(pid): g["values"] = lm.vis[pid].map(func(x: Variant) -> Variant: return McpText.untrusted(x, 120) if x is String else x)
		if kind == "chip":
			chips.append(pid)
			var st: Dictionary = lm.statuses.get(pid, {})
			g["state"] = ["empty", "running", "error", "stopped"][clampi(int(st.get("state", 0)), 0, 3)]
		kinds[kind] = KeyNames.apply(str(GadgetDefs.def_of(kind).get("desc", ""))).substr(0, 400)
		gadgets.append(g)
	var wires: Array = []
	var signals: Array = []
	for wr: Array in lm.wires:
		if in_machine.has(wr[0]) and in_machine.has(wr[2]):
			wires.append({"src": wr[0], "out": wr[1], "dst": wr[2], "in": wr[3]})
			signals.append("%s %d.%s -> %s %d.%s" % [_name(wr[0]), wr[0], wr[1], _name(wr[2]), wr[2], wr[3]])
	var joints: Array = []
	for cid: int in w.constraints.cons:
		var c: ConstraintManager.Con = w.constraints.cons[cid]
		if in_machine.has(c.a) or in_machine.has(c.b): joints.append({"id": cid, "kind": c.kind, "a": c.a, "b": c.b})
	var codes := {}
	var code_note := ""
	var chip_rows: Array = []
	if not chips.is_empty():
		if a.area("chips"):
			for pid in chips.slice(0, MAX_CHIPS):
				var r: Dictionary = await a.act("chip_read", {"id": pid})
				if r.get("ok", false):
					codes[pid] = str(r.get("code", {}).get("untrusted_text", "")) if r.get("code") is Dictionary else str(r.get("code", ""))
					chip_rows.append({"id": pid, "state": r.get("state", ""), "ports": r.get("ports", ""), "error": r.get("error", ""), "code": r.get("code", ""), "console": r.get("console", [])})
				else: chip_rows.append({"id": pid, "unreadable": str(r.get("message", "refused"))})
			if chips.size() > MAX_CHIPS: code_note = "only the first %d chips were read" % MAX_CHIPS
		else: code_note = "the chips area is not ticked in the player's AI settings, so the chips' code was not read"
	var findings := _findings(pids, in_machine, codes)
	return {"ok": true, "message": "%d objects, %d gadgets, %d wires, %d chips, %d findings" % [pids.size(), gadgets.size(), wires.size(), chips.size(), findings.size()],
		"root": root, "props": props, "gadgets": gadgets, "wires": wires, "signals": signals, "joints": joints, "chips": chip_rows, "chip_note": code_note,
		"findings": findings, "kinds": kinds, "notes": a.notes.list(),
		"hint": "Explain the machine in plain words, then pin a note on the parts that matter with note_pin. Findings are heuristics: say so when you are not sure."}

func _name(pid: int) -> String:
	var p := _w().props.get_prop(pid)
	var k := _w().logic.kind_of_prop(p) if p != null else ""
	return GadgetDefs.kind_name(k) if k != "" else str(p.def_id) if p != null else "object"

## Things that usually mean a mistake. Each is a sentence.
func _findings(pids: Array[int], in_machine: Dictionary, codes: Dictionary) -> Array:
	var lm := _w().logic
	var out: Array = []
	var into := {}      # "pid:port" -> number of wires
	var outof := {}     # "pid:port" -> true
	for wr: Array in lm.wires:
		if in_machine.has(wr[2]): into["%d:%s" % [wr[2], wr[3]]] = int(into.get("%d:%s" % [wr[2], wr[3]], 0)) + 1
		if in_machine.has(wr[0]): outof["%d:%s" % [wr[0], wr[1]]] = true
	var shown := {}     # chips that an exhibit stand shows: their inputs can be set from its panel
	for wr: Array in lm.wires:
		if in_machine.has(wr[2]) and str(wr[3]) == "Link" and lm.kind_of_prop(_w().props.get_prop(wr[2])) == "exhibit": shown[wr[0]] = true
	for pid in pids:
		var p := _w().props.get_prop(pid)
		var kind := lm.kind_of_prop(p)
		if kind == "": continue
		var ins: Array = lm.ports_of(pid, false)
		var outs: Array = lm.ports_of(pid, true)
		var label := "%s %d" % [GadgetDefs.kind_name(kind), pid]
		if kind == "chip":
			for pt: Array in ins:
				if not into.has("%d:%s" % [pid, pt[0]]) and not shown.has(pid): out.append("%s: input '%s' has no wire, it stays at its default" % [label, pt[0]])
			for pt: Array in outs:
				if not outof.has("%d:%s" % [pid, pt[0]]): out.append("%s: output '%s' is not wired to anything" % [label, pt[0]])
			if codes.has(pid):
				var code: String = codes[pid]
				for pt: Array in ins:
					if not _mentions(code, "inputs", pt[0]) and not _compares(code, pt[0]): out.append("%s: its code never reads input '%s', so a wire into it does nothing (is the name right?)" % [label, pt[0]])
				for pt: Array in outs:
					if not _mentions(code, "outputs", pt[0]): out.append("%s: its code never sets output '%s'" % [label, pt[0]])
		elif not ins.is_empty():
			var any := false
			for pt: Array in ins: if into.has("%d:%s" % [pid, pt[0]]): any = true
			if not any and kind != "exhibit" and kind != "wheel": out.append("%s: none of its inputs is wired, nothing can drive it" % label)
	return out

func _mentions(code: String, table: String, port: String) -> bool:
	return code.contains("%s.%s" % [table, port]) or code.contains("%s[\"%s\"]" % [table, port]) or code.contains("%s['%s']" % [table, port])

## on_input(name, v) handlers compare the name with a string.
func _compares(code: String, port: String) -> bool:
	return code.contains("\"%s\"" % port) or code.contains("'%s'" % port)
