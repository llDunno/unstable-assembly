extends GameMode
## A stand-in mode for the gun tests (tests/gate/gate_gun.gd, tests/pl2_gun_shots.gd): the world's mode is swapped for it for a moment so that
## "no weapons here", "not before the round starts", "a safe zone" and "ammo is counted" can be shown in any map. Nothing else of the mode runs.
var can := true        ## can_use_weapon
var ammo := true       ## uses_ammo
var named := ""        ## the reason a mode would name itself (weapon_refusal)
var only_play := false ## can_use_weapon is true only in the play phase
func title() -> String: return "Test Mode"
func can_use_weapon(_p: PlayerInfo) -> bool: return can and (phase == Phase.PLAY or not only_play)
func uses_ammo() -> bool: return ammo
func weapon_refusal(_p: PlayerInfo) -> String: return named
