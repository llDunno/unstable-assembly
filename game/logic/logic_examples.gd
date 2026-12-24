class_name LogicExamples
extends RefCounted
## Template and built-in example scripts for the chip editor.
const TEMPLATE := """--@inputs A B
--@outputs Out
-- BlockLua (Lua 5.1 style). Runs on the server.
-- Events: on_input(name, value)   on_tick(dt) at 20 Hz   on_use(player) when E is pressed on the chip
--         on_timer(name) after timer(name, seconds, repeat)
-- inputs.A reads a wired input, outputs.Out = value writes an output, `state` survives re-uploads.

function on_input(name, value)
  outputs.Out = (inputs.A ~= 0 and inputs.B ~= 0) and 1 or 0
  print(name, value)
end
"""

const NAMES := ["Counter", "Door controller", "Traffic light", "Gate logic", "Trap", "Score counter", "Round timer (trusted)", "King of the hill (trusted)", "Arcade: Pong", "Arcade: Snake", "Arcade: Brick Breaker", "Robot: Rammer", "Robot: Dodger", "Robot: Hunter", "Script UI: shop stand", "Script UI: round HUD (trusted)", "Script UI: sign in the world"]

## The start page of a new chip (docs/plans/BLOCK_CODING.md 5.5): the example, one line about it, the gadgets it wants beside the chip.
const RECIPES := [
	{"name": "Door controller", "blurb": "Opens a door while a button is on and closes it 3 seconds later.", "gadgets": "a button and a door", "trusted": false},
	{"name": "Counter", "blurb": "Counts presses and shows the number on a screen.", "gadgets": "a button and a screen", "trusted": false},
	{"name": "Traffic light", "blurb": "Green, yellow and red lamps that change by themselves.", "gadgets": "three lamps", "trusted": false},
	{"name": "Gate logic", "blurb": "And, or, xor and majority of three inputs.", "gadgets": "three switches and some lamps", "trusted": false},
	{"name": "Trap", "blurb": "A plate opens the floor for 2 seconds.", "gadgets": "a pressure plate and a trapdoor or piston", "trusted": false},
	{"name": "Score counter", "blurb": "Counts points to a goal, then lights a lamp.", "gadgets": "buttons, a screen and a lamp", "trusted": false},
	{"name": "Round timer (trusted)", "blurb": "Press E to start a 60 second round with a clock for everyone.", "gadgets": "nothing else, but an admin must trust you first", "trusted": true},
]

const EXAMPLES := {
	"Counter": """--@inputs Add Reset
--@outputs Count Text:string
-- Wire a button to Add and a screen's Text input to Text.
state.count = state.count or 0

local function show()
  outputs.Count = state.count
  outputs.Text = "Count: " .. state.count
end

function on_input(name, value)
  if name == "Add" and value ~= 0 then state.count = state.count + 1 end
  if name == "Reset" and value ~= 0 then state.count = 0 end
  show()
end

show()
""",
	"Door controller": """--@inputs Button Keypad
--@outputs Open
-- Opens while a button or keypad signal is on and closes 3 seconds after both ended.
local OPEN_TIME = 3

function on_input(name, value)
  if value ~= 0 then
    outputs.Open = 1
    timer_stop("close")
  elseif inputs.Button == 0 and inputs.Keypad == 0 then
    timer("close", OPEN_TIME, false)
  end
end

function on_timer(name)
  if name == "close" then outputs.Open = 0 end
end
""",
	"Traffic light": """--@outputs Red Yellow Green
-- Wire the three outputs to lamps.
local phases = { {"Green", 4}, {"Yellow", 1.5}, {"Red", 4} }
state.i = state.i or 1

local function show()
  for _, p in ipairs(phases) do outputs[p[1]] = 0 end
  local cur = phases[state.i]
  outputs[cur[1]] = 1
  timer("next", cur[2], false)
end

function on_timer(name)
  state.i = state.i % #phases + 1
  show()
end

show()
""",
	"Gate logic": """--@inputs A B C
--@outputs And Or Xor Majority
function on_input()
  local a, b, c = inputs.A ~= 0, inputs.B ~= 0, inputs.C ~= 0
  local n = (a and 1 or 0) + (b and 1 or 0) + (c and 1 or 0)
  outputs.And = n == 3 and 1 or 0
  outputs.Or = n >= 1 and 1 or 0
  outputs.Xor = n % 2
  outputs.Majority = n >= 2 and 1 or 0
end
""",
	"Trap": """--@inputs Step
--@outputs Drop
-- Wire a pressure plate to Step and a trapdoor or piston to Drop.
-- When someone steps on the plate the floor opens after half a second and closes again after 2 seconds.
function on_input(name, value)
  if name == "Step" and value ~= 0 then
    timer("open", 0.5, false)
  end
end

function on_timer(name)
  if name == "open" then
    outputs.Drop = 1
    timer("close", 2, false)
  elseif name == "close" then
    outputs.Drop = 0
  end
end
""",
	"Score counter": """--@inputs Point Reset
--@outputs Score Text:string Won
-- Wire buttons or plates to Point and Reset, a screen to Text and a lamp to Won.
local GOAL = 5
state.score = state.score or 0

local function show()
  outputs.Score = state.score
  outputs.Text = "Score: " .. state.score .. " / " .. GOAL
  outputs.Won = state.score >= GOAL and 1 or 0
end

function on_input(name, value)
  if value == 0 then return end
  if name == "Point" then state.score = state.score + 1 end
  if name == "Reset" then state.score = 0 end
  show()
end

show()
""",
	"Round timer (trusted)": """-- TRUSTED: needs the game API, so an admin must /trust the chip's owner.
-- Press E on the chip to start a 60 second round with a clock on every screen. When it ends everyone is told.
local LENGTH = 60

function on_use(player)
  game.timer(LENGTH, "Round")
  game.announce("Round started!", 1, 0.85, 0.2, 3)
  timer("end", LENGTH, false)
end

function on_timer(name)
  if name == "end" then
    game.end_round("Round over", "Time is up", {})
  end
end
""",
	"King of the hill (trusted)": """-- TRUSTED: needs the game API, so an admin must /trust the chip's owner.
-- Stand within RADIUS metres of this chip to earn a point per second. First to GOAL wins the round.
local RADIUS, GOAL = 4, 30
state.pts = state.pts or {}
timer("second", 1, true)

function on_timer(name)
  for _, p in ipairs(game.players()) do
    local dx, dz = p.position.x - chip.x, p.position.z - chip.z
    if p.alive and math.sqrt(dx * dx + dz * dz) < RADIUS and math.abs(p.position.y - chip.y) < 3 then
      state.pts[p.name] = (state.pts[p.name] or 0) + 1
      game.set_score(p.id, state.pts[p.name])
      if state.pts[p.name] >= GOAL then
        game.announce(p.name .. " is the King of the Hill!", 1, 0.85, 0.2, 5)
        game.end_round("King of the Hill", p.name .. " wins", {p.id})
        state.pts = {}
      end
    end
  end
end
""",
	"Arcade: Pong": ArcadeGames.PONG,
	"Arcade: Snake": ArcadeGames.SNAKE,
	"Arcade: Brick Breaker": ArcadeGames.BREAKER,
	"Robot: Rammer": RobotExamples.RAMMER,
	"Robot: Dodger": RobotExamples.DODGER,
	"Robot: Hunter": RobotExamples.HUNTER,
	"Script UI: shop stand": """--@outputs Sold
-- A window for the player who presses E on this chip. Any player's chip may do this (no trust needed).
-- Esc or Close shuts it, arrow keys and Enter work. Only the player who pressed E sees it or the line "You chose".
local shop = ui.panel("shop", {title = "Mushroom stand", kind = "window"})
shop:text("gold", "Pick something")
shop:list("goods", {"Red cap  3", "Glow cap  8", "Giant cap  20"}, function(player, i)
  outputs.Sold = i                                        -- a wire carries it on
  shop:set_for(player, "gold", "You chose item " .. i)    -- only this player sees that line
end)
shop:button("bye", "Done", function(player) shop:hide(player) end)

function on_use(player) shop:show(player) end
""",
	"Script UI: round HUD (trusted)": """-- TRUSTED: needs the game API, so an admin must /trust the chip's owner. Everybody sees this panel; the standard banner is hidden while the chip runs
-- (stop the chip and it comes back). Put the chip where players are when it starts.
local hud = ui.panel("round", {title = "Mushroom hunt", slot = "right", to = "all"})
hud:timer("left", 180, {label = "Time"})
hud:bar("team", 0, {label = "Basket", color = "green"})
hud:text("mine", "You: 0")
game.hud_part("banner", false)

function on_game(name, data)
  if name == "score" then
    state.total = (state.total or 0) + 1
    hud:set("team", math.min(1, state.total / 40), {over = 0.4})          -- the client eases the bar
    hud:set_for(data.peer, "mine", "You: " .. data.score)                  -- one player's own value
  end
end
""",
	"Script UI: sign in the world": """--@inputs Level
-- A sign that hangs over the chip, seen by anyone near. Any player's chip may do this. Wire a number 0 to 100 to Level.
local sign = ui.panel("tank", {at = "chip", range = 20, title = "Water tank"})
sign:text("name", "Water tank")
sign:bar("lvl", 0, {color = "blue"})

function on_input(name, v)
  if name == "Level" then sign:set("lvl", v / 100, {text = math.floor(v) .. " %"}) end
end
""",
}
