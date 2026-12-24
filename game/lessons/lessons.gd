class_name Lessons
extends RefCounted
## The three lessons: where they live (map ids), what they are called and what the three tasks of each say. The menu,
## the Yard board and the guide all read this one list. A task is done by doing it (lessons/lesson_guide.gd checks the world).
const ALL := [
	{"id": "physics", "map": "lesson_physics", "title": "Physics tools", "short": "Physics", "minutes": 4,
		"blurb": "Lift and freeze a crate, weld a cart together and push it with a thruster.",
		"tasks": ["Lift the crate onto the green platform and freeze it", "Weld both barrels onto the pallet", "Fit a thruster to the cart and drive it over the line"],
		"tips": ["Physgun: hold {primary} on the crate, raise it, move it over the platform and let go. {secondary} freezes it where it is.",
			"Weld tool: {primary} the pallet, then a barrel. Do it again for the second barrel.",
			"Thruster tool: {primary} the back of the rear barrel (the side away from the finish) to stick a thruster on it. Then hold {thrust}."]},
	{"id": "wiring", "map": "lesson_wiring", "title": "Wiring", "short": "Wiring", "minutes": 4,
		"blurb": "Connect a button to a lamp, a switch to a door and a timer to a screen with the Wire tool.",
		"tasks": ["Wire the button to the lamp, then press the button", "Wire the switch to the door and flip it", "Wire the timer's Count to the screen's Value"],
		"tips": ["Wire tool: {primary} the button ({wheel_up} picks the port: Out), then {primary} the lamp (port On). Then press {use} on the button.",
			"Same again: the switch's Out goes to the door's Open. Then press {use} on the switch.",
			"The timer has two outputs, switch the port ({wheel_up}) to Count and wire it to the screen's Value. The screen starts counting."]},
	{"id": "chip", "map": "lesson_chip", "title": "Your first chip", "short": "Chip", "minutes": 5,
		"blurb": "A chip is a tiny program. Watch one count, change what it adds, then teach it a new trick.",
		"tasks": ["Press the button three times and watch the chip count", "Change the chip so each press adds 2", "Make the red lamp light when the count reaches 5"],
		"tips": ["Press {use} on the button. The chip adds one and tells the screen and the lamps.",
			"Wire tool: {secondary} the chip to open its code. Change the 1 to a 2, press Upload (Ctrl+Enter), close the editor and try the button.",
			"Open the chip. In on_input, after the count changes, add: if state.n >= 5 then outputs.Alarm = 1 end"]}]

static func get_lesson(id: String) -> Dictionary:
	for l: Dictionary in ALL: if l.id == id or l.map == id: return l
	return {}

static func index_of(id: String) -> int:
	for i in ALL.size(): if ALL[i].id == id or ALL[i].map == id: return i
	return -1

## The lesson after `id`, or an empty dictionary after the last one.
static func next_after(id: String) -> Dictionary:
	var i := index_of(id)
	return ALL[i + 1] if i >= 0 and i + 1 < ALL.size() else {}

static func is_lesson_map(map: String) -> bool: return index_of(map) >= 0
