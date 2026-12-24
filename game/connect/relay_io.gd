class_name RelayIO
extends RefCounted
## One UDP socket as the relay code sees it. The tests replace it with a simulated NAT (tests/l3_nat.gd).
const MAX_PER_POLL := 512
var _udp: PacketPeerUDP
var _open := false
var dropped_oversize := 0

func open(port: int, bind_ip := "*") -> Error:
	close()
	_udp = PacketPeerUDP.new()
	var err := _udp.bind(port, bind_ip)
	_open = err == OK
	if not _open: _udp = null
	return err

func is_open() -> bool: return _open

func local_port() -> int: return _udp.get_local_port() if _open else 0

func close() -> void:
	if _udp != null: _udp.close()
	_udp = null; _open = false

func send(ip: String, port: int, data: PackedByteArray) -> void:
	if not _open or port < 1 or port > 65535 or not ip.is_valid_ip_address(): return
	if _udp.set_dest_address(ip, port) != OK: return
	_udp.put_packet(data)

## Waiting datagrams as [ip, port, data] (at most MAX_PER_POLL per call, anything over 1500 bytes is discarded).
func recv() -> Array:
	var out := []
	if not _open: return out
	var n := mini(_udp.get_available_packet_count(), MAX_PER_POLL)
	for i in n:
		var d := _udp.get_packet()
		if _udp.get_packet_error() != OK: continue
		if d.size() > RelayProto.MAX_DATAGRAM: dropped_oversize += 1; continue
		out.append([_udp.get_packet_ip(), _udp.get_packet_port(), d])
	return out
