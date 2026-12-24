# Sharing builds and modes (team L2)

Blueprints, cartridges, "take the world home" and the signal x-ray. Paths are under `game/`. Message ids 420-439 (`share_builds/share_manager.gd`).
No server of ours is involved anywhere: things move between players by clipboard, file, or inside the game they are both in.

## For players

**Blueprint tool** (Tools tab, icon with corner brackets). LMB on a prop picks its whole contraption: everything welded, roped, hinged or wired to it
(click again for more). R switches to blocks: click two corners for a box (up to 40 blocks a side, 12000 blocks). RMB opens the workshop.
Props that belong to other players are left out of a copy; vehicles are not copied.

**Workshop** (RMB with the tool, or `/share`):
- *Blueprints*: Copy selection, then Save (name + picture), Paste, Code. The library lists your blueprints with thumbnails: Paste, Code, Send, File, Delete.
  - Paste shows a ghost at the crosshair: LMB places, R or the wheel turns it (45 degrees; blocks turn in quarters), RMB puts it away.
  - Code puts `BYB1:...~` on the clipboard; "Paste a code from the clipboard" reads one (it may sit inside a longer message).
  - File exports a `.byb`; drop a `.byb` on the window or copy it into the blueprints folder to import.
  - Send hands the blueprint to a player on the same server. They get a question and must accept.
- *Cartridges*: see below. *World*: ask the host for a copy of the world.

**Chips in a blueprint** are pasted stopped and untrusted. The owner gets a card with the code to read and starts them (or not). They never get the
game API: only the host can give that, and only through a cartridge.

**Signal x-ray** (key \\ (backslash), a switch in the workshop, `/xray`): wires glow through walls, a spark runs along a wire when its value changes, the value is written
on the wire, and each chip shows its last event and how busy it is. The server sends values only to players who switched it on.

## Cartridges

A cartridge is a game mode in a file (`.byc`, or plain JSON for the two built in under `data/cartridges/`): title, description, map, player numbers, teams,
round length, loadout, what players may build, and an absolute blueprint (blocks, props, wires, chips). It is a mode with the id `cart:<name>`:
listed on the host screen for its map, and offered in the end-of-round vote (approved ones only).

- Make one: select the blocks and contraptions (host or admin), write the rules in a chip, wire it, then Workshop > Cartridges > "Make the cartridge".
- Approval: a cartridge's chips run with the game API, so a cartridge that was not made on this computer needs the host's approval of that exact file
  (sha256, kept in `cartridge_trust.json`). The host dialog shows what is in it and asks. On a dedicated server an admin uses
  `/cartridge info <name>`, `/cartridge approve <name>`, `/cartridge play <name>`, `/cartridges`. Built-in cartridges are always approved.
- Receive one: another player can Send a cartridge to the host; it is kept but never runs until approved.
- Chips get four new functions in the `game` table: `game.hud(key, text, id?)` (up to 8 lines, empty text removes), `game.timer(seconds, label?, id?)`
  (a countdown; no argument clears it), `game.team_score(team, n)`, `game.teams(on)`. Scores and teams use the existing `game.set_score` and `game.set_team`.
  They work in any mode where the chip is trusted. The HUD lines and the timer are script panels of the chip now (docs/plans/SCRIPT_UI.md): the lines stand in the left rail under
  the header "SCRIPT  Chip  by <uploader>", the timer under the banner; two chips that use the same key no longer clash, and the lines go when the chip stops or is deleted.
  A cartridge that sets the scene can also use `game.hud_part(name, on, id?)` to hide a part of the standard HUD (`banner score feed hint hotbar ammo crosshair`, never health or chat) and
  `game.hud_label("title" or "objective", text, id?)` to give the banner other words; both are undone when the chip stops, and a player can bring the standard HUD back from the pause menu (Script panels).
- Built in: **King of the Hill** (the chip from the chip editor's examples, plus HUD text and lamps) and **Hot Potato** (original: pass the potato by touching,
  the fuse gets shorter, last one standing wins; uses `game.timer`, `game.hud`, `game.kill`, `game.rule`). Both were built with the game's own tools:
  `tests/l2_make_carts.gd` places blocks, props, chips and wires in a real world and writes them out with `Blueprint.capture`.

## Take the world home

A guest asks (Workshop > World, `/worldcopy`). The host, or the admins of a dedicated server, get a question. If they agree, the whole world (blocks, props, wires,
chip code without author ids) is sent in chunks and saved on the guest's computer as an unsigned save, so the game treats it as made elsewhere: its chips wait
for approval and are never trusted. The guest hosts it from Host a game > World. The host can say no; one request a minute.

## Formats

- Blueprint file: `"BYB"` + version byte, 4 bytes of checksum, gzip of JSON (`Blueprint.pack/unpack`). Plain JSON is accepted too. `props` (def, quaternion + position
  relative to the anchor, frozen, tint, `l` = gadget settings and chip code), `cons` (weld, rope, axis, thruster with their parameters), `wires`, `box` (offset, size, block palette, packed cells).
- Everything from outside goes through `Blueprint.parse`, which rebuilds the dictionary and refuses anything out of range (200 props, 400 joints, 16 chips,
  16 KB a chip, 400 KB a file). `tests/l2_unit.gd` feeds it damaged and hostile files.
- Cartridge: the same file plus meta (`Cartridge.document`). `abs: true` means world positions; a player can never paste one (only the game can).

## Where things are

| | |
|---|---|
| `props/blueprint.gd` | capture, parse, paste (server), code, limits |
| `share_builds/share_manager.gd` | server: select, copy, upload, paste, offers, world copy, x-ray stream, HUD |
| `share_builds/share_client.gd` | client: selection, held blueprint, uploads, downloads, toasts |
| `share_builds/blueprint_handler.gd` | the Blueprint tool, ghost, block box |
| `share_builds/share_panel.gd`, `share_popups.gd` | workshop window, question cards |
| `share_builds/blueprint_library.gd`, `blueprint_thumb.gd` | library on disk, thumbnails |
| `share_builds/cartridge.gd`, `cart_library.gd`, `cart_mode.gd`, `cart_commands.gd` | cartridges |
| `share_builds/world_home.gd`, `xray_view.gd`, `cart_hud.gd` | world copies, x-ray drawing, chip HUD |

Small edits outside: `core/world.gd` (the manager), `core/registry.gd` (tool, `cart:` modes), `core/game.gd` (accept `cart:` ids), `modes/round_mode.gd` (vote),
`logic/logic_manager.gd` (cartridge trust flag, last event for the x-ray), `logic/logic_game_api.gd` (hud, timer, team_score, teams), `props/prop_manager.gd` (undo of a paste),
`connect/services.gd` (chat commands, `queue_load`), `ui/host_dialog.gd` (world copies, approval), `combat/fx.gd` (a timer that could outlive its node).

## Tests

- `tests/l2_unit.gd` (one process, about 15 s): blueprints, hostile input, paste and rotation, limits, ownership, undo, offers, cartridges, world copy, HUD, x-ray.
  `./gd run -- --server --map=void --port=31101 --no-save --max_props_per_player=14 --test=res://tests/l2_unit.gd`
- `tests/l2_net.sh`: dedicated server and two clients, one joining late: copy and paste over the wire, hand-over, x-ray, world copy, both cartridges to the end and the vote.
- `tests/l2_listen.sh`: a listen host and a guest: the host does everything through the client path, approves an outside cartridge and plays it.
- `tests/l2_shot.gd` (`./gd shot`): the picture tour.

## End to end (integration, L0)

`tests/l0_story.sh` (ports 31520-31541) plays the whole path with real processes: a join-code relay, a listen host that registered with it, a friend who joins by the code and is forced through the relay, both build, the host hands a blueprint over (the friend places it with the AI tool path), the friend takes a copy of the world, the host starts a Brawl round, the end-of-round vote offers a cartridge and a twist, the vote starts the cartridge with the twist active, the friend becomes Game Master (chat seat, the Game Master bar message, and the AI bridge), and the friend leaves and hosts the copy of the world with their blocks and props in it.

Cartridges take twists: `Mutators.allowed("cart:<name>")` gives the common four, plus the fighting ones when the cartridge has player-versus-player, plus giant props when players may spawn props. The Game Master works in cartridges (they are round modes).

Other test: `tests/l0_wiring.gd` (maps per mode, votes reach the new maps and cartridges, twists on a ballot fit every option).
