class_name MxBallot
extends RefCounted
## The rule ballot (docs/VISION.md moonshot 10): about 40 percent into a round, three rule changes and "keep the rules" are
## put to a vote for 15 seconds, and the winner is added to the round on the spot. Players can put their own pick on the
## ballot beforehand with /propose. One ballot per round happens by itself; an admin can call another with /ballot.
const DURATION := 15.0
const AT_FRACTION := 0.4
var mx: MxRules
var open := false
var options: Array = []     ## mutator ids; "" at the end = keep the rules
var votes := {}             ## peer -> option index
var proposals := {}         ## peer -> mutator id for the next ballot
var done := false           ## the automatic ballot of this round has happened
var _ends := 0
var _acc := 0.0

func _init(r: MxRules) -> void: mx = r

func counts() -> Array:
	var c := []
	c.resize(options.size()); c.fill(0)
	for peer: int in votes: if int(votes[peer]) < c.size() and Game.is_ready(peer): c[votes[peer]] += 1
	return c

func remaining() -> float: return maxf(0.0, (_ends - Time.get_ticks_msec()) / 1000.0)

func state() -> Dictionary:
	if not open: return {}
	return {"options": options.duplicate(), "counts": counts(), "left": remaining()}

## Twists exist in this mode on this server (a ballot may be proposed for and called by an admin).
func twists_on() -> bool:
	return mx.mode.has_rounds() and bool(Config.sv("mutators", true)) and not Mutators.allowed(mx.mode.id).is_empty()

## The ballot opens by itself in the middle of a round only when the host turned it on: a round has the normal rules unless players chose a twist at the end of the one before.
func enabled() -> bool:
	return twists_on() and bool(Config.sv("mutator_ballot", false))

func tick(dt: float) -> void:
	var m := mx.mode
	_acc += dt
	if _acc < 0.25: return
	_acc = 0.0
	if open:
		var voters := m.members().size()
		if Time.get_ticks_msec() >= _ends or (voters > 0 and votes.size() >= voters): resolve()
		return
	if done or not enabled() or m.phase != GameMode.Phase.PLAY or m.time_left < 0.0 or m.members().size() < 2: return
	var total := m.sc(m.play_seconds())
	if total > 0.0 and (total - m.time_left) / total >= AT_FRACTION: start()

## Opens a ballot now. False when there is nothing left to propose.
func start() -> bool:
	if open: return false
	var m := mx.mode
	var pool: Array = Mutators.allowed(m.id).filter(func(id: String): return id not in mx.active)
	if pool.is_empty() or mx.active.size() >= Mutators.MAX_ACTIVE: done = true; return false
	var picks: Array = []
	for id in proposals.values(): if id in pool and id not in picks: picks.append(id)
	pool.shuffle()
	for id in pool: if picks.size() < 3 and id not in picks: picks.append(id)
	options = picks.slice(0, 3); options.append("")
	proposals.clear(); votes.clear(); done = true; open = true
	_ends = Time.get_ticks_msec() + int(maxf(3.0, m.sc(DURATION)) * 1000.0)
	Game.announce("Rule ballot! Vote for a twist", Color(1.0, 0.8, 0.35), 3.0)
	m._sfx("countdown")
	mx.push()
	return true

func vote(peer: int, i: int) -> void:
	if not open or i < 0 or i >= options.size() or not Game.is_ready(peer) or mx.gm.is_gm(Game.players.get(peer)): return
	votes[peer] = i
	mx.push()

func propose(p: PlayerInfo, id: String) -> String:
	if not twists_on(): return "Twists are switched off on this server."
	if not Mutators.is_allowed(mx.mode.id, id): return "Not available here. Try: " + ", ".join(Mutators.allowed(mx.mode.id))
	proposals[p.id] = id
	return "Proposed: %s. It goes on the next ballot." % Mutators.title(id)

func resolve() -> void:
	if not open: return
	var c := counts()
	var best: int = c.max()
	var winners := []
	for i in c.size(): if c[i] == best: winners.append(i)
	var keep := options.size() - 1
	var pick: int = keep if best == 0 or keep in winners else winners.pick_random()
	var id: String = options[pick]
	open = false; votes.clear()
	if id != "" and mx.add(id):
		Game.announce("New twist: " + Mutators.title(id), Color(1.0, 0.8, 0.35), 3.0)
		mx.mode._sfx("round_start")
		Game.services.system_message("Ballot: %s - %s" % [Mutators.title(id), Mutators.blurb(id)])
	else:
		Game.announce("The rules stay as they are", Color(0.8, 0.8, 0.8), 2.0)
	mx.push()
