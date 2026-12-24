# Human characters: the contract for C1, C2 and C3

Source: three CC0 packs by Quaternius (Universal Base Characters, Universal Animation Library 1 and 2). The raw packs stay outside git
(`<main checkout>/.tools/dl/quaternius`, or set `QUATERNIUS=<dir>`). **Everything committed is made by the scripts in this folder; never
edit a generated file by hand, change the script or the spec and run it again.** Licence texts: `game/assets/humans/licenses/`,
credit: `game/CREDITS.md`.

## 1. Run the pipeline (no window ever opens)

From the worktree root, in Git Bash:

| Step | Command | Writes |
|---|---|---|
| textures | `python -I tools/characters/textures.py` | `game/assets/humans/tex/*.png` |
| meshes | `tools/characters/build.sh all` (or `.tools/blender/blender-4.5.18-windows-x64/blender.exe -b -P tools/characters/build_humans.py -- [--sex m\|f] [--skip-hair] [--garments-only] [--hair-only]`) | `body_<m\|f>.glb`, `garments/*.glb`, `garments.json`, `hair_*.glb`, `points_*.json` |
| garments only | `tools/characters/build.sh` (garments, then `./gd import`; about 10 s) | `garments/*.glb`, `garments.json` |
| hair only | `blender -b -P tools/characters/build_humans.py -- --hair-only` | `hair_<style>_<m\|f>.glb` |
| face map | `blender -b -P tools/characters/facemap.py` (once, or when the body changes) | `tools/characters/data/facemap_<m\|f>.npz`, `game/assets/humans/landmarks_<m\|f>.json` |
| faces | `python -I tools/characters/faces.py` | `tex/face_<id>_<m\|f>.png`, `faces.json` |
| import | `./gd import` | Godot's cache |
| clips | `./gd run -- --no-ui --no-save --test=res://../tools/characters/gen_anims.gd` | `anims_m.res`, `anims_f.res` |
| tests | `./gd run -- --no-ui --no-save --test=res://tests/h0_humans.gd` and `--test=res://tests/c1_clothes.gd` | `[test] PASS` |
| pictures | `./gd shot 95 -- --no-ui --no-save --test=res://tests/c1_shot.gd --scene=presets\|view\|faces\|hairs\|accs\|poses\|motion\|game` (see the header of `c1_shot.gd`), then `tools/characters/contact.py` | `shot_*.png` (git-ignored) |

Order matters: textures, meshes, face map, faces, import, clips. Two builds of the garments give the same shapes but not the same bytes (Blender's exporter orders vertices by hash), so only commit regenerated glb files when a spec or the generator changed. The `Cannot read ... _png.png` lines Blender prints are the pack's missing normal maps; the
scripts never use the pack's materials, they make their own textures, so they are harmless. A garment-only change needs only
`build_humans.py -- --garments-only`, `./gd import`.

## 2. Files (all under `game/assets/humans/`)

| File | Content | Owner |
|---|---|---|
| `body_m.glb`, `body_f.glb` | skeleton, body in `body_lod0..2` (surfaces `reg_<region>`), `eyes_lod0/1`, `brows_lod0/1`, morph target `plain` | **C3** (rig, clips) with C1 reading it |
| `anims_m.res`, `anims_f.res` | the 85 clips, tracks `Rig/Skeleton3D:<bone>`, retargeted to each body | **C3** |
| `garments/<id>_<m\|f>.glb`, `garments.json` | generated garments, one glb per body | **C1** (specs in `tools/characters/garments/<id>.json`) |
| `hair_<style>_<m\|f>.glb`, `catalog.json` | hair on the Head bone; `catalog.json` maps wardrobe catalogue ids to a style per sex | **C1** |
| `tex/` | skin detail, normal, roughness; eyes; hair maps | **C1** (new skins, faces) |
| `points_<m\|f>.json` | positions of the attachment points (information only) | generated |
| undead files (`undead_*`, see section 8) | - | **C2** |

Code: `game/humans/human_char.gd` (the character class), `game/humans/human_look.gd` (skin, eye and hair materials). Shared by all: C1 does not
edit `human_char.gd` except to add slots, C3 owns the `STATES`, `AIM_WEIGHTS`, clip names in it and `Avatar`'s human branches
(`_human`), C2 owns everything under its own `undead_*` names. `tools/characters/build_humans.py`/`humanlib.py` (body split, plain shape,
points) belong to whoever changes the bodies: tell the others first.

## 3. The character

`CharBuilder.build(outfit, lod, with_anim)` sends outfit bodies **7 (Man)** and **8 (Woman)** to `HumanChar.build`. The outfit format is
unchanged (`Wardrobe.BODY_NAMES` has two more names). The node:

```
Character (Node3D, faces -Z, scale = slider size * 0.989)      meta: human, sex, tris
  Rig (turned PI, y = 9.5 mm so the soles touch the floor)
    Skeleton3D   65 Quaternius bones + handslot_l/r + wp_<point> (79 bones)
      Body       ONE MeshInstance3D: surfaces skin, cloth, eyes, hair, brows; blend shape "plain"
      handslot_l, handslot_r   BoneAttachment3D
  AnimationPlayer             library "" = anims_<sex>.res
```

* **Height.** Man 1.80 m (matches the 1.8 m capsule), woman 1.75 m. First-person eye height of the capsule is `h - 0.18`; the model's own eyes
  are 1.68 m, nothing of it is drawn in first person.
* **Facing.** `Character` faces -Z. `Avatar` does not turn human models (`_human`); the classic bodies still get `rotation.y = PI`.
* **Sliders** (`Outfit.sliders`, 0.9..1.1): height and width scale the node, head scales the Head bone, **shoulders = build** (1.1 muscular as
  the pack made it, 0.9 plain; the default 1.0 is halfway). Legs: not used for humans.
* **Skin tone** = role colour 0 (palette 0..11, twelve natural tones) through one shader colour (`HumanLook.skin`); the texture is a neutral
  multiplier map. The painted underwear of the pack is replaced by skin in `textures.py`, but it is never meant to be seen: see section 4.
* **Plain build.** `plain` morph (arms, legs, chest and waist scaled, muscle relief of the normal map lowered by up to 55 %). Made in
  `humanlib.PLAIN`; garments get the same morph automatically, they are derived from the body.
* **Hand and tools.** `handslot_r` is oriented as `Avatar` expects (+Y along the barrel, -Z up) when the hand holds the pistol-aim pose, for
  every weapon and tool; worked out in `HumanChar._fix_hand_slots` from the clip `Pistol_Aim_Neutral`. Weapon scale for humans is 0.2.
* **Aim pitch** is applied by `Avatar.AimModifier` on `spine_01, spine_02, spine_03, neck_01, Head` with `HumanChar.AIM_WEIGHTS`.
* **Detail levels** (`lod` 0 near, 1 mid, 2 far) are three real meshes. `Avatar` passes 0/1/2 for humans (12 m and 35 m, `WardrobeHub.detail_for`).

## 4. How nobody is undressed and nothing clips

The body is cut into ten **regions**, one surface each in `body_lod*`: `head, neck, torso_u (chest, shoulders, upper back), torso_l (belly, hips,
backside), arm_u (both upper arms), arm_l (forearms), hand (hands and fingers), thigh, calf, foot`. A face belongs to the region with the most
bone weight; borders at the waist, neck, head, elbows, knees and ankles are cut on straight planes (LOD 0).

A garment is made from the surface of the body (section 5) and comes with **hide planes** in `garments.json` (`hide.<m|f>.<region>`: a list of cells,
each a list of planes `[nx, ny, nz, d]`, inside when `n.p + d >= 0`). `HumanChar._skin_arrays` leaves out every body triangle whose three corners lie
inside one cell of a worn garment, so nothing of the body pokes through and the underwear of the pack never shows; at every opening of a loose garment
(sleeve ends, hems, neck) a margin keeps a band of skin drawn, so the arm is there inside a wide sleeve. `HumanChar.worn` guarantees a garment in
`top`, `bottom` and `shoes`: an outfit that names none of ours gets `top_tee`, `bot_work`, `shoe_trainers` (`HumanChar.DEFAULTS`).

**Layers.** `HumanChar.LAYER` ranks the slots (bottom 1, top 2, shoes and gloves 3, outerwear 4). A garment loses the triangles that lie inside the
volume (`vol` in the manifest: the cells of the higher garment inside the box of its cloth) of every garment of a higher layer: a jumper under a
lab coat, trousers tucked into boots, a sleeve under a glove cuff are not drawn there. Specs keep this honest by easing: bottoms 1 to 3 cm, tops 2 to 4 cm,
outerwear 4 to 6 cm off the skin at the trunk.

## 5. Making and registering a garment (C1)

A garment is one JSON file in `tools/characters/garments/`; `garmentlib.py` makes it for both bodies and three levels of detail. Example (a hoodie, shortened):

```json
{"id": "top_hoodie", "name": "Hoodie", "slot": "top", "palette": ["main", "second", "trim"],
 "cover": [{"region": ["torso_u", "neck"], "cut": {"ref": "neck_01", "axis": "tilt", "slope": 0.3, "d": 0.03, "keep": "below"}},
           {"region": ["torso_l", "thigh"], "cut": {"ref": "pelvis", "axis": "z", "d": -0.05, "keep": "above"}},
           {"region": "arm_u"}, {"region": "arm_l", "cut": {"ref": "lowerarm", "axis": "bone", "at": 0.94, "keep": "prox"}}],
 "ease": {"default": 0.028, "torso_u": 0.03, "torso_l": 0.034, "thigh": 0.04, "arm_u": 0.03, "arm_l": 0.026},
 "round": {"arm_u": 0.5, "arm_l": 0.4}, "smooth": 18, "min_gap": 0.012, "wsmooth": 4,
 "bands": {"arm": {"len": 0.045, "ease": 0.011, "role": "trim", "fade": 0.03}, "waist": {"len": 0.05, "ease": 0.03, "role": "trim"}},
 "collar": {"type": "hood", "h": 0.05, "back_h": 0.1, "back_out": 0.06, "back_drop": 0.14, "role": "main"},
 "patches": [{"ref": "pelvis", "dz": 0.11, "w": 0.24, "h": 0.12, "rise": 0.006, "role": "second", "face": "front", "abs_x": true, "chamfer": 0.03}],
 "folds": {"drape": 0.0026, "noise": 0.0016, "creases": [{"bone": "lowerarm", "bend": [0, -1, 0], "amp": 0.006, "width": 0.08}]},
 "hide_margin": {"arm": 0.05, "waist": 0.03}, "roles": {"torso_u": "main", "arm_u": "main"}, "rules": []}
```
   * `id`: the **wardrobe catalogue id** (`top_hoodie`, `bot_jeans`, `shoe_boots`, `out_labcoat`, `glove_work`); it is worn when an outfit asks for that
     piece. `slot`: `top, bottom, shoes, gloves, outerwear`. All 26 built-in clothes of docs/WARDROBE.md exist.
   * `cover`: the body faces the cloth is made of, by region (a name or a list). Every open edge **must** come from a `cut`, a plane relative to a bone:
     `axis: z` (a height from the bone's head), `bone` (a fraction `at` of the bone, `keep: prox|dist`), `x_abs` (armholes), `tilt` (necklines, lower at the front).
     Sided bones (`upperarm` = both) make one plane per side. Then hems, sleeve ends and trouser ends are exact planes and the loop is flattened onto them.
     `exclude_bones`, `keep_faces` (sandals) and `hole` select inside a region. The pack's body regions are noisy at LOD 0.5, so small holes are closed automatically.
   * `ease`: how far the cloth stands off the skin, per region; `round` (0..1) makes limbs round tubes around the bone (loose legs), `flare` grows the ease along a
     bone, `smooth` relaxes the cloth, `keep` (0.75) is the least share of the ease left after smoothing, `min_gap` the least distance from the skin.
   * `bands`: what the last `len` metres at an open edge (`arm` sleeve end or wrist, `waist`, `neck`, `leg`, `hem`, `fingers`) look like: another ease (a rib cuff,
     a waistband) and another colour region. The colour edge is cut into the finished cloth on a plane parallel to the hem, so it is straight.
   * `collar` (`stand`, `fold`, `hood`), `skirt` (lofted from the lowest waist loop), `patches` (raised, crisp-edged rectangles: pockets, plackets, knee pads, straps;
     `face: front|back|side|top`), `slices` (extra cuts only for straight colour edges: stripes, soles), `shoe` (sole ledge and toe box), `folds` (hanging folds,
     noise, creases at elbow and knee).
   * `wsmooth`: iterations that smooth the skin weights over the cloth (copied from the body first), so loose cloth does not tear at the joints.
   * Colours: three **regions** `main, second, trim` (the three region colours of the wardrobe item, patterns apply to the pattern part of the cloth). `palette` says
     which wardrobe **role** region 0, 1, 2 takes when the outfit gives no colour; `roles` sets the region per body region, `rules` refine per face
     (`below_z`/`above_z` of the finished cloth, `x_abs_above/below`, `front`, `near_edge`, `region`).
2. `tools/characters/build.sh` (Blender in the background, then `./gd import`). This writes `garments/<id>_m.glb`, `_f.glb` and the manifest entry.
   **That is the whole registration**; nothing else lists garments.
3. `./gd run -- --no-ui --no-save --test=res://tests/c1_clothes.gd` and `h0_humans.gd` must still pass.

**Hair** (`hairlib.py`): ten styles, `hair_<style>_<m|f>.glb` with `lod0..2` and the hat variants `lod0h..2h`; `catalog.json` maps the wardrobe's ids to them. The pack's
caps and cuts are the base (crop, bob from the long cut, long, buns); afro, curls, swept, bun, ponytail, braids and buzz are made from the cap (inflated,
bumped, with a sphere or tubes added). `HumanChar.build` uses the hat variant whenever an accessory sits on `head_top`: nothing of the hair rises above the head
then, so a hat sits on every style. To add a style: a recipe function in `hairlib.RECIPES`, a line in `hairlib.STYLES`, the id in `catalog.json`.

**Faces** (`faces.py`, `facemap.py`): `face_neutral, face_wry, face_tired, face_grin, face_stern, face_scarred` for both bodies. `FACES` in `faces.py` is the definition:
warp handles (a landmark of the face, an offset, a radius, a pull; mirrored with `m`) that `HumanChar._warp` applies to head, neck, eyes, brows, hair and beard when it builds the
character (cached); an overlay painted from the 3D head map (stubble, freckles, eye bags, forehead lines, crow's feet, nasolabial lines, blush, lips, scar), laid over the skin by the skin shader
(`HumanLook.SKIN_SHADER`, `face_over`); the iris colour (`HumanLook.eyes`); the brow thickness; and the pack's beard for the stern man.

**Accessories**: the wardrobe's rigid items were made for larger heads. `fit.json` gives, per attachment point and per item, a scale about the point and an offset in the item's
frame (`HumanChar._fit`); the test measures hats, glasses, headphones, pack and belt on both bodies.

**Presets**: `presets.json` holds eight ready outfits (men and women) in the format of the catalogue's own; `WardrobeSource.presets()` lists them after the classic ones,
`HumanChar.shuffle(rng)` picks one with random skin and hair for bots.

## 6. Budgets

| Item | Near (lod 0) | Mid (1) | Far (2) |
|---|---|---|---|
| Body, all regions | 13,700 | 3,300 | 700 |
| Dressed character, at most (`HumanChar.BUDGET`, enforced) | 20,000 | 5,000 | 1,300 |
| Default dressed character (measured) | 16,800 (man) / 17,300 (woman) | 3,800 | 900 |
| One garment | 1,000 to 5,400 | 190 to 1,400 | 35 to 270 |
| Eyes + brows | 768 + 984 / 1,480 | 100 + 160 | none |
| Hair | 740 to 3,300 | 320 | 110 |

`HumanChar._plan` counts the triangles of what will be drawn and, while a character is over the budget of its level, draws one part one level lower, the biggest saving first
(brows, then garments, then hair). The test builds 60 random outfits and the heaviest possible one at three levels. Garments are made from thinned copies of the body
(`humanlib.GARMENT_BASE_TRIS`: 6,800 / 2,300 / 400 triangles, welded first: the pack splits vertices at UV seams and decimation would tear them). Textures: 1024 x 1024
for skin detail, normal and hair (roughness 512, eyes 256), imported VRAM-compressed with mipmaps (`.import` files are committed); the face overlays are about 250 x 300.
No texture per garment (garments are vertex coloured and patterned in the shader). The whole `assets/humans` folder is about 30 MB (the garments 15 MB, the textures 6.5 MB).
Build time of one character in game: 70 to 140 ms near, 15 to 40 ms mid and far (first build of a look; cached parts afterwards).

## 7. Animation (C3)

* Source clips: UAL1 (42) + UAL2 (42) + `A_TPose` = 85. `gen_anims.gd` retargets each to the body (world rotation of every bone relative to the
  pack's rest pose is applied on the body's rest pose; pelvis height scaled to the body's legs), resamples at 30 fps, thins the keys and compresses:
  about 0.7 MB per body. Loops follow the pack (`*_Loop`) plus `FORCE_LOOP` in the script.
* **`game/humans/human_motion.gd` (`HumanMotion`) owns everything that moves a human in `Avatar`** (one instance per model; `HumanChar.STATES` is no
  longer used by the avatar). It builds its own `AnimationTree`, which `Avatar` advances by hand (`Avatar._update_human`: `reset_bone_poses`,
  `tree.advance`, `Pose.apply`). No `SkeletonModifier3D` is used: it was never called in manual mode and its result was not visible.
  * **Gait.** A blend space over the signed ground speed with the planted-foot speed of each clip (`SPEEDS`, measured by
    `tools/characters/measure_stride.gd`: walk 1.02, jog 6.19, sprint 9.25, crouch walk 0.75 m/s for the man). `HumanMotion.gait_params` picks position
    and time scale so the planted foot moves at the body's speed: walk up to 1.7x, jog 0.6 to 1.3x, sprint from 6.5 to 8 m/s. 1.7 to 3.7 m/s is the one
    band where walk and jog are blended and feet slide (the woman more than the man); the game's own speeds (crouch 2.5, walk 5, sprint 8) are outside it.
  * **Directions.** The legs only walk forward or backward (backward = the same clips played backwards). Strafing and diagonals turn the HIPS to the
    direction of travel (`model.rotation.y = twist`, up to 90 degrees) and the spine counter-turns (`Pose.counter`, spread over spine, neck and head) so
    chest and head keep facing the view. Hips and view are separate: standing, the hips stay until the view is 50 degrees away and then turn on the spot
    (no stepping clip exists; the feet pivot).
  * **`Pose`** (after the clips): torso twist, aim pitch (`PITCH_W`), lean into turns (view yaw rate times speed), hit flinch by direction, flying bend,
    left hand IK on the weapon (`Avatar.GRIP_LEFT`, a point in the frame of `handslot_r`; fingers curled), right arm gestures (wave, point) by two-bone IK.
  * **States** (`STATE_ORDER`): gait, crouch, air, sit, drive, dead, swim, fly (noclip), slide (crouched above 5 m/s), surf, emote, lie (beds and the Lie down emote), climb (ladders and ropes, hands and feet by IK), mantle (ClimbUp_1m). Upper-body layers:
    aim (pistol pose) or carry (`F_CARRY`), shoot, reload, melee, throw, hit, interact. Whole-body one-shots: jump start, landing, roll, knock-back,
    getting up (spawn). Landing is chosen by the fall height of the feet (`last_land`): under 0.55 m none, up to 1.8 m soft (landing clip at 2.4x), above
    hard, above 3.6 m with speed a roll. Death picks one of four fall directions and a speed at random.
  * **Emotes** (`game/humans/emotes.gd`, the wheel on the period key, 15 ids): wave, point and cheer are IK gestures (one or both arms); yes, no, dance, fold arms, talk, phone, rail, chop, spell, sit on the ground and sit and talk are clips; Lie down is the first frame of LayToIdle.
    Sit on the ground is the chair clip lowered by 0.43 m: it reads as a squat, not a floor sit.
* **State on the network.** `PMsg` state flags are 32 bits (see game/docs/DESIGN.md, "The merge of G1, G2, G3 and P1"): swim 128, surf 1 << 13, carry 1 << 14, driver 1 << 15, emote id in bits 16-19, climb 1 << 20, lie 1 << 21, mantle 1 << 22.
  The server relays the client-reported bits in `PMsg.EXTRA_MASK` while the player lives. One-shots go through `PMsg.ACT` (95): client to server
  `[kind, arg]`, server to everybody else `[peer, kind, arg]`; `PlayerManager.local_act` plays it on the own body and sends it. Hits are announced by
  `Combat.damage` through `PlayerManager.announce_hit` with the octant the blow came from (bits 0-2), heavy (8) and head (16).
* **Update rate.** `Avatar._interval`: every frame within 4 m, 30 Hz to 8 m, 20 Hz beyond (near detail), 15 Hz mid, 8 Hz far; far skips the pose
  modifiers; the first update of each avatar is staggered at random.
* Tests: `tests/c3_motion.gd` (foot sliding measured in the world on both bodies, hips and chest, lean, states, one-shots, falls, remote player with
  25 % packet loss and jitter, the cost of 24 avatars), `tests/c3_net.sh dedicated|listen` (actor and observers over a real connection),
  pictures: `tests/c3_shot.gd` and `tools/characters/c3_sheet.py`.
* Missing in the packs and not done: a real turn-in-place and strafe clip (derived by the hip turn), a floor sit, a wave clip (IK), seat-specific poses
  and hands on a real wheel (the driving clip assumes a wheel), first-person arms (the view models are weapons only).

## 8. The undead (C2)

Done. Five kinds (`game/npc/undead_build.gd`: looks, variants, proportions; `npc_view.gd`: the client view) on the same bodies and skeleton.
* **Garments** `undead_tee, undead_shirt, undead_vest, undead_trousers, undead_shorts, undead_shoes, undead_jacket` (`garments/undead_*.json`).
  New spec keys: `tatter` (`borders`, `depth`, `holes`: torn hems and holes, level 0 only) and `bare` (regions whose skin stays drawn under the cloth at
  level 0, so holes show skin; read by `HumanChar.build` from `garments.json`). Mid and far levels are whole cloth.
* **Look**: `HumanChar.build` takes `o.skin_tone` (a Color) and `o.look == "undead"` (`humans/undead_look.gd`: skin map with tired eyes and mottling,
  dull eyes). Textures: `python -I tools/characters/undead_textures.py` (after `textures.py`).
* **Clips**: `./gd run -- --no-ui --no-save --test=res://../tools/characters/gen_undead_anims.gd` writes `undead_anims_<m|f>.res` (`<kind>_idle walk run windup
  attack hit death rise`, climber also `climb`). Each walk/run clip carries the meta `speed` (m/s at model scale 1 at which its feet fit the ground).
  `game/npc/undead_rig.gd` has the pose maths (world rotations, two-bone limbs, ground contact). `tools/characters/undead_rm.gd` prints the packs' own
  root-motion speeds, `undead_probe.gd` the measured foot speeds, `undead_uv.gd` the face coordinates.
* Tests: `tests/c2_undead.gd` (budgets, size against hit boxes, speeds, views), `tests/c2_shot.gd` (pictures), `tests/c2_perf.gd`, `tests/c2_mode_shot.gd`.

## 9. Known weak points

* Cloth is a shell around the body, not a simulation: wide skirts and coat tails (`bot_skirt`, `out_labcoat`) are weighted half to the pelvis and half to the thighs and
  show the legs through them in a deep squat or a sit with the knees up; loose trousers do not bunch at the knee in motion (creases are baked into the shape).
* Colour edges on the finished cloth are straight, but the cloth under a rib cuff or a waistband that is tighter than what lies under it (a bomber hem over a jersey) still shows
  teeth of the layer below; keep outerwear bands at 5 cm ease or more.
* Sleeveless garments (`top_vest`, `out_hivis`): the skin of the upper arm next to the armhole is partly missing in some poses (hide planes there are wider than the cloth); seen on the Wasteland preset.
* Gloves cover the whole hand region without fingers separated; a fist and a pistol grip are fine, a spread hand shows webbed fingers (the pack's own skinning of the hand).
* The sandals are a sole and three straps cut from the foot surface, the toes stay bare (so their skin is drawn); laces and tongues of shoes are not modelled.
* Hair is rigged to the Head bone only (like the pack's): long hair and the ponytail do not swing, and the long cut touches the shoulders in a deep nod.
* The faces differ by shape, colour and overlay, not by expression: the mouth stays closed and the eyes cannot blink or look around (the body has no face rig).
* The wardrobe's hats were made for the KayKit heads: `fit.json` scales them; the welding mask hides the whole face by design.
* Garments are not bit-reproducible: two builds give the same shapes with a different vertex order.
* Strafing and walking backwards reuse the forward clips (C3).

* The default tee and trousers are fitted and look like sportswear; sleeves end at the elbow (a region border). Loose garments need
  a real second layer (`thickness` up, `smooth` up helps a little).
* Open edges of garments follow body triangles at LOD 1 and 2 (jagged, only seen from afar); LOD 0 borders are straight except the sleeve
  and ankle loops, where tiny specks can show at joints.
* Shoes are a shell on the foot region: they look like slippers; the boots/trainers of the catalogue need real shapes.
* The hands hold a fist or a pistol grip in many clips; fingers are 25 % of the near triangles (3,000+).
* Strafing and walking backwards reuse the forward clips (hips turned, see section 7); the walk-jog band slides.
* Female bodies use the 5-UV-set mesh of the pack; only UV 0 is used.


## 10. Review round (agent/humans, December 2026): what changed and what is still weak

Fixed and measured:
* **Forearms were invisible under every garment with sleeves**: the hide cell of the left arm had no side plane and swallowed the whole right arm too (`garmentlib._hide_planes` now adds the half-space of the side). Vests are cut at the shoulder on the torso (no arm flaps); patches are painted on (extruded ones broke into shards); stripes use the weighted distance along all bones of a vertex; bands end on straight planes; a garment under another sinks 4.5 mm per layer into it. Default trousers lost their knee patches.
* **Bodies**: stronger `plain` morph, the default slider (1.0) is now 85 % plain, presets carry their own sliders (`presets.json` `sliders`).
* **Everybody wears a human preset**: `WardrobeHub.default_look(peer)` for players without a look, hidden players and replays (`c1_clothes` checks it). The classic KayKit characters are only drawn when somebody picks one in the wardrobe.
* **Gait**: `Gait_0..Gait_11` (walk to jog) and `Gait_12`... are one-second phase-aligned clips baked by `gen_anims.gd`; the blend space of clips of different length drifted out of phase (feet slid 60 to 90 cm per step between 1.7 and 3.7 m/s). `tests/h0_slide.gd` measures slide in cm per step per contact: 0.2 to 3 cm from 1 m/s to sprint, forward, backward, sideways; 4 to 11 cm crouching; a creep of 0.6 m/s still slides (blend with the idle). Backward and sideways walking are still the forward clips (reversed / hips turned), judged in 12-frame sequences only.
* Surf and fly have their own clips (`gen_pose_clips.gd`), 13 emotes, the seated driver sinks per vehicle (`VehicleManager.seat_drop_for`: head under the hull top).
* **Undead**: heads up, runner crouch, climber reaching with the pack on the lower back, washed-out cloth, sizes against the capsules (`c2_undead` checks body radius and near budget). The crawler's body (0.45 m) is still wider than its 0.30 m capsule: the server box was not changed.
* **Remote players** are eased against stalls (`remote_player.gd`): the 20 m/s displayed-speed outlier of `c_run.sh move` is extrapolate-and-snap under load and happens on main as well (4 of 4 runs there).

Frame time, 60 undead in view, vsync off, same machine and load (`c2_perf.gd`): main (KayKit) 6.9 to 7.8 ms, humans 3.3 to 3.9 ms; triangles drawn 0.66 M against 1.08 M; static memory 309 MB against 250 MB; video memory 169 against 173 MB; creating the 60 views 0.47 s against 1.8 to 2.2 s (first build of every template); `assets/humans` 34 MB against the 19 MB of removed KayKit models (+15 MB download).

Still weak: no first-person arms (the view models are weapons only and the hands have no grip points; not attempted); vehicles have no steering wheel or seat, so the hands hold an imaginary wheel; faces differ only slightly; thin wire-like slivers at vest necklines and sleeve rings; the woman's vest armhole is asymmetric; undead faces are readable but not expressive; the far budget of humans was raised to 1,300 triangles; merge history still holds commit 700d1c2 (conflict markers): squash when merging; a0/a_maps (surf_light), b_tools, core_smoke fail identically on main when run bare, they need their own arguments.

## 11. Garment repair round (agent/H4, December 2026)

Causes found and fixed in the generator, not in the pictures:
* **Garments were drawn one level of detail lower than asked** (`HumanChar._plan` counted every garment whole, before the part under another garment is cut away, so most
  presets looked over budget and the biggest garments were demoted to level 1: jagged colour edges, no plackets, torn necklines). `_plan` now counts what is drawn
  (`_gtris(id, sex, lod, over)`); `HumanChar.build` stores the plan in the meta `plan`.
* **Layers**: the cloth under a garment of a higher layer is cut on the planes of that garment's cells (`game/humans/garment_clip.gd`, `GarmentClip.remove_inside`): a triangle that
  crosses a plane is split there, so a jumper ends exactly on the hem line of the coat over it (levels 0 and 1; level 2 keeps whole triangles to stay inside its budget).
  The cells (`vol` in `garments.json`) no longer carry the margin of the skin cells, and their box is per side (the box of a glove covered both hands and the chest between them:
  the Scavenger's vest lost a band across the chest).
* **Open edges**: the lip is a lining that runs back inside the cloth. On tubes (`arm`, `leg`, `fingers` loops) it follows the cloth one ring in and is kept inside the circle
  of the hem; elsewhere it is 9 mm (`lip` in a spec). It is shaded as if facing down (inside of a hem). Single-sided cloth has no inside: of a boot only the near wall was
  seen, and the far rim hung in the air like a wire ring. The hem's offset from the skin is smoothed along the loop (`hem_smooth`), spikes of rings that follow region
  borders are flattened (`_flatten_outliers`).
* **Closed shoes** get a toe cap (`_toe_cap`: every 6 mm slice in front of the ball becomes a rounded box, a blunt tip) and the sole line is cut after the shape, so it is straight. `"cap": false` in the
  `shoe` block keeps the toes (sandals). Shoes smooth their weights (`wsmooth` 6): the toe bumps stretched in the swim pose otherwise.
* **Skirts** hang from one ring around both legs when the hem plane lies below the crotch and cuts the two thighs apart (`_skirt_ring`: convex hull of the loops). The lab coat's skirt
  used one leg's loop only and swung to one side.
* **Looseness**: `relax` (iterations) builds the cloth from a low-passed copy of the skin (Taubin smoothing), so coats and trousers do not follow every muscle; the minimum gap from the real skin holds.
  Work trousers, jeans, cargo and the four coats use it; trousers got 1 cm more ease and rounder legs.
* Vest: shoulder straps (the cover now includes `arm_u` inside the armhole plane) and a crew neck with a rib. Cargo pockets are painted on (the extruded flaps showed white edges).
* Mid level: colour bands are cut on the hem planes at level 1 too (`slices_lod1` in a spec does the same for stripes: the hi-vis vest); the thinned body the mid level is made from has 1,950 triangles (was 2,300) to pay for it.
* Tools: `GARMENTS=id,id tools/characters/build_humans.py --garments-only` builds only those garments; `game/tests/h4_shot.gd` renders any preset from any camera in any clip
  (`--presets --clip --t --rot --views="cam;at;fov|..." --rest --plain=0 --drop= --c_<slot>=`), `h4_probe.gd` prints glb vertices near a point.

Still weak after this round: the hi-vis vest stretches into ribbons in a deep crouch (bone weights of its hem and back; the old glb does the same), sleeve and glove cuffs of
the work shirt keep a small dark flap at the extreme points of the hem, shirts under vests show a wavy hem, lab coat and bomber still show the muscles of the bodybuilder body at the shoulders,
the sandals' straps are jagged pieces, and the toe caps are a little wide (they follow the width of the splayed toes of the pack's foot).

## 12. Second garment repair round (agent/H4, December 2026)

What the review found and what the generator does now (all in `garmentlib.py` and the specs; no generated file was touched by hand):
* **Closed shoes are new geometry** (`_shoe_loft`): the body's foot (with its toes) is no longer copied. The foot piece is a loft of cross-sections along the foot (plan and height profile
  from the skin, smoothed; rounded toe cap and heel; sole wall and ledge as exact faces coloured `sole_role`, a flat sole), closed at both ends. The shaft (the calf part of the shell) is carried down onto
  the surface of the piece (the bottom ring is low-passed and dropped to the piece: a seam inside it) and the lower shaft is smoothed (Taubin). `toe_role` / `toe_len` colour the toe cap as a straight band.
  `"sandal": true` in the `shoe` block makes a thin sole slab and arched straps (`strap_ys`, `strap_w`) instead. Level 2 keeps the old shell. Tools: `SHOEDBG=1` prints the profile.
* **Inside of boots**: single-sided cloth showed the ground through the far wall of a boot top ("white wire ring"). `inner_shell: true` adds a second skin (inset 4 mm, reversed, dark) in the top
  `inner_h` (13 cm) of the shaft. Other open edges keep the lip; planar hems (all cut planes) get one uniform lip (same depth and lean along the loop, `lip_depth`), cached vertices (no cracks), `lip_off` skips a loop label (armholes of vests).
* **Hems**: every closed loop is smoothed along itself (Taubin, 14 iterations, at most 2 cm, three fading rings of cloth follow: `_regularize_hems`, `hem_iters`, `no_regularize`) and the skin weights of a hem are smoothed along the
  hem before the lip is made (`_smooth_hem_weights`, `hem_wsmooth`): a hem followed the noisy weights of the body and was wavy in every pose.
* **Collars and necklines**: `fold` collars flared 3 cm out and stood up at the shoulders like wings; flare, back_out and heights are about a third now. The lip of a collar is shaded dark and even (no light-dark ticks).
  The hi-vis vest has the cut of the plain vest (straps, crew neck), no horns at the shoulders.
* **Looseness**: `relax` (Taubin iterations of the skin the cloth is made from) is 70 to 90 for tops and coats and 40 for trousers, `keep` is the least share of the ease left above the real skin (0.3 to 0.5 for
  tops and coats: they bridge pectorals and abs; 0.8 for trousers: calves and thighs stay off the leg). The ease of trousers is 5 to 7 cm at thigh and calf, of coat sleeves 6 cm (jumper sleeves poked through).
* **Lab coat**: the hem is cut above the crotch (one loop), the skirt hangs from it (`ring_n`, `flare_pow`, weights: the centre follows both thighs, the sides their own thigh), patches are never painted on arm faces.
* Plaid of the Field trip preset is now wide bands (pattern coordinates around the limb are not smooth where the dominant bone changes: vertical stripes, checks and plaid show steps there).
* Budgets: shoes cost about 2,100 triangles (near) and 600 (mid); the mid thinned body is 1,700 triangles; `inner_h`, rows (`ny` 15) and skirt rings were chosen so that all eight presets and 60 random outfits stay at level 0 where they were.

Still weak: pectorals and shoulders of the bodybuilder body still show under tight tops (jersey, tee); shirts under vests and jumpers under bombers show wavy hems in idle poses (hip tilt); the thin shoulder straps of the hi-vis vest
have small sliver tears at the strap tip; the tail of the Rain preset's scarf (an accessory) lies on the chest like a flap; trainers' ankle cuffs have small dark flaps; a deep crouch still stretches the hi-vis hem.


## 13. Third garment repair round (agent/H4, December 2026)

Causes found and fixed in the generator (no generated file was touched by hand):
* **Long sleeves never had their cuffs**: `label_loop` called every loop beyond 0.78 of the hand's x plus 10 cm "fingers", and a sleeve that ends at the wrist (`at 0.94`: bomber, jumper, hoodie, boiler,
  rain jacket, lab coat) lies there. Their `arm` bands (rib colour, narrower ease) were never applied and the sleeve ended in a bell. A loop is now "fingers" only 5 cm beyond the wrist.
* **Material is drawn on both sides** (`CharLook.SHADER`, `cull_disabled`): cloth is single sheets, with back faces culled the far wall of a neckline, a sleeve or a boot was missing and the
  rim of the opening hung in the air like a wire ring. Closed meshes are not affected.
* **Linings**: sleeve ends, waists and trouser ends have no turned-in lining by default (`lip_off`, default `arm, waist, leg`; `fingers`, `neck`, `hem` keep it; undead keep all): the lining
  was seen as grey slivers standing off the cuff when the elbow bends and as a wire-like double line at waistbands. The direction of the lip is smoothed along the loop (no spikes at the
  corner of a neckline and an armhole), `_trim_ears` cuts one-point spikes off open edges.
* **Collars**: a rolled top edge (outer wall, round cap, lip, inside; `thick` 8 to 12 mm) instead of a flat ribbon, lower (`h` 11 to 30 mm). The work shirt, the flannel and both vests have no standing collar
  and are cut at the base of the neck (`torso_u` only: the neck region made a floating hoop); the hi-vis vest is closer to the body (ease 4 cm at the shoulders, no wings).
* **Rain jacket** has a skirt from one ring (like the lab coat) instead of two trouser-leg tubes that pinched into a star at the crotch; hems of the work shirt, hi-vis vest and boiler suit moved so
  that the layer below ends under the layer above and no hem crosses the crotch.
* The belt accessory is larger (`fit.json`, `waist_belt`) so it sits over a vest instead of its pouches poking through.
* Budgets: long-sleeve garments grew by about 90 triangles (cuff slices); collars and skirts of the lab coat, rain jacket, jumper and bomber have fewer segments so all eight presets stay at level 0
  (the fullest, Rainy day, is 19,575 of 20,000).

Still weak: coats (lab coat, rain jacket) balloon below the seat when sitting; the pectorals still show under tight tops; shirt hems under vests show a small wave in some poses; the vest's shoulder
tips curl up a little; pouches and badges of accessories are rigid and sit at fixed offsets.
