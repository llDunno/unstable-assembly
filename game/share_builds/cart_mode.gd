class_name CartMode
extends RoundMode
## OWNER L2. Plays a cartridge (a game mode in a file, see Cartridge). The mode id is "cart:<slug>". On the server it places
## the cartridge's blocks, props and chips when the world starts; the chips (trusted, because the host approved the file) are the
## rules: they score, run timers, end rounds and may show HUD text through the game API. Teams, loadout and what players may
## build come from the cartridge's settings. A cartridge that is not approved places its chips stopped.
var cart: Cartridge
var teams_on := false

func _cart() -> Cartridge:
	if cart == null: cart = CartLibrary.of_mode(id)
	return cart

func title() -> String: return _cart().title if _cart() != null else CartLibrary.pretty(id)
func description() -> String: return "%s (%d-%d players)" % [_cart().desc, _cart().min_players, _cart().max_players] if _cart() != null else ""
func min_players() -> int: return _cart().min_players if _cart() != null else 1
func supports_solo() -> bool: return min_players() <= 1
func uses_teams() -> bool: return teams_on
func play_seconds() -> float: return _cart().seconds if _cart() != null else 300.0

func start() -> void:
	var c := _cart()
	if c == null:
		objective = "This cartridge is not on the server"; return
	teams_on = c.teams
	objective = c.desc.get_slice("\n", 0)
	var approved := CartLibrary.approved(c)
	var ok := approved and world.logic.perm.mode != "none"
	var r := Blueprint.paste(world, c.bp, 0, Vector3.ZERO, 0.0, false, ok)
	if not r.ok: push_warning("cartridge %s: %s" % [c.slug, r.text]); return
	if not approved: Game.services.system_message("The cartridge '%s' is not approved here, so its chips stay stopped." % c.title)
	elif not ok: Game.services.system_message("Scripting is switched off on this server, so the chips of '%s' stay stopped." % c.title)
	print("[cart] %s: %s" % [c.slug, r.text])

func play_started() -> void:
	if _cart() != null: objective = _cart().desc.get_slice("\n", 0)

func joined(p: PlayerInfo) -> void:
	if not teams_on: return
	var a := members(1).size(); var b := members(2).size()
	Game.set_team(p, 1 if a <= b else 2)

func spawned(p: PlayerInfo) -> void: Game.set_loadout(p, get_loadout(p))

func rule_loadout(_p: PlayerInfo) -> Array:
	var c := _cart()
	return c.loadout if c != null and not c.loadout.is_empty() else ["weapon:blaster", "tool:physgun"]

func rule_can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return _cart() != null and _cart().build and phase != Phase.END
func rule_can_spawn_prop(_p: PlayerInfo, _prop_id: String, _pos: Vector3) -> bool: return _cart() != null and _cart().spawn_props and phase != Phase.END
func rule_can_use_tool(_p: PlayerInfo, _tool: String, _prop: Node) -> bool: return _cart() != null and _cart().spawn_props
func rule_can_damage(att: PlayerInfo, vic: PlayerInfo) -> bool:
	if phase != Phase.PLAY or _cart() == null or not _cart().pvp: return false
	return not teams_on or att == null or att.team != vic.team
func rule_respawn_delay(_p: PlayerInfo) -> float: return _cart().respawn if _cart() != null else 3.0
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return phase == Phase.PLAY

## When the clock runs out the best score wins (best team in team games). Chips can end the round earlier themselves.
func time_up() -> void:
	var win: Array = []
	var text := ""
	if teams_on:
		var t := 1 if team_scores[1] >= team_scores[2] else 2
		if team_scores[1] != team_scores[2]:
			win = winners_of(t); text = "%s team wins" % PlayerInfo.TEAM_NAMES[t]
	else:
		var best := -999999
		for p: PlayerInfo in members(): best = maxi(best, p.score)
		for p: PlayerInfo in members(): if p.score == best and best > 0: win.append(p.id)
		if win.size() == 1: text = "%s wins" % (Game.players[win[0]] as PlayerInfo).name
	end_round({"title": "Time is up", "text": text, "winners": win})
