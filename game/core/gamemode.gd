class_name GameMode
extends Node
## Base class for gamemodes. An instance exists on the server and on every client. Rule hooks run on the
## server only; clients (and the listen host) get client_state(state) whenever the mode state changes.
enum Phase {WARMUP, BUILD, PLAY, END}
const PHASE_NAMES := ["Warmup", "Build", "Play", "Round over"]
var id := ""
var phase: int = Phase.WARMUP
var time_left := -1.0            ## seconds, negative = no limit
var team_scores := [0, 0, 0]     ## index = team
var objective := ""              ## short line under the timer
var result := {}                 ## {title, text, winners: [peer ids]} during END
var world: World
var _push := 0.0

func title() -> String: return "Gamemode"
func description() -> String: return ""
func min_players() -> int: return 1
## The name on the banner (the title of the mode, unless the map changes it: Heist by day). The vote labels and the lists use title().
func banner_title() -> String: return title()
func max_props() -> int: return Config.sv("max_props_per_player", 60)
func uses_teams() -> bool: return false

# --- server hooks ---
func on_start() -> void: pass                       ## world is loaded, no player has entered yet
func on_tick(_dt: float) -> void: pass              ## 60 Hz
func on_phase_end(_p: int) -> void: pass            ## time_left reached 0
func on_player_join(_p: PlayerInfo) -> void: pass   ## before the first spawn; assign teams here
func on_player_leave(_p: PlayerInfo) -> void: pass  ## already removed from Game.players
func on_player_spawned(_p: PlayerInfo) -> void: pass
func on_player_killed(_vic: PlayerInfo, _att: PlayerInfo, _cause: String) -> void: pass  ## att may be null
func on_block_changed(_cell: Vector3i, _old: int, _new: int, _by: int) -> void: pass
func on_use(_p: PlayerInfo, _hit: Dictionary) -> bool: return false  ## E pressed; true = handled
func hides_killer(_vic: PlayerInfo) -> bool: return false  ## true = the killer is neither credited nor named to anybody (Turncoat)
func respawn_delay(_p: PlayerInfo) -> float: return 3.0   ## negative = stay dead
func pick_spawn(p: PlayerInfo) -> Transform3D:
	return free_spawn(world.map.spawns(p.team), p)

## A random entry that is not inside blocks, buildings or props; the least bad one when all are blocked.
## Spots with somebody else standing on them come last, so a round start does not stack players inside each other.
func free_spawn(list: Array, who: PlayerInfo = null) -> Transform3D:
	var s := list.duplicate(); s.shuffle()
	if who != null:
		var taken := func(xf: Transform3D) -> bool:
			for o: PlayerInfo in Game.players.values():
				if o != who and o.alive and o.position.distance_to(xf.origin) < 1.5: return true
			return false
		s.sort_custom(func(a: Transform3D, b: Transform3D) -> bool: return not taken.call(a) and taken.call(b))
	for xf: Transform3D in s:
		if world.spot_free(xf.origin): return xf
		var c := Vector3(floorf(xf.origin.x) + 0.5, xf.origin.y, floorf(xf.origin.z) + 0.5)   # off the block edges
		if world.spot_free(c): return Transform3D(xf.basis, c)
	return s[0]
func get_loadout(_p: PlayerInfo) -> Array: return []      ## up to 9 item strings
func dig_scale() -> float: return 0.0                     ## above 0: a hand needs hardness x 0.08 x this seconds per block (Dig); 0 = instant
func can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return true
func can_spawn_prop(_p: PlayerInfo, _prop_id: String, _pos: Vector3) -> bool: return true
## Whether this mode ever lets `p` (null: anybody) spawn props: false for a mode that always refuses, so the first-run tips do not teach the spawn menu there. Override it with every `rule_can_spawn_prop` that is a plain `return false`
## (tests/nx_minor.gd lists Registry.MODES and fails when one is forgotten).
func allows_spawning(_p: PlayerInfo = null) -> bool: return true
## E on a signal switch: using it is not editing blocks, but by default the rules of editing apply (a mode may let a switch be used where blocks are locked).
func can_flip_switch(p: PlayerInfo, cell: Vector3i, id: int) -> bool: return can_edit_block(p, cell, id)
func can_use_tool(_p: PlayerInfo, _tool: String, _prop: Node) -> bool: return true   ## _prop may be null
func can_use_weapon(_p: PlayerInfo) -> bool: return true
## E verbs of UseVerbs: "open", "carry", ... A mode may forbid one (no eating in a brawl). `_prop` is the Prop.
func can_use_verb(_p: PlayerInfo, _verb: String, _prop: Node) -> bool: return true
func can_damage(_att: PlayerInfo, _vic: PlayerInfo) -> bool: return true  ## att null = fall, world
func can_noclip(_p: PlayerInfo) -> bool: return false
func weapons_free() -> bool: return false                 ## true = any weapon may be fired without ammo (Sandbox); false = only loadout weapons
func uses_ammo() -> bool: return false                    ## true = weapons need ammo from World.items
func drops_items() -> bool: return false                  ## true = a dead player leaves its items as loot
func shared_props() -> bool: return false                 ## anyone may use tools on anyone's props
func spectates_itself() -> bool: return false             ## true = the mode runs its own spectating for the dead (Last Zone); else the dead watch players (comfort/spectate.gd)

# --- client hooks ---
func client_state(_s: Dictionary) -> void: pass
## Called by the UI when the local player picks option i of state()["vote"] = {options: [[map, mode, label]], counts: [int]}.
func client_vote(_i: int) -> void: pass

# --- helpers (server) ---
func set_phase(p: int, seconds: float) -> void:
	phase = p
	time_left = seconds * Config.rule_scale if seconds >= 0.0 else -1.0
	push_state()

func push_state() -> void: Game.push_mode_state(state())

func state() -> Dictionary:
	return {"mode": id, "title": banner_title(), "phase": phase, "time": time_left, "teams": team_scores.duplicate(),
		"objective": objective, "result": result, "uses_teams": uses_teams() and not bool(get("solo"))}

func end_round(res: Dictionary, seconds := 12.0) -> void:
	if phase == Phase.END: return
	result = res
	set_phase(Phase.END, seconds)

func add_score(p: PlayerInfo, n: int) -> void:
	p.score += n; Game.push_info(p)

func members(team := -1) -> Array:
	return Game.players.values().filter(func(p): return p.ready and (team < 0 or p.team == team))

func living(team := -1) -> Array: return members(team).filter(func(p): return p.alive)

func server_tick(dt: float) -> void:
	on_tick(dt)
	if time_left > 0.0:
		time_left = maxf(0.0, time_left - dt)
		if time_left == 0.0: on_phase_end(phase)
	_push += dt
	if _push > 5.0: _push = 0.0; push_state()
