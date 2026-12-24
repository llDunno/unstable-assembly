class_name RvBase
extends RefCounted
## TEAM V3. Base of the round variants (see round_variants.gd). The mode owns one instance while its variant is on and calls
## these hooks; everything runs on the server, the clients only read state() (RvClient draws it).
var mode: RoundMode
var world: World

func _init(m: RoundMode) -> void:
	mode = m; world = m.world

func key() -> String: return ""
func title() -> String: return RoundVariants.name_of(mode.id)
## The rules in short lines; RvClient shows them while a round starts and whenever the player taps "Rules".
func rules() -> Array: return []
## False while the variant steps aside (solo practice with drones): the normal rules apply and the panel says so.
func applies() -> bool: return not mode.solo
func extra() -> Dictionary: return {}        ## variant data for the client panels, small and plain
func chip() -> String: return ""             ## one line for the small status chip ("Half 2 of 2")

func begin() -> void: pass                   ## the mode's start() ran
func build_started() -> void: pass
func play_started() -> void: pass
func tick(_dt: float) -> void: pass
func joined(_p: PlayerInfo) -> void: pass
func left(_p: PlayerInfo) -> void: pass
func killed(_vic: PlayerInfo, _att: PlayerInfo, _cause: String) -> void: pass
func on_pick(_peer: int, _i: int) -> void: pass
func on_listen(_peer: int) -> void: pass
func finish() -> void: pass                  ## the mode leaves the tree

func state() -> Dictionary:
	return {"key": key(), "name": title(), "rules": rules(), "on": applies(), "chip": chip(), "x": extra()}
