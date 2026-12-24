class_name HeistMode
extends RoundMode
## Team V5, mode 29 Heist Night. Two teams. Both build a vault for the other in the same eight minutes (host option 4, 6 or 8): doors, traps and logic gadgets
## inside a bedrock shell with a gate and a core against the back wall. Then the teams swap roles twice: the attackers walk in through the gate and touch the core,
## the defenders watch from a glass balcony and can do nothing but watch. The team that cracked the other's vault faster wins; a vault that was never cracked beats one that was.
## Rules on sealing (party/heist_rules.gd): the way from the gate to the core's front and one block of shell around the core cannot be built on, and when the build
## time ends a vault whose cheapest break-in would take more than 40% of the attack time gets a breach cut along that way. Digging is slow during the attack
## (dig scale 3: planks 0.7 s, metal 2.4 s, obsidian 4.8 s a block), attackers carry planks, ladders and a physgun, nothing else; defenders' gadgets are frozen in place.
## Falls hurt and cost a respawn at the gate yard; nothing else can hurt anybody.
const DIG_SCALE := 3.0
const READY_SECONDS := 5.0
const MAX_PROPS := 60
const SEAL_SLICE_MS := 5.0

var stage := ""                        ## "build" | "ready" | "attack" | ""
var attack_no := 0                     ## 0: red attacks first, 1: blue attacks
var attackers := 1                     ## the team that is breaking in
var times := {1: -1.0, 2: -1.0}        ## seconds team t needed to reach the core of the other team (-1: never)
var crackers := {1: "", 2: ""}         ## who touched the core
var sealed := {1: {}, 2: {}}           ## team -> what the sealing rule did to the vault of that team
var _clock := 0.0
var _hold := 0.0
var _check_t := 0.0
var _seal_next := 0
var _job: HeistRules.Job
# client copy
var cs := {}
var cs_at := 0.0

func title() -> String: return "Heist Night"
func banner_title() -> String: return "Heist" if Game.map_id == "vault_row_day" else "Heist Night"   # the day map has no night in its banner (the lists keep the mode's name: "Heist Night on Vault Row (day)")
func description() -> String: return "Both teams build a vault with doors, traps and logic, then break into the other one. The faster thief wins."
func min_players() -> int: return 2
func uses_teams() -> bool: return true
func build_seconds() -> float: return float(Config.sv("heist_build_minutes", 8)) * 60.0
func attack_seconds() -> float: return float(Config.sv("heist_attack_minutes", 4)) * 60.0
func play_seconds() -> float: return attack_seconds() + READY_SECONDS
func build_end_text() -> String: return "Time's up!"   # the card under the banner says what the inspector does now
func rule_max_props() -> int: return MAX_PROPS
func rule_shared_props() -> bool: return true
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return false
func rule_can_damage(att: PlayerInfo, vic: PlayerInfo) -> bool: return att == null or (is_watcher(att) and att.team != vic.team)   ## falls and traps hurt, nothing else
func dig_scale() -> float: return DIG_SCALE if stage == "attack" else 0.0
func target() -> int: return 2 if attackers == 1 else 1
func other(team: int) -> int: return 2 if team == 1 else 1
func team_name(t: int) -> String: return "Red" if t == 1 else "Blue"

func setup_client() -> void: HeistClient.attach(self)

# --- teams --------------------------------------------------------------------------------------------------------------
func joined(p: PlayerInfo) -> void:
	var a := members(1).filter(func(o: PlayerInfo): return o != p).size()
	var b := members(2).filter(func(o: PlayerInfo): return o != p).size()
	Game.set_team(p, 1 if a <= b else 2)

func left(_p: PlayerInfo) -> void: _check_t = 0.0

func _team_slot(p: PlayerInfo) -> int: return maxi(0, members(p.team).find(p))
func is_attacker(p: PlayerInfo) -> bool: return stage in ["ready", "attack"] and p.team == attackers
func is_watcher(p: PlayerInfo) -> bool: return stage in ["ready", "attack"] and p.team != attackers

func pick_spawn(p: PlayerInfo) -> Transform3D:
	if is_attacker(p): return HeistLayout.attacker_xf(target(), _team_slot(p))
	if is_watcher(p): return HeistLayout.deck_xf(target(), _team_slot(p))
	if p.team in [1, 2]: return HeistLayout.defender_xf(p.team, _team_slot(p))
	return super(p)

func spawned(p: PlayerInfo) -> void:
	Game.set_loadout(p, get_loadout(p))
	_freeze(p)

func _freeze(p: PlayerInfo) -> void:
	world.players.set_frozen(p, is_watcher(p) or (stage == "ready" and p.team == attackers))

# --- rules ------------------------------------------------------------------------------------------------------------
func _soft(id: int) -> bool: return BlockTable.hidden[id] == 0 and BlockTable.protected_[id] == 0

func rule_can_edit_block(p: PlayerInfo, cell: Vector3i, id: int) -> bool:
	if p.team not in [1, 2]: return false
	if stage == "build":
		return HeistLayout.in_interior(p.team, cell) and not HeistLayout.reserved(p.team, cell) and (id == 0 or _soft(id)) and BlockTable.protected_[world.voxels.get_block(cell)] == 0
	if stage == "attack" and p.team == attackers:
		if not HeistLayout.in_interior(target(), cell) or BlockTable.protected_[world.voxels.get_block(cell)] == 1: return false
		return id == 0 or id == Registry.block_id("planks") or id == Registry.block_id("ladder")
	return false

## Using a signal switch is not editing: during the break-in both teams may flip the switches inside the vault's walls (doors, lifts, alarms), everywhere else
## the normal edit rules apply. Checked here on the server (LbManager.on_use asks before the switch changes).
func rule_can_flip_switch(p: PlayerInfo, cell: Vector3i, id: int) -> bool:
	if stage == "attack" and p.team in [1, 2] and HeistLayout.in_interior(target(), cell): return true
	return rule_can_edit_block(p, cell, id)

func rule_can_spawn_prop(p: PlayerInfo, id: String, pos: Vector3) -> bool:
	if stage != "build" or p.team not in [1, 2] or not HeistLayout.point_inside(p.team, pos): return false
	# The whole footprint stays off the reserved cells (a cube with the longest side of the prop, whatever way it is turned).
	if Registry.prop(id).is_empty(): return false
	var sz := Registry.prop_size(id)
	var h := maxf(maxf(sz.x, sz.y), sz.z) * 0.5
	var a := Vector3i((pos - Vector3.ONE * h).floor()); var b := Vector3i((pos + Vector3.ONE * h).floor())
	for y in range(a.y, b.y + 1):
		for z in range(a.z, b.z + 1):
			for x in range(a.x, b.x + 1):
				if HeistLayout.reserved(p.team, Vector3i(x, y, z)): return false
	return true

## Drive wheels and control seats are the moving parts of a defender's machine (a guard cart, a rolling door): they stay free to move, but the attackers cannot grab them.
func _mobile(pr: Prop) -> bool: return str(pr.def.get("gadget", "")) in ["wheel", "controlseat"]

func rule_can_use_tool(p: PlayerInfo, tool: String, prop: Node) -> bool:
	if stage == "build":
		if prop is Prop:
			var owner: PlayerInfo = Game.players.get((prop as Prop).owner_peer)
			return owner != null and owner.team == p.team
		return true
	if stage == "attack" and p.team == attackers and tool == "physgun" and prop is Prop:
		var pr := prop as Prop
		# A wall of frozen props can be broken: grabbing a frozen prop frees it. Gadgets stay frozen where the owners put them.
		return not (pr.user_frozen and pr.def.get("gadget", "") != "") and not _mobile(pr) and HeistLayout.point_inside(target(), pr.global_position)
	return false

func rule_respawn_delay(p: PlayerInfo) -> float: return 4.0 if is_attacker(p) else 2.0

func rule_loadout(p: PlayerInfo) -> Array:
	if stage == "build": return ["tool:physgun", "tool:wire", "tool:remover", "tool:weld", "block:concrete", "block:metal", "block:planks", "block:glass", "block:obsidian"]
	if stage in ["ready", "attack"] and p.team == attackers: return ["tool:physgun", "block:planks", "block:ladder"]
	return []

# --- the flow ---------------------------------------------------------------------------------------------------------
func build_started() -> void:
	stage = "build"; times = {1: -1.0, 2: -1.0}; crackers = {1: "", 2: ""}; sealed = {1: {}, 2: {}}; attack_no = 0
	team_scores = [0, 0, 0]
	objective = "Build a vault for the other team"   # what is reserved is on the step card
	for p: PlayerInfo in members():
		world.players.teleport(p, pick_spawn(p)); Game.set_loadout(p, get_loadout(p))
	push_state()

func play_started() -> void:
	if stage == "": build_started()   # no build phase (a test or a script went straight to the break-in)
	stage = "sealing"; _seal_next = 1; _job = null
	objective = "The inspector checks the vaults"
	push_state()

## The inspector works in slices (about 5 ms a tick), one vault after the other; then the gadgets are frozen and the first break-in begins.
func _seal_step() -> void:
	var t := _seal_next
	if _job == null: _job = HeistRules.Job.new(world, t, DIG_SCALE)
	if not _job.step(SEAL_SLICE_MS): return
	sealed[t] = HeistRules.breach(world, _job.result, attack_seconds())
	_job = null
	if bool(sealed[t].breached):
		for p: PlayerInfo in members(t): Game.announce("Inspector: your vault was too tight. A breach was cut (%d blocks)" % int(sealed[t].removed), Color(1, 0.75, 0.35), 4.0, p.id)
	_seal_next += 1
	if _seal_next <= 2: return
	for pr: Prop in world.props.props.values():
		if is_instance_valid(pr) and pr.def.get("gadget", "") != "" and not pr.user_frozen and not _mobile(pr): world.props.set_user_frozen(pr, true)
	_begin_attack(0)

func _begin_attack(n: int) -> void:
	attack_no = n; attackers = 1 if n == 0 else 2
	stage = "ready"; _clock = 0.0; _hold = READY_SECONDS
	objective = "%s breaks into the %s vault: touch the core" % [team_name(attackers), team_name(target()).to_lower()]
	for p: PlayerInfo in members():
		world.players.teleport(p, pick_spawn(p)); Game.set_loadout(p, get_loadout(p)); _freeze(p)
	set_phase(Phase.PLAY, attack_seconds() + READY_SECONDS)
	Game.announce("%s attacks the %s vault" % [team_name(attackers), team_name(target()).to_lower()], Color(1, 0.8, 0.4), 2.5)

func tick(dt: float) -> void:
	if world == null: return
	_check_t -= dt
	if _check_t <= 0.0:
		_check_t = 0.5
		if phase in [Phase.BUILD, Phase.PLAY] and (members(1).is_empty() or members(2).is_empty()):
			var left_team := 1 if members(1).is_empty() else 2
			end_round({"title": "%s team wins" % team_name(other(left_team)), "text": "The other team left.", "winners": members(other(left_team)).map(func(p: PlayerInfo): return p.id)})
			return
	if phase != Phase.PLAY: return
	var d := dt / Config.rule_scale
	if stage == "sealing": _seal_step()
	elif stage == "ready":
		_hold -= d
		if _hold <= 0.0:
			stage = "attack"
			for p: PlayerInfo in members(attackers): world.players.set_frozen(p, false)
			Game.announce("Break in!", Color(0.5, 1, 0.5), 1.2); _sfx("round_start"); push_state()
	elif stage == "attack":
		_clock += d
		for p: PlayerInfo in members(attackers):
			if p.alive and HeistLayout.touches_core(target(), p.position): _crack(p); return

func _crack(p: PlayerInfo) -> void:
	times[attackers] = _clock; crackers[attackers] = p.name
	_sfx("round_win")
	_end_attack("%s touched the core in %s" % [p.name, UIKit.time_text(_clock)])

func time_up() -> void:
	if stage in ["ready", "attack"]: _end_attack("The %s vault held" % team_name(target()).to_lower())
	else: super()

func _end_attack(line: String) -> void:
	var cracked := float(times[attackers]) >= 0.0
	var pts := 100 + roundi(maxf(0.0, 1.0 - float(times[attackers]) / attack_seconds()) * 100.0) if cracked else 0
	for p: PlayerInfo in members(attackers): add_score(p, pts)
	for p: PlayerInfo in members(target()): add_score(p, 0 if cracked else 100)
	team_scores[attackers] += pts
	if not cracked: team_scores[target()] += 100
	Game.announce(line, Color(0.6, 1, 0.6) if cracked else Color(1, 0.7, 0.4), 4.0)
	if cracked:
		var who := members(attackers)
		Game.services.submit_record("heist_time", who, float(times[attackers]))
	for p: PlayerInfo in members(): world.players.set_frozen(p, false)
	if attack_no == 0: _begin_attack(1)
	else: _finish()

func _finish() -> void:
	stage = ""
	var t1: float = times[1]; var t2: float = times[2]   # t1: red broke into blue's vault
	var winner := 0
	if t1 >= 0.0 and (t2 < 0.0 or t1 < t2): winner = 1
	elif t2 >= 0.0 and (t1 < 0.0 or t2 < t1): winner = 2
	var lines := []
	for t in [1, 2]:
		if float(times[t]) >= 0.0: lines.append("%s cracked the %s vault in %s (%s)" % [team_name(t), team_name(other(t)).to_lower(), UIKit.time_text(float(times[t])), crackers[t]])
		else: lines.append("%s never got into the %s vault" % [team_name(t), team_name(other(t)).to_lower()])
	var held := [1, 2].filter(func(t: int): return float(times[other(t)]) < 0.0)
	if held.size() == 1: lines.append("Vault architects: the %s team" % team_name(held[0]).to_lower())
	elif held.size() == 2: lines.append("Both vaults held")
	var title_ := "%s team wins" % team_name(winner) if winner > 0 else "Dead heat"
	end_round({"title": title_, "text": "\n".join(lines), "winners": members(winner).map(func(p: PlayerInfo): return p.id) if winner > 0 else []})

func killed(_vic: PlayerInfo, _att: PlayerInfo, _cause: String) -> void:
	if stage == "attack": push_state()

# --- state ------------------------------------------------------------------------------------------------------------
func state() -> Dictionary:
	var s := super()
	if not Net.is_server() or world == null: return s
	var inside := 0
	for p: PlayerInfo in members(attackers): if p.alive and stage in ["ready", "attack"] and HeistLayout.point_inside(target(), p.position): inside += 1
	s["heist"] = {"stage": stage, "attack_no": attack_no, "attackers": attackers, "target": target(), "clock": _clock, "len": attack_seconds(), "ready": maxf(_hold, 0.0) if stage == "ready" else 0.0,
		"times": [times[1], times[2]], "by": [crackers[1], crackers[2]], "core": HeistLayout.core_center(target()), "inside": inside,
		"count": [members(1).size(), members(2).size()], "sealed": [int(sealed[1].get("removed", 0)), int(sealed[2].get("removed", 0))]}
	return s

func client_state(s: Dictionary) -> void:
	cs = s.get("heist", {}); cs_at = Time.get_ticks_msec() / 1000.0
