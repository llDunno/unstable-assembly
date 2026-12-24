extends Node
## Team P2 tool, wave 4: the flash of a tool click over a real network. One dedicated server and two clients (tests/pl2_flash_net.sh):
## "Actor" paints a prop 12 times a second for six seconds, "Watch" must see the flash from the tool of Actor, at the rate limit (ToolServer.FLASH_RATE) and no more,
## and Actor must not get any (his own tool has answered him). The server counts the bytes of the message (--net-stats) against everything else it sent.
var role := ""
var seen := 0
var first_msec := 0
var last_msec := 0

func _ready() -> void:
	role = "server" if Config.is_dedicated() else str(Config.args.get("name", "Bot"))
	if role == "server":
		get_tree().create_timer(float(Config.args.get("secs", 24.0))).timeout.connect(_server_end)
		return
	get_tree().create_timer(float(Config.args.get("secs", 24.0)) - 3.0).timeout.connect(_client_end)
	Game.session_ready.connect(_go, CONNECT_ONE_SHOT)

func _go() -> void:
	# count what arrives (the handler of the game stays in place)
	var orig: Callable = Net._client_h[ToolServer.FLASH]
	Net._client_h[ToolServer.FLASH] = func(d: Array) -> void:
		seen += 1
		if first_msec == 0: first_msec = Time.get_ticks_msec()
		last_msec = Time.get_ticks_msec()
		orig.call(d)
	if role != "Actor": return
	await get_tree().create_timer(9.0).timeout   # the watcher joins later than the actor: let it settle
	var w := Game.world
	var l: LocalController = w.players.local
	w.props.request_spawn("proto_box_a", l.global_position + Vector3(0, 1.0, -3.0), 0.0, true)
	await get_tree().create_timer(1.5).timeout
	var pr: Prop = null
	for p: Prop in w.props.props.values(): if p.owner_peer == Net.my_id(): pr = p
	if pr == null: print("[pl2n] FAIL no prop"); return
	var n := 0
	for i in 72:
		Net.to_server(PropNet.TOOL_REQ, ["paint", "primary", pr.pid, pr.global_position, Vector3.UP, float(1 + (i % 8))])
		n += 1
		await get_tree().create_timer(1.0 / 12.0).timeout
	print("[pl2n] Actor sent %d paint requests in 6 s" % n)

func _client_end() -> void:
	print("[pl2n] %s saw %d flash messages%s" % [role, seen, (" over %.1f s" % (float(last_msec - first_msec) / 1000.0)) if seen > 0 else ""])
	get_tree().quit(0)

func _server_end() -> void:
	var total := 0
	for k: int in Net.tx_bytes: total += int(Net.tx_bytes[k])
	var fb := int(Net.tx_bytes.get(ToolServer.FLASH, 0)); var fc := int(Net.tx_count.get(ToolServer.FLASH, 0))
	print("[pl2n] server sent %d flash messages, %d bytes of payload (%d per message); all messages together: %d bytes" % [fc, fb, fb / maxi(fc, 1), total])
	var top: Array = Net.tx_bytes.keys()
	top.sort_custom(func(a: int, b: int) -> bool: return Net.tx_bytes[a] > Net.tx_bytes[b])
	for i in mini(4, top.size()): print("[pl2n]   message %d: %d bytes in %d messages" % [top[i], Net.tx_bytes[top[i]], Net.tx_count.get(top[i], 0)])
	get_tree().quit(0)
