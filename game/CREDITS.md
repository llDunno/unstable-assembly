# Credits and licences

Unstable Assembly is a non-commercial fan project built with **Godot Engine 4.8** (MIT licence, godotengine.org).

## Art and sound (all CC0 / public domain)
| Source | Used for | Licence |
|---|---|---|
| KayKit Character Pack: Adventures 1.0 by Kay Lousberg (kaylousberg.com) | player avatars, weapon props | CC0 |
| KayKit City Builder Bits, Dungeon Remastered, Furniture Bits, Halloween Bits, Prototype Bits, Restaurant Bits, Space Base Bits (1.0) by Kay Lousberg | props, decor, cars, space trucks | CC0 |
| Kenney Starter Kits (FPS, Racing, 3D Platformer, City Builder) by Kenney (kenney.nl) | blasters, trucks, motorcycle, drone, sounds, Lilita One font (OFL, see assets/fonts/license.txt) | assets CC0 |
| The Free Firearm Sound Library and Gun Reload Sounds (opengameart.org, CC0), processed | gun voices and reloads in `assets/sounds/voice` (numbered files; licence text in `assets/sounds/voice/LICENSE.txt`) | CC0 |
| ambientCG materials Metal049A, Bricks105, Asphalt031, CorrugatedSteel009, Concrete034 (ambientcg.com) | factory belts and machines (`assets/factory`, resized 512 px) | CC0 |
| Quaternius Stylized Nature MegaKit, Downtown City MegaKit and Modular SciFi MegaKit (Standard versions; quaternius.com) | map dressing: rocks, pebbles, stepping stones, planters, bollards, vents, columns, crates, door frames, floor lines (`assets/dress/*.res`: geometry only, restyled to one flat palette by `tools_dev/dress_bake.gd`; no textures were copied; licence texts in `assets/dress/LICENSE_kit_*.txt`) | CC0 |

The original licence files sit next to the assets in `assets/models/*/LICENSE.txt` and `assets/characters/LICENSE.txt`.
Block textures, icons and the generated sound effects were made for this project by scripts in `tools_dev/`.

Thank you to Kay Lousberg and Kenney for releasing their work into the public domain.

## Fonts and own models
Barlow and Barlow Condensed by Jeremy Tribby (SIL Open Font License, `assets/fonts/Barlow-OFL.txt`). The physgun, gravity gun,
tool gun and all weapon models were made for this project with Blender scripts (`tools/gun_models/`).

## FFmpeg (clip videos)
Client packages include an unmodified **FFmpeg n8.1.4-43-gfc652537fd** (BtbN FFmpeg-Builds, `lgpl` variant: `--enable-version3`, without `--enable-gpl` and
without `--enable-nonfree`), started as a separate program to encode clips. Licence: GNU LGPL v3 or later (`ffmpeg/LICENSE.txt` in the package).
Build: https://github.com/BtbN/FFmpeg-Builds/releases/tag/latest (file `ffmpeg-n8.1-latest-win64-lgpl-8.1.zip` / `-linux64-lgpl-8.1.tar.xz`),
build scripts https://github.com/BtbN/FFmpeg-Builds, source https://github.com/FFmpeg/FFmpeg/commit/fc652537fd. H.264 uses the operating system's
encoder (h264_mf) or OpenH264 (BSD, https://github.com/cisco/openh264), VP9 uses libvpx (BSD). The binaries are not part of the git repository.


## Undead
The undead are the Quaternius human bodies and clips above (torn clothes, skin and eye textures and clips derived by `tools/characters/`); the KayKit skeletons are no longer used.

## The Forge (in-game modeler), `addons/forge/`
Native extension built by `ext/forge/build.sh`; licence texts in `ext/forge/licenses/`.
| Component | Used for | Licence |
|---|---|---|
| Manifold 3.5.5 (Emmett Lalish and contributors) | solid booleans, extrude, revolve, Minkowski rounds, hulls | Apache-2.0 |
| Clipper2 (Angus Johnson), inside Manifold | 2D polygon operations | Boost Software Licence 1.0 |
| V-HACD 4.1 (Khaled Mamou) | convex decomposition for physics shapes | BSD-3-Clause |
| godot-cpp (Godot Engine contributors) | extension bindings | MIT |
| LLVM libc++ and MinGW-w64 runtime (statically linked by the Zig toolchain) | C++ runtime | Apache-2.0 with LLVM exception; MinGW-w64 runtime: ZPL / public domain |
The sketch constraint solver and the subdivision code are our own.

## Wardrobe characters and items
The adult bodies, all 74 starter items, their patterns and thumbnails were made for this project by the scripts in
`tools_dev/x1_*` and `wardrobe/items/` (no outside models or textures). The adult skeleton uses the bone names and rest
rotations of the KayKit Character Pack (CC0, listed above), and the animation clips in `assets/characters2/anims.res` are
the KayKit clips retargeted onto it by `wardrobe/items/anim_fit.gd`. The wardrobe was designed after how the avatar systems
of other games work (ideas and usability only; see `docs/WARDROBE.md`): no names, logos, models, code or character designs
were taken from any of them.


## Human characters (Quaternius, CC0)
The man and the woman, their hair, eyes and eyebrows, and all of their animation clips come from three CC0 packs by Quaternius
(https://quaternius.com): Universal Base Characters [Standard], Universal Animation Library [Standard] and Universal Animation
Library 2 [Standard]. The licence texts are in `assets/humans/licenses/`. The packs are not in the repository; what is committed
is what `tools/characters/` made from them (bodies split into regions, three levels of detail, skin and hair textures as neutral
shading maps, clips retargeted to each body, body-fitted garments). See `tools/characters/README.md`.
