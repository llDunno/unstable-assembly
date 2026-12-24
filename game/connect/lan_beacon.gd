class_name LanBeacon
extends Node
## Broadcasts a small JSON description of this server on UDP every 1.5 s so that LAN browsers can list it.
## `info` is a callable returning {name, map, mode, players, max, port, version, password}.
const DEFAULT_PORT := 24566
var port := DEFAULT_PORT
var info: Callable
var _udp := PacketPeerUDP.new()
var _timer := 0.0
var _id := str(randi())   ## lets listeners merge the loopback and broadcast copies of one packet

func _ready() -> void:
	_udp.set_broadcast_enabled(true)

func _process(dt: float) -> void:
	_timer -= dt
	if _timer > 0.0 or not info.is_valid(): return
	_timer = 1.5
	var d: Dictionary = info.call()
	d["id"] = _id
	var data := JSON.stringify(d).to_utf8_buffer()
	for dest in ["255.255.255.255", "127.0.0.1"]:
		_udp.set_dest_address(dest, port)
		_udp.put_packet(data)
