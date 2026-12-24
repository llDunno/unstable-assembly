class_name NpcKinds
## OWNER N. The npc kinds. Network index = position in IDS. Heights and radii are the hit shapes; how a kind looks and moves is UndeadBuild's
## (Quaternius bodies, clips by tools/characters/gen_undead_anims.gd), sized so that the visible figure fits `height` and `radius`.
const IDS := ["walker", "runner", "brute", "crawler", "climber"]
const KINDS := {
	"walker": {"hp": 60.0, "speed": 2.1, "damage": 10, "windup": 0.65, "cooldown": 1.3, "radius": 0.35, "height": 1.75,
		"reach": 1.5, "block_dmg": 16.0, "climb": 1},
	"runner": {"hp": 35.0, "speed": 4.6, "damage": 8, "windup": 0.40, "cooldown": 0.9, "radius": 0.32, "height": 1.7,
		"reach": 1.45, "block_dmg": 10.0, "climb": 1},
	"brute": {"hp": 420.0, "speed": 1.5, "damage": 34, "windup": 1.2, "cooldown": 2.2, "radius": 0.6, "height": 2.5,
		"reach": 2.1, "block_dmg": 70.0, "climb": 1},
	"crawler": {"hp": 30.0, "speed": 2.7, "damage": 9, "windup": 0.5, "cooldown": 1.0, "radius": 0.3, "height": 0.8,
		"reach": 1.3, "block_dmg": 12.0, "climb": 1},
	"climber": {"hp": 80.0, "speed": 3.0, "damage": 10, "windup": 0.5, "cooldown": 1.1, "radius": 0.32, "height": 1.65,
		"reach": 1.45, "block_dmg": 8.0, "climb": 6},
}

static func data(kind: String) -> Dictionary: return KINDS.get(kind, KINDS.walker)
static func index(kind: String) -> int:
	var i := IDS.find(kind)
	return i if i >= 0 else 0
