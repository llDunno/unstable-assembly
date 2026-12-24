class_name ShareHub
extends Node
## Created by Game. Holds the item store and the server and client halves of sharing; reach it as Game.share.
## Also runs the maker key creation in a thread, so making a key never freezes the game.
signal maker_key_ready
static var instance: ShareHub

var store: ItemStore
var server: ShareServer
var client: ShareClient
var bake_sync: BakeSync
var _server_started := false
var _key_thread: Thread

func _ready() -> void:
	instance = self
	name = "Share"
	store = ItemStore.new(); store.name = "Store"; add_child(store)
	server = ShareServer.new(); server.name = "Server"; add_child(server)
	bake_sync = BakeSync.new(); bake_sync.name = "BakeSync"; add_child(bake_sync)
	if not Net.is_dedicated():
		client = ShareClient.new(); client.name = "Client"; add_child(client)
	Game.session_started.connect(func(): if Net.is_server() and not _server_started: _server_started = true; server.start())

func _process(_dt: float) -> void:
	if _server_started and not Net.is_server(): _server_started = false
	if _key_thread != null and not _key_thread.is_alive():
		_key_thread.wait_to_finish(); _key_thread = null
		maker_key_ready.emit()

func _exit_tree() -> void:
	if _key_thread != null: _key_thread.wait_to_finish()

## Starts making the maker key in the background; emits maker_key_ready.
func create_maker_key() -> void:
	if _key_thread != null or MakerKey.has_key(): return
	_key_thread = Thread.new()
	_key_thread.start(MakerKey.create)

func creating_key() -> bool: return _key_thread != null

## Item ids this player wears: the made items of the look in use (the wardrobe), or a plain list when there is no wardrobe.
func worn_ids() -> Array[String]:
	var out: Array[String] = []
	var src: Array = ShareHooks.worn_ids.call() if ShareHooks.worn_ids.is_valid() else Config.setting("worn_items", [])
	for id in src: if id is String and ItemCheck.is_hex_id(id) and store.has_item(id): out.append(id)
	return out

func set_worn(id: String, on: bool) -> void:
	if ShareHooks.set_worn.is_valid():
		ShareHooks.set_worn.call(id, on)
		store.changed.emit()
		return
	var ids := worn_ids()
	if on and id not in ids:
		if ids.size() >= 10: ids.pop_front()
		ids.append(id)
	elif not on: ids.erase(id)
	Config.set_setting("worn_items", ids)
	if on and client != null and Net.active: client.offer(id)
	store.changed.emit()

## True when the wardrobe may draw this item on another player: not hidden by you or by the server, custom looks not switched
## off by you or the server's policy. Hidden items fall back to built-in parts.
func may_draw(id: String) -> bool:
	if ItemStore.show_custom() == "nobody" or Looks.policy().level == "off": return false
	if store.is_hidden(id): return false
	return client == null or not client.server_hidden.has(id)
