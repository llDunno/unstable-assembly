class_name ItemDefs
## OWNER N. Static facts about loot items: display names, stack sizes, use times, effects, icons.
## Item strings: weapon:<id>, ammo:light|heavy|shell|boom|grenade, heal:bandage|medkit, armor:plate, food:can,
## drink:bottle, mat:plank|scrap, key:<name>, tool:<id>.
const STACKS := 12                    ## distinct stacks one inventory holds
const REACH := 3.6                    ## metres to pick something up or loot it
const DEFS := {
	"ammo:light": {"name": "Light Ammo", "max": 120, "auto": true},
	"ammo:heavy": {"name": "Heavy Ammo", "max": 60, "auto": true},
	"ammo:shell": {"name": "Shells", "max": 40, "auto": true},
	"ammo:boom": {"name": "Rockets", "max": 9, "auto": true},
	"ammo:grenade": {"name": "Grenades", "max": 8, "auto": true},
	"heal:bandage": {"name": "Bandage", "max": 10, "use": 1.5, "heal": 25},
	"heal:medkit": {"name": "Medkit", "max": 4, "use": 4.0, "heal": 70},
	"armor:plate": {"name": "Armor Plate", "max": 3, "use": 3.0, "armor": 50},
	"food:can": {"name": "Canned Beans", "max": 8, "use": 2.0, "heal": 15},
	"drink:bottle": {"name": "Water Bottle", "max": 8, "use": 1.5, "heal": 10},
	"mat:plank": {"name": "Planks", "max": 40, "auto": true},
	"mat:scrap": {"name": "Scrap", "max": 40, "auto": true},
}
const ICON_DIR := "res://assets/icons/item_%s_%s.png"
static var _icons := {}

static func kind(item: String) -> String: return item.get_slice(":", 0)
static func id_of(item: String) -> String: return item.get_slice(":", 1)
static func valid(item: String) -> bool:
	match kind(item):
		"weapon": return Registry.weapons.has(id_of(item))
		"tool": return Registry.TOOLS.has(id_of(item))
		"key": return id_of(item) != "" and id_of(item).length() <= 24
	return DEFS.has(item)

static func display_name(item: String) -> String:
	if DEFS.has(item): return DEFS[item].name
	match kind(item):
		"weapon", "tool": return Registry.item_name(item)
		"key": return id_of(item).capitalize() + " Key"
	return item

static func max_stack(item: String) -> int:
	if DEFS.has(item): return DEFS[item].max
	return 1

static func use_time(item: String) -> float: return float(DEFS.get(item, {}).get("use", 0.0))
static func usable(item: String) -> bool: return DEFS.get(item, {}).has("use")
static func auto_pickup(item: String) -> bool: return DEFS.get(item, {}).get("auto", false)
## Items that live on the hotbar: weapons, tools and usable consumables.
static func hotbar_item(item: String) -> bool: return kind(item) in ["weapon", "tool"] or usable(item)

static func icon(item: String) -> Texture2D:
	NSfx.install_exit_hook()
	if _icons.has(item): return _icons[item]
	var t: Texture2D = null
	match kind(item):
		"weapon", "tool": t = Registry.item_icon(item)
		_:
			var p := "res://assets/icons/item_key.png" if kind(item) == "key" else ICON_DIR % [kind(item), id_of(item)]
			t = load(p) if ResourceLoader.exists(p) else null
	_icons[item] = t
	return t
