class_name PropWeight
extends RefCounted
## Pitch by weight for the sounds of grabbing, letting go and punting a prop (the server's fx carry only a place): the prop standing at
## that place decides. A crate is high and light, a car low and heavy. Used by PropManager when it plays a tool effect.
const NAMES := ["punt", "physgun_grab", "physgun_release"]
const NEAR := 1.6

static func pitch_of(mass: float) -> float:
	return clampf(1.28 - 0.17 * log(maxf(mass, 1.0)) / log(10.0), 0.72, 1.3)

## 1.0 for names that do not depend on weight or when no prop stands there.
static func pitch(name: String, pos: Vector3) -> float:
	if not NAMES.has(name) or Game.world == null or Game.world.props == null: return 1.0
	var best := NEAR; var mass := 0.0
	for p: Prop in Game.world.props.props.values():
		if not is_instance_valid(p): continue
		var d := p.global_position.distance_to(pos)
		if d < best: best = d; mass = p.mass
	return pitch_of(mass) if mass > 0.0 else 1.0
