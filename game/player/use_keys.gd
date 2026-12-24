class_name UseKeys
extends RefCounted
## Keys fit locks (docs/DEPTH.md item 241). An owner locks a door or a chest with crouch + E as before. A key (a Key, a Key Ring) painted
## the same colour as the locked thing turns its lock: carry the key (hold E on it) to the door or chest, aim at it and let go of E.
## Locked it opens, open it locks, for anybody who holds such a key: a key may be carried by any player, so it can be handed over, lost
## in a fridge or hidden under a rug. Only keys made (spawned) by the lock's owner fit it. An unpainted key or door never fits. A key that does not fit is put into a chest like any prop.
## Which props are keys is data (`keys.words` in data/use.json).

## True when the definition is a key.
static func is_key(def_id: String) -> bool:
	var words: Array = UseData.data().get("keys", {}).get("words", [])
	for w: String in def_id.split("_"):
		if w in words: return true
	return false

## True when `key` is a painted key of the colour of the painted `lock` AND was made by the lock's owner (a key keeps its maker as owner
## when it is handed over). So painting a lock only for looks, or painting a spawned key to match, never opens somebody else's lock.
static func fits(key: Prop, lock: Prop) -> bool:
	return is_key(key.def_id) and key.tint > 0 and key.tint == lock.tint and lock.owner_peer != 0 and key.owner_peer == lock.owner_peer

## What a locked door or chest tells somebody without the key.
static func locked_text(lock: Prop) -> String:
	return "Locked: drop a key of this colour on it" if lock.tint > 0 else "Locked"
