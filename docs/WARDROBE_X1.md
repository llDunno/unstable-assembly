# Wardrobe, part X1: characters and items (what is built)

Spec: `docs/WARDROBE.md`. Code: `game/wardrobe/items/`, generators `game/tools_dev/x1_*`, tests `game/tests/x1_*`.

## Pieces
| File | What it is |
|---|---|
| `body_rig.gd` `BodyRig` | Skeleton of builds A (broad) and B (slim): KayKit bone names, hierarchy and rest rotations, new bone lengths (1.8 m, head 0.29 m). Twelve point bones `wp_<point>` (world-aligned at rest), size boxes `BOX`, classic-body points. |
| `body_gen.gd` `BodyGen` | Skinned geometry: base body (skin + undersuit that cannot be removed) and clothing shells (top, bottom, shoes, gloves, outerwear) as the same lofted tubes, slightly wider, so they bend with the body. |
| `wgeo.gd` `WGeo` | Mesh data without any Mesh object (dedicated servers can count triangles and measure boxes). Primitives: box, frustum, ellipsoid/dome, torus (arc), wedge. |
| `wardrobe_catalog.gd` `WardrobeCatalog` | The 74 starter items (`starter.json`): `item(id)`, `ids(slot)`, `stats(id)` (tris, aabb), `BOX`, `palette()`, `outfits()`, `shuffle()`, `digest()`. |
| `wardrobe_palette.gd` | 64 muted colours: 12 skin, 12 hair, 40 cloth. Roles: skin, hair, main, second, trim, team. |
| `char_look.gd` `CharLook` | One shared shader material for every character (vertex colours + 24 built-in patterns, no textures, no emission, no transparency) and WGeo to ArrayMesh. |
| `char_builder.gd` `CharBuilder` | `build(outfit, lod, with_anim)` returns a node shaped like a KayKit model: `Rig/Skeleton3D`, `AnimationPlayer` beside `Rig`, `BoneAttachment3D` `handslot_l/r`, ONE skinned mesh with ONE material however much is worn. Classic bodies 2..6 get accessories only. |
| `outfit_clean.gd` `OutfitClean` | Never trusts input: clamps, checks slots/points/limits, drops bad pieces one by one, reports why. |
| `anim_fit.gd` + `assets/characters2/anims.res` | The retargeted clips (the 12 the game uses plus Walking_B/C, Running_B, Unarmed_Idle). |

## Outfit dictionary (what CharBuilder takes; X2's binary codec maps to it)
`{body: 0|1 (adult A, B) | 2..6 (Knight, Barbarian, Mage, Rogue, Rogue_Hooded), sliders: {height, width, shoulders, legs 0.92-1.08, head 0.9-1.1},
colors: [skin, hair, main, second, trim, team] (palette indices), style: 0..2,
parts: {face|hair|top|bottom|shoes|gloves|outerwear: id | {id, c: [3 palette indices, -1 = role], pat: 0-23, c2}},
acc: [id | {id, point, off: [x,y,z] m, rot: [x,y,z] deg, scl 0.8-1.2, c, pat, c2}]}`

## Key facts
* **Animations.** Rotation tracks are the KayKit ones plus 12 degrees of shoulder adduction; position tracks of every bone but root and hips are dropped; the hips track is rebuilt with the height solved per frame so the lower sole keeps the height the original foot had (scaled by 1.8). Feet stay within 3 cm of the ground in every clip (`x1_rig.gd`). Movement styles: `CharBuilder.STYLES`.
* **Sliders** are visual only: height and width scale the character node, head scales the head bone, shoulders and legs rebuild the body, with the rig lifted so the feet stay on the floor (`x1_lod.gd`). Collider, name tag, camera and speed are the game's and never change.
* **Detail:** lod 0 full, lod 1 (12-35 m) fine details dropped and curves halved, lod 2 (beyond 35 m) also faces and items under 15 cm dropped. One mesh at every level.
* **Items:** hair, faces and accessories are rigid pieces on a `wp_` bone; clothing slots are skinned shells. All items are recoloured through roles, not fixed colours (except small details such as soles and lenses).
* **Regenerating:** `./gd run -- --no-ui --no-save --test=res://tools_dev/x1_gen_items.gd` (starter.json), `x1_gen_anim.gd` (anims.res), `./gd shot 150 -- --no-ui --no-save --test=res://tools_dev/x1_thumbs.gd` (thumbnails). After adding files run `./gd import`.
* **Known limits:** accessories on classic bodies use hand-tuned point positions and one scale per point; rigid long hair does not move with the shoulders; faces are small geometry (no textures) and are only readable within about 12 m; the sitting clip hangs the feet 0.49 m above the floor (the avatar places it on a seat).
