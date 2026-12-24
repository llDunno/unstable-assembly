class_name ServerBook
extends RefCounted
## Favourite and recently used servers, kept in the user settings ("favourites", "recents").
## An entry is {name, host, port}; extra keys are ignored.
const MAX_RECENTS := 8

static func favourites() -> Array: return _list("favourites")
static func recents() -> Array: return _list("recents")

static func _list(key: String) -> Array:
	var v = Config.setting(key, [])
	return v if v is Array else []

static func is_favourite(host: String, port: int) -> bool:
	return _index(favourites(), host, port) >= 0

static func toggle_favourite(name: String, host: String, port: int) -> void:
	var l := favourites()
	var i := _index(l, host, port)
	if i >= 0: l.remove_at(i)
	else: l.append({"name": name, "host": host, "port": port})
	Config.set_setting("favourites", l)

static func add_recent(name: String, host: String, port: int) -> void:
	var l := recents()
	var i := _index(l, host, port)
	if i >= 0: l.remove_at(i)
	l.push_front({"name": name, "host": host, "port": port})
	while l.size() > MAX_RECENTS: l.pop_back()
	Config.set_setting("recents", l)

static func _index(l: Array, host: String, port: int) -> int:
	for i in l.size(): if l[i].get("host") == host and int(l[i].get("port", 0)) == port: return i
	return -1
