class_name ItemManager
extends Node3D
## OWNER N. Ground loot and per-player inventories (server decides). Items are strings with a count:
## weapon:<id>, ammo:light|heavy|shell|boom|grenade, heal:bandage|medkit, armor:plate, food:can, drink:bottle,
## mat:plank|scrap, key:<name>, tool:<id>. The nine hotbar slots show weapons, tools and usable items.
## Costs nothing until a mode calls give(), drop() or take(): every server tick returns at once while inactive.
## Keys: E picks up what you aim at (or walk over ammo and materials), G drops the selected item, I opens the inventory.
## Everything the keys do is also a method (pickup_aimed, drop_selected, toggle_inventory, use_item) for touch buttons.
## Messages 192-199.
signal inventory_changed                                    ## client: my inventory changed
signal picked_up(p: PlayerInfo, item: String, count: int)   ## server
signal used(p: PlayerInfo, item: String)                    ## server, after a heal/food/drink item worked
signal use_progress(item: String, seconds: float)           ## client: an item use started (seconds > 0) or ended (0)

const LOOT_ADD := 192    ## S->C [fresh, [id, item, count, position, from]...]
const LOOT_DEL := 193    ## S->C [id]
const SYNC_REQ := 194    ## C->S []
const PICKUP := 195      ## C->S [loot id]
const DROP := 196        ## C->S [item, count]
const INV := 197         ## S->C owner [flat item/count list, armor]
const USE := 198         ## C->S [item] start or "" cancel
const USE_STATE := 199   ## S->C owner [item, seconds]
const MAX_LOOT := 400
const AUTO_RADIUS := 1.4
const ARMOR_MAX := 100
const ARMOR_SHARE := 0.7  ## share of each hit the armor soaks up while it lasts

class Loot:
	var id := 0
	var item := ""
	var count := 1
	var ammo := -1          ## magazine of a dropped weapon
	var pos := Vector3.ZERO
	var node: Node3D
	var age := 0.0

var world: World
var _loot := {}              ## id -> Loot
var _next := 1
var _inv := {}               ## server: peer -> {items, armor, mags, use, managed}
var _alive := {}
var _dirty := {}
var _active := false
var _scan := 0.0
var _my := {}                ## client: item -> count
var _my_armor := 0
var _aimed: Loot
var _label: Label3D
var _hud: CanvasLayer
var _name_label: Label
var _bar: ProgressBar
var _bar_t := 0.0
var _bar_total := 0.0
var _panel: InventoryPanel
var _t := 0.0
var _last_total := 0

static func ensure_actions() -> void:
	for pair in [["drop", KEY_G], ["inventory", KEY_I]]:
		if not InputMap.has_action(pair[0]):
			InputMap.add_action(pair[0])
			var e := InputEventKey.new(); e.physical_keycode = pair[1] as Key; InputMap.action_add_event(pair[0], e)
	WeaponHandler.ensure_actions()

func setup(w: World) -> void:
	world = w
	ensure_actions()
	Net.on_server(SYNC_REQ, func(peer: int, _d: Array): sync_to(peer), [], 1.0)
	Net.on_server(PICKUP, _sv_pickup, [Proto.I], 8.0)
	Net.on_server(DROP, _sv_drop, [Proto.S, Proto.I], 6.0)
	Net.on_server(USE, _sv_use, [Proto.S], 6.0)
	Net.on_client(LOOT_ADD, _cl_add)
	Net.on_client(LOOT_DEL, _cl_del)
	Net.on_client(INV, _cl_inv)
	Net.on_client(USE_STATE, _cl_use_state)
	if Net.is_server(): w.voxels.block_changed.connect(_on_block)
	if not Net.is_dedicated():
		w.add_handler(ItemUseHandler.new())
		if not Net.is_server(): Game.session_ready.connect(func(): Net.to_server(SYNC_REQ), CONNECT_ONE_SHOT)

# ============================================================================ server API
## Loot id, 0 when the ground is full. `ammo` is the magazine of a dropped weapon, `toss` an initial velocity.
func drop(item: String, count: int, pos: Vector3, ammo := -1, toss := Vector3.ZERO) -> int:
	if not Net.is_server() or count <= 0 or not ItemDefs.valid(item) or _loot.size() >= MAX_LOOT: return 0
	_active = true
	var l := Loot.new()
	l.id = _next; _next += 1
	l.item = item; l.count = mini(count, ItemDefs.max_stack(item)); l.ammo = ammo
	var start := pos
	l.pos = _settle(start, toss if toss != Vector3.ZERO else Vector3(randf_range(-1.2, 1.2), 3.0, randf_range(-1.2, 1.2)))
	if l.pos.y < PMsg.VOID_Y: return 0
	_loot[l.id] = l
	_visual(l, start)
	Net.broadcast(LOOT_ADD, [true, [[l.id, l.item, l.count, l.pos, start]]])
	var rest := count - l.count
	if rest > 0: drop(item, rest, pos, ammo)
	return l.id

func remove(loot_id: int) -> void:
	var l: Loot = _loot.get(loot_id)
	if l == null: return
	_loot.erase(loot_id)
	if is_instance_valid(l.node): l.node.queue_free()
	if _aimed == l: _aimed = null
	if Net.is_server(): Net.broadcast(LOOT_DEL, [loot_id])

func clear_ground() -> void:
	for id in _loot.keys(): remove(id)

func loot_count() -> int: return _loot.size()

## Everything on the ground: [{id, item, count, pos}]. Server or client.
func ground() -> Array:
	return _loot.values().map(func(l: Loot) -> Dictionary: return {"id": l.id, "item": l.item, "count": l.count, "pos": l.pos})

func give(p: PlayerInfo, item: String, count := 1) -> int:
	if not Net.is_server() or p == null or count <= 0 or not ItemDefs.valid(item): return 0
	var s := _slot(p)
	var items: Dictionary = s.items
	if not items.has(item) and items.size() >= ItemDefs.STACKS: return 0
	var cur: int = items.get(item, 0)
	var n := mini(count, ItemDefs.max_stack(item) - cur)
	if n <= 0: return 0
	items[item] = cur + n
	if ItemDefs.kind(item) == "weapon" and not s.mags.has(ItemDefs.id_of(item)):
		s.mags[ItemDefs.id_of(item)] = int(Registry.weapons[ItemDefs.id_of(item)].mag)
	_changed(p)
	return n

func take(p: PlayerInfo, item: String, count := 1) -> bool:
	if not Net.is_server() or p == null or count <= 0: return false
	var s: Dictionary = _inv.get(p.id, {})
	if s.is_empty() or s.items.get(item, 0) < count: return false
	s.items[item] -= count
	if s.items[item] <= 0:
		s.items.erase(item)
		if ItemDefs.kind(item) == "weapon": s.mags.erase(ItemDefs.id_of(item))
	_changed(p)
	return true

func count_of(p: PlayerInfo, item: String) -> int:
	if p == null: return 0
	return _inv.get(p.id, {}).get("items", {}).get(item, 0)

func inventory(p: PlayerInfo) -> Dictionary:
	return (_inv.get(p.id, {}).get("items", {}) as Dictionary).duplicate() if p != null else {}

func my_inventory() -> Dictionary: return _my.duplicate()
func my_armor() -> int: return _my_armor

func clear(p: PlayerInfo) -> void:
	if p == null or not _inv.has(p.id): return
	var s: Dictionary = _inv[p.id]
	s.items.clear(); s.mags.clear(); s.armor = 0; s.use = {}
	_changed(p)

func drop_all(p: PlayerInfo) -> void:
	if p == null or not _inv.has(p.id): return
	var s: Dictionary = _inv[p.id]
	var base := p.position + Vector3.UP * 1.0
	for item: String in s.items.keys():
		var key := ItemDefs.id_of(item)
		drop(item, s.items[item], base, s.mags.get(key, -1) if ItemDefs.kind(item) == "weapon" else -1)
	clear(p)

func armor_of(p: PlayerInfo) -> int: return _inv.get(p.id, {}).get("armor", 0) if p != null else 0

func add_armor(p: PlayerInfo, points: int) -> void:
	if p == null: return
	var s := _slot(p)
	s.armor = clampi(s.armor + points, 0, ARMOR_MAX)
	_changed(p)

func ammo_in_mag(p: PlayerInfo, weapon: String) -> int:
	if p == null or not Registry.weapons.has(weapon): return 0
	return _inv.get(p.id, {}).get("mags", {}).get(weapon, int(Registry.weapons[weapon].mag))

func set_mag(p: PlayerInfo, weapon: String, n: int) -> void:
	if p != null and _inv.has(p.id): _inv[p.id].mags[weapon] = maxi(n, 0)

## Items for a mode's get_loadout(): weapons, tools and usable items in inventory order, at most nine.
func hotbar_items(p: PlayerInfo) -> Array:
	var out := []
	for k in ["weapon", "tool", ""]:
		for item: String in inventory(p):
			if (ItemDefs.kind(item) == k if k != "" else ItemDefs.usable(item)) and out.size() < 9: out.append(item)
	return out

## Let the inventory drive the hotbar of this player (automatic when the mode uses ammo or drops items).
func manage_hotbar(p: PlayerInfo, on := true) -> void:
	_slot(p).managed = on
	if on: refresh_loadout(p)

func refresh_loadout(p: PlayerInfo) -> void:
	var list := hotbar_items(p)
	_slot(p).hotbar = list
	Game.set_loadout(p, list)

## Called by Combat.damage: armor soaks part of the hit, any hit interrupts using an item. Returns the damage left.
func absorb(p: PlayerInfo, amount: int, cause: String) -> int:
	if not _active or p == null: return amount
	var s: Dictionary = _inv.get(p.id, {})
	if s.is_empty(): return amount
	if not s.use.is_empty(): _end_use(p, s, true)
	if s.armor <= 0 or cause == "void": return amount
	var soak := mini(s.armor, roundi(amount * ARMOR_SHARE))
	s.armor -= soak
	_dirty[p.id] = true
	return amount - soak

func player_left(peer: int) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p != null and Net.is_server() and world.mode.drops_items(): drop_all(p)
	_inv.erase(peer); _alive.erase(peer); _dirty.erase(peer)

func save_player(p: PlayerInfo) -> Dictionary:
	var s: Dictionary = _inv.get(p.id, {})
	if s.is_empty(): return {}
	return {"items": s.items.duplicate(), "armor": s.armor, "mags": s.mags.duplicate()}

func load_player(p: PlayerInfo, d: Dictionary) -> void:
	if p == null or not Net.is_server(): return
	clear(p)
	var items: Variant = d.get("items", {})
	if items is Dictionary:
		for item: Variant in items:
			if item is String and (items[item] is int or items[item] is float): give(p, item, clampi(int(items[item]), 0, 999))
	var s := _slot(p)
	s.armor = clampi(int(d.get("armor", 0)), 0, ARMOR_MAX)
	var mags: Variant = d.get("mags", {})
	if mags is Dictionary:
		for k: Variant in mags:
			if k is String and s.items.has("weapon:" + k): s.mags[k] = clampi(int(mags[k]), 0, int(Registry.weapons[k].mag))
	_changed(p)

func sync_to(peer: int) -> void:
	if not Net.is_server() or _loot.is_empty() and not _inv.has(peer): return
	var list := []
	for l: Loot in _loot.values():
		list.append([l.id, l.item, l.count, l.pos, l.pos])
		if list.size() >= 60: Net.send(peer, LOOT_ADD, [false, list]); list = []
	if not list.is_empty(): Net.send(peer, LOOT_ADD, [false, list])
	var p: PlayerInfo = Game.players.get(peer)
	if p != null and _inv.has(peer): _send_inv(p)

# ============================================================================ server internals
func _slot(p: PlayerInfo) -> Dictionary:
	_active = true
	if not _inv.has(p.id):
		_inv[p.id] = {"items": {}, "armor": 0, "mags": {}, "use": {}, "managed": world.mode.uses_ammo() or world.mode.drops_items()}
		_alive[p.id] = p.alive
	return _inv[p.id]

func _changed(p: PlayerInfo) -> void:
	_dirty[p.id] = true
	var s: Dictionary = _inv.get(p.id, {})
	if s.get("managed", false):
		var list := hotbar_items(p)
		if list != s.get("hotbar", []): s.hotbar = list; Game.set_loadout(p, list)

func _send_inv(p: PlayerInfo) -> void:
	var s: Dictionary = _inv.get(p.id, {})
	var flat := []
	for item: String in s.get("items", {}): flat.append(item); flat.append(s.items[item])
	Net.send(p.id, INV, [flat, s.get("armor", 0)])
	for item: String in s.get("items", {}):
		if ItemDefs.kind(item) == "weapon": world.combat.weapons.push_ammo(p, ItemDefs.id_of(item))

func _on_block(cell: Vector3i, _o: int, _n: int, _by: int) -> void:
	if _loot.is_empty(): return
	for l: Loot in _loot.values():
		if absi(floori(l.pos.x) - cell.x) <= 0 and floori(l.pos.z) == cell.z and cell.y <= floori(l.pos.y):
			var np := _settle(l.pos, Vector3.ZERO)
			if np.distance_to(l.pos) > 0.05:
				l.pos = np
				if np.y < PMsg.VOID_Y: remove(l.id); return
				Net.broadcast(LOOT_ADD, [true, [[l.id, l.item, l.count, np, np + Vector3.UP * 0.3]]])
				if is_instance_valid(l.node): l.node.position = np

## Where a dropped item comes to rest: a short ballistic flight through the blocks, then straight down.
func _settle(from: Vector3, toss: Vector3) -> Vector3:
	var v := toss
	var p := from
	var vox := world.voxels
	var dt := 1.0 / 30.0
	if vox.is_solid(Vector3i(p.floor())): p.y += 1.0
	for i in 40:
		if v == Vector3.ZERO: break
		v.y -= 20.0 * dt
		var np := p + v * dt
		if vox.is_solid(Vector3i(np.floor())):
			if vox.is_solid(Vector3i(Vector3(np.x, p.y, np.z).floor())): v.x = 0.0; v.z = 0.0
			if vox.is_solid(Vector3i(Vector3(p.x, np.y, p.z).floor())):
				if v.y < 0.0: break
				v.y = 0.0
			np = p + v * dt
			if vox.is_solid(Vector3i(np.floor())): break
		p = np
	var c := Vector3i(p.floor())
	var guard := 0
	while not vox.is_solid(c + Vector3i.DOWN) and c.y > -30 and guard < 60: c.y -= 1; guard += 1
	return Vector3(p.x, c.y + 0.3, p.z)

func _physics_process(dt: float) -> void:
	if not Net.is_server() or not _active: return
	for peer: int in _inv.keys():
		var p: PlayerInfo = Game.players.get(peer)
		if p == null: continue
		var s: Dictionary = _inv[peer]
		if _alive.get(peer, false) and not p.alive:
			if not s.use.is_empty(): _end_use(p, s, true)
			if world.mode.drops_items(): drop_all(p)
		elif p.alive and not _alive.get(peer, false):
			world.combat.weapons.forget(peer)
		_alive[peer] = p.alive
		if not s.use.is_empty(): _tick_use(p, s)
	_scan += dt
	if _scan >= 0.15:
		_scan = 0.0
		_auto_pickup()
	if not _dirty.is_empty():
		for peer: int in _dirty.keys():
			var p: PlayerInfo = Game.players.get(peer)
			if p != null: _send_inv(p)
		_dirty.clear()

func _auto_pickup() -> void:
	if _loot.is_empty(): return
	for l: Loot in _loot.values():
		if not ItemDefs.auto_pickup(l.item): continue
		for p: PlayerInfo in Game.players.values():
			if not p.alive or not p.ready or p.position.distance_to(l.pos) > AUTO_RADIUS + 0.4: continue
			if _take_loot(p, l) > 0 and not _loot.has(l.id): break

## Moves what fits from loot to the player and returns how many. The loot is removed when nothing is left.
func _take_loot(p: PlayerInfo, l: Loot) -> int:
	var n := give(p, l.item, l.count)
	if n <= 0: return 0
	if ItemDefs.kind(l.item) == "weapon" and l.ammo >= 0: _inv[p.id].mags[ItemDefs.id_of(l.item)] = l.ammo
	picked_up.emit(p, l.item, n)
	l.count -= n
	if l.count > 0: Net.broadcast(LOOT_ADD, [false, [[l.id, l.item, l.count, l.pos, l.pos]]])
	else: remove(l.id)
	return n

func _sv_pickup(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var l: Loot = _loot.get(d[0])
	if p == null or l == null or not p.alive: return
	if (p.position + Vector3.UP * 1.0).distance_to(l.pos) > ItemDefs.REACH + 0.5: return
	if _take_loot(p, l) == 0: Game.announce("Inventory full", BYTheme.AMBER, 1.2, peer)

func _sv_drop(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var item: String = d[0]
	var n: int = clampi(d[1], 1, 999)
	if p == null or not p.alive or count_of(p, item) <= 0: return
	n = mini(n, count_of(p, item))
	var s: Dictionary = _inv[peer]
	var mag := -1
	if ItemDefs.kind(item) == "weapon": mag = s.mags.get(ItemDefs.id_of(item), -1)
	if not s.use.is_empty(): _end_use(p, s, true)
	var look := world.players.look(p)
	var from := p.position + Vector3.UP * 1.3 + look * 0.5
	if _loot.size() >= MAX_LOOT: return
	if take(p, item, n): drop(item, n, from, mag, look * 3.5 + Vector3.UP * 2.0)

func _sv_use(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive or not _inv.has(peer): return
	var s: Dictionary = _inv[peer]
	var item: String = d[0]
	if item == "":
		if not s.use.is_empty(): _end_use(p, s, true)
		return
	if not s.use.is_empty() or count_of(p, item) <= 0 or not ItemDefs.usable(item) or p.vehicle != 0: return
	var def: Dictionary = ItemDefs.DEFS[item]
	if def.has("heal") and p.health >= 100: return
	if def.has("armor") and s.armor >= ARMOR_MAX: return
	var secs := ItemDefs.use_time(item)
	s.use = {"item": item, "end": Time.get_ticks_msec() / 1000.0 + secs, "pos": p.position}
	Net.send(peer, USE_STATE, [item, secs])

func _tick_use(p: PlayerInfo, s: Dictionary) -> void:
	var u: Dictionary = s.use
	if p.position.distance_to(u.pos) > 1.2 or p.vehicle != 0: _end_use(p, s, true); return
	if Time.get_ticks_msec() / 1000.0 < u.end: return
	var item: String = u.item
	_end_use(p, s, false)
	if not take(p, item, 1): return
	var def: Dictionary = ItemDefs.DEFS[item]
	if def.has("heal"): world.combat.heal(p, def.heal)
	if def.has("armor"): add_armor(p, def.armor)
	used.emit(p, item)

func _end_use(p: PlayerInfo, s: Dictionary, interrupted: bool) -> void:
	s.use = {}
	Net.send(p.id, USE_STATE, ["", -1.0 if interrupted else 0.0])

# ============================================================================ client
func _cl_add(d: Array) -> void:
	if Net.is_server(): return
	for e: Array in d[1].slice(0, 60):    # the server sends at most 60 per message
		if e.size() < 5: continue
		var l: Loot = _loot.get(e[0])
		if l == null:
			if _loot.size() >= MAX_LOOT: continue
			l = Loot.new(); l.id = e[0]; _loot[l.id] = l
		l.item = e[1]; l.count = e[2]; l.pos = e[3]
		if l.node == null: _visual(l, e[4] if d[0] else l.pos)
		elif is_instance_valid(l.node): l.node.position = l.pos

func _cl_del(d: Array) -> void:
	if Net.is_server(): return
	remove(d[0])

func _cl_inv(d: Array) -> void:
	if Net.is_server(): _my = inventory(Game.me()); _my_armor = armor_of(Game.me())
	else:
		_my = {}
		var f: Array = d[0]
		for i in range(0, f.size() - 1, 2): _my[f[i]] = f[i + 1]
		_my_armor = d[1]
	var total := 0
	for n: int in _my.values(): total += n
	if total > _last_total and not Net.is_dedicated(): Sfx.play("pickup")
	_last_total = total
	inventory_changed.emit()

func _cl_use_state(d: Array) -> void:
	use_progress.emit(d[0], d[1])
	if Net.is_dedicated(): return
	if d[1] > 0.0:
		NSfx.play("use"); _bar_total = d[1]; _bar_t = d[1]
		_ensure_hud(); _bar.visible = true
	else:
		if _bar != null: _bar.visible = false

## Client: ask to use an item of my inventory (hotbar handler, inventory panel or a touch button).
func use_item(item: String) -> void: Net.to_server(USE, [item])
func cancel_use() -> void: Net.to_server(USE, [""])
func drop_item(item: String, count: int) -> void: Net.to_server(DROP, [item, count])
func drop_selected() -> void:
	var item := Game.item()
	if item != "" and _my.has(item): drop_item(item, 1)
## True while loot is in the crosshair and E picks it up (the player's own USE is not sent then).
func is_aiming_loot() -> bool: return _aimed != null and not _menu_open()

static func _menu_open() -> bool:
	return Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or bool(Engine.get_meta("ui_modal", false))

func pickup_aimed() -> void:
	if _aimed != null: Net.to_server(PICKUP, [_aimed.id])
func toggle_inventory() -> void:
	if Net.is_dedicated() or not Game.is_ready(Net.my_id()): return
	if _panel == null:
		_panel = InventoryPanel.new(); _panel.items = self; add_child(_panel)
	_panel.toggle()

func _unhandled_input(e: InputEvent) -> void:
	if Net.is_dedicated() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or Engine.get_meta("ui_modal", false): return
	if e.is_action_pressed("use"): pickup_aimed()
	elif e.is_action_pressed("drop"): drop_selected()
	elif e.is_action_pressed("inventory"): toggle_inventory()

func _visual(l: Loot, from: Vector3) -> void:
	if Net.is_dedicated(): return
	var n := Node3D.new(); n.name = "Loot%d" % l.id
	var sp := Sprite3D.new()
	sp.texture = ItemDefs.icon(l.item); sp.pixel_size = 0.0036; sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sp.shaded = false; sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD; sp.position.y = 0.32; sp.name = "Icon"
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(sp)
	var disc := MeshInstance3D.new(); disc.mesh = _disc_mesh(); disc.position.y = -0.27; disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(disc)
	add_child(n)
	n.position = l.pos
	l.node = n
	if from.distance_to(l.pos) > 0.3 and is_inside_tree():
		n.position = from
		var tw := n.create_tween(); tw.tween_property(n, "position", l.pos, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

static var _disc: CylinderMesh
static func _disc_mesh() -> CylinderMesh:
	if _disc == null:
		NSfx.install_exit_hook()
		_disc = CylinderMesh.new(); _disc.top_radius = 0.3; _disc.bottom_radius = 0.3; _disc.height = 0.015; _disc.radial_segments = 16; _disc.rings = 1
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(0.95, 0.65, 0.2, 0.55)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; _disc.material = m
	return _disc

func _ensure_hud() -> void:
	if _hud != null: return
	_hud = CanvasLayer.new(); _hud.layer = 30; add_child(_hud)
	var root := Control.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = BYTheme.build(); _hud.add_child(root)
	_name_label = Label.new(); _name_label.theme_type_variation = "Outlined"; _name_label.add_theme_font_size_override("font_size", 26)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER); _name_label.position = Vector2(-200, 70); _name_label.size = Vector2(400, 40)
	root.add_child(_name_label)
	_bar = ProgressBar.new(); _bar.show_percentage = false; _bar.custom_minimum_size = Vector2(240, 12)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER); _bar.position = Vector2(-120, 120); _bar.size = Vector2(240, 12)
	_bar.visible = false; _bar.max_value = 1.0
	root.add_child(_bar)
	_label = Label3D.new(); _label.billboard = BaseMaterial3D.BILLBOARD_ENABLED; _label.no_depth_test = true; _label.fixed_size = false
	_label.pixel_size = 0.004; _label.font_size = 48; _label.outline_size = 12; _label.visible = false; _label.render_priority = 6
	add_child(_label)

func _process(dt: float) -> void:
	if Net.is_dedicated() or world == null: return
	if _name_label != null: _name_label.visible = not _menu_open()   # no [E] prompt over a menu
	if _bar != null and _bar.visible:
		_bar_t = maxf(_bar_t - dt, 0.0)
		_bar.value = 1.0 - _bar_t / maxf(_bar_total, 0.01)
	if _loot.is_empty():
		if _aimed != null: _aimed = null; _show_aimed(null)
		return
	_t += dt
	var cam := world.players.camera()
	var local := world.players.local
	if cam == null or local == null: return
	var eye := cam.global_position
	var fwd := -cam.global_transform.basis.z
	var best: Loot = null
	var best_dot := 0.965
	for l: Loot in _loot.values():
		var to := l.pos + Vector3.UP * 0.3 - eye
		var dist := to.length()
		if is_instance_valid(l.node) and dist < 40.0:
			(l.node.get_node("Icon") as Node3D).position.y = 0.34 + sin(_t * 2.0 + l.id) * 0.04
		if dist > 6.0 or dist < 0.05: continue
		var dt_ := fwd.dot(to / dist)
		if dt_ > best_dot: best_dot = dt_; best = l
	if best != _aimed or (best != null and _label != null and _label.text.is_empty()):
		_aimed = best; _show_aimed(best)

func _show_aimed(l: Loot) -> void:
	_ensure_hud()
	if l == null:
		_name_label.text = ""; _label.visible = false
		return
	var txt := ItemDefs.display_name(l.item) + (" x%d" % l.count if l.count > 1 else "")
	_name_label.text = "[E] pick up"
	_label.text = txt; _label.global_position = l.pos + Vector3.UP * 0.95
	_label.visible = true
	_label.modulate = Color(1.0, 0.92, 0.7)
