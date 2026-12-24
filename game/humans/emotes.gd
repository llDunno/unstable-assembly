class_name Emotes
extends RefCounted
## THE emote system (the only one): a wheel (comfort/emote_wheel.gd, key period) chooses, `LocalController.set_emote` plays it on the own body, and the id
## travels in four bits of the player state flags (PMsg.EMOTE_SHIFT), 0 = none. The server relays it while the player lives (and strips it where the mode
## forbids the verb "emote"), so late joiners and replays see it without any message of its own. Moving, jumping, shooting, riding, dying or choosing 0
## stops it.
## `clip` is a looping body clip from the Quaternius libraries; `gesture` ones keep the normal idle and move the arms by IK (HumanMotion); `lie` is the
## first frame of the clip LayToIdle (a body on its back, the same pose as in a bed). `classic` is what the classic KayKit bodies (skins 0-6) do with it:
## the index of EmoteAnims.LIST (arm clips and the two held poses), or -1 for nothing but the camera turning third person.
const LIST := {
	1: {"name": "Wave", "gesture": "wave", "classic": 0},
	2: {"name": "Point", "gesture": "point", "classic": 1},
	3: {"name": "Yes", "clip": "Yes", "classic": 2},
	4: {"name": "No / shrug", "clip": "Idle_No_Loop", "classic": 4},
	5: {"name": "Dance", "clip": "Dance_Loop", "classic": 2},
	6: {"name": "Fold arms", "clip": "Idle_FoldArms_Loop", "classic": 4},
	7: {"name": "Sit on the ground", "clip": "Sitting_Idle_Loop", "drop": 0.43, "classic": 3},
	8: {"name": "Talk", "clip": "Idle_Talking_Loop", "classic": 0},
	9: {"name": "Phone call", "clip": "Idle_TalkingPhone_Loop", "classic": -1},
	10: {"name": "Lean on a rail", "clip": "Idle_Rail_Loop", "classic": -1},
	11: {"name": "Chop wood", "clip": "TreeChopping_Loop", "classic": -1},
	12: {"name": "Cast a spell", "clip": "Spell_Simple_Idle_Loop", "classic": 2},
	13: {"name": "Sit and talk", "clip": "Sitting_Talking_Loop", "drop": 0.43, "classic": 3},
	14: {"name": "Cheer", "gesture": "cheer", "classic": 2},
	15: {"name": "Lie down", "lie": true, "classic": 5},
}
const COUNT := 15
const WAVE := 1
const LIE := 15

static func name_of(id: int) -> String: return str((LIST.get(id, {}) as Dictionary).get("name", ""))
static func valid(id: int) -> bool: return LIST.has(id)
static func is_lie(id: int) -> bool: return bool((LIST.get(id, {}) as Dictionary).get("lie", false))
## The EmoteAnims index the classic bodies play for emote `id`, -1 for none.
static func classic(id: int) -> int: return int((LIST.get(id, {}) as Dictionary).get("classic", -1))
## The id in the state flags.
static func of_flags(flags: int) -> int: return (flags >> PMsg.EMOTE_SHIFT) & 15
