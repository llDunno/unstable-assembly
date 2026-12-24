# Wardrobe: characters, items and sharing (build-ready)

Owner request: "Add character customization and a store to share the items", working like the Roblox avatar system. Fixed: everything is free; nothing is hosted; sharing is only from the server you are on, as a file, or as a text code holding the whole item. Ideas and usability come from Roblox; no names, logos, assets, code or designs. Numbers are guesses to tune.

## 1. Reference: how Roblox does it

| How Roblox does it | What we take | What we leave out, and why |
|---|---|---|
| Avatar is one description: body parts, scales, body colours, clothing, accessories, animations ([appearance](https://create.roblox.com/docs/characters/appearance)) | One **outfit record** per player (section 4) | Asset ids pointing at a catalogue: nothing is hosted |
| 15 body parts, three body types, fixed named attachment points ([body spec](https://create.roblox.com/docs/avatar/character-bodies/specifications)) | Segmented body, two builds, 12 named points | Player-made bodies and heads: skinning is a large job and a clipping source |
| Rigid accessory types (hat, hair, face, neck, shoulder, front, back, waist), each with a size box, 4,000 triangles, one mesh, no scripts ([accessory spec](https://create.roblox.com/docs/art/accessories/specifications)) | Same slots, a size box per point, 2,000 triangles | Textures on items: images are the main moderation and copyright burden |
| Several accessories at once, per-type caps | 10 accessories, 3 per point, one triangle budget | Per-type caps |
| Classic clothing: image templates on the body | Clothing as built-in parts with colour regions and built-in patterns | Image upload |
| Layered clothing wrapped by inner and outer cages ([layered](https://create.roblox.com/docs/art/accessories/layered-clothing)) | Nothing in this version | Cages on every body are costly and the known source of clipping |
| Body colours, scale sliders, saved outfits, animation packs, try-on, item page with creator name (player help site; not fetchable here, from general knowledge) | All of them | Emotes and player-made animations |
| Validation with a specific message per failed check ([validation](https://create.roblox.com/docs/marketplace/validation-system)) | Same, live in the editor, free | Automated judgement of content; fees |
| A game may fix collider, scale, clothing and accessory bounds ([avatar settings](https://create.roblox.com/docs/studio/avatar-settings)) | Collider always fixed; hosts and modes may force looks | |
| Marketplace: currency, resale, limited runs | Nothing | Never commercial |

**Complaints there, and our answer** (forum reports, not audited):
- Avatars or items giving an advantage in hiding and PvP ([thread](https://devforum.roblox.com/t/small-invisible-avatars-wreaking-havoc-on-games/3172363)): the collider, hit shape, camera, speed and name tag never change.
- Arbitrary per-type caps, outfits losing items on save ([thread](https://devforum.roblox.com/t/the-current-accessory-limits-are-needlessly-restrictive-use-accessory-cost-instead/1896296)): one budget, lossless saving.
- Copied items sold as originals, weak takedowns ([thread](https://devforum.roblox.com/t/moderation-loopholes-resulting-in-a-flood-of-copied-faces-on-the-catalog/3427509)): nothing is sold or ranked; copying is openly allowed and the maker's signature travels with the copy.
- Oversized items slipping past limits ([thread](https://devforum.roblox.com/t/bug-allowing-oversized-ugc-items-to-bypass-size-limits/3495855)): the server measures the baked mesh after placement and refuses anything over the box.
- Unexplained automated moderation: the game checks measurable limits only; hosts judge, and the wearer is told which item and why.

## 2. Contradictions resolved

1. **Body.** Two designs kept the five KayKit characters; one replaced them. Decision: a new segmented body with adult proportions on the KayKit skeleton is the default; the five KayKit characters stay as "classic" bodies (accessories only, no colour regions). Gate G0: X1 proves the proportions with every kept animation within two days. If it fails, the wave ships on classic bodies and the new body waits for retargeting.
2. **Signing key.** Never the identity key (`IDENTITY.md`: the uid is not shown to other clients). A separate, optional **maker key**.
3. **Imported meshes** are never valid in a wearable, even where the host allows import. A "do not offer" flag is dropped: clients that draw an item have its data.
4. **Starter items** are prebuilt meshes from our script, not Forge recipes, so this wave does not wait for agent/M.

## 3. Character system

**Skeleton and animations.** One skeleton with the KayKit bone names. All twelve clips used by `avatar.gd` are kept: Idle, Walking_A, Running_A, Walking_Backwards, Running_Strafe_Left, Running_Strafe_Right, Jump_Idle, Sit_Chair_Idle, Death_A, Hit_A, 1H_Ranged_Aiming, 1H_Ranged_Shoot. Longer limbs come from changed bone rest positions; X1's import script strips position tracks from all bones but the root.

**Body types.** Build A (broad) and build B (slim), about 6.5 heads tall instead of chibi, clothed base that cannot be removed or coloured as skin. Classic bodies 1 to 5 are the KayKit characters. Sliders, 4 bits each, visual only: height 0.92-1.08, width 0.92-1.08, head 0.9-1.1, shoulders, leg length. No sliders for sexual features.

**Built-in slots** (parts made by us, swapped on the body): face, hair, top, bottom, shoes, gloves, outerwear. Each part has up to 3 colour regions and one of 24 built-in patterns.

**Colour roles:** skin, hair, main, second, trim, **team**. Values are indices into a 64-colour muted palette (skin from a 12-tone row). Items map up to 4 of their palette indices to roles, so one change restyles the outfit. The team role belongs to the mode. No emissive or transparent materials on players; vertex colours give one material per player.

**Attachment points** (bones `wp_<name>`): head_top, hair, face, neck, chest, back, shoulder_l, shoulder_r, waist_front, waist_back, hand_l, hand_r. Hand points are reserved for held tools in this version. Size boxes in metres: head_top 0.7x0.6x0.7; hair 0.6x0.8x0.6; face 0.4x0.3x0.3; neck 0.6x0.4x0.5; shoulder 0.4x0.5x0.4; chest 0.6x0.7x0.35; back 1.2x1.2x0.6; waist 0.8x0.5x0.8. Nothing may reach more than 0.5 m above the head.

**Movement style:** built-in idle, walk and run variants where the KayKit pack has them (X1 checks). First person shows arms and gloves only.

## 4. Formats

**Item** (player-made wearable): strict JSON, UTF-8, keys whitelisted, depth at most 6:
`{v, name, point, recipe, roles, wobble, based_on}` plus optional `maker_name`, `maker_key`, `sig`.
- `recipe` is a Forge feature list (`MODELER.md` section 3) without `mesh_import`. Geometry and palette colours only: no images, text, sound, scripts, particles, lights or animations.
- `name`, `maker_name`: at most 24 letters, digits and spaces; shown only on item pages; chat-filtered.
- **Item id** = SHA-256 of the canonical bytes (sorted keys, no whitespace, numbers with 4 decimals) of everything except maker fields. Items are immutable; an edit is a new item with `based_on` set to the old id.

**File and code.** `.wear` file = `WEAR` + version byte + zstd(canonical JSON + maker fields) + CRC32. Text code = `W1:` + base64url of the same bytes. Caps: 16 KB compressed, 128 KB unpacked (decompression with a hard output limit), 64 features. A simple hat is about 1,400 characters, plus about 750 when signed. Codes over 1,800 characters prompt "save as file instead". `.look` bundles an outfit and its items.

**Parser rule.** Only our own decoder. Never Godot resource loading, never `bytes_to_var`.

**Outfit** (binary, at most 512 bytes, typically 300): version, body, sliders, six role colours, built-in part ids (u16) with region colours and pattern, movement style, up to 10 accessories (u16 built-in id or 32-byte item id, point, 6 bytes of placement: offset up to 10 cm beyond the anchor, rotation, scale 0.8-1.2). It lives in `PlayerInfo.outfit`; `skin` stays as the fallback.

**Local storage.** Under `user://wardrobe/`: `items/<id>.wear`, `outfits/` (50), `hidden.json`, `maker.key`. Cache: `user://cache/items/` (256 MB).

## 5. Limits

- Accessories: 10 per player, at most 3 per point.
- Triangles: 2,000 per item, 12,000 per player (host setting).
- Bake: Forge budgets (150 ms per feature, 2 s per item), else refused.
- Outfit changes: one per 2 s. Shelf: 200 pinned items per server.
- Full custom looks drawn: nearest 12. Phones: half budget, "simple looks" on by default.
- Detail: under 12 m full; 12-35 m items at 25% triangles; beyond, one merged mesh, items under 15 cm dropped.

## 6. Starter items (74, all free from the first second)

Made by `tools_dev/x1_gen_items.gd` (our own script). CC0 packs (KayKit, Kenney, Quaternius) may fill gaps after a licence check, recorded in `CREDITS.md`.

- **Hair (10):** short crop, side part, swept back, curls, bun, ponytail, braids, afro, buzz cut, long straight.
- **Faces (6):** neutral, wry, tired, grin, stern, scarred.
- **Tops (8):** tee, work shirt, hoodie, jumper, vest, flannel, boiler-suit top, jersey.
- **Bottoms (6):** jeans, cargo trousers, shorts, work trousers, skirt, track bottoms.
- **Shoes (5):** boots, trainers, work boots, sandals, wellingtons.
- **Gloves (3):** work, fingerless, rubber.
- **Outerwear (4):** rain jacket, bomber, lab coat, hi-vis vest.
- **Head (8):** hard hat, beanie, cap, welding mask, wide brim, traffic cone, headlamp, bucket hat.
- **Face (5):** safety goggles, glasses, respirator, bandana, eye patch.
- **Neck (3):** scarf, lanyard, headphones.
- **Shoulder (3):** plate, radio, rope coil.
- **Chest (3):** tool bib, chest rig, blank badge.
- **Back (6):** backpack, toolbox pack, tank, antenna, blueprint tube, plate cape.
- **Waist (4):** tool belt, pouch, tape measure, carabiner chain.

Plus eight ready outfits and **Shuffle**; new players start with a random coherent look.

## 7. Wardrobe interface

Key **C**, a mirror prop, or the menu. Live character left (drag to turn), tabs right: **Body, Clothing, Accessories, Colours, Movement, Outfits, Store**.

- Controls are at least 48 px; nothing needs hover, right-click or a keyboard. Placement works by drag or by tap on nudge buttons.
- A cost bar shows accessories and triangles used; messages name the item and the failed check.
- Try-on is local until **Wear** is pressed. **Save outfit** stores everything worn; modes can each have their own outfit.

## 8. Forge models as wearables

Built (see `MODELER.md` section 13): the Forge's baker is installed with `Wardrobe.set_baker`, and **Wear this** sits next to **Make it real**. The list below is what the window does.

1. In the Forge, a finished single solid gets **Wear**.
2. Choose a point; the shape appears on the mirror character with move, rotate and scale handles held inside the size box.
3. Map palette colours to roles; set wobble 0-1 for long parts.
4. Live checks: one closed solid, triangle count, box, no `mesh_import`, bake time.
5. Confirm: saved locally, optionally signed, wearable at once.

Servers re-bake the recipe under their own limits, on a worker thread, and cache the result by item. Clients bake locally too and send the server a hash of their result; when it differs, or when the client could not build the item inside its time budget, the server sends its own mesh (messages 396-398). Items are never changed by editing: **Edit again** makes a new item that names the old one in `based_on`; **Remix with credit** does the same for somebody else's item and writes its maker's name into `credit`, unless the maker set `noremix`.

## 9. On the network

Ids 380-399; control channel unless stated.

- 380 OUTFIT_SET, client to server: outfit, after WELCOME and on change.
- 381 OUTFIT, server to all: player, validated outfit.
- 382 OUTFIT_DENY, server to client: reason code per piece.
- 383 ITEM_NEED, both ways: item ids wanted.
- 384 ITEM_DATA, both ways, world channel: item id, part, bytes (recipe or bake).
- 385 LOOKS_POLICY, server to client: level, budgets, uniform level.
- 386 SHELF_REQ, client to server: page, filter (pinned, worn now).
- 387 SHELF_LIST, server to client: item heads (id, name, maker tag, point, triangles).
- 388 SHELF_PIN, admin to server: item id, pin or unpin.
- 389 ITEM_OFFER, client to client through the server: item id.
- 390 KIT_OFFER, server to team: outfit for this round.
- 391 KIT_ANSWER, client to server: accept or decline.
- 392 ITEM_REPORT, client to server: item id, wearer, reason 1-6.
- 393 REPORT_QUEUE, server to admins: open reports.
- 394 MOD_ACTION, admin to server: block item, block maker, restrict player, dismiss.
- 395 ITEM_HIDDEN, server to all: item id hidden or restored.
- 396 BAKE_CHECK, client to server: item id, the client's bake hash (empty when it could not build the item), whether it wants the server's mesh.
- 397 BAKE_ANSWER, server to client: item id, hashes equal, the server's hash, whether the server's mesh follows.
- 398 BAKE_MESH, server to client, world channel: item id, part, parts, bytes of the compact mesh (at most 36 KB, paced like items).
- 399 reserved.

**Flow.** The server checks ranges, points, budget, policy and mode rules. For unknown item ids it asks the wearer for the recipe, validates and bakes it once (cached by id). Failing pieces are replaced one by one; the outfit is never refused whole. Other clients fetch missing items from the server at 32 KB/s behind chunk sync, nearest players first. Items never travel between players directly.

**How others see it.** Body, clothing and colours appear at once. A loading, hidden or blocked item shows nothing (hair falls back to a built-in piece). "Simple looks" shows everyone in built-in parts with their own colours.

## 10. Getting an item, and the Store tab

**From a player.** Look at them and hold **G** (touch: tap the player, then **Look**). A card row shows what they wear: name, maker name with maker tag, "based on", triangles. **Try on** is local; **Keep** saves a copy; **Keep all** saves the outfit. Wearing an item on a server means others can copy it; the interface says so.

**Store tab**, four lists, same card everywhere (Try on, Keep, Hide, Report, Copy code, Save file, Open in Forge):
1. **Built-in:** the starter set.
2. **Mine:** made or kept.
3. **This server:** items the host pinned to the shelf, then items worn now.
4. **Added:** paste a code or open a file. The item opens in a preview with the validator's verdict and is saved only on confirmation. No clipboard watching or file association.

No ranks, counts or featured rows. In-game chat carries a short reference to a shelf item, never a code.

## 11. Authors, hosts and safety

- **Maker key:** optional RSA-2048 pair, separate from identity. A signed item shows the maker name and a **maker tag** (four characters and a colour from the key). Unsigned items say so. The tag proves "same maker as that other item", not who was first. No verified badges.
- A copy keeps the original signature; a remix keeps `based_on`. A modified client can strip both.
- **Host setting `custom_looks`:** `off` (built-in only); `shelf` (pinned items only; default for publicly listed servers); `settled` (own items after 30 minutes on this server); `open` (default for LAN and join-code servers).
- **Allow and block lists** on the server, permanent, exportable as files: allow = the shelf, plus trusted maker keys; block = item id, maker key, and a coarse shape signature (16x16x16 occupancy of the bake) so a one-number edit does not slip through. Three blocked items from one key put that player on built-in looks.
- **Player controls:** show custom looks for everyone, known players or nobody; hide this item, this player's look, or everything by this maker; item offers from everyone, known players or nobody.
- **Reports** go only to the host: item id, maker key, wearer, one of six fixed reasons, no free text. The reporter's view hides the item at once. With no admin online, reports from 3 players or a quarter of the server hide it for all until reviewed.
- No age check is possible, so defaults suit a general audience.

## 12. Modes and teams

- A mode declares `uniform`: **none** (sandbox), **trim** (team role forced, default for team modes), **full** (team kit replaces clothing; head items stay).
- Name tag, team outline and admin marks are drawn by the HUD, never by an item.
- Team modes may shrink back and shoulder boxes by 40%. Prop disguise hides all cosmetics.
- **Kits:** a captain or host offers an outfit to the team; one press accepts, for that mode only.
- On knock-out, head items pop off as short-lived client-side props.

## 13. Builders

First commit (X3): the ids above in `core/proto.gd`.

- **X1 characters and items.** Owns `game/assets/characters2/`, `game/wardrobe/items/`, `tools_dev/x1_*`. Delivers G0, builds A and B, point bones on new and classic bodies, 74 items, 8 outfits, palette, patterns, detail levels.
- **X2 wardrobe in the game.** Owns `game/wardrobe/` (except `items/`), hooks in `player/avatar.gd` and `core/player_info.gd`, wardrobe screens. Delivers outfit codec, geometry validator, applying outfits, interface, Forge **Wear**, inspect, fallbacks, uniforms, kits.
- **X3 sharing and store.** Owns `game/share/`. Delivers item codec, file and code, maker key, server validation and transfer, shelf, policy, lists, reports, Store tab.

**Contracts**
- X1 gives X2: `WardrobeCatalog.item(id) -> {id, name, slot, point, mesh, tris, regions, roles}`, `WardrobeCatalog.BOX[point]`, `PALETTE`, bodies whose skeleton exposes `wp_<point>`.
- X2 gives X3: `Wardrobe.validate(item) -> {ok, reason, tris, aabb}`, `Wardrobe.try_on(item)`, `Wardrobe.keep(item)`, `WardrobeScreen.add_tab(name, control)`, the shared `ItemCard` scene.
- X3 gives X2: `ItemCodec.decode(bytes) -> {ok, reason, item}`, `encode`, `id_of`, `to_code`, `from_code`; `ItemStore.get(id)`, signal `item_ready(id)`; `Looks.policy()`.
- From agent/M: `Forge.bake(recipe, limits) -> {ok, mesh, tris, aabb, reason}` on a worker thread.
- From agent/Q: the per-server alias for wearer ids; until merged, the peer id.

**Tests** (`game/tests/`)
- `x1_rig.gd`: twelve clips on both builds, feet within 3 cm of the ground; `x1_items.gd`: every starter item inside box and budget.
- `x2_outfit.gd`: round trip, clamping, piecewise replacement; `x2_shot.gd`: wardrobe, inspect, team round; `x2_perf.gd`: 16 full looks.
- `x3_codec.gd`: hostile input (oversized, decompression bomb, bad JSON, unknown keys, deep nesting, `mesh_import`, bad signature); `x3_net.sh`: late join, policy levels, block and report flow, transfer rate.

**Order:** G0; body, built-in items, outfits on the network, hide controls; inspect and keep; files and codes; Forge wearables; shelf, lists, reports; kits, pop-off, detail levels.

## 14. Deliberately left out

- Any hosted catalogue, upload service, central block list, or fetch from an address.
- Currency, prices, rarity, limited runs, trading, random or timed rewards, unlocks, download counts.
- Images, decals, free-drawn patterns or text on items; sounds, particles, lights, scripts.
- Layered clothing with cages; player-made bodies, skinned meshes, animations and emotes.
- Imported meshes in wearables; copy protection.
- Anything changing collider, hit shape, speed, camera or name tag.
