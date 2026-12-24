class_name RvSwap
extends RvBase
## TEAM V3, Fort Wars variant "Swap Sides" (idea 104). Half 1 is the normal round. When it is decided the teams do not leave:
## they trade sides, the cores are repaired and everybody gets 20 seconds to look at the fort they now defend (nobody can
## build). Half 2 is the fight again; every block changed during half 1 is put back (the forts as they were designed), so you attack the fort you designed. The match goes to the
## group (the original Red or Blue players) that won more halves; equal halves go to the group that did more core damage.
const PREP_SECONDS := 20.0
var half := 1
var prep := false
var half1 := {}                  ## {win: group (0 = draw), dealt: {1: hp, 2: hp}, why}
var _outcome := {}
var _orig := {}                  ## cell -> block it held when half 1 began fighting: half 2 starts from the forts as they were designed
var _recording := false
var _restoring := false

func key() -> String: return "swap"
func rules() -> Array:
	return ["Two halves on one fort. Half 1 is the normal Fort Wars round.",
		"Half time: the teams swap sides, the cores are repaired and both forts are put back as they were when the fight began.",
		"Whoever wins more halves wins. Equal halves: the team that did more core damage."]
func chip() -> String:
	if prep: return "HALF TIME"
	return "HALF %d OF 2" % half
func extra() -> Dictionary:
	return {"half": half, "prep": prep, "half1": half1.get("text", ""), "result": _outcome}

## The group of a player: the team they started the match in.
func group_of(p: PlayerInfo) -> int:
	return p.team if half == 1 else 3 - p.team

## Called by Fort Wars when a half is decided: `team` is the winner of the half (0 = draw). Returns true when it took over.
func half_done(team: int, why: String) -> bool:
	if not applies() or mode.phase != GameMode.Phase.PLAY: return false
	var fw: FortWars = mode as FortWars
	var dealt := {1: FortWars.CORE_HP - int(fw.core_hp[2]), 2: FortWars.CORE_HP - int(fw.core_hp[1])}   # group -> damage done to the enemy core
	var win_group := 0 if team == 0 else (team if half == 1 else 3 - team)
	if half == 1:
		var wtxt := "nobody" if win_group == 0 else "%s won" % PlayerInfo.TEAM_NAMES[win_group]
		half1 = {"win": win_group, "dealt": dealt, "why": why, "text": "Half 1: %s (%s)" % [wtxt, why]}
		_start_swap()
		return true
	_finish(win_group, dealt)
	return true

## Fort Wars tells every block change; during half 1 the first change of each cell is remembered.
func block_changed(cell: Vector3i, old: int, new: int) -> void:
	if not _recording or _restoring or old == new or _orig.has(cell): return
	_orig[cell] = old

func _restore_forts() -> void:
	var fw: FortWars = mode as FortWars
	_restoring = true
	for cell: Vector3i in _orig:
		if fw._core_of(cell) == 0: world.voxels.set_block(cell, int(_orig[cell]), 0)
	_restoring = false
	_orig.clear()

## The winner of the match when a whole team has left: `team` is the team that stays, as it is called now.
func forfeit(team: int) -> void:
	var champ := group_of_team(team)
	var ids: Array = mode.members(team).map(func(p: PlayerInfo) -> int: return p.id)
	for p: PlayerInfo in mode.members(team): mode.add_score(p, 10)
	mode.end_round({"title": "%s team wins the swap match!" % PlayerInfo.TEAM_NAMES[champ], "text": "The other team left", "winners": ids})

func group_of_team(team: int) -> int: return team if half == 1 else 3 - team

func _start_swap() -> void:
	_recording = false
	half = 2; prep = true
	_restore_forts()
	for p: PlayerInfo in mode.members(): Game.set_team(p, 3 - p.team)
	fw_restore()
	for p: PlayerInfo in mode.members():
		p.health = 100; Game.push_info(p)
		world.players.teleport(p, mode.pick_spawn(p))
		Game.set_loadout(p, mode.get_loadout(p))
		mode.announce_to(p, "Half time! You now defend the fort the other team designed.", BYTheme.AMBER, 4.0)
	mode.objective = "Half time: look at the fort you will attack. Nobody can build."
	Game.announce("Half time: teams swap sides", BYTheme.AMBER, 3.0)
	mode._sfx("round_start")
	mode.set_phase(GameMode.Phase.BUILD, PREP_SECONDS)

func fw_restore() -> void:
	var fw: FortWars = mode as FortWars
	for t in [1, 2]:
		fw.core_hp[t] = FortWars.CORE_HP
		if fw.core_base.has(t): fw._fill_core(t, fw._core_block(t))
	fw.team_scores = [0, FortWars.CORE_HP, FortWars.CORE_HP]

func play_started() -> void:
	if half == 1: _recording = true; _orig.clear()
	if not prep: return
	prep = false
	mode.objective = "Half 2: attack the fort you designed, defend the other"
	mode.push_state()

func _finish(win2: int, dealt2: Dictionary) -> void:
	var wins := {1: 0, 2: 0}
	if int(half1.win) != 0: wins[int(half1.win)] += 1
	if win2 != 0: wins[win2] += 1
	var dealt := {1: int(half1.dealt[1]) + int(dealt2[1]), 2: int(half1.dealt[2]) + int(dealt2[2])}
	var champ := 0
	if wins[1] != wins[2]: champ = 1 if wins[1] > wins[2] else 2
	elif dealt[1] != dealt[2]: champ = 1 if dealt[1] > dealt[2] else 2
	var ids: Array = []
	for p: PlayerInfo in mode.members(): if group_of(p) == champ: ids.append(p.id)
	for id: int in ids: mode.add_score(Game.players[id], 10)
	var score := "Halves %d : %d, core damage %d : %d" % [wins[1], wins[2], dealt[1], dealt[2]]
	_outcome = {"wins": wins, "dealt": dealt}
	if champ == 0: mode.end_round({"title": "Draw", "text": score, "winners": []})
	else: mode.end_round({"title": "%s team wins the swap match!" % PlayerInfo.TEAM_NAMES[champ], "text": score, "winners": ids})
