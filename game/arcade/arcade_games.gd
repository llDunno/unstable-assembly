class_name ArcadeGames
extends RefCounted
## OWNER P3. Three finished games in BlockLua for the pixel screens: Pong (two players or one against the machine), Snake
## and Brick Breaker. Each is a chip program that reads a control seat (X, Y, Fire, Seated), draws with gfx and can beep through a
## speaker (Beep and Sound). The chip editor lists them under "Arcade: ...", and the arcade hall map has a cabinet of each.
const PONG := """--@inputs Y Fire Y2 Fire2 Seated Seated2
--@outputs Screen:string Beep Sound:string
-- PONG for a 32x32 pixel screen. Wire a control seat to Y, Fire and Seated (left player) and a second seat
-- to Y2, Fire2 and Seated2 (right player); without one the right paddle plays itself. First to 5 wins.
-- Wire Screen to the screen's Link, Beep to a speaker's Play and Sound to its Sound.
local W, H = 32, 32
local TOP, BOTTOM = 7, 30
local PH = 6
local WIN = 5
local S = state
S.mode = S.mode or "title"
S.t = S.t or 0
S.lock = S.lock or 0
S.idle = S.idle or 0

local function beep(name)
  outputs.Sound = name
  outputs.Beep = 1
  timer("beep", 0.1, false)
end

function on_timer(name)
  if name == "beep" then outputs.Beep = 0 end
end

local function serve(dir)
  local a = (math.random() - 0.5) * 0.9
  S.bx = W / 2
  S.by = (TOP + BOTTOM) / 2
  S.sp = 13
  S.vx = dir * S.sp * math.cos(a)
  S.vy = S.sp * math.sin(a)
  S.hold = 0.8
end

local function start()
  S.mode = "play"
  S.p1 = (TOP + BOTTOM) / 2
  S.p2 = S.p1
  S.s1 = 0
  S.s2 = 0
  S.idle = 0
  serve(1)
  beep("coin")
end

local function limit(y) return math.clamp(y, TOP + PH / 2, BOTTOM - PH / 2) end

local function bounce(dir, py)
  S.sp = math.min(S.sp * 1.06, 30)
  local a = (S.by - py) / (PH / 2 + 1) * 0.9
  S.vx = dir * S.sp * math.cos(a)
  S.vy = S.sp * math.sin(a)
  beep("click")
end

local function point(who)
  if who == 1 then S.s1 = S.s1 + 1 else S.s2 = S.s2 + 1 end
  if S.s1 >= WIN or S.s2 >= WIN then
    S.mode = "over"
    S.winner = who
    S.lock = 1.5
    beep("round_win")
  else
    beep("coin")
    serve(who == 1 and 1 or -1)
  end
end

local function update(dt)
  S.p1 = limit(S.p1 - inputs.Y * 22 * dt)
  if inputs.Seated2 ~= 0 then
    S.p2 = limit(S.p2 - inputs.Y2 * 22 * dt)
  else
    local d = S.by - S.p2
    if math.abs(d) > 1.5 then S.p2 = limit(S.p2 + math.sign(d) * 11 * dt) end
  end
  if inputs.Seated == 0 and inputs.Seated2 == 0 then S.idle = S.idle + dt else S.idle = 0 end
  if S.idle > 10 then S.mode = "title" end
  if S.hold > 0 then
    S.hold = S.hold - dt
    return
  end
  S.bx = S.bx + S.vx * dt
  S.by = S.by + S.vy * dt
  if S.by < TOP + 1 then S.by = TOP + 1; S.vy = math.abs(S.vy); beep("click") end
  if S.by > BOTTOM then S.by = BOTTOM; S.vy = -math.abs(S.vy); beep("click") end
  if S.vx < 0 and S.bx <= 5 and S.bx >= 1 and math.abs(S.by - S.p1) <= PH / 2 + 1 then
    S.bx = 5
    bounce(1, S.p1)
  elseif S.vx > 0 and S.bx >= 27 and S.bx <= 31 and math.abs(S.by - S.p2) <= PH / 2 + 1 then
    S.bx = 27
    bounce(-1, S.p2)
  end
  if S.bx < 0 then point(2) elseif S.bx > W then point(1) end
end

local function draw()
  gfx.clear(0)
  if S.mode == "title" then
    gfx.text(8, 6, "PONG", 10)
    gfx.rect(8, 13, 15, 1, 5)
    if inputs.Seated + inputs.Seated2 == 0 then
      gfx.text(0, 18, "SIT DOWN", 6)
    elseif math.floor(S.t * 2) % 2 == 0 then
      gfx.text(8, 18, "FIRE", 7)
    end
    gfx.rect(2, 24, 2, 6, 12)
    gfx.rect(28, 24, 2, 6, 9)
    gfx.rect(15, 26, 2, 2, 7)
    return
  end
  gfx.rect(0, TOP - 1, W, 1, 5)
  gfx.rect(0, BOTTOM + 1, W, 1, 5)
  for y = TOP + 1, BOTTOM, 4 do gfx.rect(15, y, 2, 2, 5) end
  gfx.text(8, 0, S.s1, 12)
  gfx.text(21, 0, S.s2, 9)
  gfx.rect(2, math.floor(S.p1 - PH / 2), 2, PH, 12)
  gfx.rect(28, math.floor(S.p2 - PH / 2), 2, PH, 9)
  gfx.rect(math.floor(S.bx - 1), math.floor(S.by - 1), 2, 2, 7)
  if S.mode == "over" then
    gfx.rect(1, 11, 30, 13, 0)
    gfx.box(1, 11, 30, 13, 10)
    gfx.text(2, 13, "P" .. S.winner .. " WINS", 10)
    if S.lock <= 0 and math.floor(S.t * 2) % 2 == 0 then gfx.text(8, 18, "FIRE", 7) end
  end
end

function on_tick(dt)
  S.t = S.t + dt
  if S.lock > 0 then S.lock = S.lock - dt end
  if S.mode == "play" then
    update(dt)
  elseif S.lock <= 0 and (inputs.Fire ~= 0 or inputs.Fire2 ~= 0) then
    start()
  end
  draw()
end
"""

const SNAKE := """--@inputs X Y Fire Seated
--@outputs Screen:string Beep Sound:string
-- SNAKE for a 32x32 pixel screen. Wire a control seat to X, Y, Fire and Seated: steer with the movement keys,
-- eat the red dots, do not hit a wall or yourself. Fire starts a game.
-- Wire Screen to the screen's Link, Beep to a speaker's Play and Sound to its Sound.
local GW, GH = 15, 12
local OX, OY = 1, 7
local S = state
S.mode = S.mode or "title"
S.t = S.t or 0
S.lock = S.lock or 0
S.hi = S.hi or 0
S.idle = S.idle or 0

local function beep(name)
  outputs.Sound = name
  outputs.Beep = 1
  timer("beep", 0.1, false)
end

function on_timer(name)
  if name == "beep" then outputs.Beep = 0 end
end

local function occupied(x, y)
  for i = 1, #S.sx do
    if S.sx[i] == x and S.sy[i] == y then return true end
  end
  return false
end

local function place_food()
  for tries = 1, 60 do
    local x = math.random(0, GW - 1)
    local y = math.random(0, GH - 1)
    if not occupied(x, y) then
      S.fx = x
      S.fy = y
      return
    end
  end
  for y = 0, GH - 1 do
    for x = 0, GW - 1 do
      if not occupied(x, y) then
        S.fx = x
        S.fy = y
        return
      end
    end
  end
end

local function start()
  S.mode = "play"
  S.sx = { 7, 6, 5 }
  S.sy = { 6, 6, 6 }
  S.dx = 1
  S.dy = 0
  S.nx = 1
  S.ny = 0
  S.score = 0
  S.step = 0.2
  S.acc = 0
  S.idle = 0
  place_food()
  beep("coin")
end

local function die()
  S.mode = "over"
  S.lock = 1.5
  if S.score > S.hi then S.hi = S.score end
  beep("error")
end

local function advance()
  S.dx = S.nx
  S.dy = S.ny
  local x = S.sx[1] + S.dx
  local y = S.sy[1] + S.dy
  if x < 0 or y < 0 or x >= GW or y >= GH then die() return end
  local eating = x == S.fx and y == S.fy
  if not eating then
    table.remove(S.sx)
    table.remove(S.sy)
  end
  if occupied(x, y) then die() return end
  table.insert(S.sx, 1, x)
  table.insert(S.sy, 1, y)
  if eating then
    S.score = S.score + 1
    S.step = math.max(0.08, 0.2 - 0.012 * S.score)
    beep("coin")
    place_food()
  end
end

local function steer()
  if inputs.X == 0 and inputs.Y == 0 then return end
  if math.abs(inputs.X) >= math.abs(inputs.Y) then
    local d = math.sign(inputs.X)
    if S.dx == 0 then S.nx = d; S.ny = 0 end
  else
    local d = -math.sign(inputs.Y)
    if S.dy == 0 then S.ny = d; S.nx = 0 end
  end
end

local function cell(x, y, c)
  gfx.rect(OX + x * 2, OY + y * 2, 2, 2, c)
end

local function draw()
  gfx.clear(0)
  gfx.box(0, OY - 1, 32, 26, 5)
  if S.mode == "title" then
    gfx.text(6, 0, "SNAKE", 11)
    if inputs.Seated == 0 then gfx.text(0, 14, "SIT DOWN", 6)
    elseif math.floor(S.t * 2) % 2 == 0 then gfx.text(8, 14, "FIRE", 7) end
    gfx.text(0, 26, "BEST " .. S.hi, 5)
    return
  end
  gfx.text(1, 0, S.score, 7)
  gfx.text(17, 0, "HI " .. S.hi, 5)
  cell(S.fx, S.fy, 8)
  for i = #S.sx, 2, -1 do cell(S.sx[i], S.sy[i], i % 2 == 0 and 11 or 3) end
  cell(S.sx[1], S.sy[1], 10)
  if S.mode == "over" then
    gfx.rect(4, 8, 24, 17, 0)
    gfx.box(4, 8, 24, 17, 8)
    gfx.text(9, 10, "GAME", 8)
    gfx.text(9, 16, "OVER", 8)
    if S.lock <= 0 and math.floor(S.t * 2) % 2 == 0 then gfx.text(9, 26, "FIRE", 7) end
  end
end

function on_tick(dt)
  S.t = S.t + dt
  if S.lock > 0 then S.lock = S.lock - dt end
  if S.mode == "play" then
    steer()
    S.acc = S.acc + dt
    if inputs.Seated == 0 then S.idle = S.idle + dt else S.idle = 0 end
    if S.idle > 10 then S.mode = "title" end
    if S.acc >= S.step then
      S.acc = S.acc - S.step
      advance()
    end
  elseif S.lock <= 0 and inputs.Fire ~= 0 then
    start()
  end
  draw()
end
"""

const BREAKER := """--@inputs X Fire Seated
--@outputs Screen:string Beep Sound:string
-- BRICK BREAKER for the big 64x48 pixel screen. Wire a control seat to X, Fire and Seated: left and right move the
-- bat, Fire launches the ball. Clear the wall to reach the next, faster level; three lives.
-- Wire Screen to the screen's Link, Beep to a speaker's Play and Sound to its Sound.
local W, H = 64, 48
local COLS, ROWS = 10, 5
local BX0, BY0 = 2, 9
local BATY, BATW = 44, 10
local S = state
S.mode = S.mode or "title"
S.t = S.t or 0
S.lock = S.lock or 0
S.hi = S.hi or 0
S.idle = S.idle or 0

local function beep(name)
  outputs.Sound = name
  outputs.Beep = 1
  timer("beep", 0.1, false)
end

function on_timer(name)
  if name == "beep" then outputs.Beep = 0 end
end

local function wall()
  S.bricks = {}
  for i = 1, COLS * ROWS do S.bricks[i] = 1 end
  S.left = COLS * ROWS
end

local function stick()
  S.stuck = true
  S.armed = false
  S.bx = S.px
  S.by = BATY - 2
  S.vx = 0
  S.vy = 0
end

local function start()
  S.mode = "play"
  S.score = 0
  S.lives = 3
  S.level = 1
  S.px = W / 2
  S.idle = 0
  wall()
  stick()
  beep("coin")
end

local function launch()
  S.stuck = false
  S.sp = 22 + 3 * (S.level - 1)
  local a = math.clamp(inputs.X, -1, 1) * 0.5
  S.vx = S.sp * math.sin(a)
  S.vy = -S.sp * math.cos(a)
  beep("click")
end

local function lose_ball()
  S.lives = S.lives - 1
  if S.lives <= 0 then
    S.mode = "over"
    S.lock = 1.5
    if S.score > S.hi then S.hi = S.score end
    beep("error")
  else
    stick()
    beep("hit")
  end
end

local function hit_bricks()
  local c = math.floor((S.bx - BX0) / 6)
  local r = math.floor((S.by - BY0) / 3)
  if c < 0 or c >= COLS or r < 0 or r >= ROWS then return end
  local i = r * COLS + c + 1
  if S.bricks[i] == 0 then return end
  S.bricks[i] = 0
  S.left = S.left - 1
  S.score = S.score + (ROWS - r) * 10
  local cx = BX0 + c * 6 + 3
  local cy = BY0 + r * 3 + 1.5
  if math.abs(S.bx - cx) / 3 > math.abs(S.by - cy) / 1.5 then S.vx = -S.vx else S.vy = -S.vy end
  beep("click")
  if S.left <= 0 then
    S.level = S.level + 1
    wall()
    stick()
    beep("round_win")
  end
end

local function update(dt)
  S.px = math.clamp(S.px + inputs.X * 42 * dt, BATW / 2, W - BATW / 2)
  if inputs.Seated == 0 then S.idle = S.idle + dt else S.idle = 0 end
  if S.idle > 10 then S.mode = "title" end
  if S.stuck then
    S.bx = S.px
    S.by = BATY - 2
    if inputs.Fire == 0 then S.armed = true end
    if S.armed and inputs.Fire ~= 0 then launch() end
    return
  end
  S.bx = S.bx + S.vx * dt
  S.by = S.by + S.vy * dt
  if S.bx < 1 then S.bx = 1; S.vx = math.abs(S.vx); beep("click") end
  if S.bx > W - 2 then S.bx = W - 2; S.vx = -math.abs(S.vx); beep("click") end
  if S.by < 8 then S.by = 8; S.vy = math.abs(S.vy); beep("click") end
  if S.vy > 0 and S.by >= BATY - 2 and S.by <= BATY + 1 and math.abs(S.bx - S.px) <= BATW / 2 + 1 then
    local off = (S.bx - S.px) / (BATW / 2 + 1)
    S.vx = S.sp * 0.9 * off
    S.vy = -math.sqrt(math.max(S.sp * S.sp - S.vx * S.vx, 16))
    S.by = BATY - 2
    beep("click")
  end
  hit_bricks()
  if S.by > H then lose_ball() end
end

local function draw()
  gfx.clear(0)
  if S.mode == "title" then
    gfx.text(6, 6, "BRICK BREAKER", 10)
    for r = 0, 3 do
      for c = 0, 7 do gfx.rect(8 + c * 6, 16 + r * 3, 5, 2, 8 + r) end
    end
    if inputs.Seated == 0 then gfx.text(16, 34, "SIT DOWN", 6)
    elseif math.floor(S.t * 2) % 2 == 0 then gfx.text(12, 34, "PRESS FIRE", 7) end
    gfx.text(20, 42, "BEST " .. S.hi, 5)
    return
  end
  gfx.text(1, 1, S.score, 7)
  gfx.text(26, 1, "LV " .. S.level, 5)
  for i = 1, S.lives do gfx.rect(W - 4 * i - 1, 1, 3, 3, 8) end
  gfx.rect(0, 6, W, 1, 5)
  for r = 0, ROWS - 1 do
    for c = 0, COLS - 1 do
      if S.bricks[r * COLS + c + 1] == 1 then gfx.rect(BX0 + c * 6, BY0 + r * 3, 5, 2, 8 + r) end
    end
  end
  gfx.rect(math.floor(S.px - BATW / 2), BATY, BATW, 2, 6)
  gfx.rect(math.floor(S.bx - 1), math.floor(S.by - 1), 2, 2, 7)
  if S.stuck and math.floor(S.t * 2) % 2 == 0 then gfx.text(12, 30, "PRESS FIRE", 7) end
  if S.mode == "over" then
    gfx.rect(11, 18, 42, 14, 0)
    gfx.box(11, 18, 42, 14, 8)
    gfx.text(15, 21, "GAME OVER", 8)
    if S.lock <= 0 and math.floor(S.t * 2) % 2 == 0 then gfx.text(26, 27, "FIRE", 7) end
  end
end

function on_tick(dt)
  S.t = S.t + dt
  if S.lock > 0 then S.lock = S.lock - dt end
  if S.mode == "play" then
    update(dt)
  elseif S.lock <= 0 and inputs.Fire ~= 0 then
    start()
  end
  draw()
end
"""

## The program of a game by its constant name ("PONG", "SNAKE", "BREAKER").
static func code_of(game: String) -> String:
	match game:
		"PONG": return PONG
		"SNAKE": return SNAKE
	return BREAKER
