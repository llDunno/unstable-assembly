class_name RobotExamples
extends RefCounted
## OWNER P3. Three finished robots of rising skill, as blueprints: the league's house robots, and models to read and change
## (the chip editor lists their programs under "Robot: ..."). All three drive with two wheels and two casters and are driven by a
## chip that reads the radar (and, from the second on, the gyro).
##   Rammer   (Feather)  radar only: turns towards what it sees and pushes at full speed. Falls for a sidestep.
##   Dodger   (Middle)   keeps off the rim with the gyro's position, carries a sidestep through when something charges at it (four-wheel drive).
##   Hunter   (Middle)   a spinner on top (a spinning blade that touches the foe throws it, see RobotMatch); works round to the middle side of the foe and shoves it out.
const IDS := ["rammer", "dodger", "hunter"]
const NAMES := {"rammer": "Rammer", "dodger": "Dodger", "hunter": "Hunter"}
const BLURBS := {
	"rammer": "Skill 1. Radar only: turns to face what it sees and pushes at full speed. It knows nothing about the edge.",
	"dodger": "Skill 2. Reads its place from the gyro to stay off the rim, and sidesteps a charge.",
	"hunter": "Skill 3. Spinner blade, works round to the middle side of the foe and shoves it out. Remembers where it saw the foe."}

const RAMMER := """--@inputs Seen Distance Bearing Closing
--@outputs L R
-- RAMMER, the simplest robot there is. Radar: is something ahead, how far, which way (degrees, positive = to the right).
-- Turn towards it and push at full speed; with nothing in sight, spin on the spot. L and R drive the left and right wheel.
function on_tick(dt)
  if inputs.Seen ~= 0 then
    local t = math.clamp(inputs.Bearing / 30, -1, 1)
    outputs.L = math.clamp(1 + t, -1, 1)
    outputs.R = math.clamp(1 - t, -1, 1)
  else
    outputs.L = 0.6
    outputs.R = -0.6
  end
end
"""

const DODGER := """--@inputs Seen Distance Bearing Closing Heading X Z Speed Arena
--@outputs L R
-- DODGER. The gyro gives the place (X, Z), the heading, the speed and the radius of the platform that is left (Arena).
-- 1. Near the rim: turn to the middle and drive there.  2. Something charges at us: step aside, away from the rim.
-- 3. Locked head to head with something: back off and come at it from another angle.
-- 4. Otherwise approach at 80% and push when close.  Heading 0 faces -Z, positive turns right.
local CX, CZ = 64.5, 48.5
local function rim() return math.max(inputs.Arena - 2.3, 1.5) end

local function angle(h)
  while h > 180 do h = h - 360 end
  while h < -180 do h = h + 360 end
  return h
end

local function steer(rel, speed)
  local t = math.clamp(rel / 40, -1, 1)
  local f = speed * (1 - math.abs(t) * 0.7)
  outputs.L = math.clamp(f + t, -1, 1)
  outputs.R = math.clamp(f - t, -1, 1)
end

-- true while backing out of a stalemate
local function escaping(dt, dist)
  if dist > rim() - 1.2 then
    state.escape = 0
    return false
  end
  if inputs.Seen ~= 0 and inputs.Distance < 3.2 and math.abs(inputs.Speed) < 0.3 then
    state.stuck = (state.stuck or 0) + dt
  else
    state.stuck = 0
  end
  if (state.escape or 0) > 0 then
    state.escape = state.escape - dt
    outputs.L = -1
    outputs.R = -0.3 * (state.dir or 1)
    return true
  end
  if state.stuck > 1.2 then
    state.escape = 0.9
    state.dir = (inputs.Bearing > 0) and 1 or -1
    state.stuck = 0
  end
  return false
end

function on_tick(dt)
  local dx, dz = inputs.X - CX, inputs.Z - CZ
  local dist = math.sqrt(dx * dx + dz * dz)
  if escaping(dt, dist) then return end
  if dist > rim() then
    local rel = angle(math.deg(math.atan2(-dx, dz)) - inputs.Heading)
    if math.abs(rel) > 100 then
      outputs.L = -0.9
      outputs.R = -0.9
    else
      steer(rel, 0.9)
    end
  elseif (state.dodge or 0) > 0 then
    -- a sidestep is carried through, so the charging foe shoots past; then it is behind us and cannot see us
    state.dodge = state.dodge - dt
    outputs.L = 1 + state.away * 0.45
    outputs.R = 1 - state.away * 0.45
  elseif inputs.Seen ~= 0 then
    if inputs.Closing > 3 and inputs.Distance < 6 then
      -- sidestep towards the middle of the ring
      local towards_middle = angle(math.deg(math.atan2(-dx, dz)) - inputs.Heading)
      local away = (inputs.Bearing > 0) and -1 or 1
      if math.abs(towards_middle) < 90 then away = (towards_middle > 0) and 1 or -1 end
      state.away = away
      state.dodge = 0.9
    else
      steer(inputs.Bearing, inputs.Distance > 3 and 0.8 or 1)
    end
  else
    -- the foe went past: turn on the spot, back towards it
    outputs.L = -0.7 * (state.away or 1)
    outputs.R = 0.7 * (state.away or 1)
  end
end
"""

const HUNTER := """--@inputs Seen Distance Bearing Closing Heading X Z Speed Arena
--@outputs L R Spin
-- HUNTER. A spinner on top (Spin drives the motor), a radar in front, the gyro for the place and heading.
-- It turns the radar reading into a place in the arena, remembers it for a moment when the foe slips out of view, and
-- tries to get onto the side of the foe that faces the middle, so that pushing sends the foe over the rim.
-- When it is locked head to head with the foe it backs off and tries again from another angle.
local CX, CZ = 64.5, 48.5
local function rim() return math.max(inputs.Arena - 2.3, 1.5) end

local function angle(h)
  while h > 180 do h = h - 360 end
  while h < -180 do h = h + 360 end
  return h
end

local function steer(rel, speed)
  local t = math.clamp(rel / 35, -1, 1)
  local f = speed * (1 - math.abs(t) * 0.75)
  outputs.L = math.clamp(f + t, -1, 1)
  outputs.R = math.clamp(f - t, -1, 1)
end

local function escaping(dt, dist)
  if dist > rim() - 1.2 then
    state.escape = 0
    return false
  end
  if inputs.Seen ~= 0 and inputs.Distance < 3.2 and math.abs(inputs.Speed) < 0.3 then
    state.stuck = (state.stuck or 0) + dt
  else
    state.stuck = 0
  end
  if (state.escape or 0) > 0 then
    state.escape = state.escape - dt
    outputs.L = -1
    outputs.R = -0.3 * (state.dir or 1)
    return true
  end
  if state.stuck > 1.0 then
    state.escape = 0.9
    state.dir = (inputs.Bearing > 0) and 1 or -1
    state.stuck = 0
  end
  return false
end

function on_tick(dt)
  outputs.Spin = 28
  local me_x, me_z = inputs.X, inputs.Z
  local dx, dz = me_x - CX, me_z - CZ
  local dist = math.sqrt(dx * dx + dz * dz)
  if escaping(dt, dist) then return end
  state.age = (state.age or 99) + dt
  if inputs.Seen ~= 0 then
    local hf = math.rad(inputs.Heading + inputs.Bearing)
    state.fx = me_x + inputs.Distance * math.sin(hf)
    state.fz = me_z - inputs.Distance * math.cos(hf)
    state.age = 0
  end
  if dist > rim() then
    local rel = angle(math.deg(math.atan2(CX - me_x, me_z - CZ)) - inputs.Heading)
    if math.abs(rel) > 100 then
      outputs.L = -0.9
      outputs.R = -0.9
    else
      steer(rel, 0.9)
    end
    return
  end
  if state.age < 1.5 and state.fx then
    local fx, fz = state.fx, state.fz
    local rx, rz = fx - CX, fz - CZ
    local rl = math.sqrt(rx * rx + rz * rz)
    if rl < 0.5 then rx, rz, rl = dx, dz, math.max(dist, 0.5) end
    -- the point on the middle side of the foe
    local ax, az = fx - rx / rl * 1.8, fz - rz / rl * 1.8
    local to_aim = math.sqrt((ax - me_x) * (ax - me_x) + (az - me_z) * (az - me_z))
    local to_foe = math.sqrt((fx - me_x) * (fx - me_x) + (fz - me_z) * (fz - me_z))
    if to_aim > 2.2 and to_foe > 2.5 then
      steer(angle(math.deg(math.atan2(ax - me_x, me_z - az)) - inputs.Heading), 0.85)
    else
      steer(angle(math.deg(math.atan2(fx - me_x, me_z - fz)) - inputs.Heading), 1)
    end
  else
    steer(angle(math.deg(math.atan2(CX - me_x, me_z - CZ)) - inputs.Heading), 0.35)
    if dist < 3 then
      outputs.L = 0.5
      outputs.R = -0.5
    end
  end
end
"""

const CODES := {"rammer": RAMMER, "dodger": DODGER, "hunter": HUNTER}

## The program of a robot for an arena whose middle is (cx, cz).
static func code_of(id: String, cx: float, cz: float) -> String:
	return (CODES[id] as String).replace("local CX, CZ = 64.5, 48.5", "local CX, CZ = %s, %s" % [cx, cz])

## A blueprint of the robot, built to face -Z with its lowest point at height 0.
static func blueprint(id: String, cx: float, cz: float) -> Dictionary:
	var props: Array = []
	var cons: Array = []
	var wires: Array = []
	var chassis := _add(props, "robot_plate_l", Vector3(0, 0.40, 0))
	var wl := _add(props, "gadget_wheel", Vector3(-0.87, 0.3, 0.0))
	var wr := _add(props, "gadget_wheel", Vector3(0.87, 0.3, 0.0))
	_joint(cons, "axis", wl, chassis, Vector3(-0.87, 0.3, 0.0), Vector3.RIGHT)
	_joint(cons, "axis", wr, chassis, Vector3(0.87, 0.3, 0.0), Vector3.RIGHT)
	for z in [-0.5, 0.5]:
		var c := _add(props, "robot_caster", Vector3(0, 0.15, z))
		_joint(cons, "weld", c, chassis, Vector3(0, 0.15, z))
	var wedge := _add(props, "robot_wedge", Vector3(0, 0.19, -0.95))
	_joint(cons, "weld", wedge, chassis, Vector3(0, 0.3, -0.55))
	var top := chassis
	var top_y := 0.47
	if id != "rammer":
		top = _add(props, "robot_plate_l", Vector3(0, 0.54, 0))
		_joint(cons, "weld", top, chassis, Vector3(0, 0.47, 0))
		top_y = 0.61
	var chip := _add(props, "gadget_chip", Vector3(0, top_y + 0.07, 0.3), 0.0, code_of(id, cx, cz))
	_joint(cons, "weld", chip, top, Vector3(0, top_y, 0.3))
	var radar := _add(props, "gadget_radar", Vector3(0, top_y + 0.2, -0.38))
	_joint(cons, "weld", radar, top, Vector3(0, top_y, -0.38))
	wires.append([chip, "L", wl, "Drive"]); wires.append([chip, "R", wr, "Drive"])
	if id != "rammer":      # four-wheel drive: twice the push of the Rammer when it comes to a shoving match
		var wl2 := _add(props, "gadget_wheel", Vector3(-0.87, 0.3, 0.6))
		var wr2 := _add(props, "gadget_wheel", Vector3(0.87, 0.3, 0.6))
		_joint(cons, "axis", wl2, chassis, Vector3(-0.87, 0.3, 0.6), Vector3.RIGHT)
		_joint(cons, "axis", wr2, chassis, Vector3(0.87, 0.3, 0.6), Vector3.RIGHT)
		wires.append([chip, "L", wl2, "Drive"]); wires.append([chip, "R", wr2, "Drive"])
	for k in ["Seen", "Distance", "Bearing", "Closing"]: wires.append([radar, k, chip, k])
	if id != "rammer":
		var gyro := _add(props, "gadget_gyro", Vector3(-0.4, top_y + 0.13, 0.35))
		_joint(cons, "weld", gyro, top, Vector3(-0.4, top_y, 0.35))
		for k in ["Heading", "X", "Z", "Speed", "Arena"]: wires.append([gyro, k, chip, k])
	if id == "hunter":
		var motor := _add(props, "gadget_motor", Vector3(0, top_y + 0.33, -0.05 + 0.0))
		_joint(cons, "axis", motor, top, Vector3(0, top_y + 0.33, -0.05), Vector3.UP)
		var blade := _add(props, "robot_blade", Vector3(0, top_y + 0.33 + 0.1, -0.05))
		_joint(cons, "weld", blade, motor, Vector3(0, top_y + 0.33, -0.05))
		wires.append([chip, "Spin", motor, "Speed"])
	var bp := {"v": Blueprint.FORMAT, "name": str(NAMES[id]), "author": "House", "abs": false, "props": props, "cons": cons, "wires": wires}
	var r2 := Blueprint.normalize(bp)
	return r2.bp if r2.ok else {}

static func _add(props: Array, def: String, pos: Vector3, yaw := 0.0, code := "") -> int:
	var q := Quaternion(Vector3.UP, yaw)
	var e := {"d": def, "x": [pos.x, pos.y, pos.z, q.x, q.y, q.z, q.w], "f": 0, "t": 0}
	if code != "": e["l"] = {"cfg": {}, "code": code, "running": true}
	props.append(e)
	return props.size() - 1

static func _joint(cons: Array, kind: String, a: int, b: int, pos: Vector3, axis := Vector3.ZERO) -> void:
	var p := {"pos": [pos.x, pos.y, pos.z]}
	if kind == "axis": p["axis"] = [axis.x, axis.y, axis.z]
	cons.append({"k": kind, "a": a, "b": b, "p": p})
