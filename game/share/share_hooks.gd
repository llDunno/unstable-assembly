class_name ShareHooks
extends RefCounted
## Plug points between the Store (share/) and the rest of the game. Each is an empty Callable until its owner registers it;
## every caller checks `is_valid()` and has a plain fallback, so sharing also runs on its own (tests do).
##   try_on(item: Dictionary)          show the item on the wardrobe mirror character (WardrobeHub registers Wardrobe.try_on)
##   set_worn(id: String, on: bool)    wear an item you have, or take it off, in the look in use (WardrobeHub)
##   worn_ids() -> Array               ids of the made items the look in use wears (WardrobeHub)
##   open_in_forge(item: Dictionary)   load the recipe into the Forge (agent/M)
## The recipe baker is not a hook here: the Forge installs it with Wardrobe.set_baker, and ItemCheck, the store previews and the
## server all bake through Wardrobe.bake.
static var try_on := Callable()
static var set_worn := Callable()
static var worn_ids := Callable()
static var open_in_forge := Callable()
