class_name Social
extends RefCounted
## Client side: who this player has muted or blocked, remembered across sessions in user://social.json.
## Entries are keyed by the server's per-server alias of the player (PlayerInfo.alias), so nothing here can be turned
## back into a uid and the same person is a new stranger on another server.
##   mute  = their chat lines are hidden
##   block = muted, and their name tag is hidden too
signal changed
const FILE := "user://social.json"
var entries := {}   ## alias -> {name, mute, block}

func _init() -> void:
	if Config.args.has("no-save") or not FileAccess.file_exists(FILE): return
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if v is Dictionary: entries = v

func _save() -> void:
	if not Config.args.has("no-save"):
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(entries))
	changed.emit()

func is_muted(alias: String) -> bool:
	var e: Dictionary = entries.get(alias, {})
	return alias != "" and (bool(e.get("mute", false)) or bool(e.get("block", false)))

func is_blocked(alias: String) -> bool:
	return alias != "" and bool(entries.get(alias, {}).get("block", false))

func set_mute(alias: String, name: String, on: bool) -> void: _put(alias, name, "mute", on)
func set_block(alias: String, name: String, on: bool) -> void: _put(alias, name, "block", on)

func _put(alias: String, name: String, key: String, on: bool) -> void:
	if alias == "": return
	var e: Dictionary = entries.get(alias, {"name": name, "mute": false, "block": false})
	e[key] = on; e["name"] = name
	if not e.mute and not e.block: entries.erase(alias)
	else: entries[alias] = e
	_save()

## True when a chat line from this display name should be hidden: names are unique among the players of a session.
func hides_chat_from(name: String) -> bool:
	name = name.trim_prefix("[dead] ")   # Turncoat dead chat
	for p: PlayerInfo in Game.players.values():
		if p.name == name: return is_muted(p.alias)
	return false
