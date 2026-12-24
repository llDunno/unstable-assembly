class_name YSurvival
extends RefCounted
## OWNER Y. Hunger, thirst and bleeding as plain numbers so tests can check them. All times are design seconds.
## State dictionary: food, water (0-100), bleed (seconds of bleeding left, 0 = none), acc (fractional health carry).
const FOOD_RATE := 100.0 / 600.0        ## a full stomach lasts ten minutes
const WATER_RATE := 100.0 / 390.0       ## a full bottle of water six and a half minutes
const SPRINT_WATER := 2.2               ## sprinting makes you thirsty
const STARVE_EVERY := 2.0               ## seconds per health point lost when food or water is 0
const BLEED_EVERY := 1.4
const BLEED_TIME := 45.0
const REGEN_EVERY := 2.4
const REGEN_MIN := 45.0                 ## food and water must be above this to heal slowly
const CAN_FOOD := 35.0
const BOTTLE_WATER := 45.0

static func fresh() -> Dictionary:
	return {"food": 90.0, "water": 90.0, "bleed": 0.0, "acc": 0.0, "hurt_acc": 0.0}

## Advances the state. Returns the health change in whole points (negative = damage). `can_regen` is false while hurt by zombies.
static func step(s: Dictionary, dt: float, sprinting: bool, health: int) -> int:
	s.food = maxf(0.0, float(s.food) - FOOD_RATE * dt)
	s.water = maxf(0.0, float(s.water) - WATER_RATE * dt * (SPRINT_WATER if sprinting else 1.0))
	var delta := 0.0
	if s.food <= 0.0: delta -= dt / STARVE_EVERY
	if s.water <= 0.0: delta -= dt / STARVE_EVERY
	if s.bleed > 0.0:
		s.bleed = maxf(0.0, float(s.bleed) - dt)
		delta -= dt / BLEED_EVERY
	elif s.food > REGEN_MIN and s.water > REGEN_MIN and health < 100:
		delta += dt / REGEN_EVERY
	s.acc = float(s.acc) + delta
	var whole := int(s.acc) if s.acc >= 0.0 else -int(-float(s.acc))
	s.acc = float(s.acc) - whole
	return whole

static func eat(s: Dictionary) -> void: s.food = minf(100.0, float(s.food) + CAN_FOOD)
static func drink(s: Dictionary) -> void: s.water = minf(100.0, float(s.water) + BOTTLE_WATER)
static func bandage(s: Dictionary) -> void: s.bleed = 0.0

## A zombie hit may open a wound. `roll` is a random number 0..1.
static func wound(s: Dictionary, roll: float, chance := 0.3) -> bool:
	if roll < chance and s.bleed <= 0.0:
		s.bleed = BLEED_TIME
		return true
	return false

static func label(s: Dictionary) -> String:
	if s.bleed > 0.0: return "Bleeding"
	if s.food <= 0.0 or s.water <= 0.0: return "Starving"
	if s.food < 25.0 or s.water < 25.0: return "Weak"
	return "Fine"
