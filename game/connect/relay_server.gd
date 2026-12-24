class_name RelayServer
extends Node
## The join-code relay: a small program anyone can run (`--relay`) so that friends behind home routers can join a hosted
## game with a short code and no port forwarding. It does three jobs and keeps no names, chat or addresses in any log:
##   1. rendezvous: a host registers and gets a six symbol code and a secret session key; a client sends the code and
##      learns where the host's game socket is, while the host is told where the client is (NAT punch-through);
##   2. relay: when punching fails (symmetric NATs, mobile data) the relay forwards the game's own UDP packets;
##   3. protection: rate limits, hard table sizes, a size check before every field is read, and a MAC on everything the
##      relay and a host say to each other.
## Ports: `port` control (registration, lookups), `port + 1` data (clients' game packets in relay mode),
## `port + 2 .. port + 1 + slots` one socket per relayed client facing the host. Open them all in the firewall (UDP).
## Run it with `--relay` in the dedicated server program, settings from server.cfg `relay_*` or the command line.

const DEFAULT_PORT := 24580
const SESSION_TTL := 45.0           ## seconds without an authenticated keepalive
const TICKET_TTL := 90.0
const ALLOC_IDLE := 30.0
const PUNCH_REPEATS := 3

class Session extends RefCounted:
	var sid := 0
	var key := PackedByteArray()
	var code := ""
	var owner_ip := ""
	var ctrl_ip := ""
	var ctrl_port := 0
	var game_ip := ""
	var game_port := 0
	var ka_seq := 0
	var probe_seq := 0
	var close_seq := 0
	var punch_seq := 0
	var last_seen := 0.0
	var allocs := 0
	var clients := 0

class Ticket extends RefCounted:
	var sid := 0
	var client_ip := ""
	var client_port := 0
	var expires := 0.0
	var alloc: Alloc = null

class Alloc extends RefCounted:
	var ticket := PackedByteArray()
	var sid := 0
	var io: RelayIO
	var port := 0
	var client_ip := ""
	var client_port := 0
	var host_ip := ""
	var host_port := 0
	var last_active := 0.0
	var tokens := 0.0
	var token_time := 0.0
	var bytes := 0

class Bucket extends RefCounted:
	var tokens := 0.0
	var time := 0.0

var port := DEFAULT_PORT
var bind_ip := "*"
var slots := 128
var max_sessions := 2000
var max_sessions_per_ip := 5
var max_allocs_per_session := 24
var ip_rate := 60.0                  ## control packets per second per address (burst 2 seconds)
var global_rate := 6000.0
var register_per_minute := 8
var join_per_minute := 40
var failed_per_minute := 12
var alloc_bytes_per_sec := 3000000.0
var log_stats := true
var stats_every := 60.0
var auto_poll := true
var counters := {"registered": 0, "joins": 0, "punched": 0, "relayed_allocs": 0, "relay_bytes": 0, "relay_packets": 0,
	"dropped_rate": 0, "dropped_bad": 0, "errors_sent": 0, "expired": 0}

var _ctrl := RelayIO.new()
var _data := RelayIO.new()
var _sessions := {}       ## sid -> Session
var _by_code := {}        ## code -> sid
var _tickets := {}        ## ticket hex -> Ticket
var _allocs := {}         ## ticket hex -> Alloc
var _by_client := {}      ## "ip:port" -> Alloc
var _free_ports: Array[int] = []
var _ip_bucket := {}      ## ip -> Bucket
var _global := Bucket.new()
var _reg_times := {}      ## ip -> Array of times
var _join_times := {}     ## ip -> Array of times
var _fail_times := {}     ## ip -> Array of times
var _blocked := {}        ## ip -> time until
var _next_sid := 1
var _clock_offset := 0.0
var _last_housekeeping := 0.0
var _last_log := 0.0
var _started := false

func _now() -> float: return Time.get_ticks_msec() / 1000.0 + _clock_offset

## Tests move the clock forward instead of waiting.
func advance_clock(seconds: float) -> void: _clock_offset += seconds

func start() -> Error:
	var err := _ctrl.open(port, bind_ip)
	if err != OK: return err
	err = _data.open(port + 1, bind_ip)
	if err != OK: _ctrl.close(); return err
	_free_ports.clear()
	for i in slots: _free_ports.append(port + 2 + i)
	_started = true
	_last_log = _now()
	return OK

func stop() -> void:
	for a: Alloc in _allocs.values(): a.io.close()
	_allocs.clear(); _by_client.clear(); _tickets.clear(); _sessions.clear(); _by_code.clear()
	_ctrl.close(); _data.close(); _started = false

func control_port() -> int: return _ctrl.local_port()
func data_port() -> int: return _data.local_port()
func session_count() -> int: return _sessions.size()
func alloc_count() -> int: return _allocs.size()
func ticket_count() -> int: return _tickets.size()
func table_sizes() -> int: return _ip_bucket.size() + _reg_times.size() + _join_times.size() + _fail_times.size() + _blocked.size()

func _ready() -> void:
	if not auto_poll: return
	port = int(Config.sv("relay_port", port))
	bind_ip = str(Config.sv("relay_bind", bind_ip))
	slots = clampi(int(Config.sv("relay_slots", slots)), 0, 4000)
	max_sessions = int(Config.sv("relay_max_sessions", max_sessions))
	alloc_bytes_per_sec = float(Config.sv("relay_kbps_per_player", 24000)) * 125.0
	log_stats = bool(Config.sv("relay_log_stats", true))
	stats_every = maxf(5.0, float(Config.sv("relay_stats_seconds", 60.0)))
	var err := start()
	if err != OK:
		printerr("[relay] cannot listen on UDP %d and %d: %s" % [port, port + 1, error_string(err)])
		get_tree().quit(1); return
	print("[relay] listening: control UDP %d, data UDP %d, relay slots UDP %d-%d" % [port, port + 1, port + 2, port + 1 + slots])
	print("[relay] no names, chat or addresses are logged; only the counters below")

func _process(_dt: float) -> void:
	if auto_poll and _started: poll()

## One pass: read everything waiting, forward relayed packets, expire old state.
func poll() -> void:
	var now := _now()
	for p in _ctrl.recv(): _on_control(p[0], p[1], p[2], now)
	for p in _data.recv(): _on_data(p[0], p[1], p[2], now)
	for a: Alloc in _allocs.values(): _on_host_side(a, now)
	for i in range(_pending.size() - 1, -1, -1):
		if _pending[i][0] <= now:
			var fn: Callable = _pending[i][1]
			_pending.remove_at(i)
			fn.call()
	if now - _last_housekeeping >= 1.0:
		_last_housekeeping = now
		_housekeeping(now)
	if log_stats and now - _last_log >= stats_every:
		_last_log = now
		print("[relay] sessions %d  relayed clients %d  relayed %.0f KB  registered %d  joins %d  rate-limited %d  bad %d" % [
			_sessions.size(), _allocs.size(), counters.relay_bytes / 1024.0, counters.registered, counters.joins, counters.dropped_rate, counters.dropped_bad])

# --- rate limits ---------------------------------------------------------------------------------
func _take(b: Bucket, rate: float, burst: float, now: float) -> bool:
	if b.time == 0.0: b.tokens = burst; b.time = now
	b.tokens = minf(burst, b.tokens + (now - b.time) * rate); b.time = now
	if b.tokens < 1.0: return false
	b.tokens -= 1.0
	return true

func _allow_packet(ip: String, now: float) -> bool:
	if _blocked.has(ip):
		if _blocked[ip] > now: return false
		_blocked.erase(ip)
	if not _take(_global, global_rate, global_rate, now): return false
	var b: Bucket = _ip_bucket.get(ip)
	if b == null:
		if _ip_bucket.size() >= 20000: return false   # a flood of spoofed sources cannot grow the table without end
		b = Bucket.new(); _ip_bucket[ip] = b
	return _take(b, ip_rate, ip_rate * 2.0, now)

## Records an event for `ip` and tells whether it is still within `limit` per minute.
func _within(table: Dictionary, ip: String, limit: int, now: float) -> bool:
	if table.size() >= 20000 and not table.has(ip): return false
	var a: Array = table.get_or_add(ip, [])
	while not a.is_empty() and now - a[0] > 60.0: a.pop_front()
	if a.size() >= limit: return false
	a.append(now)
	return true

# --- control port ------------------------------------------------------------------------------------
func _on_control(ip: String, src_port: int, d: PackedByteArray, now: float) -> void:
	if not _allow_packet(ip, now): counters.dropped_rate += 1; return
	if d.size() < RelayProto.MIN_REQUEST or d.size() > RelayProto.MAX_REQUEST or d[0] != RelayProto.MAGIC:
		counters.dropped_bad += 1; return
	match d[1]:
		RelayProto.T.REGISTER: _register(ip, src_port, d, now)
		RelayProto.T.KEEPALIVE: _keepalive(ip, src_port, d, now)
		RelayProto.T.PROBE: _probe(ip, src_port, d, now)
		RelayProto.T.CLOSE: _close(d)
		RelayProto.T.JOIN: _join(ip, src_port, d, now)
		RelayProto.T.RELAY_REQ: _relay_request(ip, src_port, d, now)
		_: counters.dropped_bad += 1

func _error(ip: String, port_: int, nonce: PackedByteArray, err: int) -> void:
	var p := RelayProto.new_packet(RelayProto.T.ERROR, 11)
	for i in RelayProto.NONCE_BYTES: p[2 + i] = nonce[i]
	p[10] = err
	counters.errors_sent += 1
	_ctrl.send(ip, port_, p)

func _register(ip: String, src_port: int, d: PackedByteArray, now: float) -> void:
	var nonce := d.slice(2, 10)
	if d[10] != RelayProto.VERSION: _error(ip, src_port, nonce, RelayProto.Err.BAD_VERSION); return
	if not _within(_reg_times, ip, register_per_minute, now): counters.dropped_rate += 1; _error(ip, src_port, nonce, RelayProto.Err.RATE_LIMITED); return
	var own := 0
	for s: Session in _sessions.values(): if s.owner_ip == ip: own += 1
	if _sessions.size() >= max_sessions or own >= max_sessions_per_ip: _error(ip, src_port, nonce, RelayProto.Err.RELAY_BUSY); return
	var s := Session.new()
	s.sid = _next_sid; _next_sid = (_next_sid + 1) & 0x7FFFFFFF
	if _next_sid == 0: _next_sid = 1
	s.key = RelayProto.random_bytes(RelayProto.KEY_BYTES)
	for i in 30:
		s.code = RelayProto.random_code()
		if not _by_code.has(s.code): break
	if _by_code.has(s.code): _error(ip, src_port, nonce, RelayProto.Err.RELAY_BUSY); return
	s.owner_ip = ip; s.ctrl_ip = ip; s.ctrl_port = src_port; s.last_seen = now
	_sessions[s.sid] = s; _by_code[s.code] = s.sid
	counters.registered += 1
	var p := RelayProto.new_packet(RelayProto.T.REGISTERED, 40)
	for i in 8: p[2 + i] = nonce[i]
	p.encode_u32(10, s.sid)
	for i in RelayProto.KEY_BYTES: p[14 + i] = s.key[i]
	for i in RelayProto.CODE_LEN: p[30 + i] = s.code.unicode_at(i)
	p.encode_u16(36, _data.local_port())
	_ctrl.send(ip, src_port, p)

## Common check for KEEPALIVE, PROBE and CLOSE: [2..5] sid, [6..9] seq, MAC at 10. Returns the session or null.
func _host_msg(d: PackedByteArray) -> Session:
	var s: Session = _sessions.get(d.decode_u32(2))
	if s == null or not RelayProto.verify(s.key, d, 10): counters.dropped_bad += 1; return null
	return s

func _keepalive(ip: String, src_port: int, d: PackedByteArray, now: float) -> void:
	var s := _host_msg(d)
	if s == null: return
	var seq := d.decode_u32(6)
	if seq <= s.ka_seq and s.ka_seq != 0: counters.dropped_bad += 1; return   # a replayed packet moves nothing
	s.ka_seq = seq; s.last_seen = now; s.ctrl_ip = ip; s.ctrl_port = src_port
	_send_observed(s, RelayProto.T.ACK, seq, ip, src_port)

func _probe(ip: String, src_port: int, d: PackedByteArray, now: float) -> void:
	var s := _host_msg(d)
	if s == null: return
	var seq := d.decode_u32(6)
	if seq <= s.probe_seq and s.probe_seq != 0: counters.dropped_bad += 1; return
	s.probe_seq = seq; s.last_seen = now; s.game_ip = ip; s.game_port = src_port
	_send_observed(s, RelayProto.T.PROBED, seq, ip, src_port)

## ACK / PROBED: [2..5] sid [6..9] seq [10..25] observed address [26..27] observed port [28..35] MAC, sent to the host's control socket.
func _send_observed(s: Session, type: int, seq: int, ip: String, src_port: int) -> void:
	var p := RelayProto.new_packet(type, 36)
	p.encode_u32(2, s.sid); p.encode_u32(6, seq)
	RelayProto.put_ip(p, 10, ip)
	p.encode_u16(26, src_port)
	RelayProto.seal(s.key, p, 28)
	_ctrl.send(s.ctrl_ip, s.ctrl_port, p)

func _close(d: PackedByteArray) -> void:
	var s := _host_msg(d)
	if s != null: _drop_session(s)

func _drop_session(s: Session) -> void:
	_sessions.erase(s.sid); _by_code.erase(s.code)
	for k in _tickets.keys():
		var t: Ticket = _tickets[k]
		if t.sid != s.sid: continue
		if t.alloc != null: _free_alloc(k)
		_tickets.erase(k)

func _join(ip: String, src_port: int, d: PackedByteArray, now: float) -> void:
	var nonce := d.slice(2, 10)
	if d[16] != RelayProto.VERSION: _error(ip, src_port, nonce, RelayProto.Err.BAD_VERSION); return
	if not _within(_join_times, ip, join_per_minute, now): counters.dropped_rate += 1; _error(ip, src_port, nonce, RelayProto.Err.RATE_LIMITED); return
	var code := d.slice(10, 16).get_string_from_ascii()
	var sid: int = _by_code.get(code, 0)
	var s: Session = _sessions.get(sid)
	if s == null:
		# Guessing codes is the only attack on a code, so a miss costs more than a hit.
		if not _within(_fail_times, ip, failed_per_minute, now):
			_blocked[ip] = now + 120.0; counters.dropped_rate += 1; _error(ip, src_port, nonce, RelayProto.Err.RATE_LIMITED); return
		_error(ip, src_port, nonce, RelayProto.Err.UNKNOWN_CODE); return
	if s.game_port == 0: _error(ip, src_port, nonce, RelayProto.Err.HOST_NOT_READY); return
	if s.clients >= 64 or _tickets.size() >= max_sessions * 8: _error(ip, src_port, nonce, RelayProto.Err.SESSION_FULL); return
	var tk := RelayProto.random_bytes(RelayProto.TICKET_BYTES)
	var t := Ticket.new()
	t.sid = s.sid; t.client_ip = ip; t.client_port = src_port; t.expires = now + TICKET_TTL
	_tickets[tk.hex_encode()] = t
	s.clients += 1
	counters.joins += 1
	var p := RelayProto.new_packet(RelayProto.T.JOINED, 37)
	for i in 8: p[2 + i] = nonce[i]
	for i in 8: p[10 + i] = tk[i]
	RelayProto.put_ip(p, 18, s.game_ip)
	p.encode_u16(34, s.game_port)
	p[36] = 1 if not _free_ports.is_empty() else 0
	_ctrl.send(ip, src_port, p)
	_punch(s, RelayProto.Mode.DIRECT, tk, ip, src_port)

func _relay_request(ip: String, src_port: int, d: PackedByteArray, now: float) -> void:
	var nonce := d.slice(2, 10)
	var tk := d.slice(10, 18)
	var key := tk.hex_encode()
	var t: Ticket = _tickets.get(key)
	var s: Session = _sessions.get(t.sid) if t != null else null
	if t == null or s == null or t.client_ip != ip: _error(ip, src_port, nonce, RelayProto.Err.BAD_TICKET); return
	var a: Alloc = _allocs.get(key)
	if a == null:
		if _free_ports.is_empty() or s.allocs >= max_allocs_per_session: _error(ip, src_port, nonce, RelayProto.Err.RELAY_BUSY); return
		a = Alloc.new()
		a.io = RelayIO.new()
		var chosen := -1
		for i in _free_ports.size():
			if a.io.open(_free_ports[i], bind_ip) == OK: chosen = i; break
		if chosen < 0: _error(ip, src_port, nonce, RelayProto.Err.RELAY_BUSY); return
		a.port = _free_ports[chosen]; _free_ports.remove_at(chosen)
		a.ticket = tk; a.sid = s.sid; a.client_ip = ip; a.last_active = now
		a.tokens = alloc_bytes_per_sec; a.token_time = now
		_allocs[key] = a; t.alloc = a; s.allocs += 1
		counters.relayed_allocs += 1
	t.expires = now + TICKET_TTL
	var p := RelayProto.new_packet(RelayProto.T.RELAYED, 14)
	for i in 8: p[2 + i] = nonce[i]
	p.encode_u16(10, _data.local_port())
	_ctrl.send(ip, src_port, p)
	_punch(s, RelayProto.Mode.RELAYED, tk, "", a.port)

## Tells the host (on its control socket, MAC'd) where to send its punching packets. Repeated because UDP may lose it.
func _punch(s: Session, mode: int, tk: PackedByteArray, ip: String, target_port: int) -> void:
	for r in PUNCH_REPEATS:
		var p := RelayProto.new_packet(RelayProto.T.PUNCH, 45)
		s.punch_seq += 1
		p.encode_u32(2, s.sid); p.encode_u32(6, s.punch_seq)
		p[10] = mode
		for i in 8: p[11 + i] = tk[i]
		if ip != "": RelayProto.put_ip(p, 19, ip)
		p.encode_u16(35, target_port)
		RelayProto.seal(s.key, p, 37)
		if r == 0: _ctrl.send(s.ctrl_ip, s.ctrl_port, p)
		else: get_tree_timer(0.12 * r, func(): if _sessions.has(s.sid): _ctrl.send(s.ctrl_ip, s.ctrl_port, p))
	if mode == RelayProto.Mode.DIRECT: counters.punched += 1

## Delayed call that also works when the server is not in the scene tree (tests).
func get_tree_timer(seconds: float, fn: Callable) -> void:
	if is_inside_tree(): get_tree().create_timer(seconds).timeout.connect(fn)
	else: _pending.append([_now() + seconds, fn])

var _pending: Array = []

# --- data port: clients' game packets -----------------------------------------------------------------
func _on_data(ip: String, src_port: int, d: PackedByteArray, now: float) -> void:
	var key := "%s:%d" % [ip, src_port]
	var a: Alloc = _by_client.get(key)
	if a != null:
		if not _afford(a, d.size(), now): counters.dropped_rate += 1; return
		if a.host_port == 0: return   # the host has not opened its side yet; ENet resends
		a.last_active = now
		counters.relay_bytes += d.size(); counters.relay_packets += 1; a.bytes += d.size()
		a.io.send(a.host_ip, a.host_port, d)
		return
	# unknown sender: only a hello carrying a ticket from this very address is accepted
	if d.size() >= 10 and d[0] == RelayProto.MAGIC and d[1] == RelayProto.T.DATA_HELLO:
		if not _allow_packet(ip, now): counters.dropped_rate += 1; return
		var al: Alloc = _allocs.get(d.slice(2, 10).hex_encode())
		if al == null or al.client_ip != ip: counters.dropped_bad += 1; return
		if al.client_port != 0: _by_client.erase("%s:%d" % [al.client_ip, al.client_port])
		al.client_port = src_port; al.last_active = now
		_by_client[key] = al
		return
	counters.dropped_bad += 1

func _afford(a: Alloc, size: int, now: float) -> bool:
	a.tokens = minf(alloc_bytes_per_sec, a.tokens + (now - a.token_time) * alloc_bytes_per_sec); a.token_time = now
	if a.tokens < size: return false
	a.tokens -= size
	return true

## Packets the host's game sends to this client's slot socket.
func _on_host_side(a: Alloc, now: float) -> void:
	var s: Session = _sessions.get(a.sid)
	if s == null: return
	for p in a.io.recv():
		var d: PackedByteArray = p[2]
		if a.host_port == 0:
			# first packet must be the host's MAC'd hello; it also tells us which mapping the host's NAT gave this slot
			if d.size() >= 18 and d[0] == RelayProto.MAGIC and d[1] == RelayProto.T.HOST_HELLO and d.slice(2, 10) == a.ticket and RelayProto.verify(s.key, d, 10):
				a.host_ip = p[0]; a.host_port = p[1]; a.last_active = now
			else: counters.dropped_bad += 1
			continue
		if p[0] != a.host_ip or p[1] != a.host_port: counters.dropped_bad += 1; continue
		if a.client_port == 0 or not _afford(a, d.size(), now): counters.dropped_rate += 1; continue
		a.last_active = now
		counters.relay_bytes += d.size(); counters.relay_packets += 1; a.bytes += d.size()
		_data.send(a.client_ip, a.client_port, d)

func _free_alloc(key: String) -> void:
	var a: Alloc = _allocs.get(key)
	if a == null: return
	a.io.close()
	_by_client.erase("%s:%d" % [a.client_ip, a.client_port])
	_free_ports.append(a.port)
	var s: Session = _sessions.get(a.sid)
	if s != null: s.allocs = maxi(0, s.allocs - 1)
	_allocs.erase(key)
	var t: Ticket = _tickets.get(key)
	if t != null: t.alloc = null

func _housekeeping(now: float) -> void:
	for s: Session in _sessions.values():
		if now - s.last_seen > SESSION_TTL: counters.expired += 1; _drop_session(s)
	for k in _allocs.keys():
		if now - _allocs[k].last_active > ALLOC_IDLE: _free_alloc(k)
	for k in _tickets.keys():
		var t: Ticket = _tickets[k]
		if t.expires < now and t.alloc == null:
			_tickets.erase(k)
			var s: Session = _sessions.get(t.sid)
			if s != null: s.clients = maxi(0, s.clients - 1)
	for table in [_ip_bucket]:
		for k in table.keys(): if now - table[k].time > 120.0: table.erase(k)
	for table in [_reg_times, _join_times, _fail_times]:
		for k in table.keys():
			var a: Array = table[k]
			if a.is_empty() or now - a.back() > 60.0: table.erase(k)
	for k in _blocked.keys(): if _blocked[k] < now: _blocked.erase(k)
