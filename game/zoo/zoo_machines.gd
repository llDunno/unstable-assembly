class_name ZooMachines
extends RefCounted
## Team V1, idea 80 "Machine Zoo": thirty small machines that really work, in the order of the zoo's plots. Each is a blueprint made with ZooBuilder, with a
## short label for its sign and the steps that prove it works (ZooCheck runs them one by one in tests/v1_zoo.gd). Everything uses the parts a player has:
## gadgets, chips, wheels, seats, levers, exhibit stands and the usual welds. Take one apart, change its chip, copy it: they are in every blueprint library too.
const IDS := ["switch_lamp", "doorbell", "blinker", "plate_door", "toggle_door", "keypad_door", "proximity_lamp", "piston_pusher", "lift", "thruster_hopper",
	"motor_fan", "counter", "traffic_light", "latch", "combo_lock", "vending", "elevator_call", "tripwire_alarm", "pixel_counter", "lever_gate",
	"exhibit_lift", "joystick_lamps", "airlock", "compass", "pallet_cart", "sofa_car", "tank", "rover_avoider", "jet_sled", "brake_lever_cart"]
## The rows of the zoo are six machines each, in this order: switches and doors; pistons, lifts and fans; locks and signals; screens, levers and panels; the vehicles (the last row has a
## long lane behind every plot).
## [title, how it works and what to try]
const LABELS := {
	"switch_lamp": ["SWITCH AND LAMP", "Flip the switch ({use}). One wire."],
	"doorbell": ["DOORBELL", "Press the button: the lamp and the bell follow it for a moment."],
	"blinker": ["BLINKER", "A timer pulses, a chip flips on every pulse, the lamp blinks."],
	"plate_door": ["PLATE DOOR", "Stand on the plate: the door slides open."],
	"toggle_door": ["TOGGLE DOOR", "Flip the switch to open and close the door."],
	"keypad_door": ["CODE DOOR", "Keypad code 1234. Change the code in its settings."],
	"proximity_lamp": ["WELCOME LIGHT", "The lamp comes on when you come within 4 metres."],
	"piston_pusher": ["PISTON PUSHER", "A press of the button pushes the crate two metres."],
	"lift": ["LIFT", "The switch raises a pallet on a piston, and lowers it again."],
	"thruster_hopper": ["THRUSTER HOPPER", "A chip turns a button into thrust: the pallet hops up."],
	"motor_fan": ["FAN", "Switch on: a chip spins the motor, the blade turns."],
	"counter": ["COUNTER", "Each press adds one. A chip counts, a screen shows it."],
	"traffic_light": ["TRAFFIC LIGHT", "One chip, three lamps: red, green, yellow."],
	"latch": ["LATCH", "Set turns the lamp on and it stays; Reset turns it off."],
	"combo_lock": ["COMBINATION LOCK", "Press A, B, C in order. Anything else starts over."],
	"vending": ["VENDING MACHINE", "Press Coin, then Select, and a crate comes out. Select alone does nothing."],
	"elevator_call": ["ELEVATOR", "Up and Down call buttons; a chip remembers where it should be."],
	"tripwire_alarm": ["TRIPWIRE", "A ranger watches the wall; anything that steps in front sets off the lamp."],
	"pixel_counter": ["PIXEL COUNTER", "A chip draws the number of presses on a pixel screen."],
	"lever_gate": ["LEVER GATE", "Throw the lever ({use}) and the door opens."],
	"pallet_cart": ["PALLET CART", "Four wheels welded to a pallet. The switch drives them."],
	"sofa_car": ["SOFA CAR", "Wheels and a control seat on a sofa. W/S drive, A/D steer."],
	"tank": ["TANK", "Two wheels, a seat and a chip that mixes steering: it turns on the spot."],
	"rover_avoider": ["ROVER", "Flip the switch: it drives, and turns away from what its radar and ranger see."],
	"jet_sled": ["JET SLED", "A thruster on its side pushes the pallet along the floor."],
	"exhibit_lift": ["EXHIBIT STAND", "Press {use} on the stand: a panel with the lift's inputs. Visitors can run it."],
	"joystick_lamps": ["JOYSTICK", "Sit in the seat: four lamps follow W A S D."],
	"brake_lever_cart": ["BRAKE LEVER", "The cart drives. Pull the lever on it and the wheels brake."],
	"airlock": ["AIRLOCK", "Two doors, never open together: a chip keeps one shut."],
	"compass": ["COMPASS", "Sit in the seat and look around: the screen names the direction."]}

## What to change first, one line each (the Machines tab of the spawn menu shows it). Every line is a change that can be made in under a minute with
## the Wire tool's settings (right click a part), the chip's code editor (E on the chip) or the Paint tool.
const FIRST := {
	"switch_lamp": "Paint the lamp another colour, then flip the switch.",
	"doorbell": "Raise the button's duration in its settings: the lamp stays lit longer.",
	"blinker": "Raise the timer's interval in its settings: it blinks slower.",
	"plate_door": "Raise the door's distance in its settings: it opens wider.",
	"toggle_door": "Raise the door's speed in its settings: it slams open.",
	"keypad_door": "Change the code in the keypad's settings, then try the new one.",
	"proximity_lamp": "Raise the sensor's radius in its settings: it sees you from further away.",
	"piston_pusher": "Raise the piston's distance in its settings: the crate flies further.",
	"lift": "Raise the piston's distance in its settings: the lift goes higher.",
	"thruster_hopper": "Change the 100 in the chip's code to 200: it hops higher.",
	"motor_fan": "Change the 9 in the chip's code to 20: the blade spins faster.",
	"counter": "In the chip's code change state.n + 1 to state.n + 2: it counts in twos.",
	"traffic_light": "Change the 1.2 in the chip's code: every colour stays on longer.",
	"latch": "Wire a second button to the chip's Reset: two places switch it off.",
	"combo_lock": "In the chip's code change the code {\"A\", \"B\", \"C\"} to {\"C\", \"B\", \"A\"}.",
	"vending": "In the chip's code let a coin add 2 credits: one coin, two crates.",
	"elevator_call": "Wire a second button to the chip's Up: call it from upstairs too.",
	"tripwire_alarm": "Change the 2.5 in the chip's code to 3: it sees intruders from further away.",
	"pixel_counter": "In the chip's code change gfx.color.navy to gfx.color.red.",
	"lever_gate": "Swap the lever for a button and wire it to the door.",
	"pallet_cart": "Set Reverse on one wheel in its settings, and watch the cart turn by itself.",
	"sofa_car": "Sit in the seat and drive; then set Reverse on the wheels of one side.",
	"tank": "In the chip's code write 2 * inputs.X for inputs.X on both lines: it turns sharper.",
	"rover_avoider": "Change the 4.5 in the chip's code to 8: it turns away earlier.",
	"jet_sled": "Change the 100 in the chip's code to 300: the sled shoots off.",
	"exhibit_lift": "Press {use} on the stand and move Height: you run the lift from the panel.",
	"joystick_lamps": "Change the 0.5 in the chip's code to 0.2: a light touch lights a lamp.",
	"brake_lever_cart": "Drive it, pull the lever, let go: it brakes only while the lever is held.",
	"airlock": "Change the 2.5 in the chip's code: a door stays open longer.",
	"compass": "Change a word in the chip's code (AHEAD to NORTH): the screen says it."}

## The first change of FIRST where it is an edit of the chip's code: [text to find, text to put there] (every occurrence). A test makes each one and
## checks that the chip still runs (tests/w5_machines.gd).
const EDITS := {
	"thruster_hopper": ["and 100 or 0", "and 200 or 0"], "motor_fan": ["and 9 or 0", "and 20 or 0"], "counter": ["state.n + 1", "state.n + 2"],
	"traffic_light": ["1.2, false", "3.0, false"], "combo_lock": ["{\"A\", \"B\", \"C\"}", "{\"C\", \"B\", \"A\"}"], "vending": ["state.credit + 1", "state.credit + 2"],
	"tripwire_alarm": ["inputs.Distance < 2.5", "inputs.Distance < 3"], "pixel_counter": ["gfx.color.navy", "gfx.color.red"],
	"tank": ["inputs.X", "2 * inputs.X"], "rover_avoider": ["inputs.Distance < 4.5", "inputs.Distance < 8"], "jet_sled": ["and 100 or 0", "and 300 or 0"],
	"joystick_lamps": ["0.5", "0.2"], "airlock": ["2.5, false", "6.0, false"], "compass": ["AHEAD", "NORTH"]}

static func title(id: String) -> String: return str(LABELS[id][0])
static func note(id: String) -> String: return str(LABELS[id][1])
## The name as a person reads it: "Switch and lamp" (the sign over a plot is in capitals).
static func name_of(id: String) -> String:
	var t := title(id).to_lower()
	return t.substr(0, 1).to_upper() + t.substr(1)
static func first(id: String) -> String: return str(FIRST.get(id, ""))
static func sign_text(id: String) -> String: return "%s\n%s" % [LABELS[id][0], LABELS[id][1]]

## The blueprint of a machine ({} when something is wrong).
static func blueprint(id: String) -> Dictionary:
	var b := ZooBuilder.new()
	fill(b, id)
	return b.build("Zoo: " + title(id).capitalize())

## Puts the props, joints and wires of machine `id` into a builder.
static func fill(b: ZooBuilder, id: String) -> void:
	ZooMachines.new().call("_b_" + id, b)

## The steps that prove it works (see ZooCheck for the words).
static func steps(id: String) -> Array:
	return ZooMachines.new().call("_s_" + id)

# ---- helpers ---------------------------------------------------------------------------------------------------
static func _chip(b: ZooBuilder, tag: String, pos: Vector3, code: String) -> void:
	b.add(tag, "gadget_chip", pos, {"code": code, "frozen": true})

static func _lamp(b: ZooBuilder, tag: String, x: float, z: float, base := "table", tint := 0) -> void:
	b.top_prop(tag, "gadget_lamp", base, x * b.sx, z, {"frozen": true, "tint": tint})

static func _door(b: ZooBuilder, tag: String, x: float, z: float) -> void:
	b.floor_prop(tag, "gadget_door", x, z, {"cfg": {"distance": 1.6, "speed": 3.0}})

static func _gadget(b: ZooBuilder, tag: String, def: String, x: float, z: float, o := {}) -> void:
	var oo := o.duplicate(); oo["frozen"] = true
	b.top_prop(tag, def, "table", x * b.sx, z, oo)

static func _on_table_chip(b: ZooBuilder, tag: String, x: float, z: float, code: String) -> void:
	_chip(b, tag, Vector3(x * b.sx, float(b.tops["table"]) + 0.07, z), code)

static func _cart(b: ZooBuilder, body_def := "proto_pallet_small") -> void:
	b.add("body", body_def, Vector3(0, 0.62, 0))   # the pallet rests on the wheels
	for s: Array in [[-0.95, -0.5, "w1"], [0.95, -0.5, "w2"], [-0.95, 0.5, "w3"], [0.95, 0.5, "w4"]]:
		b.wheel(s[2], "body", s[0], s[1], 0.3)

## The piston lies at the left and pushes the crate to the right, across the stand, so that the visitor sees the crate go (a piston at the front hid it).
static func _pusher(b: ZooBuilder, z: float, crate_tint := 0) -> void:
	b.floor_prop("piston", "gadget_piston", -1.0, z, {"pitch": -90.0, "yaw": -90.0, "cfg": {"distance": 2.0, "speed": 4.0}})
	b.floor_prop("crate", "proto_box_a", 0.0, z, {"tint": crate_tint})

static func _lift(b: ZooBuilder, distance: float) -> void:
	b.floor_prop("piston", "gadget_piston", 0.0, 0.0, {"cfg": {"distance": distance, "speed": 4.0}})
	b.top_prop("pallet", "proto_pallet_small", "piston", 0.0, 0.0)
	b.weld("piston", "pallet", Vector3(0, float(b.tops["piston"]), 0))

static func _tracked(b: ZooBuilder, body_y := 0.4) -> void:
	b.add("body", "robot_plate_l", Vector3(0, body_y, 0), {})
	b.wheel("wl", "body", -0.87, 0.0, 0.3); b.wheel("wr", "body", 0.87, 0.0, 0.3)
	for z: float in [-0.5, 0.5]:
		var tag := "caster%d" % int(z * 10)
		b.add(tag, "robot_caster", Vector3(0, 0.15, z)); b.weld(tag, "body", Vector3(0, 0.3, z))

# ---- 1-10 ------------------------------------------------------------------------------------------------------
static func _b_switch_lamp(b: ZooBuilder) -> void:
	b.table()
	_gadget(b, "toggle", "gadget_toggle", -0.4, 0.0); _lamp(b, "lamp", 0.4, 0.0)
	b.wire("toggle", "Out", "lamp", "On")
static func _s_switch_lamp() -> Array:
	return [["use", "toggle"], ["wait", 0.3], ["in", "lamp", "On", "==", 1], ["use", "toggle"], ["wait", 0.3], ["in", "lamp", "On", "==", 0]]

static func _b_doorbell(b: ZooBuilder) -> void:
	b.table()
	_gadget(b, "button", "gadget_button", -0.5, 0.0, {"cfg": {"duration": 0.4}}); _lamp(b, "lamp", 0.0, 0.0, "table", 3); _gadget(b, "bell", "gadget_speaker", 0.5, 0.0, {"cfg": {"sound": "click"}})
	b.wire("button", "Out", "lamp", "On"); b.wire("button", "Out", "bell", "Play")
static func _s_doorbell() -> Array:
	return [["use", "button"], ["wait", 0.2], ["in", "lamp", "On", "==", 1], ["in", "bell", "Play", "==", 1], ["wait", 0.8], ["in", "lamp", "On", "==", 0]]

const BLINK := """--@inputs Pulse
--@outputs Lamp Flips
-- Every pulse of the timer flips the lamp.
state.on = state.on or 0
state.flips = state.flips or 0
function on_input(name, v)
  if name == "Pulse" and v ~= 0 then
    state.on = 1 - state.on
    state.flips = state.flips + 1
    outputs.Lamp = state.on
    outputs.Flips = state.flips
  end
end
"""
static func _b_blinker(b: ZooBuilder) -> void:
	b.table()
	_gadget(b, "timer", "gadget_timer", -0.5, 0.0, {"cfg": {"interval": 0.5}}); _on_table_chip(b, "chip", 0.0, 0.0, BLINK); _lamp(b, "lamp", 0.5, 0.0, "table", 2)
	b.wire("timer", "Out", "chip", "Pulse"); b.wire("chip", "Lamp", "lamp", "On")
static func _s_blinker() -> Array:
	return [["wait", 2.7], ["out", "chip", "Flips", ">=", 4], ["out", "chip", "Flips", "<=", 7]]

static func _b_plate_door(b: ZooBuilder) -> void:
	b.floor_prop("plate", "gadget_plate", 0.0, 1.6, {"frozen": true}); _door(b, "door", 0.0, -1.0)
	b.wire("plate", "Pressed", "door", "Open")
static func _s_plate_door() -> Array:
	return [["mark"], ["player", 0.0, 1.6], ["wait", 1.6], ["in", "door", "Open", "==", 1], ["moved", "door", 1.0], ["player", 6.0, 6.0], ["wait", 1.8], ["in", "door", "Open", "==", 0], ["moved", "door", 0.0, 0.3]]

static func _b_toggle_door(b: ZooBuilder) -> void:
	b.table()
	_gadget(b, "toggle", "gadget_toggle", 0.0, 0.0); _door(b, "door", 0.0, -2.0)
	b.wire("toggle", "Out", "door", "Open")
static func _s_toggle_door() -> Array:
	return [["mark"], ["use", "toggle"], ["wait", 1.6], ["moved", "door", 1.0], ["use", "toggle"], ["wait", 1.8], ["moved", "door", 0.0, 0.3]]

static func _b_keypad_door(b: ZooBuilder) -> void:
	b.floor_prop("keypad", "gadget_keypad", 1.5, 0.0, {"frozen": true, "cfg": {"code": "1234", "duration": 4.0}}); _door(b, "door", 0.0, -1.5)
	b.wire("keypad", "Out", "door", "Open")
static func _s_keypad_door() -> Array:
	return [["mark"], ["near", "keypad"], ["keypad", "keypad", "0000"], ["wait", 0.6], ["in", "door", "Open", "==", 0], ["moved", "door", 0.0, 0.2], ["keypad", "keypad", "1234"], ["wait", 1.4], ["in", "door", "Open", "==", 1], ["moved", "door", 0.8]]

static func _b_proximity_lamp(b: ZooBuilder) -> void:
	b.table()
	_gadget(b, "sensor", "gadget_proximity", -0.4, 0.0, {"cfg": {"radius": 4.0}}); _lamp(b, "lamp", 0.4, 0.0, "table", 3)
	b.wire("sensor", "Near", "lamp", "On")
static func _s_proximity_lamp() -> Array:
	return [["player", 30.0, 30.0], ["wait", 0.5], ["in", "lamp", "On", "==", 0], ["player", 2.0, 2.0], ["wait", 0.5], ["in", "lamp", "On", "==", 1]]

static func _b_piston_pusher(b: ZooBuilder) -> void:
	_pusher(b, -0.2, 7)   # a blue crate on the green row
	b.floor_prop("button", "gadget_button", 1.5, 1.5, {"frozen": true, "cfg": {"duration": 3.0}})
	b.wire("button", "Out", "piston", "Extend")
static func _s_piston_pusher() -> Array:
	return [["mark"], ["use", "button"], ["wait", 2.2], ["moved", "crate", 1.0]]

static func _b_lift(b: ZooBuilder) -> void:
	_lift(b, 3.0)
	b.floor_prop("toggle", "gadget_toggle", 2.0, 0.0, {"frozen": true})
	b.wire("toggle", "Out", "piston", "Extend")
static func _s_lift() -> Array:
	return [["mark"], ["use", "toggle"], ["wait", 2.0], ["rise", "pallet", 2.2], ["use", "toggle"], ["wait", 2.4], ["rise", "pallet", -0.2, 0.3]]

const HOP := """--@inputs Go
--@outputs Force
-- A button gives 1; the thruster wants a force. Go = 1 means 1000 N.
function on_input(name, v)
  outputs.Force = (v ~= 0) and 100 or 0
end
"""
static func _b_thruster_hopper(b: ZooBuilder) -> void:
	b.floor_prop("pallet", "proto_pallet_small", 0.0, 0.0)
	b.top_prop("thruster", "gadget_thruster", "pallet", 0.0, 0.0)
	b.weld("pallet", "thruster")
	b.floor_prop("button", "gadget_button", 2.0, 0.0, {"frozen": true, "cfg": {"duration": 3.0}})
	_chip(b, "chip", Vector3(2.0, 0.3, 0.8), HOP)
	b.wire("button", "Out", "chip", "Go"); b.wire("chip", "Force", "thruster", "Force")
static func _s_thruster_hopper() -> Array:
	return [["mark"], ["use", "button"], ["wait", 2.0], ["rise", "pallet", 0.8]]

# ---- 11-20 -----------------------------------------------------------------------------------------------------
const FAN := """--@inputs Go
--@outputs Speed
function on_input(name, v) outputs.Speed = (v ~= 0) and 9 or 0 end
"""
static func _b_motor_fan(b: ZooBuilder) -> void:
	b.floor_prop("base", "proto_pallet_small", 0.0, 0.0, {"frozen": true})
	b.add("motor", "gadget_motor", Vector3(0, float(b.tops["base"]) + 0.33 + 0.04, 0))   # a hair above the base: a spinning motor must not drag on it
	b.top_prop("blade", "robot_blade", "motor", 0.0, 0.0)
	b.hinge("motor", "base", b.pos_of("motor"), Vector3.UP)
	b.weld("blade", "motor")
	b.floor_prop("toggle", "gadget_toggle", 2.0, 0.3, {"frozen": true}); _chip(b, "chip", Vector3(2.0, 0.3, -0.5), FAN)
	b.wire("toggle", "Out", "chip", "Go"); b.wire("chip", "Speed", "motor", "Speed")
static func _s_motor_fan() -> Array:
	return [["use", "toggle"], ["wait", 1.5], ["spin", "blade", 3.0], ["use", "toggle"], ["wait", 2.5], ["spin", "blade", 0.0, 3.0]]

const COUNT := """--@inputs Add
--@outputs Count Text:string
state.n = state.n or 0
function on_input(name, v)
  if name == "Add" and v ~= 0 then state.n = state.n + 1 end
  outputs.Count = state.n
  outputs.Text = "Count: " .. state.n
end
"""
static func _b_counter(b: ZooBuilder) -> void:
	b.table()
	_gadget(b, "button", "gadget_button", -0.5, 0.3, {"cfg": {"duration": 0.15}}); _on_table_chip(b, "chip", 0.1, 0.3, COUNT)
	b.top_prop("screen", "gadget_screen", "table", 0.0, -0.4, {"frozen": true, "yaw": 180.0})   # on the table behind the button: nothing covers it
	b.wire("button", "Out", "chip", "Add"); b.wire("chip", "Text", "screen", "Text")
static func _s_counter() -> Array:
	return [["use", "button"], ["wait", 0.4], ["use", "button"], ["wait", 0.4], ["use", "button"], ["wait", 0.4], ["out", "chip", "Count", "==", 3], ["in", "screen", "Text", "==", "Count: 3"]]

const TRAFFIC := """--@outputs Red Yellow Green
-- Red, then green, then yellow, 1.2 seconds each.
local order = {"Red", "Green", "Yellow"}
state.i = 0
local function show()
  for _, n in ipairs(order) do outputs[n] = 0 end
  outputs[order[state.i]] = 1
end
timer("step", 0.1, false)
function on_timer(name)
  state.i = state.i % 3 + 1
  show()
  timer("step", 1.2, false)
end
"""
static func _b_traffic_light(b: ZooBuilder) -> void:
	b.table()
	_on_table_chip(b, "chip", 0.0, 0.35, TRAFFIC)
	_lamp(b, "red", -0.5, -0.2, "table", 1); _lamp(b, "yellow", 0.0, -0.2, "table", 3); _lamp(b, "green", 0.5, -0.2, "table", 4)
	b.wire("chip", "Red", "red", "On"); b.wire("chip", "Yellow", "yellow", "On"); b.wire("chip", "Green", "green", "On")
static func _s_traffic_light() -> Array:
	return [["wait", 0.3], ["in", "red", "On", "==", 1], ["wait", 1.2], ["in", "green", "On", "==", 1], ["in", "red", "On", "==", 0], ["wait", 1.2], ["in", "yellow", "On", "==", 1]]   # red 0.1 to 1.3 s, green to 2.5 s, yellow to 3.7 s: each look is 0.2 s inside its colour (settle 0.8 s + the waits)

const LATCH := """--@inputs Set Reset
--@outputs Q
function on_input(name, v)
  if v == 0 then return end
  if name == "Set" then outputs.Q = 1 end
  if name == "Reset" then outputs.Q = 0 end
end
"""
static func _b_latch(b: ZooBuilder) -> void:
	b.table()
	_gadget(b, "set", "gadget_button", -0.6, 0.3, {"cfg": {"duration": 0.15}}); _gadget(b, "reset", "gadget_button", 0.6, 0.3, {"cfg": {"duration": 0.15}})
	_on_table_chip(b, "chip", 0.0, 0.3, LATCH); _lamp(b, "lamp", 0.0, -0.2, "table", 2)
	b.wire("set", "Out", "chip", "Set"); b.wire("reset", "Out", "chip", "Reset"); b.wire("chip", "Q", "lamp", "On")
static func _s_latch() -> Array:
	return [["use", "set"], ["wait", 0.5], ["in", "lamp", "On", "==", 1], ["use", "reset"], ["wait", 0.5], ["in", "lamp", "On", "==", 0]]

const COMBO := """--@inputs A B C
--@outputs Open
-- The code is A, B, C. A wrong button starts over.
local code = {"A", "B", "C"}
state.at = 0
function on_input(name, v)
  if v == 0 then return end
  if name == code[state.at + 1] then state.at = state.at + 1 else state.at = (name == "A") and 1 or 0 end
  if state.at == 3 then
    state.at = 0
    outputs.Open = 1
    timer("shut", 3, false)
  end
end
function on_timer(name) outputs.Open = 0 end
"""
static func _b_combo_lock(b: ZooBuilder) -> void:
	b.table()
	for k: Array in [["a", -0.6], ["b", 0.0], ["c", 0.6]]: _gadget(b, k[0], "gadget_button", k[1], 0.3, {"cfg": {"duration": 0.12}})
	_on_table_chip(b, "chip", 0.0, -0.2, COMBO); _lamp(b, "lamp", 0.0, -0.5, "table", 4)
	b.wire("a", "Out", "chip", "A"); b.wire("b", "Out", "chip", "B"); b.wire("c", "Out", "chip", "C"); b.wire("chip", "Open", "lamp", "On")
static func _s_combo_lock() -> Array:
	return [["use", "b"], ["wait", 0.3], ["use", "a"], ["wait", 0.3], ["use", "c"], ["wait", 0.3], ["in", "lamp", "On", "==", 0], ["use", "a"], ["wait", 0.3], ["use", "b"], ["wait", 0.3], ["use", "c"], ["wait", 0.4], ["in", "lamp", "On", "==", 1], ["wait", 3.2], ["in", "lamp", "On", "==", 0]]

const VEND := """--@inputs Coin Select
--@outputs Push Credit
state.credit = 0
function on_input(name, v)
  if v == 0 then return end
  if name == "Coin" then state.credit = state.credit + 1 end
  if name == "Select" and state.credit > 0 then
    state.credit = state.credit - 1
    outputs.Push = 1
    timer("back", 1.6, false)
  end
  outputs.Credit = state.credit
end
function on_timer(name) outputs.Push = 0 end
"""
static func _b_vending(b: ZooBuilder) -> void:
	_pusher(b, -0.2, 3)   # a yellow crate on the red row
	b.floor_prop("coin", "gadget_button", -1.2, 1.6, {"frozen": true, "cfg": {"duration": 0.15}}); b.floor_prop("select", "gadget_button", -0.5, 1.6, {"frozen": true, "cfg": {"duration": 0.15}})
	_chip(b, "chip", Vector3(-1.1, 0.3, 0.9), VEND)   # beside the piston, out of the crate's way and not in front of it
	b.wire("coin", "Out", "chip", "Coin"); b.wire("select", "Out", "chip", "Select"); b.wire("chip", "Push", "piston", "Extend")
static func _s_vending() -> Array:
	return [["mark"], ["use", "select"], ["wait", 1.6], ["moved", "crate", 0.0, 0.2], ["use", "coin"], ["wait", 0.3], ["use", "select"], ["wait", 1.8], ["moved", "crate", 0.8]]

const ELEV := """--@inputs Up Down
--@outputs Extend
function on_input(name, v)
  if v == 0 then return end
  outputs.Extend = (name == "Up") and 1 or 0
end
"""
static func _b_elevator_call(b: ZooBuilder) -> void:
	_lift(b, 3.0)
	b.floor_prop("up", "gadget_button", 2.0, 0.3, {"frozen": true, "cfg": {"duration": 0.15}}); b.floor_prop("down", "gadget_button", 2.0, -0.4, {"frozen": true, "cfg": {"duration": 0.15}})
	_chip(b, "chip", Vector3(2.0, 0.3, 1.0), ELEV)
	b.wire("up", "Out", "chip", "Up"); b.wire("down", "Out", "chip", "Down"); b.wire("chip", "Extend", "piston", "Extend")
static func _s_elevator_call() -> Array:
	return [["mark"], ["use", "up"], ["wait", 1.8], ["rise", "pallet", 2.2], ["use", "down"], ["wait", 2.2], ["rise", "pallet", -0.2, 0.3]]

const ALARM := """--@inputs Distance Hit
--@outputs Alarm
function on_tick(dt)
  outputs.Alarm = (inputs.Hit ~= 0 and inputs.Distance < 2.5) and 1 or 0
end
"""
static func _b_tripwire_alarm(b: ZooBuilder) -> void:
	b.floor_prop("ranger", "gadget_ranger", 0.0, 1.8, {"frozen": true})
	b.floor_prop("wall", "proto_box_c", 0.0, -1.8, {"frozen": true}); b.top_prop("wall_top", "proto_box_c", "wall", 0.0, -1.8, {"frozen": true})   # a tall target
	b.floor_prop("intruder", "proto_barrel_a", 1.8, -0.5)
	_chip(b, "chip", Vector3(-1.5, 0.3, 1.8), ALARM)
	b.floor_prop("post", "proto_box_c", -1.3, 0.0, {"frozen": true}); b.top_prop("lamp", "gadget_lamp", "post", -1.3, 0.0, {"frozen": true, "tint": 1})   # the alarm lamp on a post: seen from far
	b.wire("ranger", "Distance", "chip", "Distance"); b.wire("ranger", "Hit", "chip", "Hit"); b.wire("chip", "Alarm", "lamp", "On")
static func _s_tripwire_alarm() -> Array:
	return [["wait", 0.6], ["in", "lamp", "On", "==", 0], ["teleport", "intruder", Vector3(0, 0.4, 0.0)], ["wait", 0.8], ["in", "lamp", "On", "==", 1]]

const PIXEL := """--@inputs Add
--@outputs Screen:string
state.n = state.n or 0
local function draw()
  gfx.clear(gfx.color.navy)
  gfx.text(4, 12, tostring(state.n), gfx.color.white)
end
function on_input(name, v)
  if name == "Add" and v ~= 0 then state.n = state.n + 1 end
  draw()
end
function on_tick(dt)
  if not state.drawn then
    state.drawn = true
    draw()
  end
end
"""
static func _b_pixel_counter(b: ZooBuilder) -> void:
	b.table()
	_gadget(b, "button", "gadget_button", -0.5, 0.3, {"cfg": {"duration": 0.15}}); _on_table_chip(b, "chip", 0.1, 0.3, PIXEL)
	b.top_prop("screen", "gadget_pixelscreen", "table", 0.0, -0.4, {"frozen": true, "yaw": 180.0})
	b.wire("button", "Out", "chip", "Add"); b.wire("chip", "Screen", "screen", "Link")
static func _s_pixel_counter() -> Array:
	return [["wait", 0.4], ["use", "button"], ["wait", 0.5], ["use", "button"], ["wait", 0.5], ["drawn", "screen"], ["px", "screen", 6]]

static func _b_lever_gate(b: ZooBuilder) -> void:
	b.floor_prop("post", "proto_box_c", 0.0, 0.0, {"frozen": true})
	b.top_prop("lever", "gadget_lever", "post", 0.0, 0.0)
	b.hinge("lever", "post", b.pos_of("lever") + Vector3(0, -0.4, 0), Vector3.RIGHT, 45.0)
	_door(b, "door", 0.0, -2.0)
	b.wire("lever", "Pulled", "door", "Open")
static func _s_lever_gate() -> Array:
	return [["mark"], ["use", "lever"], ["wait", 1.8], ["out", "lever", "Pulled", "==", 1], ["moved", "door", 1.0]]

# ---- 21-30 -----------------------------------------------------------------------------------------------------
static func _b_pallet_cart(b: ZooBuilder) -> void:
	_cart(b)
	b.floor_prop("toggle", "gadget_toggle", 2.2, 0.0, {"frozen": true})
	for w in ["w1", "w2", "w3", "w4"]: b.wire("toggle", "Out", w, "Drive")
static func _s_pallet_cart() -> Array:
	return [["wait", 0.8], ["mark"], ["use", "toggle"], ["wait", 2.4], ["moved", "body", 3.0]]

static func _b_sofa_car(b: ZooBuilder) -> void:
	b.add("body", "furniture_couch", Vector3(0, 0.75, 0), {})
	for s: Array in [[-1.1, -0.4, "w1"], [1.1, -0.4, "w2"], [-1.1, 0.4, "w3"], [1.1, 0.4, "w4"]]: b.wheel(s[2], "body", s[0], s[1])
	b.top_prop("seat", "gadget_controlseat", "body", 0.0, 0.2, {"yaw": 180.0})
	b.weld("seat", "body")
	for w in ["w1", "w2", "w3", "w4"]:
		b.wire("seat", "Y", w, "Drive"); b.wire("seat", "X", w, "Steer"); b.wire("seat", "Brake", w, "Brake")
static func _s_sofa_car() -> Array:
	return [["wait", 0.8], ["mark"], ["set", "seat", "Y", 1], ["wait", 2.4], ["moved", "body", 3.0], ["set", "seat", "Y", 0], ["mark"], ["set", "seat", "X", 1], ["wait", 2.0], ["turned", "body", 25.0]]

const MIX := """--@inputs X Y
--@outputs L R
function on_input(name, v)
  outputs.L = math.clamp(inputs.Y + inputs.X, -1, 1)
  outputs.R = math.clamp(inputs.Y - inputs.X, -1, 1)
end
"""
static func _b_tank(b: ZooBuilder) -> void:
	_tracked(b)
	b.top_prop("seat", "gadget_controlseat", "body", 0.0, 0.1, {"yaw": 180.0}); b.weld("seat", "body")
	b.add("chip", "gadget_chip", Vector3(0.0, float(b.tops["body"]) + 0.07, 0.45), {"code": MIX}); b.weld("chip", "body", Vector3(0, float(b.tops["body"]), 0.45))
	b.wire("seat", "X", "chip", "X"); b.wire("seat", "Y", "chip", "Y"); b.wire("chip", "L", "wl", "Drive"); b.wire("chip", "R", "wr", "Drive")
static func _s_tank() -> Array:
	return [["wait", 0.8], ["mark"], ["set", "seat", "Y", 1], ["wait", 2.0], ["moved", "body", 3.0], ["set", "seat", "Y", 0], ["wait", 0.8], ["mark"], ["set", "seat", "X", 1], ["wait", 1.6], ["turned", "body", 40.0], ["moved", "body", 0.0, 1.5]]

const ROVER := """--@inputs Seen Distance Bearing Wall Go
--@outputs L R
-- The switch sets it going. The radar sees loose things; the ranger in front sees walls: it turns away from both.
function on_tick(dt)
  if inputs.Go == 0 then
    outputs.L = 0
    outputs.R = 0
  elseif (inputs.Seen ~= 0 and inputs.Distance < 4.5) or inputs.Wall < 3 then
    outputs.L = 0.7
    outputs.R = -0.7
  else
    outputs.L = 0.8
    outputs.R = 0.8
  end
end
"""
static func _b_rover_avoider(b: ZooBuilder) -> void:
	_tracked(b)
	b.add("radar", "gadget_radar", Vector3(0, 0.67, -0.38)); b.weld("radar", "body", Vector3(0, 0.47, -0.38))
	b.add("chip", "gadget_chip", Vector3(0, 0.54, 0.3), {"code": ROVER}); b.weld("chip", "body", Vector3(0, 0.47, 0.3))
	b.add("ranger", "gadget_ranger", Vector3(-0.5, 0.67, -0.4)); b.weld("ranger", "body", Vector3(-0.5, 0.47, -0.4)); b.wire("ranger", "Distance", "chip", "Wall")
	b.wire("radar", "Seen", "chip", "Seen"); b.wire("radar", "Distance", "chip", "Distance"); b.wire("radar", "Bearing", "chip", "Bearing")
	b.wire("chip", "L", "wl", "Drive"); b.wire("chip", "R", "wr", "Drive")
	b.floor_prop("obstacle", "proto_barrel_a", 1.8, 1.2)
	b.floor_prop("toggle", "gadget_toggle", 1.3, 2.3, {"frozen": true}); b.wire("toggle", "Out", "chip", "Go")
static func _s_rover_avoider() -> Array:
	return [["wait", 0.8], ["use", "toggle"], ["mark"], ["wait", 1.2], ["moved", "body", 2.0], ["ahead", "obstacle", "body", 3.2], ["mark"], ["wait", 2.2], ["turned", "body", 20.0]]

static func _b_jet_sled(b: ZooBuilder) -> void:
	b.floor_prop("pallet", "proto_pallet_small", 0.0, 0.0)
	b.top_prop("thruster", "gadget_thruster", "pallet", 0.0, 0.6, {"pitch": -90.0})
	b.weld("pallet", "thruster")
	b.floor_prop("button", "gadget_button", 2.0, 0.0, {"frozen": true, "cfg": {"duration": 3.0}})
	_chip(b, "chip", Vector3(2.0, 0.3, 0.8), HOP)
	b.wire("button", "Out", "chip", "Go"); b.wire("chip", "Force", "thruster", "Force")
static func _s_jet_sled() -> Array:
	return [["mark"], ["use", "button"], ["wait", 2.0], ["moved", "pallet", 3.0]]

const LIFT_PANEL := """--@inputs Height
--@outputs Extend
-- The exhibit panel offers Height (0 to 1): the lift goes there.
function on_input(name, v)
  if name == "Height" then outputs.Extend = math.clamp(v, 0, 1) end
end
"""
static func _b_exhibit_lift(b: ZooBuilder) -> void:
	_lift(b, 3.0)
	b.floor_prop("stand", "gadget_exhibit", 2.2, 0.0, {"frozen": true, "yaw": -90.0, "cfg": {"title": "Lift"}})
	_chip(b, "chip", Vector3(2.2, 0.3, 1.2), LIFT_PANEL)
	b.wire("chip", "Extend", "piston", "Extend"); b.wire("chip", "Extend", "stand", "Link")
static func _s_exhibit_lift() -> Array:
	return [["mark"], ["use", "stand"], ["viewing", "stand"], ["exhibit", "stand", "Height", "0.8"], ["wait", 2.0], ["rise", "pallet", 1.8], ["exhibit", "stand", "Height", "0"], ["wait", 2.4], ["rise", "pallet", -0.2, 0.3]]

const STICK := """--@inputs X Y
--@outputs Left Right Up Down
function on_input(name, v)
  outputs.Left = (inputs.X < -0.5) and 1 or 0
  outputs.Right = (inputs.X > 0.5) and 1 or 0
  outputs.Down = (inputs.Y < -0.5) and 1 or 0
  outputs.Up = (inputs.Y > 0.5) and 1 or 0
end
"""
static func _b_joystick_lamps(b: ZooBuilder) -> void:
	b.table()
	b.floor_prop("seat", "gadget_controlseat", 1.9, 0.2, {"frozen": true})   # beside the table: its back does not hide the lamps
	_on_table_chip(b, "chip", 0.0, 0.0, STICK)
	_lamp(b, "left", -0.55, 0.0, "table", 3); _lamp(b, "right", 0.55, 0.0, "table", 3); _lamp(b, "up", 0.0, -0.35, "table", 4); _lamp(b, "down", 0.0, 0.35, "table", 1)
	b.wire("seat", "X", "chip", "X"); b.wire("seat", "Y", "chip", "Y")
	for k in ["Left", "Right", "Up", "Down"]: b.wire("chip", k, k.to_lower(), "On")
static func _s_joystick_lamps() -> Array:
	return [["set", "seat", "X", 1], ["wait", 0.3], ["in", "right", "On", "==", 1], ["in", "left", "On", "==", 0], ["set", "seat", "X", -1], ["wait", 0.3], ["in", "left", "On", "==", 1], ["set", "seat", "X", 0], ["set", "seat", "Y", 1], ["wait", 0.3], ["in", "up", "On", "==", 1], ["set", "seat", "Y", -1], ["wait", 0.3], ["in", "down", "On", "==", 1], ["in", "up", "On", "==", 0]]

static func _b_brake_lever_cart(b: ZooBuilder) -> void:
	_cart(b)
	b.top_prop("lever", "gadget_lever", "body", 0.0, 0.0)
	b.hinge("lever", "body", b.pos_of("lever") + Vector3(0, -0.4, 0), Vector3.BACK, 45.0)   # swings sideways, so driving does not throw it
	b.floor_prop("toggle", "gadget_toggle", 2.2, 0.0, {"frozen": true})
	for w in ["w1", "w2", "w3", "w4"]:
		b.wire("toggle", "Out", w, "Drive"); b.wire("lever", "Pulled", w, "Brake")
static func _s_brake_lever_cart() -> Array:
	return [["wait", 0.8], ["use", "toggle"], ["wait", 1.6], ["speed", "body", 2.0], ["near", "lever"], ["use", "lever"], ["wait", 2.4], ["speed", "body", 0.0, 0.5]]

const LOCK := """--@inputs A B
--@outputs OpenA OpenB
-- A door opens only when the other one is shut.
outputs.OpenA = 0
outputs.OpenB = 0
local function try(me, other)
  if outputs[other] == 0 then
    outputs[me] = 1
    timer(me, 2.5, false)
  end
end
function on_input(name, v)
  if v == 0 then return end
  if name == "A" then try("OpenA", "OpenB") end
  if name == "B" then try("OpenB", "OpenA") end
end
function on_timer(name) outputs[name] = 0 end
"""
static func _b_airlock(b: ZooBuilder) -> void:
	b.table()
	_gadget(b, "a", "gadget_button", -0.5, 0.3, {"cfg": {"duration": 0.15}}); _gadget(b, "b", "gadget_button", 0.5, 0.3, {"cfg": {"duration": 0.15}})
	_on_table_chip(b, "chip", 0.0, -0.2, LOCK)
	_door(b, "door_a", -1.5, -2.0); _door(b, "door_b", 1.5, -2.0)
	b.wire("a", "Out", "chip", "A"); b.wire("b", "Out", "chip", "B"); b.wire("chip", "OpenA", "door_a", "Open"); b.wire("chip", "OpenB", "door_b", "Open")
static func _s_airlock() -> Array:
	return [["use", "a"], ["wait", 0.4], ["in", "door_a", "Open", "==", 1], ["use", "b"], ["wait", 0.4], ["in", "door_b", "Open", "==", 0], ["wait", 2.6], ["in", "door_a", "Open", "==", 0], ["use", "b"], ["wait", 0.4], ["in", "door_b", "Open", "==", 1]]

const COMPASS := """--@inputs Yaw
--@outputs Text:string
function on_input(name, v)
  local a = v
  if a < 0 then a = a + 360 end
  local names = {"AHEAD", "RIGHT", "BEHIND", "LEFT"}
  outputs.Text = names[math.floor((a + 45) / 90) % 4 + 1]
end
"""
static func _b_compass(b: ZooBuilder) -> void:
	b.table()
	b.floor_prop("seat", "gadget_controlseat", 1.9, 0.2, {"frozen": true})   # beside the table: its back does not hide the screen
	_on_table_chip(b, "chip", 0.0, 0.3, COMPASS)
	b.top_prop("screen", "gadget_screen", "table", 0.0, -0.4, {"frozen": true, "yaw": 180.0})
	b.wire("seat", "Yaw", "chip", "Yaw"); b.wire("chip", "Text", "screen", "Text")
static func _s_compass() -> Array:
	return [["set", "seat", "Yaw", 90], ["wait", 0.3], ["in", "screen", "Text", "==", "RIGHT"], ["set", "seat", "Yaw", -90], ["wait", 0.3], ["in", "screen", "Text", "==", "LEFT"], ["set", "seat", "Yaw", 170], ["wait", 0.3], ["in", "screen", "Text", "==", "BEHIND"]]
