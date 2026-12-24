class_name ItemUseHandler
extends ItemHandler
## OWNER N. Hotbar behaviour of usable items (heal, food, drink, armor): LMB starts using, RMB or switching cancels.
## The server owns the timer; moving away or taking damage interrupts it.
var _item := ""

func handles(item: String) -> bool: return ItemDefs.usable(item)
func select(item: String) -> void: _item = item
func deselect() -> void:
	if _item != "": Game.world.items.cancel_use()
	_item = ""
func primary(pressed: bool) -> void: if pressed and _item != "": Game.world.items.use_item(_item)
func secondary(pressed: bool) -> void: if pressed: Game.world.items.cancel_use()
func hint(item: String) -> String:
	return "LMB use (%.1f s)   RMB cancel   G drop" % ItemDefs.use_time(item)
func stock(item: String) -> Dictionary: return {"now": int(Game.world.items.my_inventory().get(item, 0))} if Game.world else {}
