# Vision review: what the finished game offers, and where to aim

Name: "Unstable Assembly" (renamed from the working title "Blockyard"). Written December 2026 from the code, the design docs, the screenshots and web research. No human has played the game yet, so everything about fun is a guess and is marked as one. File references are relative to `game/`.

## 1. Honest review of the beta

### The first 10 minutes (as the code will deliver them)

- **0:00 to 0:30.** Clean title screen, five text buttons. Play starts a private Sandbox on Meadow. This is the best part of onboarding: no account, no launcher, no download queue.
- **0:30 to 2:00.** Three toasts appear once (break/place, spawn menu, undo; `ui/ui_root.gd` `_hints`). The hotbar holds four blocks, Physgun, Gravity Gun, Weld, Remover and Blaster. Placing blocks works like Minecraft, so this lands.
- **2:00 to 5:00.** The player opens the spawn menu and finds 617 props, 12 vehicles, 17 gadgets. Spawning a truck and driving it is the first real smile (guess). Nothing explains weld, axis, rope or thrusters beyond a one-line hint per item.
- **5:00 to 10:00.** Alone, the player runs out of reasons. The modes need a second player to matter, the Logic tab is a wall for anyone who has not met Wiremod, and the chip editor only shows its value after you already understand ports. With a friend the story is better, but the friend first has to get in: a join code only works with UPnP or a forwarded port (`connect/services.gd` `join_code_note`).

### What is really distinctive

1. **Live scripting that can reach the rules.** A chip is hot-swapped while it runs and keeps its `state`. A trusted chip can register a callback for any gamemode hook, change phase, scores, teams, loadouts, blocks and the session (`logic/logic_game_api.gd`). Garry's Mod needs server-side Lua and a restart of the gamemode; Roblox needs Studio and a publish. Here the mode is an object in the room. Nothing else in this review has that.
2. **Blocks and physics props in one world, with one control scheme.** Minecraft has no rigid bodies; Garry's Mod has no terrain you can dig.
3. **Scripts never reach a client.** BlockLua is a from-scratch interpreter that runs only on the server and has no file, OS or network access (I found none in `logic/bl_*.gd`). Joining a server cannot run code on your PC. That removes the worst class of problem in section 2.
4. **Nobody owns the players.** No accounts, no store, no algorithm. The same binary is client, server and server list.

### What is thin

- **Content per mode.** Fort Wars runs only on Arena, Sky Stack only on Stackpads, Prop Hunt only on Town (`maps/*.gd` `modes()`). The end-of-round vote offers built-in modes only (`modes/round_mode.gd` `_make_vote`), so a chip-made mode can never be voted for.
- **The world.** 128x48x128 blocks, and the network position format is hard-coded to that scale (`core/proto.gd` `POS_MIN`/`POS_RANGE`). 32 block types. A hard cap of 400 props in total (`props/prop_manager.gd`), which is 25 each at 16 players.
- **Teaching.** Three toasts and an examples dropdown. No guided first build, nothing that shows a finished machine.
- **Scripted modes have no face.** A chip can announce text and set scores, but cannot add HUD, and the Screen gadget only shows a string or a number (`logic/gadget_defs.gd`).
- **Sharing.** Worlds are saved on the host's disk and only the host or an admin can save or load (`ui/spawn_menu.gd`). There is no way to hand a contraption, a chip or a world to another person inside the game.
- **Social tools.** Text chat with a rate limit; no mute, no block, no report, no voice (none found in `ui/`, `connect/`, `core/`). Bans are by IP only.

### What will break or bore people first (guesses, ordered)

1. "I sent my friend the code and it does not work." NAT, before anyone has played.
2. Solo sandbox boredom at about minute five.
3. Sixteen players hitting the 400 prop cap, or one welded tower waking 200 bodies.
4. A trusted player's infinite loop: with `script_unlimited` the only guard is a 2 second watchdog, on the server's main thread (`logic/logic_perm.gd`).
5. The same five maps by the second evening.

## 2. Shortcomings of similar games

Evidence is linked; forum sources are anecdotal and marked (anec.).

| Problem | Evidence | This game today | It should |
|---|---|---|---|
| Platform launches empty and gets flooded with low-effort content | s&box launched April 2026 to mixed Steam reviews, with complaints about AI-made modes, missing features and performance ([PC Gamer](https://www.pcgamer.com/games/eventually-the-slop-will-just-fall-to-the-bottom-garrys-mod-sequel-launches-to-mixed-reviews-but-garry-himself-isnt-worried-about-ai-games-on-the-main-page/), [PC Gamer on launch problems](https://www.pcgamer.com/games/s-and-box-makes-nearly-usd1-million-on-launch-day-and-yes-there-are-problems-but-thats-okay-we-love-it-when-things-break-because-then-we-get-to-fix-them/)) | Ships as a game with five modes, not a store | Stay a game. Never build a global content feed |
| Child safety and chat on open platforms | Many lawsuits against Roblox; mandatory age checks for chat, criticised as unreliable ([Malwarebytes](https://www.malwarebytes.com/blog/news/2026/04/roblox-clamps-down-on-chats-and-age-checks-as-legal-pressure-builds), [NBC Miami](https://www.nbcmiami.com/news/local/roblox-rolls-out-mandatory-age-checks-for-online-chat-amid-child-safety-lawsuits/3749842/)) | No public matchmaking by default; friends-first | Keep the public list opt-in. Add mute, block and a host-side chat off switch before beta |
| Discovery algorithms reward clones and engagement farming | Roblox developer complaints ([DevForum, anec.](https://devforum.roblox.com/t/discovery-does-not-respect-the-community-and-desperately-needs-to-change/2448418/2)); UEFN creators say the same ([Epic forum, anec.](https://forums.unrealengine.com/t/the-uefn-discovery-system-is-broken-and-unfair-to-new-developers/2765022)) | No algorithm, no payouts | Share by file, code and word of mouth only |
| Paid store splits the community | Bedrock Marketplace charges for what Java players get free ([Windows Central](https://www.windowscentral.com/gaming/minecraft/minecraft-bedrock-edition-add-ons-editorial)) | Free, CC0 assets | Nothing. Never add currency |
| Mods that run code on your PC | Fractureiser infostealer in Minecraft mods, 2023 ([investigation](https://github.com/fractureiser-investigation/fractureiser/blob/main/README.md)); BleedingPipe remote code execution ([Bitdefender](https://www.bitdefender.com/en-gb/blog/hotforsecurity/minecraft-mods-hit-by-massive-bleedingpipe-vulnerability-leaving-thousands-at-risk)); altered Garry's Mod addons ([PC Gamer](https://pcgamer.com/psa-popular-garrys-mod-add-ons-were-altered-to-include-pornographic-jump-scares)) | Scripts run server-side in a sandboxed VM | Keep it that way for ever. The save-file trust hole found in this review is fixed (section 6) |
| Players crash servers with vanilla tools | Garry's Mod physics crash exploits ([Physgun](https://blog.physgun.com/blog/gmod-crash-exploit-patched)) | Rate limits, prop caps, ownership, script budgets | Add a server tick watchdog that freezes the most expensive contraption |
| Copyrighted uploads | Nintendo takedowns removed about 20 years of Garry's Mod Workshop items ([Engadget](https://www.engadget.com/garrys-mod-faces-deluge-of-nintendo-related-dmca-takedown-notices-123027589.html)) | Fixed CC0 catalogue, no uploads | Do not add model or texture upload |
| Sandbox with no goal confuses new players | Garry's Mod newcomers describe an empty toybox ([Steam thread, anec.](https://steamcommunity.com/app/4000/discussions/5/3158630999990982628)) | Same problem | A playable example world and a first-build prompt |
| Physics multiplayer desync and late join | Teardown had to build deterministic destruction commands and caps late join ([developer blog](https://blog.voxagon.se/2026/03/13/teardown-multiplayer.html)); Scrap Mechanic desync reports ([Steam, anec.](https://steamcommunity.com/app/387990/discussions/0/599638172337511750)) | Server-authoritative props, full chunk sync on join, dedicated servers | Keep scope small; do not chase large-scale destruction |
| Scripting language too hard for creators | UEFN Verse complaints ([Epic forum, anec.](https://forums.unrealengine.com/t/verse-the-elephant-in-the-room/2722619)) | Lua-like, examples in the editor, gadgets need no code | Make gadgets-only the default path; code is step three |
| Creation platforms cost more than they earn | Rec Room closed in June 2026 citing costs and a flood of low-quality creations ([Rec Room blog](https://blog.recroom.com/posts/schools-out-for-rec-room), [Road to VR](https://roadtovr.com/rec-room-layoff-half-staff-august-2025/)); Dreams ended live support ([Push Square](https://www.pushsquare.com/news/2023/07/dreams-live-service-ending-as-media-molecule-couldnt-find-a-sustainable-path)) | No servers to pay for, no staff | Keep every service optional and self-hosted |
| Generic look | Core was criticised for stiff, ugly avatars and imitation games ([Wikipedia summary of reviews](https://en.wikipedia.org/wiki/Core_(video_game))) | Graphics overhaul in progress, cleaner menu | One art direction, applied everywhere |

My reading (opinion): the big platforms fail on what they own (accounts, stores, feeds, uploads). This game owns none of that, which is its main structural advantage. Its own risks are the opposite ones: getting two people connected, and giving them a reason to stay.

## 3. The core idea

**Identity: a friends-sized workshop world where everything, including the rules of the game you are playing, is a machine on the table that anyone the host trusts can rewire while it runs.**

Short form for the menu: *build it, wire it, change the rules.*

| Player | One minute | One session | Many weeks |
|---|---|---|---|
| Hangs out with friends | Grab, throw, drive, shoot; something funny happens every 20 seconds | Two or three rounds of modes, then someone says "what if" and the host flips a rule or loads a friend's mode | A weekly evening on one persistent server; the reason to return is what the group built last time |
| Builder / engineer | Place, weld, press the button, watch it fail, undo | One machine with a purpose: a door, a catapult, a car with a turret | A collection of blueprints, and an entry for the group's next challenge night |
| Scripter / mode maker | Edit a line, Ctrl+Enter, see the world change with players still in it | One small mode that friends play before the session ends | A library of cartridges the group votes on; other hosts run them |

The retention mechanism is the social one that kept Garry's Mod and Minecraft servers alive: a place that remembers what you did, and people who expect you. No daily rewards, streaks, currencies or unlock trees.

## 4. Moonshots

Feasibility is my estimate for Godot 4.8 with the current server-authoritative design.

| # | Pitch | The moment | Why hard | Feasibility | Smallest proof |
|---|---|---|---|---|---|
| 1 | **Cartridges.** A gamemode is a saved bundle (blocks, props, chips) that appears in the end-of-round vote | "We played a mode my friend wrote an hour ago, and it won the vote" | Trust model for saved chips; chip modes need HUD and spawn control | High | Ship King of the Hill (already in `logic_examples.gd`) as a file and add one saved world to the vote |
| 2 | **Game Master seat.** One player gets a director's hotbar: spawn drones, drop explosions, flip gravity, change the objective, live | "The host turned the floor to ice while we were mid-fight" | Balance, and a UI that is fast enough to perform with | High; the `game` API already does it | Six prewritten `game.*` actions on keys, one evening with friends |
| 3 | **Blueprint strings.** Select a contraption, copy it as text, paste it in any server | "I pasted his walker from Discord and it just stood up" | Size limits, prop caps, chips inside blueprints carry code | High; `save_data` already serialises props, constraints and wires | Copy and paste of up to 30 props through the clipboard |
| 4 | **Break-off debris.** Blocks cut off from the ground become one physics body | "We shot out the tower's base and it actually fell" | Connectivity search cost, collision shapes, sync of new bodies | Medium, small pieces only | Flood fill capped at 64 blocks in Fort Wars only |
| 5 | **Instant replay.** The end screen replays the round's last 15 seconds from a free camera | "Watch the replay, you can see the exact weld that failed" | Recording blocks as well as props; memory | Medium; snapshots already exist | Record the prop and player stream, replay with no block changes |
| 6 | **Arcade screens.** A pixel screen gadget plus a seat that feeds input to a chip | "There is a working Pong cabinet inside our fort" | Bandwidth for pixels, per-chip budgets | Medium | 32x32 screen, 16 colours, delta updates at 10 Hz |
| 7 | **Robot league.** Contraptions fight with nobody driving; only chips | "My bot beat his because I wrote a better dodge" | Needs sensors, motors and fair budgets | Medium; ranger, motor and thruster gadgets exist | Two welded cars, one ranger each, push the other off a pad |
| 8 | **Signal x-ray.** A view where wires pulse with live values and chips show their last event | "I finally understood how his door worked by watching it" | Client visuals only; value streaming exists (`VALUES`) | High | Toggle key, coloured wires |
| 9 | **Take the world home.** A host can let guests download the world, and a guest can re-host it when the host leaves | "The host went to bed and we carried on" | Save transfer, chip trust, who is admin now | Medium | "Send me a copy" button, host approves |
| 10 | **Rule ballot.** Mid-round, players propose one rule change from a list and vote; the mode mutates | "Round five had low gravity, one-hit kills and no guns" | Combinations that break modes | High | Five mutators on Blaster Brawl |
| 11 | **Lesson worlds.** The tutorial is a world built with the game's own gadgets and chips | "The tutorial door opened when I wired it right" | Authoring time | High | One room, three tasks |

## 5. Features ranked, and a roadmap

Impact and effort are 1 (low) to 5 (high); guesses.

| Feature | Impact | Effort | Depends on |
|---|---|---|---|
| Connection without port forwarding (self-hosted punch-through and relay such as [noray](https://ziva.sh/blogs/godot-multiplayer-without-server), same optional-service pattern as the server list) | 5 | 3 | A small public host someone must run |
| Mute, block, chat off, kick vote | 4 | 1 | none |
| Fix saved-chip trust and stable identity | 4 | 2 | none |
| Example world on first Play, lesson room | 4 | 2 | none |
| Blueprint strings | 5 | 2 | trust fix |
| Cartridges in the vote | 5 | 3 | trust fix, chip HUD text |
| Game Master seat, rule ballot | 4 | 2 | none |
| Signal x-ray | 3 | 1 | none |
| Server tick watchdog, script work off the hot path | 4 | 3 | script performance numbers |
| More maps per mode | 3 | 2 | none |
| Instant replay | 3 | 3 | none |
| Break-off debris | 4 | 4 | performance headroom |
| Bigger or streaming worlds | 3 | 5 | protocol position format, mesher cost |

**Before beta:** mute/block; trust and identity fixes; first-run example world; a join test button that tells the host plainly whether outsiders can reach them; decide the name.
**First month:** NAT traversal; blueprint strings; signal x-ray; Game Master seat; one extra map for each round mode.
**Three months:** cartridges with vote integration and chip HUD; rule ballot; lesson worlds; watchdog; instant replay.
**Moonshot:** break-off debris, arcade screens, robot league, take the world home.

**Do not build:** accounts or friends lists; a central content browser with ratings; any currency, cosmetics shop or battle pass; model, texture or sound upload; client-side scripting; infinite worlds; survival crafting; mobile or console ports; AI content generation. Each one imports a problem from section 2 that this game currently does not have.

## 6. Risks

- **Shared worlds carry code.** *Fixed after this review:* every listen host used to have the same id, so a world saved on someone else's computer ran its chips with full `game` powers on yours. Hosts now have their own private id, and chips from a foreign save load without game access (tested in `tests/int_logic.gd`). Still open: before blueprints or worlds are shared in-game, loaded chips should start stopped until the current host approves them.
- **Identity is per address.** The client token is derived from the server address it typed (`core/config.gd` `identity_for`). A home host whose IP changes loses its `/trust` list, and the same player arriving by LAN address and by join code is two people. *Correction to the first draft:* a server-chosen id alone is not safe, because a malicious server could announce another server's id and collect players' tokens for it. The proper fix is a key pair per player: the server sends a random challenge and the client signs it together with the address it connected to.
- **Plain text.** The server password and `/admin` password travel unencrypted (no DTLS use found). Acceptable among friends; say so in the server README.
- **Moderation.** Friends-first hides the problem, the optional public list exposes it. Hosts need mute, block and logs before any public list is promoted.
- **Performance.** The script VM is a closure-tree interpreter in GDScript on the main thread; meshing is GDScript too. Only bots have loaded it. Unknown: real 16-player behaviour.
- **Scope.** The feature list is already wider than it is deep. Every roadmap item above deepens an existing system; resist new systems.
- **Name.** (Written about the old working title "Blockyard"; the game is now "Unstable Assembly".) "Blockyard" sits close to several block-game names, and small browser games already use it ([example](https://app.cinevva.com/arcade/blockyard)). I did not run a trademark search. Avoid "block", "craft" and "mod" in the final name; pick something that says workshop, not toy.

### Five cheap experiments with real people

| # | Experiment | Pass | Fail |
|---|---|---|---|
| 1 | Send the zip and a join code to 5 friends on different home networks, no help | 4 of 5 in the world within 5 minutes | Fewer: NAT traversal moves to before beta |
| 2 | Watch 3 new players alone for 10 minutes, say nothing | 2 of 3 weld or drive something and keep playing past minute 10 | They stop or ask what to do: example world first |
| 3 | One 90-minute evening, 4 to 6 friends, all five modes | They ask to replay at least one mode, and someone asks to change a rule | Modes are played once each and dropped |
| 4 | Give one person who knows any programming the chip editor and the examples for 30 minutes | They ship a rule change that others play in that session | They do not get past ports and wiring: gadgets and x-ray first |
| 5 | Same group, one week later, no reminder beyond "server is up" | Half return and go to what they built | Nobody mentions it: persistence and blueprints are not enough of a hook |

## The three things I would do next

1. **Run experiment 1 and 3 this month with the build as it is.** Two evenings will tell more than any further bot test, and the join result decides the roadmap order.
2. **Fix the trust and identity model and add mute/block.** Small, and everything shareable (blueprints, cartridges, public servers) is unsafe until it is done.
3. **Build cartridges, starting with blueprint strings.** It is the one feature that turns the scripting system from a clever extra into the reason this game exists.
