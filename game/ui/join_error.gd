class_name JoinError
extends RefCounted
## Plain reasons for a join that failed or a connection that ended, each with what to try next (docs/POLISH_PLAN.md 5.2).
## explain(reason, ctx) -> {kind, title, text}. `reason` is what Game.session_ended gave (a kick text from the server, or one of
## Net's own); ctx may hold host, port, phase ("connecting" | "loading" | "playing"), tried_password, lookup (the name that
## could not be found), start_error (the Error code of a connection that could not even start).
## Kinds: nobody, lookup, full, password, lockout, banned, kicked, voted, version, content, loading, lost, handshake, other.

static func explain(reason: String, ctx := {}) -> Dictionary:
	var where := ""
	if ctx.has("host"): where = "%s:%d" % [ctx.host, int(ctx.get("port", Config.DEFAULT_PORT))]
	if bool(ctx.get("lookup_failed", false)) or (ctx.has("start_error") and int(ctx.start_error) == ERR_CANT_RESOLVE):
		return _r("lookup", "Name not found", "The name \"%s\" could not be looked up. Check the spelling (no web prefix, no slashes) and your internet connection, or use the numeric address or the join code instead." % str(ctx.get("host", "")))
	if ctx.has("start_error"):
		return _r("other", "Cannot connect", "The connection could not be started (%s). Another program may be using the port; close it or restart the game." % error_string(int(ctx.start_error)))
	if reason == Net.UNREACHABLE:
		var port := int(ctx.get("port", Config.DEFAULT_PORT))
		return _r("nobody", "Nobody answered", "Nothing answered at %s after 10 seconds. Check that the address and port are right and that the game is running there. If your friend is on another network, their router has to forward UDP port %d%s." % [where if where != "" else "that address", port, ", or they can host with a join code" if Services.relay_address() != "" else ""])   # without a join-code service a code is only the address and port, so it needs the same forwarding
	if reason == "Wrong password":
		if bool(ctx.get("tried_password", false)): return _r("password", "Wrong password", "That password was not accepted. Passwords are case sensitive; check it with the host and try again.")
		return _r("password", "Password needed", "This server is password protected.")
	if reason.begins_with("Too many wrong passwords"): return _r("lockout", "Too many wrong passwords", reason + ". Wait, then try again with the right password.")
	if reason.begins_with("Server is full"): return _r("full", "The server is full", "Every slot on %s is taken. Try again in a minute, or ask the host to free a slot or raise the player limit." % (where if where != "" else "this server"))
	if reason.begins_with("You are banned"): return _r("banned", "You are banned", "The host banned you from this server. Only the host can lift it: ask them to unban you, or join another game.")
	if reason.begins_with("You were voted out"): return _r("voted", "Voted out for now", "Other players voted to remove you a few minutes ago. You can join again later.")
	if reason == "Kicked by an admin": return _r("kicked", "You were removed", "The host or an admin kicked you out of the game. You can try to join again, but they may not want you back: ask them if it was a mistake.")
	if reason.begins_with("Game version mismatch"): return _r("version", "Different game version", reason + "\nBoth sides must run the same version of the game.")
	if reason.begins_with("Game content mismatch"): return _r("content", "Different game content", reason)
	if reason == "Handshake timed out" or reason.begins_with("Identity check failed"):
		return _r("handshake", "The server did not finish saying hello", "%s. The server may be overloaded or the connection very slow. Try again in a minute." % reason)
	if reason == "Lost connection to the server" or reason == "":
		if str(ctx.get("phase", "")) == "loading": return _r("loading", "Connection lost while loading", "The connection broke while the world was still loading. The host may have closed the game or restarted it, or your internet dropped. Try again; if it keeps happening, ask the host to check their game.")
		return _r("lost", "Connection lost", "No word from the server for 30 seconds. The host may have closed the game, or your internet or theirs dropped. You can join again.")
	return _r("other", "Disconnected", reason)

static func _r(kind: String, title: String, text: String) -> Dictionary: return {"kind": kind, "title": title, "text": text}
