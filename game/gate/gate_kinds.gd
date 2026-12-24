class_name GateKinds
extends RefCounted
## Team V6. The gadget kinds of the gates and the hologram table, read by GadgetDefs next to its own table. Their props are in
## data/gadgets_v6.json, made by gate/gen_assets.gd. A gate keeps its destination and name as two settings, so they are saved
## with the world like every gadget setting; they are only changed through GateHub (it checks the destination), never by the
## raw settings message.
const GATE := "gate"
const TABLE := "holotable"
const KINDS := {
	"gate": {"name": "Server gate", "ins": [], "outs": [], "vis": "none", "cfg": [["code", "string", "", "Destination"], ["label", "string", "", "Name"]],
		"desc": "Walking in, or {use}, asks the player whether to visit another server. It never connects by itself. Aim at it and press {use} to set its destination."},
	"holotable": {"name": "Replay table", "ins": [], "outs": [], "vis": "none", "cfg": [],
		"desc": "Press {use} to put the last seconds of what you saw on the table as a small model everyone can walk around."},
}

static func is_gate(kind: String) -> bool: return kind == GATE
static func is_table(kind: String) -> bool: return kind == TABLE
