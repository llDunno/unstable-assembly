class_name MasterClient
extends Node
## Talks to a master server over HTTP. A game server calls start_announcing(); the browser calls fetch_list().
## `url` looks like http://host:24570. All requests are asynchronous.
signal list_received(servers: Array)
signal list_failed(reason: String)
const INTERVAL := 30.0
var url := ""
var info: Callable          ## returns the announce dictionary
var _timer := 0.0
var announcing := false
var announced_ok := 0       ## successful announces so far

func _base() -> String:
	var u := url.strip_edges().trim_suffix("/")
	return u if u.begins_with("http://") or u.begins_with("https://") else "http://" + u

func start_announcing() -> void:
	announcing = true; _timer = 0.0

func stop_announcing() -> void: announcing = false

func _process(dt: float) -> void:
	if not announcing or url.is_empty() or not info.is_valid(): return
	_timer -= dt
	if _timer > 0.0: return
	_timer = INTERVAL
	announce_now()

func announce_now() -> void:
	var r := _request()
	r.request_completed.connect(func(res: int, code: int, _h, _b): if res == HTTPRequest.RESULT_SUCCESS and code == 200: announced_ok += 1)
	if r.request(_base() + "/announce", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(info.call())) != OK: r.queue_free()

func fetch_list() -> void:
	var r := _request()
	r.request_completed.connect(_on_list)
	if r.request(_base() + "/list") != OK: r.queue_free(); list_failed.emit("Bad master server address")

func _on_list(res: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var v = JSON.parse_string(body.get_string_from_utf8()) if res == HTTPRequest.RESULT_SUCCESS and code == 200 else null
	if v is Dictionary and v.get("servers") is Array: list_received.emit(v.servers)
	else: list_failed.emit("Master server did not answer (%d)" % code if res == HTTPRequest.RESULT_SUCCESS else "Master server unreachable")

func _request() -> HTTPRequest:
	var r := HTTPRequest.new()
	r.timeout = 6.0
	add_child(r)
	r.request_completed.connect(func(_a, _b, _c, _d): r.queue_free())
	return r
