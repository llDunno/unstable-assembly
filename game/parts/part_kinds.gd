class_name PartKinds
extends RefCounted
## Gadget kinds of the machine parts (team V1), read by GadgetDefs next to its own table: the lever (a hinge input, also what a
## modelled part with a "lever" face becomes) and the exhibit stand (a public control panel for one chip). The wheel and the control
## seat keep their kinds in robots/robot_kinds.gd and arcade/arcade_kinds.gd; what they do is in parts/machine_parts.gd.
const LEVER := "lever"
const EXHIBIT := "exhibit"
## Kinds that mount on a hinge when welded (docs/DESIGN.md "Machine parts"). The value is the default mount, in the prop's own space.
const MOUNTS := {
	"wheel": {"pos": [0.0, 0.0, 0.0], "dir": [1.0, 0.0, 0.0]},
	"lever": {"pos": [0.0, -0.4, 0.0], "dir": [1.0, 0.0, 0.0]},
}
const LEVER_LIMIT := 45.0   ## degrees to each side
const KINDS := {
	"lever": {"name": "Lever", "ins": [], "outs": [["Angle", "number"], ["Pos", "number"], ["Pulled", "number"]], "vis": "none", "cfg": [],
		"desc": "A handle on a hinge. Weld it to a prop with the Weld tool: it swings about its pivot, 45 degrees either way. {use} throws it to the other end; the physgun can move it too. Angle in degrees, Pos from -1 to 1, Pulled is 1 past half way."},
	"exhibit": {"name": "Exhibit stand", "ins": [["Link", "string"]], "outs": [], "vis": "none",
		"cfg": [["title", "string", "", "Panel title"]],
		"desc": "Puts a machine on show. Wire any output of the machine's chip to Link; {use} on the stand opens a panel with one control for each input of that chip, so visitors can operate the machine without touching its wiring."},
}
