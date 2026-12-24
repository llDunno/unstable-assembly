class_name ForgeEdit
extends RefCounted
## Takes a made item back into the Forge: "Edit again" for an item you made (the result is a new item that says it is based on the old
## one: items never change), and "Remix with credit" for somebody else's item unless its maker switched remixes off. Registered as
## ShareHooks.open_in_forge, so the Store's card offers it. The model goes onto a bench near the player, replacing what was there
## (Undo brings that back).
const WAIT := 6.0

## True when `item` was made by this player: kept as "made" here, or signed with this player's maker key.
static func is_mine(item: Dictionary, source := "") -> bool:
	if MakerKey.has_key() and item.has("maker_key"): return str(item.maker_key) == MakerKey.public_b64()
	return source == "made" and not item.has("maker_key")

static func may_remix(item: Dictionary, source := "") -> bool:
	return is_mine(item, source) or not bool(item.get("noremix", false))

## What the Wear panel needs to say where the new item comes from.
static func wear_opts(item: Dictionary, source := "") -> Dictionary:
	var id := ItemCodec.id_of(item)
	var own := is_mine(item, source)
	var o := {"based_on": id, "roles": item.roles, "own": own, "wobble": item.wobble}
	if not own: o["credit"] = str(item.get("maker_name", "")) if str(item.get("maker_name", "")) != "" else "Unsigned"
	return o

static func install() -> void:
	ShareHooks.open_in_forge = Callable(ForgeEdit, "open_item")

## Loads the item's recipe into the Forge on the nearest bench. Returns an empty string when it worked, else what to tell the player.
static func open_item(item: Dictionary, source := "") -> String:
	if not may_remix(item, source): return "The maker does not allow remixes of this item."
	if Game.world == null or Game.world.forge == null or Game.world.forge.ui == null: return "Join a game with a Forge bench first."
	var fg: ForgeManager = Game.world.forge
	var me := Game.me()
	var best: Prop = null
	var best_d := 1.0e9
	for p: Prop in Game.world.props.props.values():
		if str(Registry.prop(p.def_id).get("forge", "")) != "bench": continue
		var d := p.global_position.distance_to(me.position) if me != null else 0.0
		if p.owner_peer == Net.my_id(): d -= 1000.0      # your own bench first: you may always work there
		if d < best_d: best_d = d; best = p
	if best == null: return "Place a Forge bench first (Spawn menu, Forge), then open the item again."
	fg.request_open(best.pid)
	var tree := Engine.get_main_loop() as SceneTree
	var t0 := Time.get_ticks_msec()
	var ed: ForgeEditor = fg.ui.editor
	while not ed.visible and (Time.get_ticks_msec() - t0) < int(WAIT * 1000.0): await tree.process_frame
	if not ed.visible: return "The bench did not open."
	ed.wear_opts = wear_opts(item, source)
	ed.send({"o": "replace", "r": item.recipe})
	ed.act_guide(str(item.point))
	fg.note.emit("%s is on the bench. Change it, then press Wear this." % item.name)
	return ""
