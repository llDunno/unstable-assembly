extends LessonMap
## Lesson 3, Your first chip. Three small machines, each a button, a chip and a screen (the first with three lamps, the last
## with a red alarm lamp). The chips run BlockLua that the player reads, changes and extends in the code editor.
const TOP := 0.75
const CODE_COUNT := """--@inputs Add Reset
--@outputs B1 B2 B4 Text:string
-- A chip is a tiny program. Press the button: the three lamps count in binary (1 2 4).
state.n = state.n or 0

local function show()
  outputs.B1 = state.n % 2
  outputs.B2 = math.floor(state.n / 2) % 2
  outputs.B4 = math.floor(state.n / 4) % 2
  outputs.Text = "Count: " .. state.n
end

function on_input(name, value)
  if value ~= 0 then
    if name == "Add" then state.n = (state.n + 1) % 8 else state.n = 0 end
  end
  show()
end

show()
"""
const CODE_STEP := """--@inputs Add
--@outputs Text:string
-- Every press adds one. Change the 1 to a 2 and press Upload (Ctrl+Enter).
state.n = state.n or 0

function on_input(name, value)
  if value ~= 0 then
    state.n = state.n + 1
    outputs.Text = "Count: " .. state.n
  end
end

outputs.Text = "Count: " .. state.n
"""
const CODE_ALARM := """--@inputs Add
--@outputs Text:string Alarm
-- The Alarm output is wired to the red lamp but nothing ever sets it.
-- Add a line so that Alarm becomes 1 once the count reaches 5.
state.n = state.n or 0

function on_input(name, value)
  if value ~= 0 then
    state.n = state.n + 1
    outputs.Text = "Count: " .. state.n
  end
end

outputs.Text = "Count: " .. state.n
outputs.Alarm = 0
"""

func lesson_id() -> String: return "chip"
func kit() -> Array: return ["tool:wire", "tool:physgun", "tool:remover"]

func _props() -> Array:
	var out := []
	for i in 3:
		var x: float = CX[i]
		out.append(["furniture_table_medium_long", Vector3(x, G, 46.0), 0.0, true, ""])
		out.append(["gadget_button", Vector3(x - 0.8, G + TOP, 46.3), 0.0, true, "b%d_add" % i])
		out.append(["gadget_chip", Vector3(x - 0.2, G + TOP, 46.0), 0.0, true, "b%d_chip" % i])
		out.append(["gadget_screen", Vector3(x - 2.3, G, 46.0), 0.0, true, "b%d_screen" % i])
	out.append(["gadget_button", Vector3(CX[0] - 0.8, G + TOP, 45.7), 0.0, true, "b0_reset"])
	for k in 3: out.append(["gadget_lamp", Vector3(CX[0] + 0.2 + k * 0.5, G + TOP, 46.0), 0.0, true, "b0_lamp%d" % k])
	out.append(["gadget_lamp", Vector3(CX[2] + 0.5, G + TOP, 46.0), 0.0, true, "b2_lamp"])
	return out

func _wire(world: World, tags: Dictionary) -> void:
	var lm := world.logic
	var codes := [CODE_COUNT, CODE_STEP, CODE_ALARM]
	for i in 3:
		var chip: Gadget = lm.gadgets.get(tags.get("b%d_chip" % i, 0))
		if chip != null:
			var e := lm.upload_code(chip, codes[i])
			if e != "": push_error("lesson chip %d: %s" % [i, e])
		wire(world, tags, "b%d_add" % i, "Out", "b%d_chip" % i, "Add")
		wire(world, tags, "b%d_chip" % i, "Text", "b%d_screen" % i, "Text")
	wire(world, tags, "b0_reset", "Out", "b0_chip", "Reset")
	for k in 3: wire(world, tags, "b0_chip", ["B1", "B2", "B4"][k], "b0_lamp%d" % k, "On")
	wire(world, tags, "b2_chip", "Alarm", "b2_lamp", "On")

## The number in the chip's "Count: n" text, or -1.
static func count_of(chip: Gadget) -> int:
	var t := str(chip.outs.get("Text", ""))
	return int(t.get_slice(": ", 1)) if t.begins_with("Count: ") else -1

func check(g: LessonGuide) -> void:
	var c0 := g.gadget("b0_chip"); var c1 := g.gadget("b1_chip"); var c2 := g.gadget("b2_chip")
	if not g.done[0] and c0 != null and count_of(c0) >= 3: g.finish(0)
	if not g.done[1] and c1 != null:
		var n := count_of(c1)
		if n >= 0 and g.scratch.has("n1") and n - int(g.scratch.n1) == 2 and c1.code != CODE_STEP: g.finish(1)
		if n >= 0: g.scratch["n1"] = n
	if not g.done[2] and c2 != null and count_of(c2) >= 5:
		var lamp := g.gadget("b2_lamp")
		if lamp != null and float(lamp.ins.get("On", 0.0)) > 0.5: g.finish(2)

func _signs() -> Array:
	return [["COUNTER", Vector3(CX[0], G + 2.5, 44.6), 0.0, 2.4, 0.7], ["STEP", Vector3(CX[1], G + 2.5, 44.6), 0.0, 1.8, 0.7], ["ALARM", Vector3(CX[2], G + 2.5, 44.6), 0.0, 2.0, 0.7]]
