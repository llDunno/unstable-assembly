extends Node
## Builds the two example cartridges with the game's own tools: blocks, props, wires and chips are put into a real flatgrass world
## through the voxel, prop and logic managers, copied with Blueprint.capture (the same call the Blueprint tool uses) and written to
## data/cartridges/. Run:  ./gd run -- --server --map=flatgrass --port=31105 --no-save --test=res://tests/l2_make_carts.gd
const KOTH_CODE := """--@outputs Held
-- King of the Hill. Stand on the hill (within RADIUS metres of this chip) to earn a point a second.
-- First to GOAL points wins the round. The lamps wired to Held glow while somebody holds the hill.
local RADIUS, GOAL = 4, 30
state.pts = state.pts or {}
timer("second", 1, true)

function on_timer(name)
  if game.mode().phase ~= 2 then return end
  local holders = 0
  for _, p in ipairs(game.players()) do
    local dx, dz = p.position.x - chip.x, p.position.z - chip.z
    if p.alive and math.sqrt(dx * dx + dz * dz) < RADIUS and math.abs(p.position.y - chip.y) < 3 then
      holders = holders + 1
      state.pts[p.name] = (state.pts[p.name] or 0) + 1
      game.set_score(p.id, state.pts[p.name])
      if state.pts[p.name] >= GOAL then
        game.announce(p.name .. " is the King of the Hill!", 1, 0.85, 0.2, 5)
        game.end_round("King of the Hill", p.name .. " wins", {p.id})
        state.pts = {}
        outputs.Held = 0
        return
      end
    end
  end
  outputs.Held = holders > 0 and 1 or 0
  local best, who = 0, nil
  for name, n in pairs(state.pts) do
    if n > best then best, who = n, name end
  end
  if who then game.hud("lead", who .. " leads: " .. best .. " / " .. GOAL)
  else game.hud("lead", "Hold the hill. First to " .. GOAL .. " wins") end
end
"""
const POTATO_CODE := """--@outputs Fuse Boom
-- HOT POTATO. One player holds the potato. Touch somebody to pass it on. When the fuse runs out the holder blows up.
-- The fuse gets shorter every time. The last player standing wins.
local PASS_RANGE, COOLDOWN = 2.4, 1.3
local FUSE_START, FUSE_MIN, FUSE_STEP = 18, 8, 2.5
state.holder = state.holder or 0
state.fuse_end = state.fuse_end or 0
state.fuse_len = state.fuse_len or FUSE_START
state.cool_until = state.cool_until or 0
state.out = state.out or 0
timer("tick", 0.1, true)

local function alive_players()
  local list = {}
  for _, p in ipairs(game.players()) do
    if p.alive then list[#list + 1] = p end
  end
  return list
end

local function find(list, id)
  for _, p in ipairs(list) do
    if p.id == id then return p end
  end
  return nil
end

local function give(p, list)
  state.holder = p.id
  state.cool_until = time() + COOLDOWN
  for _, o in ipairs(list) do
    game.set_team(o.id, o.id == p.id and 1 or 0)
  end
  game.hud("potato", "POTATO: " .. p.name)
  game.hud("alive", "Alive: " .. #list)
end

local function new_fuse()
  state.fuse_end = time() + state.fuse_len
  game.timer(state.fuse_len, "Fuse")
end

local function reset_hud()
  game.hud("potato", "")
  game.hud("alive", "")
  game.timer(-1)
  outputs.Fuse = 0
end

local function finish(list)
  local winner = list[1]
  state.holder = 0
  reset_hud()
  if winner then
    game.set_score(winner.id, winner.score + 3)
    game.announce(winner.name .. " survives the potato!", 1, 0.85, 0.2, 5)
    game.end_round("Hot Potato", winner.name .. " is the last one standing", {winner.id})
  else
    game.end_round("Hot Potato", "Nobody survived", {})
  end
end

local function boom(p, list)
  outputs.Boom = 1
  timer("silence", 0.3, false)
  game.explode(p.position.x, p.position.y + 1, p.position.z, 1.4, 0)
  game.announce(p.name .. " blew up!", 1, 0.45, 0.2, 2.5)
  game.kill(p.id, "potato")
  for _, o in ipairs(list) do
    if o.id ~= p.id then game.set_score(o.id, o.score + 1) end
  end
  state.fuse_len = math.max(FUSE_MIN, state.fuse_len - FUSE_STEP)
  state.holder = 0
end

function on_timer(name)
  if name == "silence" then outputs.Boom = 0 return end
  if game.mode().phase ~= 2 then
    if state.holder ~= 0 or state.fuse_len ~= FUSE_START then
      state.holder = 0
      state.fuse_len = FUSE_START
      reset_hud()
    end
    return
  end
  local list = alive_players()
  if #list < 2 then
    if state.started then finish(list) end
    return
  end
  state.started = true
  local holder = find(list, state.holder)
  if holder == nil then
    holder = list[math.random(#list)]
    give(holder, list)
    new_fuse()
    return
  end
  local now = time()
  if now >= state.fuse_end then
    boom(holder, list)
    return
  end
  local left = state.fuse_end - now
  outputs.Fuse = math.floor(now * (left < 3 and 6 or 2)) % 2
  if now >= state.cool_until then
    for _, p in ipairs(list) do
      if p.id ~= holder.id then
        local dx, dz = p.position.x - holder.position.x, p.position.z - holder.position.z
        if dx * dx + dz * dz < PASS_RANGE * PASS_RANGE and math.abs(p.position.y - holder.position.y) < 2 then
          give(p, list)
          game.announce(p.name .. " has the potato!", 1, 0.8, 0.3, 1.2, p.id)
          break
        end
      end
    end
  end
end
"""

var world: World
var lm: LogicManager
var made := []

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): print("[l2] FAIL timeout"); get_tree().quit(1))
	await get_tree().create_timer(1.0).timeout
	world = Game.world; lm = world.logic
	_koth()
	_fill(57, 16, 57, 71, 19, 71, "air")   # the hill goes again so that it is not part of the next cartridge
	for pid in world.props.props.keys(): world.props.remove(pid)
	_potato()
	print("[l2] made ", made)
	get_tree().quit(0 if made.size() == 2 else 1)

func _fill(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, key: String) -> void:
	var id := Registry.block_id(key)
	var cells := []
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			for z in range(z0, z1 + 1): cells.append(Vector3i(x, y, z))
	world.voxels.set_blocks(cells, id, 0)

func _prop(def: String, pos: Vector3, yaw := 0.0) -> int:
	return world.props.spawn(def, Transform3D(Basis(Vector3.UP, yaw), pos), 0, true).pid

func _chip(pos: Vector3, code: String) -> int:
	var pid := _prop("gadget_chip", pos)
	var e := lm.upload_code(lm.gadgets[pid], code)
	if e != "": printerr("[l2] chip error: ", e); get_tree().quit(1)
	lm.stop_chip(lm.gadgets[pid])
	return pid

func _wire(a: int, out: String, b: int, inn: String) -> void:
	var e := lm.add_wire(a, out, b, inn, -1)
	if e != "": printerr("[l2] wire error: ", e); get_tree().quit(1)

func _save(slug: String, meta: Dictionary, pids: Array, bmin: Vector3i, bmax: Vector3i) -> void:
	var r := Blueprint.capture(world, pids, bmin, bmax, 0, true)
	if not r.ok: printerr("[l2] capture: ", r.text); get_tree().quit(1); return
	print("[l2] ", slug, ": ", r.text)
	for e: Dictionary in r.bp.props:
		if e.has("l") and (e.l as Dictionary).has("code"): e.l["running"] = true   # the chip was stopped only so that it did not run without the game API here
	var doc := Cartridge.document(meta, r.bp)
	var bytes := JSON.stringify(doc).to_utf8_buffer()
	var f := FileAccess.open("res://data/cartridges/%s.json" % slug, FileAccess.WRITE)
	f.store_buffer(bytes); f.close()
	var back := Cartridge.parse(bytes, slug)
	if not back.ok: printerr("[l2] reload: ", back.error); get_tree().quit(1); return
	made.append(slug)

func _koth() -> void:
	# a stepped hill in the middle of the pad, a glowing post at each corner, four lamps and a chip on top
	_fill(57, 16, 57, 71, 16, 71, "stone")
	_fill(59, 17, 59, 69, 17, 69, "concrete")
	_fill(61, 18, 61, 67, 18, 67, "brick")
	_fill(63, 18, 63, 65, 18, 65, "yellow")
	for c in [Vector2i(57, 57), Vector2i(71, 57), Vector2i(57, 71), Vector2i(71, 71)]: _fill(c.x, 17, c.y, c.x, 19, c.y, "neon_cyan")
	var pids := []
	pids.append(_chip(Vector3(64, 19.07, 64), KOTH_CODE))
	for c in [Vector2(61.5, 61.5), Vector2(66.5, 61.5), Vector2(61.5, 66.5), Vector2(66.5, 66.5)]:
		var lamp := _prop("gadget_lamp", Vector3(c.x, 19.29, c.y))
		pids.append(lamp)
		_wire(pids[0], "Held", lamp, "On")
	_save("koth", {"title": "King of the Hill", "desc": "Hold the glowing hill. One point a second, first to 30 wins.", "author": "Unstable Assembly", "map": "flatgrass",
		"min": 1, "max": 12, "teams": false, "seconds": 300, "respawn": 3, "loadout": ["weapon:blaster"], "build": false, "props": false, "pvp": true},
		pids, Vector3i(57, 16, 57), Vector3i(71, 19, 71))

func _potato() -> void:
	# an arena on the pad: a low wall all round, four stone pillars, a bouncy middle, lamps and a speaker driven by one chip
	_fill(51, 16, 51, 77, 17, 51, "glass"); _fill(51, 16, 77, 77, 17, 77, "glass")
	_fill(51, 16, 52, 51, 17, 76, "glass"); _fill(77, 16, 52, 77, 17, 76, "glass")
	for c in [Vector2i(51, 51), Vector2i(77, 51), Vector2i(51, 77), Vector2i(77, 77)]: _fill(c.x, 16, c.y, c.x, 19, c.y, "neon_pink")
	var posts := [Vector2i(59, 59), Vector2i(67, 59), Vector2i(59, 67), Vector2i(67, 67)]   # not on the spawn ring (radius 9 round the middle)
	for c in posts: _fill(c.x, 16, c.y, c.x + 1, 18, c.y + 1, "stone")
	_fill(62, 16, 62, 65, 16, 65, "bounce")
	var pids := []
	pids.append(_chip(Vector3(64, 16.07, 70), POTATO_CODE))
	for c in posts:
		var lamp := _prop("gadget_lamp", Vector3(c.x + 1.0, 19.29, c.y + 1.0))
		pids.append(lamp)
		_wire(pids[0], "Fuse", lamp, "On")
	var spk := _prop("gadget_speaker", Vector3(64, 16.35, 58))
	lm.gadgets[spk].cfg["sound"] = "explode"
	pids.append(spk)
	_wire(pids[0], "Boom", spk, "Play")
	_save("hot_potato", {"title": "Hot Potato", "desc": "Touch someone to pass the potato on. When the fuse runs out, the holder blows up. Last one standing wins.", "author": "Unstable Assembly", "map": "flatgrass",
		"min": 2, "max": 12, "teams": false, "seconds": 300, "respawn": -1, "loadout": [], "build": false, "props": false, "pvp": false},
		pids, Vector3i(51, 16, 51), Vector3i(77, 19, 77))
