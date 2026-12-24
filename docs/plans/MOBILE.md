> DROPPED by the owner on 2026-12-23. Kept as a record only; nothing here is to be built.

# Phones and tablets: Android first, then iOS, on the same servers as desktop

Plan only. Nothing was built, run or measured. Code read on branch `agent/plans` (commit `02af2574`), web read on 2026-12-23.
Marks: **[code]** read in this repository, **[engine]** read in the Godot 4.8-stable source, **[web]** read on the linked page, **[assumed]** not checked.
Paths are under `game/` unless they start with another top folder.

## 1. Short answer

- Possible, and the network design helps: the server decides everything, scripts run only there, and the phone needs no special server.
- The first Android build will not start without one native library (the Forge) built for phones. Once it starts, it will not react to a finger, because the game takes "the mouse is captured" to mean "the player is playing", and Android refuses that capture after a finger touch.
- So the order is: library, input layer, touch controls, phone layout, then speed. Until steps 1 to 3 are done there is nothing to judge.
- Suggested first release: Android APK for friends, join and play, solo Sandbox, no video export, no Forge editor, no code editor on small phones.
- iOS reuses almost all of it, but needs a Mac, and in practice a paid Apple account to share it with anyone.

## 2. What works as it is

| Part | Why |
|---|---|
| Network messages | ENet over UDP on every platform; one schema-checked path (`core/net.gd`, `core/proto.gd`) **[code]**. No platform branch in it. |
| Cheating model | Shots, hits, speed and height are checked on the server (`combat/weapon_net.gd:80`, `player/server_player.gd:106`) **[code]**. A phone gets no extra trust. |
| BlockLua | Runs only on the server. This also fits Apple's rule against downloaded code (2.5.2), see section 9. |
| Graphics fallback | `gfx/safe_start.gd:31` already treats the renderers `mobile` and `gl_compatibility` as the lightest level: no SDFGI, SSAO, SSIL, volumetric fog **[code]**. None of SDFGI, SSAO, SSIL or volumetric fog exist in Godot's Mobile renderer ([docs](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html)) **[web]**. |
| Our screen-reading shaders | Water, underwater, tide mark and inverted text use screen or depth textures only; none asks for the normal/roughness buffer **[code]**. Mobile supports the first two **[web]**. |
| Saves, identity, outfits | All in `user://` (`core/config.gd:22`, `core/identity.gd:32`) **[code]**; writable on both systems **[assumed]**. |
| Interface | Containers in slots, 75 to 150 % size, gives way on short screens (`ui/screen.gd:418-433`), the hotbar shrinks (`ui/hotbar.gd:76`) **[code]**. |
| Actions | Movement and most tools go through InputMap actions; `player/extra_input.gd:4` was written so "a touch layer can press them later". Hold-or-toggle exists for crouch, sprint and grab **[code]**. |
| Scripted input | `local_controller.gd:40,260` accepts a whole input dictionary for tests **[code]**: a proven seam for a touch source. |
| Looks | `wardrobe/wardrobe.gd:94` turns on simple looks on phones **[code]**. |
| Made items | If a phone bakes an item differently, the server sends its own mesh (`forge/bake_sync.gd:3-9`) **[code]**. |
| No open ports | Join codes and relay (`connect/relay_*.gd`) **[code]**. Mobile networks will often need the relay (`docs/RELAY.md`, "Honest limits"). |

## 3. What blocks, most serious first

| # | Blocker | Evidence | Fix |
|---|---|---|---|
| B1 | **The Forge library exists only for Windows and Linux x86_64.** GDScript names its class as a type in 13 files under `forge/`, and `World` creates `ForgeManager`. Without the library those scripts should fail to load and take the world with them. | `addons/forge/forge.gdextension`, `core/world.gd:14,45` **[code]**; the failure itself **[assumed]** | Build it for Android arm64 (and x86_64 for the emulator). Our Zig 0.15.2 ships no Android C library **[code]**, so use the NDK: 29.0.14206865 is what Godot 4.8 names ([docs](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html)). NDK 28 and later align to 16 KB pages by default ([Android](https://developer.android.com/guide/practices/page-sizes)). |
| B2 | **"Mouse captured" means "playing"** in 68 lines of 43 files, among them walking (`local_controller.gd:261`), look (`:182`), tools (`tools_game/tool_handler.gd:41`), driving (`vehicles/vehicle_manager.gd:338`), aiming (`combat/weapons.gd:122`). | **[code]**. Android: `_mouse_update_mode` returns without changing anything when capture is not possible, and `canCapturePointer()` is false once the last tool was a finger **[engine]**. iOS: no mouse feature; setting the mode only prints a warning **[engine]** | One function, `PlayInput.live()`, set by `ui_root.gd` and used by all of them. On desktop it still equals the mouse state. `ui_root.gd:466` must also stop asking for the capture every frame on touch. |
| B3 | **No touch controls.** Only two previews read drags (`share/item_preview.gd:67`, `wardrobe/screen/preview.gd:99`). Look reads mouse motion only. | **[code]** | Section 4. Godot's default "emulate mouse from touch" must be off while playing, or any finger fires the held item **[assumed]**; it stays on in menus. |
| B4 | **Some keys are read directly or at `_input`** as key events: `ui_root.gd:393` takes only `InputEventKey`, so an action pressed by a button does not open chat, menu, scoreboard or spawn menu. Panels close on the Escape key only. | **[code]** | Route those through named functions the buttons can call; a visible Close button in every panel; Android's Back key does what Escape does. |
| B5 | **No Android or iOS export.** `export_presets.cfg` has four desktop presets; the templates folder has only Windows and Linux; no Android SDK was found in its usual place. | **[code]** and a look at the folders | Step 1. Textures need the ETC2/ASTC import setting; `project.godot` does not have it and 150 textures use GPU compression **[code]**. |
| B6 | **The app does not know it was put in the background.** Only the window's close request saves the world (`connect/services.gd:846`). | **[code]** | Save on pause. Expect the connection to end when a player answers a call for long; no player slot is kept for a return (none found in the code). Add "Rejoin" on the message box, and hold a seat for 60 s later. |
| B7 | **Videos cannot be rendered.** The game starts a second copy of itself and FFmpeg, through `cmd` or `nice` (`clips/clip_render.gd:65,143-155`, `clips/ffmpeg.gd:15-23`). iOS has no process start at all ([OS](https://docs.godotengine.org/en/stable/classes/class_os.html)) **[web]**. | **[code]** | Hide "Make a video" on phones. Saving and watching replays can stay. Let a player send the replay file to a PC. Do not ship FFmpeg on phones. |
| B8 | **LAN list.** The listener never asks for broadcast (`connect/lan_listener.gd:25-32`); on Android, Godot takes the Wi-Fi multicast lock only when broadcast is switched on **[engine]**. Some phones then drop the server's announcements **[assumed]**. | **[code]** | `set_broadcast_enabled(true)` in the listener, plus the multicast permission in the preset. |
| B9 | **Files.** "Open the folder" buttons use desktop calls (`share_builds/share_panel.gd:148`, `store_screen.gd:640`). | **[code]** | Phones: text codes and the clipboard (they already exist), later the system's share sheet and file picker. |
| B10 | **Windowed by default.** `settings_panel.gd:197` applies windowed mode; on Android that turns full screen off **[engine]**. | **[code]** | Phones: always full screen, setting hidden, landscape only, notch margin from the safe area. |

Not blockers, but do not forget: the AI bridge (`mcp/`) and UPnP stay off on phones; tips that exist only as mouse tooltips need a long press; nothing makes room for the on-screen keyboard; a player's identity key is lost with the app, so it needs an export and import (as a file with a warning, never as a text to paste to somebody).

## 4. Touch controls

### Rules
- Landscape. Thumbs own the two lower corners; everything to read moves up or to the middle.
- Every control is at least 9 mm. The arithmetic: a 6.1 inch phone is about 65 mm high. The game's height is 900 units (`project.godot`), so one unit is 0.07 mm at 100 % and 0.11 mm at 150 %. A 74 unit hotbar slot is 5 mm at 100 % and 8 mm at 150 %. **Phones start at 150 %, tablets at 115 %**, buttons are 90 units or more at 150 %, and the player can still choose 75 to 150 %.
- A finger belongs to one job from down to up: stick, look, or a button. A button finger that slides also turns the view, so one can shoot and aim with one thumb.
- No gesture is the only way to do something. No action needs three fingers.
- Reduced motion: buttons do not grow or slide. Vibration is a separate setting, short, off with reduced motion.
- Look: dark panels at 55 % opacity, thin light line, amber only for the pressed or armed one. Icons with a short word, no cartoon buttons.
- A settings page moves the two groups (left-handed swap), sets size, opacity, look speed, fixed or floating stick.
- A Bluetooth keyboard and mouse switches back to the desktop scheme. Gamepad comes later and also helps desktop.

### Fit with the slot system
The health bar and ammo now sit in the two lower corners (`ui/screen.gd:113-121`), where the thumbs go. Add a **phone profile to GameScreen**: two new slots, `touch_left` and `touch_right`, in the lower row; health moves above the hotbar's left half and ammo above its right half; the hint line shows one short sentence with the names of the touch buttons. As they are slots in the same containers they cannot overlap anything. Width check at 150 % on a 2400 x 1080 screen: 1333 units, minus 730 for the hotbar, leaves about 300 units (33 mm) per side. On narrower screens the hotbar already shrinks to 40 units, too small for a finger, so there it shows five slots and scrolls.

### Walking (always there)
```
+--------------------------------------------------------------------------------+
| [Menu] [Chat]          SANDBOX   12:40   objective           [Players] [Spawn] |
| toasts                                                               kill feed |
|                                                                                |
|                                    +                      (drag anywhere here  |
|                              Use: open door                      = look)       |
|  [Sprint]                                                                      |
|      ___                                                      [Use]    [Jump]  |
|     /   \                health 100            ammo 24 | 90                    |
|    |  o  |              hint: one short line                 [Alt]    [MAIN]   |
|     \___/        [1][2][3][4][5][6][7][8][9]                [Crouch]           |
+--------------------------------------------------------------------------------+
```
- Stick: floating inside its corner. Godot has a built-in `VirtualJoystick` with fixed, floating and following modes that presses InputMap actions ([4.8 docs](https://docs.godotengine.org/en/4.8/classes/class_virtualjoystick.html)). Push past the ring, or tap Sprint, to run; both use the existing toggle.
- MAIN is `primary`, Alt is `secondary`. Their icons and words change with the item, taken from the item's own hint.
- Use appears only when the crosshair has something to use. A long press is the existing hold-to-carry (`player/carry.gd`).
- Flying (Sandbox): Jump is up, Crouch is down, a Fly button sits next to Sprint.
- Driving: left thumb steers, right thumb Gas and Brake, small Horn, Lights and Leave.

### Building with blocks
```
|      ___                                    [Undo]    [Row on/off]    [Jump]   |
|     | o |       [grass][stone][glass][...]           [BREAK]         [PLACE]   |
```
- Default: aim with the crosshair, Place and Break buttons. Holding repeats, as now (`voxel/block_handler.gd:65`). Row = place a line while moving the view.
- Option "tap to build": tapping a block face places, holding breaks. The server's reach check stays the same (6.5 m), so it gives no advantage. It needs an aim ray from the finger instead of the screen centre.
- Props: Place, Place frozen, Turn (45 degrees), Snap (toggle).

### Physics tools
```
 physgun, nothing held                    physgun, prop held
|          [Thaw]          [Jump]  |     |  [Turn]   [Nearer] [Farther]  [Jump]  |
|                    [GRAB on/off] |     |  [Snap]        [FREEZE]     [LET GO]  |
```
- Grab is a toggle on touch (`toggle_grab` exists), so the thumb is free to move the view and the prop.
- Turn is a toggle: while on, dragging turns the prop and not the view (`carry.gd:consume_look` already does this for the mouse). Snap replaces Shift.
- Nearer and Farther replace the wheel (hold to repeat). Two-finger pinch does the same, as an extra.
- Gravity gun: Punt, Pull/Drop. Weld, rope, axis: Pick point, Cancel; a line says "1 of 2". Remover: Remove, Remove joints. Paint: Paint, Clear, colour strip. Thruster: Place, and a Fire button that is held.

### Guns
```
|                                                       [Aim on/off]   [Jump]    |
|      ___                                    [Reload]                           |
|     | o |                                   [Crouch]              (  FIRE  )   |
```
- FIRE is held for automatic guns and turns the view while held. Aim is a toggle; only the rifle and marksman have it (`data/weapons.json`).
- Grenade: hold shows the arc only if desktop gets the same picture; otherwise a tap throws, as now.
- No automatic fire in the first version. It decides fights for the player and annoys the others.

## 5. Modes and editors on a phone

"Good" means playable against desktop players without feeling cheated; this is judged from the rules, not from a test.

| Mode | Phone | Note |
|---|---|---|
| Sandbox | Good | Start mode of the phone version |
| Sky Stack, Build Telephone, Barricade, Flood | Good | Slow aiming, building; Telephone needs typing |
| Prop Hunt, Hide and Seek, Turncoat | Good | Many short messages: check the text size |
| Time Loop, Heist Night, Last Stand, Deadlands | Good to fair | Against the game or slow fights; crowds are the speed risk |
| Races (Circuit, Downhill, Relay) | Good | Steering by stick; building the car is fair on a tablet |
| Robot League | Fair | Watching and entering a saved robot is fine; programming is not |
| Millrace | Fair | Long sessions, dense panels: tablet |
| King of the Hill, Fort Wars | Fair | Mixed teams are fine; aiming is the weak part |
| Brawl, Gun Game, Last Zone | Poor against mice | Offer "touch players only" rounds; Last Zone is also the largest map |
| Slipstream | Poor | Needs exact view and strafe together. Keep it playable, times on a separate touch table |

| Editor | Phone | Tablet |
|---|---|---|
| Spawn menu, wardrobe, colours, blueprints, item codes | Yes, first version | Yes |
| Gadget panels, setting numbers, wiring | Yes; wiring as a two-step list | Yes |
| Block coding (planned, see `TODO.md`) | The best way to script on a phone: design its blocks 48 units or taller from the start | Yes |
| BlockLua text editor | Read, small fixes, paste. A row above the keyboard with `( ) [ ] = " . end` and undo | Yes |
| Forge | View and wear only at first | Later: the touch rules are in `docs/MODELER.md`, "Touch (later)". `forge_editor.gd` takes mouse events only |
| Clip editor | Watch and trim later, no video | The same |
| Slipstream course editor, Game Master board | No | Later |

## 6. Fair cross-play

1. **One pool, honest labels.** The client says "touch" or "mouse"; the player list and scoreboard show a small icon. It is only what the client claims, so it is for information, never for rights.
2. **Server settings** (host and `server.cfg`): `touch_players = allow / separate teams / refuse`, `touch_aim_help = off / slow / on`, default `slow`. Shown in the server list.
3. **Aim help, touch only.** `slow`: the view turns up to 40 % slower while the crosshair is near a visible enemy. `on`: also up to 2 degrees a second of pull, only while the player's own finger moves the view. Never through walls, never at a disguised or hidden player (it would give them away in Prop Hunt and Turncoat), never on anything that is not already drawn. It runs on the client and changes only where the view points; the server's hit check stays the same for all. A dishonest PC client can claim to be touch, but such a client could already aim for its owner, so nothing new is lost.
4. **Lag.** The server rewinds at most 0.25 s, of which 0.1 s is the drawing delay (`weapon_net.gd:102`, `player/remote_player.gd:4`) **[code]**. So up to 150 ms of ping is covered. Phones on mobile data will pass that at times. Do not raise it (the others would be hit behind walls); show the ping instead.
5. **Teams.** Automatic teams spread touch players evenly. Records of races and Slipstream carry the input kind.
6. **No advantage by low graphics.** Fog, grass and night must hide the same things. Low has no detail grass (`gfx/quality.gd`), so grass must never be cover.
7. **Chat.** Quick phrases and pings for people who cannot type during a fight. Block a player's chat for yourself: searching the moderation file found reports, vote kick and a server chat switch, but no personal block. The stores ask for one.

## 7. Version matching

How it is: the server compares `Proto.VERSION` (5) and a hash of prop ids and block keys, and refuses with a clear sentence (`core/game.gd:163-169`) **[code]**. The LAN list hides servers of another version (`ui/server_browser.gd:121`).

Gaps and changes:
- The hash covers names only (`core/registry.gd:103`). Two builds with different weapon numbers join each other and then disagree. Hash the contents of `data/*.json` too.
- Phones update late: store review takes days, and a store offers one version. So: **a release is made on all platforms from one commit**, and the desktop download keeps the previous version for two weeks.
- Show servers of another version greyed, with "needs version 0.5", instead of hiding them.
- Separate "must match" from "nice to match": raise `Proto.VERSION` only when messages change, and say so in the release checklist.
- Send platform and input kind in HELLO. Its fields are fixed (`game.gd:46`), so this raises the version once; do it together with other message changes.
- Check on a real phone that the hash comes out the same on ARM, and that Slipstream runs replay equally: the server accepts a difference of one tick (`modes/s_verify.gd:48`). Both are likely **[assumed]**.

## 8. Speed targets

All of these are goals; no phone has been measured. The desktop figure (about 400 frames a second at Medium, `docs/POLISH_BASELINE.md`) says nothing about a phone.

| | Lowest supported | Target phone | Tablet or strong phone |
|---|---|---|---|
| Example | about 4 GB memory, 2021 middle class, Vulkan | about 6 to 8 GB, 2023 middle class | 2023 top class and later |
| Frames | 30 steady | 60, 30 as a battery choice | 60 |
| 3D resolution | 60 % | 75 % | 100 % |
| Longest hitch after the first 10 s | 150 ms | 100 ms | 75 ms (the desktop budget) |
| Memory of the app | under 1.2 GB | under 1.5 GB | under 2 GB |
| Heat | 20 minutes without falling under the target | the same | the same |
| Data | under 60 MB an hour in a normal round, measured with `--net-stats` | the same | the same |

- **Renderer: Mobile (Vulkan).** Its limits are 8 lamps and 8 decals per mesh ([docs](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html)). A 16 x 16 x 16 block chunk counts as one mesh **[assumed]**, so bullet marks may vanish on busy walls. Compatibility (OpenGL) is the fallback for phones without good Vulkan, tried only if test phones need it, as it doubles the looks to check.
- Phones start at Low. `GfxCheck` measures with vsync off, which phones may ignore; there it should only step down. Add a fourth level, "Phone": 3D resolution scale, 1024 shadow map or none, shorter view, half the particles, 20 full bodies, the rest simple.
- Likely heavy parts, in the order to measure: chunk mesh building in GDScript (`voxel/chunk_mesher.gd`), human bodies in crowds, many mirrored props, first use of each shader.
- The physics tick stays at 60. A phone below 60 frames would run several ticks per frame: watch this first.
- Frame limit 60 and "Save battery" (30). Keep the screen on while playing.
- Download: the sources in `assets/` are 109 MB. Expect an APK of 150 to 250 MB **[assumed]**. arm64 only; no 32-bit.
- Hosting on the phone: allowed for solo play and lessons. Hosting for others is off at first: when the host answers a call, the game stops for everyone.

## 9. Networks, stores and sideloading

**Local network, Android.** Godot 4.8 targets API 36 **[engine]**. Up to there the internet permission is enough. An app that targets API 37 (Android 17) needs `ACCESS_LOCAL_NETWORK`, asked at run time, for every UDP packet to or from a home network, also when a player types `192.168...` ([Android](https://developer.android.com/privacy-and-security/local-network-permission)). Stay on 36 for now and plan the prompt; the permission was not in the part of Godot's 4.8 export list I could read, so it may have to go in as a custom permission. Internet servers are not affected.

**Local network, iOS.** The first packet to a home address shows a system question; we supply its text (`NSLocalNetworkUsageDescription`). The first try can fail while the question is open, so retry. *Broadcast needs an extra right that Apple grants on request* ([TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy)). So on iOS the LAN list will not work at first: use the join code, the typed address, or a QR code on the host's screen.

**Relay.** For phones on mobile data it changes from a help to a need. It needs a rented server with a fixed address; `blockyard/relay_address` is empty today **[code]**.

**Android without a store.**
- An APK can be shared directly. The rules are changing: checks of the developer began on 2026-09-30 in Brazil, Indonesia, Singapore and Thailand and go worldwide in 2027 ([Android](https://developer.android.com/developer-verification/guides)).
- For hobby projects there is a free "limited distribution" account: up to 50 devices, no ID document, but a Google account with a payments profile, so legal name and address ([Android](https://developer.android.com/developer-verification/guides/limited-distribution)). **This fits a game for friends.**
- Unregistered apps still install by cable (ADB), or after an "advanced" setting with a one-time 24 hour wait ([report](https://www.androidauthority.com/android-24-hour-delay-3650492/)).

**Google Play** (only if wanted later): target API 36 ([Play](https://developer.android.com/google/play/requirements/target-sdk)); an AAB file through Gradle; a new personal account needs 12 testers for 14 days ([Play](https://support.google.com/googleplay/android-developer/answer/14151465)); content made by users needs accepted terms, reporting, blocking and action on reports ([Play](https://support.google.com/googleplay/android-developer/answer/9876937)).

**iOS.**
- Export needs a Mac with Xcode and a Team ID; the simulator runs only the Compatibility renderer ([Godot](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_ios.html)).
- Free Apple account: 3 devices, the app stops after 7 days ([Apple](https://developer.apple.com/support/compare-memberships/)). Fine to see it run, useless for friends.
- Paid programme (99 US dollars a year **[assumed]**, check): TestFlight, up to 100 own testers and 10,000 outside ones after a review ([Apple](https://developer.apple.com/testflight/)).
- App Store: filter, report, block and contact for user content (1.2). Server-run scripts are the safe side of 2.5.2; Apple might still read them as mini games (4.7), which asks for a list of them and age limits ([rules](https://developer.apple.com/app-store/review/guidelines/)). Only Apple can answer that. **Never show script text or buttons in a way that looks like a system dialog; on phones, screens drawn by scripts always carry the game's frame and the word "from this server".**
- The Forge library must also be built for iOS, on the Mac.

**Young players.** No child category in either store, no advertising, no tracking, no purchases, no "come back" notifications. Ask no age ourselves until a store demands it. Chat can start off on phones until the player switches it on.

## 10. Steps

Size: S = up to about 300 lines, M = 300 to 1,000, L = 1,000 to 2,500 (code and tests). "Done when" is the test.

| # | Step | Size | Needs | Done when |
|---|---|---|---|---|
| 0 | Owner's answers (section 11); a phone for testing | - | owner | |
| 1 | Android toolchain in `.tools`, preset (arm64, plus x86_64 for the emulator), ETC2/ASTC import, icon, own debug key | S | permission to download | an APK is made and the desktop packages are unchanged |
| 2 | Forge library for Android; `build.sh android`; licences unchanged (no GPL in it) | S to M | 1 | main menu opens on the phone, a made item shows |
| 3 | `PlayInput.live()` in place of the 68 mouse checks | M | - | all desktop tests pass; a test plays with a visible mouse |
| 4 | Touch layer: stick, look, buttons, mapping per item, Back key, close buttons | L | 3 | on the PC with simulated fingers: walk, build, physgun, shoot, drive |
| 5 | Phone profile of GameScreen, 150 % start, notch, keyboard space, long press for tips, touch words in hints | M to L | 4 | overlap test at 2400 x 1080, 2340 x 1080, 1600 x 720 and 4:3, at 75 to 150 % |
| 6 | Pause, resume, save, rejoin; hide video, AI bridge, UPnP; LAN listener fix | M | 2 | home button and back during a round; world kept |
| 7 | **First play test: one phone, one PC, one server** (Sandbox, Barricade) | - | owner | 30 minutes, list of complaints |
| 8 | "Phone" graphics level, measuring, fixing the slowest parts | L | 7 | the section 8 targets on the owner's phone |
| 9 | Cross-play: input icon, server settings, aim help, data hash, greyed servers, HELLO change | M | 4 | 2 clients of each kind; aim help shows nothing about hidden players |
| 10 | Personal chat block, quick phrases, short terms text, report from the player list | M | - | works on desktop too |
| 11 | Share the APK: signing key, README, release script for all platforms from one commit | S | owner's account | a friend installs it and joins |
| 12 | Tablet comfort: wiring list, code row above the keyboard, block coding | M | 5 | |
| 13 | iOS: library, export, network question, QR join, safe areas | M | Mac | runs on the owner's iPhone next to an Android phone and a PC |
| 14 | TestFlight, then a decision about stores | S | paid account | |
| 15 | Forge touch layout, gamepad | L | 12 | |

Steps 3, 9 (data hash, greyed servers) and 10 are useful for desktop alone and can start now. Steps 3 and 4 touch files other teams use often: do step 3 in one short branch and merge it the same day.

### Rough effort
Steps 1 to 11 are about 5,000 to 8,000 lines. Written by an AI agent that is a few hours of work, mostly tests and rework, not typing. The calendar is set by other things: turns with the phone in the owner's hands (steps 7 and 8, likely several rounds), downloads, and accounts. iOS starts when a Mac is there.

## 11. What the owner must provide or decide

**Provide**
1. An Android phone with a USB cable (which model?), if possible also an old or cheap one. Developer mode on.
2. A yes to downloading the Android SDK, NDK, JDK 17 (this PC has Java 22; 17 is recommended) and the Android export templates: several gigabytes.
3. Later: a Mac, an iPhone or iPad, an Apple account.
4. Any account is made by the owner, not by an agent. The signing key and its password stay with the owner, with a backup: without the key no update can be installed over the old app.
5. A small server for the relay, if phones should join from mobile data.

**Decide** (suggestion first)
1. Friends only by APK with the free 50-device account, or Google Play later? *Friends first.*
2. Lowest phone: 2021 middle class at 30 frames. *Yes.*
3. Aim help default `slow`, no automatic fire. *Yes.*
4. Mixed shooting rounds allowed by default, hosts can separate. *Yes.*
5. First version without video export, Forge editor and hosting for others. *Yes.*
6. Player chat on phones off until switched on. *Yes.*
7. Package name (for example `org.<something>.unstableassembly`). It can never change later and will be public, so not your own name.
8. iOS at all, given the yearly fee? *Decide after step 8.*

## 12. What cannot be tested on this PC

| Not testable here | What can stand in |
|---|---|
| Real speed, heat, battery, memory limits | nothing; needs phones |
| Feel of the controls, reach of thumbs, reading in sunlight | simulated fingers test only the logic |
| Phone graphics drivers | the Mobile renderer on the PC shows missing effects, not driver faults |
| ARM: Forge library, equal hashes, Slipstream replay | the emulator runs x86_64, so only start-up and interface; an ARM system image on this PC would be too slow **[assumed]** |
| Mobile data, change from Wi-Fi to mobile, calls, sleep | the relay tests with simulated routers (`l3_relay_nat`) cover part of it |
| Local network questions | Android's in the emulator once we target 37; iOS's not even in the simulator (Apple says so) |
| Anything on iOS, including building the library | nothing; needs a Mac |
| Install warnings, store review | only by doing it |

The timing tests that run on this PC now would be disturbed by an emulator or an NDK build. Start step 1 when they are finished.

## 13. Risks

- **Step 3 breaks desktop play.** It touches 43 files. Keep the desktop meaning identical and run the full gate.
- **The interface looks fine and is still too dense.** Decide after step 7 by watching a person, not by pictures.
- **GDScript meshing is too slow on phones.** Then smaller view and fewer chunks per second first; moving the mesher into our own native library second (this also helps desktop).
- **Three clients to keep equal.** Every release needs one phone check. If nobody will do it, do not start iOS.
- **Rules change.** Android's developer checks and Apple's local network rules changed this year. Read the pages again before steps 11 and 14.
