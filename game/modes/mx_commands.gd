class_name MxCommands
extends RefCounted
## Chat commands of the mode extras: /night /awards /gm /ballot /propose /mutator /option. Services hands them over;
## everything except /propose is for the host and admins (Services has already checked that).
const NAMES := ["night", "awards", "gm", "ballot", "propose", "mutator", "option"]

static func _tell(peer: int, text: String, good := false) -> void:
	Net.send(peer, Services.CHAT_MSG, ["", text, Services.GOOD if good else Services.ERROR])

static func run(peer: int, p: PlayerInfo, cmd: String, rest: String) -> void:
	if Game.world == null or not Game.world.mode is RoundMode: return
	var mode: RoundMode = Game.world.mode
	var args := rest.split(" ", false)
	match cmd:
		"night":
			var err := ""
			if rest.to_lower() == "stop": MxNight.stop()
			else:
				err = MxNight.start(Game.players.values().filter(func(o: PlayerInfo): return o.ready).size())
			if err != "": _tell(peer, err)
		"awards":
			var err := mode.mx.awards.start()
			if err != "": _tell(peer, err)
		"gm":
			if rest == "":
				_tell(peer, "Usage: /gm <player|off>"); return
			var target: PlayerInfo = null
			if rest.to_lower() != "off":
				target = Game.services._find_player(rest)
				if target == null or not target.ready: _tell(peer, "No such player."); return
			var err := mode.mx.gm.assign(target)
			if err != "": _tell(peer, err)
		"ballot":
			if not mode.mx.ballot.twists_on(): _tell(peer, "Twists are switched off here.")
			elif mode.phase != GameMode.Phase.PLAY: _tell(peer, "A ballot only works while a round is being played.")
			elif not mode.mx.ballot.start(): _tell(peer, "Nothing left to vote on.")
		"propose":
			if args.size() != 1: _tell(peer, "Usage: /propose <%s>" % "|".join(Mutators.allowed(mode.id))); return
			_tell(peer, mode.mx.ballot.propose(p, args[0].to_lower()), mode.mx.ballot.proposals.has(p.id))
		"mutator":
			if args.is_empty(): _tell(peer, "Twists here: " + ", ".join(Mutators.allowed(mode.id)) + ". Active: " + ", ".join(mode.mx.active)); return
			if args[0].to_lower() == "none": Mutators.queue = []; _tell(peer, "No twist queued for the next round.", true); return
			var now := args[0].to_lower() == "now" and args.size() > 1
			var id: String = args[1].to_lower() if now else args[0].to_lower()
			if not Mutators.ALL.has(id): _tell(peer, "Unknown twist '%s'." % id); return
			if now:
				if not mode.mx.add(id): _tell(peer, "%s cannot be added to this round." % Mutators.title(id))
				else: Game.announce("Twist: " + Mutators.title(id), Color(1.0, 0.8, 0.35), 3.0)
			else:
				Mutators.queue = [id]; _tell(peer, "%s is queued for the next round." % Mutators.title(id), true)
		"option":
			if args.size() != 2: _tell(peer, "Usage: /option <key> <value>"); return
			var o := ModeOptions.find(mode.id, args[0])
			if o.is_empty(): _tell(peer, "No option '%s' in this mode." % args[0]); return
			if not ModeOptions.set_value(o, args[1]): _tell(peer, "'%s' is not a valid value for %s." % [args[1], o.label]); return
			Game.services.system_message("%s set %s to %s (%s)." % [p.name, o.label, args[1], "from the next round on"])
			mode.mx.push()
