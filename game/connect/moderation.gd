class_name Moderation
extends RefCounted
## Server side: chat switch, vote kick and reports. Owned by Services.
##   /votekick <player>   start a vote, or add your vote to the running one. Only players who have been online for
##                        votekick_min_age seconds (server setting, default 60) vote or are counted, so brand-new
##                        identities cannot outvote anyone. Needs at least 3 such players; passes with
##                        a majority of them within 30 s; never against the host or an admin; then a 2 minute
##                        cooldown for the whole server and 5 minutes for the same target.
##   /report <player> [reason]   one line in the server log (and reports.log next to the saves).
const MIN_PLAYERS := 3
const VOTE_SECONDS := 30.0
const COOLDOWN := 120.0
const TARGET_COOLDOWN := 300.0
const KICK_REFUSAL := 600     ## seconds a vote-kicked identity cannot rejoin
const REPORT_GAP := 10.0
const MIN_AGE := 60.0         ## default for the server setting votekick_min_age
var services: Services
var chat_on := true
var vote := {}                ## {target: peer, yes: {peer: true}, ends: float}
var _cool_until := 0.0
var _target_cool := {}        ## uid -> time
var kicked_until := {}        ## uid -> unix time
var _report_t := {}
var _joined := {}             ## peer -> time they joined

func _init(s: Services) -> void: services = s

func now() -> float: return Time.get_ticks_msec() / 1000.0

## Server: the host's switch. Tells everybody.
func set_chat(on: bool, by := "") -> void:
	if on == chat_on: return
	chat_on = on
	Net.broadcast(Services.CHAT_STATE, [on])
	services.system_message("Chat was turned %s%s." % ["on" if on else "off", " by " + by if by != "" else ""])

func player_joined(peer: int) -> void: _joined[peer] = now()

## Has this player been here long enough to count in a vote? The listen host always does.
func established(peer: int) -> bool:
	if peer == 1 and not Net.is_dedicated(): return true
	return now() - float(_joined.get(peer, -1.0e9)) >= float(Config.sv("votekick_min_age", MIN_AGE))

func established_count() -> int:
	var n := 0
	for id: int in Game.players: if established(id): n += 1
	return n

func needed() -> int: return established_count() / 2 + 1

func tick() -> void:
	if not vote.is_empty() and now() > vote.ends:
		services.system_message("The vote to kick %s failed." % _name(vote.target))
		_end_vote()

func _name(peer: int) -> String:
	var p: PlayerInfo = Game.players.get(peer)
	return p.name if p else "someone"

func _end_vote() -> void:
	_cool_until = now() + COOLDOWN
	vote = {}
	Net.broadcast(Services.VOTE_STATE, [0, 0, 0])

## Returns a message for the caller when the request is refused, "" when it was taken.
func vote_kick(from: PlayerInfo, target: PlayerInfo) -> String:
	if target == null: return "No such player."
	if target.id == from.id: return "You cannot vote against yourself."
	if target.id == 1 and not Net.is_dedicated() or target.admin: return "Admins and the host cannot be vote-kicked."
	if vote.is_empty() and now() < _cool_until: return "A vote ended recently. Try again in %d s." % ceili(_cool_until - now())
	if not established(from.id): return "You have to be online for a minute before you can vote."
	if established_count() < MIN_PLAYERS: return "Vote kick needs at least %d players who have been online for a while." % MIN_PLAYERS
	if not vote.is_empty():
		if vote.target != target.id: return "A vote to kick %s is already running." % _name(vote.target)
		if vote.yes.has(from.id): return "You already voted."
		vote.yes[from.id] = true
		return _tally()
	if now() < _target_cool.get(target.uid, 0.0): return "%s was voted on recently." % target.name
	vote = {"target": target.id, "yes": {from.id: true}, "ends": now() + VOTE_SECONDS}
	_target_cool[target.uid] = now() + TARGET_COOLDOWN
	services.system_message("%s wants to kick %s (1/%d). Open Tab and tap Kick next to their name, or type /votekick %s." % [from.name, target.name, needed(), target.name])
	return _tally()

func _tally() -> String:
	var n: int = vote.yes.size()
	Net.broadcast(Services.VOTE_STATE, [vote.target, n, needed()])
	if n < needed(): return ""
	var t: PlayerInfo = Game.players.get(vote.target)
	if t != null:
		services.system_message("%s was voted out (%d/%d)." % [t.name, n, established_count()])
		kicked_until[t.uid] = Time.get_unix_time_from_system() + KICK_REFUSAL
		Net.kick(t.id, "You were voted out by the other players")
	_end_vote()
	return ""

func report(from: PlayerInfo, target: PlayerInfo, reason: String) -> String:
	if target == null: return "No such player."
	if target.id == from.id: return "You cannot report yourself."
	if now() - _report_t.get(from.id, -99.0) < REPORT_GAP: return "Please wait a few seconds between reports."
	_report_t[from.id] = now()
	var line := "%s | %s (%s) reported %s (%s) | %s" % [Time.get_datetime_string_from_system(false, true), from.name, from.alias, target.name, target.uid.substr(0, 8), reason.substr(0, 120)]
	print("[report] ", line)
	if not Config.args.has("no-save"):
		var f := FileAccess.open(services.data_dir().path_join("reports.log"), FileAccess.READ_WRITE if FileAccess.file_exists(services.data_dir().path_join("reports.log")) else FileAccess.WRITE)
		if f: f.seek_end(); f.store_line(line)
	return ""

func refuses(uid: String) -> bool:
	return kicked_until.get(uid, 0.0) > Time.get_unix_time_from_system()

func player_left(peer: int) -> void:
	_report_t.erase(peer); _joined.erase(peer)
	if not vote.is_empty():
		vote.yes.erase(peer)
		if vote.target == peer: _end_vote()
