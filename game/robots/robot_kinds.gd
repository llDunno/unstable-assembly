class_name RobotKinds
extends RefCounted
## Gadget kinds of the robot parts (docs/VISION.md moonshot 7), read by GadgetDefs next to its own table. The parts do their
## work in RobotParts (robots/robot_parts.gd); their props are in data/gadgets_p3.json, made by arcade/gen_models.gd.
## Frames: a robot faces -Z. Wheels have their axle along their own X, so a robot's wheels roll it along -Z.
const KINDS := {
	"wheel": {"name": "Drive wheel", "ins": [["Drive", "number"], ["Steer", "number"], ["Brake", "number"]], "outs": [["Spin", "number"], ["Speed", "number"]], "vis": "in",
		"cfg": [["reverse", "number", 0.0, "1 = turn the other way"]],
		"desc": "A motor wheel that works on any prop: weld it to something with the Weld tool and it becomes a hinge through its axle. Drive from -1 to 1 sets the speed (1 rolls along its forward, -Z for the stock wheel); Steer from -1 (left) to 1 (right) trades drive between the two sides of the machine, so it turns even on the spot; Brake from 0 to 1 holds it. Spin reads how fast it turns (rad/s), Speed how fast the machine moves along the wheel forward (m/s)."},
	"gyro": {"name": "Gyro", "ins": [], "vis": "none", "cfg": [],
		"outs": [["Heading", "number"], ["Tilt", "number"], ["Speed", "number"], ["Turn", "number"], ["X", "number"], ["Y", "number"], ["Z", "number"], ["Arena", "number"]],
		"desc": "Heading in degrees (0 faces -Z, positive turns right), Tilt from upright in degrees, Speed forward in m/s, Turn in degrees per second, the position X, Y, Z, and the radius of the arena platform that is still there (it crumbles from the rim late in a league fight)."},
	"radar": {"name": "Radar", "ins": [], "vis": "none", "cfg": [],
		"outs": [["Seen", "number"], ["Distance", "number"], ["Bearing", "number"], ["Closing", "number"]],
		"desc": "Looks 120 degrees ahead (-Z) for the nearest loose prop or robot that is not part of this machine, up to 30 m. Bearing in degrees, positive to the right; Closing in m/s, positive when it comes nearer."},
}
