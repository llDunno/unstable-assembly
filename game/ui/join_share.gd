class_name JoinShare
extends RefCounted
## What a player tells a friend so that the friend can get in. With a relay configured that is the short join code; with none a short code
## could not work from outside the house, so it is the address that goes into Join ("192.168.1.20:24565"; the outside address when the router
## let the game learn it). The pause menu and the Tab screen both show this.
static func by_address() -> bool: return Services.relay_address() == ""

static func word() -> String: return "address" if by_address() else "join code"

static func text() -> String:
	var sv := Game.services
	if not by_address(): return sv.join_code()
	if Net.is_server():
		var ip: String = sv.external_ip if sv.external_ip != "" else Services.lan_ip()
		return "%s:%d" % [ip, sv.listen_port] if ip != "" else ""
	if not sv.remote_target.is_empty(): return "%s:%d" % [sv.remote_target.host, int(sv.remote_target.port)]
	return ""

## The sentence under it.
static func note() -> String:
	if not by_address(): return Game.services.join_code_note()
	if not Net.is_server(): return "" if text() == "" else "Friends type this address in Join to get into the same server."
	return "Friends on your network type this in Join. From the internet it works when your router lets the port through (UDP %d)." % Game.services.listen_port
