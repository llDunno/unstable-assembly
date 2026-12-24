extends GameMode
## OWNER N. Test mode: ammo and item drops on, nothing else. Registered by the n_* tests as "ntest".
func title() -> String: return "N test"
func uses_ammo() -> bool: return true
func drops_items() -> bool: return true
func respawn_delay(_p: PlayerInfo) -> float: return -1.0
