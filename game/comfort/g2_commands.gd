class_name G2Commands
extends RefCounted
## Admin commands of the comfort items: `/hour <0-23|off>` (a fixed hour of the day, item 257) and
## `/rollback <player|sim> [minutes]` (item 275). `run` returns [text, ok, announce]: Services says `text` to the sender, or to
## everybody when `announce`.
const HELP := {"hour": "/hour <0-23|off>  fix the hour of the day (night is 20 to 5)",
	"rollback": "/rollback <player|sim> [minutes]  put back the blocks that player (or fire, water and falling sand) changed in the last minutes (default 5, at most 30)"}

static func run(cmd: String, p: PlayerInfo, args: PackedStringArray, w: World) -> Array:
	if w == null: return ["No world is running.", false, false]
	match cmd:
		"hour": return _hour(p, args, w)
		"rollback": return _rollback(p, args, w)
	return ["Unknown command.", false, false]

static func _hour(p: PlayerInfo, args: PackedStringArray, w: World) -> Array:
	if args.is_empty(): return ["The hour is %s." % ("the map's own sky" if w.ping.clock.hour < 0.0 else "%d:%02d" % [int(w.ping.clock.hour), int(fmod(w.ping.clock.hour, 1.0) * 60.0)]), true, false]
	var a := args[0].to_lower()
	if a in ["off", "default", "map"]:
		w.ping.clock.set_hour(-1.0)
		return ["%s gave the sky back to the map." % p.name, true, true]
	var h := a.replace("h", ":").get_slice(":", 0)
	if not h.is_valid_float() or float(h) < 0.0 or float(h) >= 24.0: return ["Usage: /hour <0-23|off>", false, false]
	var minutes := float(a.replace("h", ":").get_slice(":", 1)) if ":" in a.replace("h", ":") and a.replace("h", ":").get_slice(":", 1).is_valid_float() else 0.0
	w.ping.clock.set_hour(float(h) + minutes / 60.0)
	var set_h: float = w.ping.clock.hour
	return ["%s set the hour to %d:%02d." % [p.name, int(set_h), roundi(fmod(set_h, 1.0) * 60.0) % 60], true, true]

static func _rollback(p: PlayerInfo, args: PackedStringArray, w: World) -> Array:
	if args.is_empty(): return ["Usage: /rollback <player|sim> [minutes]", false, false]
	var minutes := clampf(float(args[1]) if args.size() > 1 and args[1].is_valid_float() else 5.0, 0.1, EditLog.KEEP_SECONDS / 60.0)
	var j: EditLog = w.ping.journal
	var who: Variant
	var label: String
	if args[0].to_lower() == "sim":
		who = "sim"; label = "the simulation"
	else:
		var peer := j.peer_of(args[0])
		if peer == 0: return ["No player called '%s' in the log." % args[0], false, false]
		who = peer; label = j.name_of(peer)
	if j.busy: return ["A rollback is still running.", false, false]
	var plan := j.rollback(who, minutes)
	if plan.cells.is_empty() and int(plan.blocked) == 0: return ["Nothing of %s in the last %s to put back." % [label, _mins(minutes)], false, false]
	return ["%s is putting back %d blocks of %s from the last %s (%d stay: changed since)." % [p.name, plan.cells.size(), label, _mins(minutes), int(plan.blocked)], true, true]

static func _mins(m: float) -> String:
	return "%d minute%s" % [roundi(m), "" if roundi(m) == 1 else "s"]
