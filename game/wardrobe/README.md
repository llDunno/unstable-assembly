# Wardrobe in the game (builder X2)

Implements the wardrobe of `docs/WARDROBE.md` that does not depend on the new bodies (X1) or the sharing code (X3).

## Files
- `outfit.gd` the whole look as data and its binary form (at most 512 bytes), strict decoder, random looks.
- `check.gd` server-side check, piece by piece (`OutfitCheck.sanitize`).
- `wardrobe.gd` constants, palette, limits, `validate`, `try_on`, `keep`, `set_baker`.
- `item.gd` player-made item: sanitiser, canonical form, id, transfer bytes. `bake.gd` built-in baker (box, cylinder, cone, sphere, final `move`) and the item validator. 
- `source.gd` one place to ask for a piece (the catalogue in `wardrobe/items`, numbered 1 + its place) and the conversion to the character builder.
- `store.gd` files under `user://wardrobe`, the item bank, hide lists.
- `wardrobe_hub.gd` is the autoload `WardrobeHub`: network, policy, views, kits. `wmsg.gd` message ids 380-385, 390, 391.
- `screen/` the wardrobe screen and its tabs, `ItemCard`, the Forge wear panel, the kit prompt.

## How the three parts fit together (agent/wardrobe)
One item format, one transfer path, one way of drawing.
- **Items** are the Forge's recipe in `WardrobeItem` form (`{v, name, point, recipe: {features}, roles, wobble, based_on}`, at most 3 colour roles; `p.c` picks the region 1 to 3). `ItemCheck.check` (share/) is the one gate for files, codes, messages and the Forge: `WardrobeItem.sanitize` for structure, `Wardrobe.validate` for geometry and the size box. The id is `ItemCodec.id_of` (SHA-256 of the canonical text without maker fields).
- **Transfer, policy and lists** are share/'s (`Game.share`): `WardrobeHub` calls `share.server.require` / `check_wear` / `take_local` when it checks a look, listens to `item_validated` and `lists_changed`, and asks for missing items with `share.client.need`. Message ids 383, 384 and 385 belong to share/; 380-382 and 390-391 to the hub.
- **Drawing** is `CharBuilder` (wardrobe/items). `WardrobeSource.to_x1(outfit, team_color)` turns an `Outfit` into the builder's dictionary; made items are registered with `WardrobeCatalog.add_runtime` as `w:<hex>` (primitives of the recipe, via `WardrobeBake.shapes_of`) so they are drawn, measured and budgeted like built-in accessories. `Avatar` builds one skinned mesh per character and at most one look per frame.
- **Colours** are `WardrobePalette` (skin 0-11, hair 12-23, cloth 24-63) everywhere.
- **The Forge is connected** (agent/J1): `ItemBaker.install()` puts `ForgeWear.bake` into `Wardrobe.set_baker` (recipes marked `fg` are baked by the Forge, all features; primitive-only items keep the built-in baker and their ids); `WWearPanel` is the placement panel, hosted by the wardrobe or by the Forge's own `ForgeWearDialog` (the **Wear this** button); `ShareHooks.open_in_forge` is `ForgeEdit.open_item` (Edit again, Remix with credit). See `docs/MODELER.md` section 13.
- **Not done:** hair wobble, first-person arms and gloves, long hair through the shoulders, seat placement for the sit clip, mid detail level with fewer triangles (the build is drawn at full detail up to 35 m and in a lighter form beyond).

## Host settings
`custom_looks` = off | shelf | settled | open (default open; the shelf has no pinned items until X3 adds them, so `shelf` behaves like `off`), `max_look_tris`.

## Tests (`game/tests`)
`j1_bake.gd`, `j1_items.gd`, `j1_fixes.gd`, `j1_load.gd`, `j1_e2e.sh` (Forge wearables: baker, item format, a dedicated server with four clients), `j1_shot.gd`.
`x2_outfit.gd` (data, server checks, items, storage, hiding, rig; headless), `x2_net.sh open|off|teams` (dedicated server and two bots; teams also runs kits and a session change), `x2_perf.gd` and `x2_shot.gd` (need `./gd shot`).

## Limits that keep a hostile wearer from filling memory (server and client)
- Recipes are rebuilt from a whitelist: known feature types and fields, values that are numbers, booleans or short identifier strings, at most 1,500 values; unknown recipe fields and feature labels are dropped before the id is computed.
- Item transfer: an item already queued for a peer is not queued again; 192 KB of queued data per peer; open requests expire after 30 s; one wearer may have 128 different items checked per session.
- Fetched items are evicted oldest first (512 on a server, 256 on a client) unless a look still uses them or they are kept on disk; remembered refusals are capped at 512.
- A client checks server-sent items with the same validator and clamps the server's policy.
- A change refused for the cooldown is sent again by itself; the server accepts a change 0.3 s early so jitter does not refuse a fair one.
- A changed looks level, or a player becoming "settled", re-checks every look at once.
