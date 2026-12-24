class_name CartCommands
extends RefCounted
## The chat commands for cartridges: /cartridges, /cartridge info|play|approve|revoke <name>. The host and admins run them;
## on a dedicated server this is the way to approve a file that someone put in its cartridges folder.

static func state_text(c: Cartridge) -> String:
	if c.builtin: return "built in"
	return "approved" if CartLibrary.approved(c) else "needs approval"

static func list_text() -> String:
	var lines: Array[String] = []
	for c in CartLibrary.all():
		lines.append("%s: %s on %s, %d-%d players (%s)" % [c.slug, c.title, UIKit.map_title(c.map), c.min_players, c.max_players, state_text(c)])
	return "No cartridges yet." if lines.is_empty() else "Cartridges:\n" + "\n".join(lines)

static func run(mgr: ShareManager, p: PlayerInfo, args: PackedStringArray) -> String:
	if args.size() < 2: return "Usage: /cartridge info|play|approve|revoke <name>. /cartridges lists them."
	var sub := args[0].to_lower()
	var c := CartLibrary.find(CartLibrary.slugify(args[1]))
	if c == null: return "No cartridge called '%s'. /cartridges lists them." % args[1]
	if sub == "info":
		return "%s by %s (%s). %s\n%s\nContents: %s. %s" % [c.title, c.author if c.author != "" else "unknown", state_text(c), c.desc, "Plays on " + UIKit.map_title(c.map), c.summary(), c.chip_report()]
	if not mgr._is_host(p): return "Only the host or an admin can do that."
	match sub:
		"approve":
			CartLibrary.approve(c)
			return "Approved %s. Its chips will run with the game API. %s" % [c.title, c.chip_report()]
		"revoke":
			CartLibrary.revoke(c)
			return "%s is not approved any more." % c.title
		"play":
			if not CartLibrary.approved(c): return "%s needs approval first. Read /cartridge info %s, then /cartridge approve %s." % [c.title, c.slug, c.slug]
			Game.services.system_message("%s started the cartridge %s." % [p.name, c.title])
			Game.switch_session.call_deferred(c.map, CartLibrary.mode_id(c.slug))
			return "Starting %s..." % c.title
	return "Usage: /cartridge info|play|approve|revoke <name>"
