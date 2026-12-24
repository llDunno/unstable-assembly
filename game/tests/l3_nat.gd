class_name L3NatBox
extends RefCounted
## A home router for tests, entirely on 127.0.0.x: the program's sockets live "inside" (virtual ports), the router owns real
## sockets "outside" on its own loopback address and drops what its kind of NAT would drop.
##   full        any sender may reach a mapped port
##   restricted  only addresses the inside has already sent to (address restricted cone)
##   port        only address and port pairs the inside has already sent to
##   symmetric   one mapping per destination; only that destination may answer
class Mapping extends RefCounted:
	var io := RelayIO.new()
	var inside := 0
	var dest := ""
	var ips := {}
	var pairs := {}

var kind := "full"
var public_ip := "127.0.0.20"
var maps := {}
var _next_inside := 40000
var dropped := 0

func _init(k: String, ip: String) -> void:
	kind = k; public_ip = ip

func new_inside_port() -> int:
	_next_inside += 1
	return _next_inside

func send(inside: int, ip: String, port: int, data: PackedByteArray) -> void:
	var key := str(inside) if kind != "symmetric" else "%d>%s:%d" % [inside, ip, port]
	var m: Mapping = maps.get(key)
	if m == null:
		m = Mapping.new(); m.inside = inside; m.dest = "%s:%d" % [ip, port]
		if m.io.open(0, public_ip) != OK: return
		maps[key] = m
	m.ips[ip] = true; m.pairs["%s:%d" % [ip, port]] = true
	m.io.send(ip, port, data)

func poll(inside: int) -> Array:
	var out := []
	for m: Mapping in maps.values():
		if m.inside != inside: continue
		for p in m.io.recv():
			var pair := "%s:%d" % [p[0], p[1]]
			var ok := true
			match kind:
				"restricted": ok = m.ips.has(p[0])
				"port": ok = m.pairs.has(pair)
				"symmetric": ok = pair == m.dest
			if ok: out.append(p)
			else: dropped += 1
	return out

## Public address of an inside port after it has talked to `ip:port` (what the other side sees).
func public_port_for(inside: int, ip: String, port: int) -> int:
	var key := str(inside) if kind != "symmetric" else "%d>%s:%d" % [inside, ip, port]
	var m: Mapping = maps.get(key)
	return m.io.local_port() if m != null else 0

func close_all() -> void:
	for m: Mapping in maps.values(): m.io.close()
	maps.clear()

## A socket behind the router. Closing it keeps the router's mapping, as a real router does.
class NatIO extends RelayIO:
	var nat: L3NatBox
	var inside := 0
	var up := false
	func _init(n: L3NatBox) -> void: nat = n
	func open(port: int, _bind_ip := "*") -> Error:
		inside = port if port != 0 else nat.new_inside_port()
		up = true
		return OK
	func is_open() -> bool: return up
	func local_port() -> int: return inside if up else 0
	func close() -> void: up = false
	func send(ip: String, port: int, data: PackedByteArray) -> void:
		if up: nat.send(inside, ip, port, data)
	func recv() -> Array: return nat.poll(inside) if up else []

func io() -> RelayIO: return NatIO.new(self)
