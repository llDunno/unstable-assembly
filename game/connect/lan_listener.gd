class_name LanListener
extends Node
## Listens for LanBeacon packets. `servers` holds the live entries: {name, map, mode, players, max, port, version,
## password, ip, seen}; an entry disappears 5 s after the last packet. Emits `changed` when the list changes.
signal changed
const EXPIRY := 5.0
var port := LanBeacon.DEFAULT_PORT
var servers: Array[Dictionary] = []
var _udp := PacketPeerUDP.new()
var _bound := false
var _retry := 0.0

## Browsers switch the listener off while they are hidden so that the UDP port is free for other programs.
func set_active(on: bool) -> void:
	set_process(on)
	if not on:
		_udp.close(); _bound = false; _retry = 0.0
		if not servers.is_empty(): servers.clear(); changed.emit()

func _process(dt: float) -> void:
	if not _bound:
		_retry -= dt
		if _retry > 0.0: return
		_retry = 2.0
		_bound = _udp.bind(port) == OK
		if not _bound: return
	var dirty := false
	while _udp.get_available_packet_count() > 0:
		var ip := _udp.get_packet_ip()
		var j := JSON.new()
		var v = j.data if j.parse(_udp.get_packet().get_string_from_utf8()) == OK else null
		if v is Dictionary and _valid(v): _store(v, ip); dirty = true
	var now := Time.get_ticks_msec() / 1000.0
	var n := servers.size()
	servers = servers.filter(func(s): return now - s.seen < EXPIRY)
	if dirty or servers.size() != n: changed.emit()

func _valid(v: Dictionary) -> bool:
	return v.get("name") is String and v.get("map") is String and v.get("mode") is String and v.get("port") is float \
		and v.get("players") is float and v.get("max") is float

func _store(v: Dictionary, ip: String) -> void:
	var e := {"name": String(v.name).substr(0, 40), "map": v.map, "mode": v.mode, "players": int(v.players), "max": int(v.max),
		"port": int(v.port), "id": str(v.get("id", "")), "version": int(v.get("version", 0)), "password": bool(v.get("password", false)), "ip": ip,
		"seen": Time.get_ticks_msec() / 1000.0}
	for i in servers.size():
		var o := servers[i]
		if (e.id != "" and o.id == e.id) or (e.id == "" and o.ip == ip and o.port == e.port):
			if ip == "127.0.0.1" and o.ip != "127.0.0.1": e.ip = o.ip   # keep the LAN address over the loopback copy
			servers[i] = e; return
	servers.append(e)

func _exit_tree() -> void:
	_udp.close()
