class_name UpnpHelper
extends Node
## Opens a UDP port on the router with UPnP, on a worker thread (discovery blocks for seconds).
## `finished(ok, external_ip, message)` is emitted on the main thread.
signal finished(ok: bool, external_ip: String, message: String)
var _thread: Thread
var _port := 0
var _mapped := false

func start(port: int) -> void:
	if _thread: return
	_port = port
	_thread = Thread.new()
	_thread.start(_work)

func _work() -> void:
	var u := UPNP.new()
	var r := u.discover(1500, 2, "InternetGatewayDevice")
	if r != UPNP.UPNP_RESULT_SUCCESS or u.get_gateway() == null or not u.get_gateway().is_valid_gateway():
		_report.call_deferred(false, "", "No UPnP router found")
		return
	var m := u.add_port_mapping(_port, _port, str(ProjectSettings.get_setting("application/config/name")), "UDP", 0)
	if m != UPNP.UPNP_RESULT_SUCCESS:
		_report.call_deferred(false, "", "Router refused the port mapping (code %d)" % m)
		return
	_mapped = true
	_report.call_deferred(true, u.query_external_address(), "Port %d opened" % _port)

func _report(ok: bool, ip: String, msg: String) -> void:
	if _thread: _thread.wait_to_finish(); _thread = null
	finished.emit(ok, ip, msg)

## Removes the mapping again (also on a thread) when the server stops, then frees itself.
func stop() -> void:
	if _thread or not _mapped: queue_free(); return
	_mapped = false
	_thread = Thread.new()
	_thread.start(_unmap)

func _unmap() -> void:
	var u := UPNP.new()
	if u.discover(1500, 2, "InternetGatewayDevice") == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() != null:
		u.delete_port_mapping(_port, "UDP")
	queue_free.call_deferred()

func _exit_tree() -> void:
	if _thread: _thread.wait_to_finish(); _thread = null
