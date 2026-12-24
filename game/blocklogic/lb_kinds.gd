class_name LbKinds
extends RefCounted
## The gadget kind that joins the signal blocks to the gadget wires (read by GadgetDefs next to its own table). Its prop is in data/gadgets_v2.json, made by blocklogic/gen_models.gd.
const KINDS := {
	"blockport": {"name": "Block port", "ins": [["Drive", "number"]], "outs": [["Level", "number"]], "vis": "none", "cfg": [],
		"desc": "Sits next to signal blocks. Drive not 0 lights the blocks around it like a switch; Level is 1 while a wire, switch or gate around it is on. Wire it like any gadget."},
}
