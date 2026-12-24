class_name ItemHandler
extends Node
## Client-side behaviour of one kind of hotbar item. Managers register handlers with World.add_handler();
## the local player controller routes input to the handler that owns the selected item.
func handles(_item: String) -> bool: return false
func select(_item: String) -> void: pass
func deselect() -> void: pass
func primary(_pressed: bool) -> void: pass
func secondary(_pressed: bool) -> void: pass
func reload(_pressed: bool) -> void: pass
func wheel(_dir: int) -> bool: return false     ## true = consumed, do not change the hotbar slot
func tick(_dt: float, _aim: Dictionary) -> void: pass  ## each physics frame while selected; aim = World.aim() result
func ready_in(_button: int) -> float: return 0.0  ## seconds until a click on button 0 (primary) or 1 (secondary) would act; the controller keeps a click that comes a little early (item 7)
## What of this item is counted, for the corner of the screen (ui/ammo_view.gd): {now, reserve, full, reload}; {} = nothing. Not in the hint: that is for the keys.
func stock(_item: String) -> Dictionary: return {}
func hint(_item: String) -> String: return ""   ## e.g. "LMB grab   RMB freeze   Wheel distance"
