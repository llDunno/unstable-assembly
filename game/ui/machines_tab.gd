class_name MachinesTab
extends RefCounted
## The Machines tab of the spawn menu (docs/POLISH_PLAN.md wave 5): the working machines of the Machine Zoo as things to spawn and to alter. Each tile has
## the machine's picture, its name and one line saying what to change first. A click puts the machine in front of the player (zoo/machine_spawn.gd asks the
## server, so it works at once for everybody, as the player's own: it can be taken apart, undone with Z, and so on).
## The pictures are data/thumbs/zoo_<id>.webp, made by zoo/gen_machine_thumbs.gd.
const TILE := Vector2(340, 124)
const PIC := Vector2(144, 108)
static var _pics := {}

static func items() -> Array:
	var out := []
	for id: String in ZooMachines.IDS: out.append({"item": "machine:" + id, "name": ZooMachines.name_of(id), "cat": ""})
	return out

static func picture(id: String) -> Texture2D:
	if _pics.has(id): return _pics[id]
	var path := "res://data/thumbs/zoo_%s.webp" % id
	_pics[id] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _pics[id]

## One tile: picture left, the name over the line that says what to change first.
static func tile(it: Dictionary, on_click: Callable) -> Button:
	var id := str(it.item).get_slice(":", 1)
	var b := UIKit.button("", "Tile")
	b.custom_minimum_size = TILE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.tooltip_text = KeyNames.apply("%s\n%s\n\nChange first: %s" % [ZooMachines.name_of(id), ZooMachines.note(id), ZooMachines.first(id)])   # {use} and the like: this player's keys
	var row := UIKit.hbox(12)
	UIKit.full_rect(row)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := TextureRect.new()
	pic.custom_minimum_size = PIC
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture = picture(id)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pic)
	var col := UIKit.vbox(4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_l := UIKit.label(str(it.name), 21, BYTheme.TEXT, "Display")
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_l.clip_text = true; name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var line := UIKit.muted(KeyNames.apply(ZooMachines.first(id)), 16)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_child(name_l); col.add_child(line)
	var padded := UIKit.pad(col, 8)
	padded.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # (a margin container does not pass the flag on to what is inside it)
	row.add_child(padded)
	b.add_child(row)
	b.pressed.connect(on_click)
	return b

## Columns of the grid for a panel `width` px wide.
static func columns(width: float) -> int: return maxi(2, int((width - 24.0 + 8.0) / (TILE.x + 8.0)))
