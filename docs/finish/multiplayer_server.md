# Finished state: playing together (hosting, joining, servers, saves, lag, chat)

Written 2026-12-23 against `agent/finish` (beta 4). Marks: **[seen]** in a picture, **[code]** read in the code, **[measured]** by another team, **[guess]** not checked.
How packets travel is planned elsewhere (`NX_net`). This page is about what players and hosts meet.

## 1. What it is and what it is for
One person presses "Host a game", friends type a code or an address, and they are in the same world within a minute. The same game also runs as a dedicated server that a friend group can leave on. Around that: a list of games on the home network, passwords, kick and ban, chat, saved worlds, and a watchdog that calms whatever slows the server. It is what makes the sandbox and the modes worth playing with others, so it should be boring: it works, or it says in one sentence why not.

## 2. Honest state today
The foundations are strong. The weak spots are the last step of each flow: what happens to a returning player, what the host is told, and what a button really does.

**Good, may be called finished**
- Reasons for a failed join: 13 kinds, each with what to try next (`ui/join_error.gd`). `pl0a_join.sh` runs real server and client processes for the main ones and passed again in the round now being built. **[measured]**
- "Connection lost?" shows 1.44 s after the server dies. **[measured]**
- Saving is crash-safe: temporary file, last good copy, damaged files set aside, never deleted. Play worlds are kept by themselves; Continue brings them back. **[code, tests exist]**
- The watchdog finds the costly machine, chips, fire or factory, eases it in steps, tells its owner, deletes nothing. **[code, tests exist]**
- Mute, Block, vote kick, wrong-password lockout, bans by identity. **[code]**
- Joining a world: about 1.4 to 2 s from loading screen to fully built, on this PC. **[measured, NX_perf]**

**Broken or misleading**
1. **A player who drops out loses their build.** Props belong to a connection number. 120 s after a player leaves, all their props are removed (`props/prop_manager.gd` 212, 311). Someone who rejoins gets a new number, so the check "are they back?" is never true: their old props still vanish, and until then they are not theirs. A guest who goes to bed also takes their machine out of the host's world, and the quick world then saves without it. Blocks stay. **[code; my attempt to show it in a run failed, port clash and a script error, so prove it first]**
2. **The host's Kick button cannot kick when two play.** It always sends `/votekick`, which needs three players who have been on for a minute. The real `/kick` and `/ban` exist only as typed commands (`ui/scoreboard.gd` 154, `connect/moderation.gd`). **[code]**
3. **The router answer never reaches the host.** The host screen promises to "tell you on the Tab screen whether that worked". With no relay set (our decision), Tab always shows the same general sentence (`ui/join_share.gd` 21). The good texts are already written (`Services.reach_text`) but are only used in the relay case. **[code; general sentence seen]**
4. **No way back in.** After a lost connection there is a message and the main menu. Rejoining means Play with others, Join, Recent, Join. `Recent` does not remember joins made by short code. **[code]**
5. **The host quits and everybody reads "Connection lost".** No goodbye from the server, no warning to the host that others are inside. **[code]**
6. **LAN games of another version are silently hidden**, so a friend with an older build just sees an empty list (`ui/server_browser.gd`, `_entries`). **[code]**
7. **Saved worlds are hard to use.** The list sits inside the spawn menu, shows quick worlds as `q20261223_...`, has no map, date or delete, and Load keeps the *current* map, not the map the world was made on (`load_world_next`). "Host a game" offers only a new world or copies taken home, not your own saves. **[code]**

**Rough**
- Host screen: 9 rows and 2 switches before the mode's own options, scrolls at 1920x1080; port and router words in front of a newcomer. UPnP is off by default, so friends elsewhere fail by default. **[seen]**
- Join screen: the box is clear, the rest is an empty panel; the "Internet" tab asks for a master server address that nobody has. **[seen]**
- Pause menu for a host: long, last row cut in half in the picture I saw. A later fix ends the box on a whole row. **[seen; fix in code]**
- Dedicated server: `server.cfg` names 5 maps and 5 modes; the game has 23 modes. `max_props_total`, `watchdog`, `watchdog_ms`, `disconnect_cleanup`, `chat` and `votekick_min_age` work but are not in the file. `persist=false` by default. No stop command; whether closing the window saves was not tested **[guess: no, up to 2 minutes lost]**. After a crash the Windows script waits for a key.
- Admin rights last until you leave; the password is typed in chat again each time. **[code]**
- Lag: with 400 moving props and 4 players a near prop is updated about 4 times a second, against 20 for 50 props; one server step in twenty then needs 18 ms or more for scripts alone (the budget is 16.7). The limits (60 per player, 400 in total) mean 7 busy players fill the server and the eighth gets nothing. **[measured by NX_net on a busy PC; limits read in code]**
- Never tried: two real homes; 8 real people; a server left on for a day.

**Against the best of the kind**
- *Garry's Mod*: a listen server can go through Steam, so most friends join without touching the router (summary only). Self-hosted servers still produce port-forwarding threads; in one, the owner had forwarded to the router's own address [1]. Prop protection is an add-on: spam limits, cleanup of leavers as a *choice*, buddy lists [2]. We have most of that built in; ours lacks the choice.
- *Minecraft Java*: in 2026 it replaced "Open to LAN" with a Multiplayer Options menu and a friends list that shows who is in a joinable world [3]. Lesson: one screen, few words. Its older weakness, the world is gone when the host leaves, is ours too; "take the world home" is our answer.
- *Roblox*: joining is one press, and players still complain about bare disconnect codes (summaries only). Our reasons in words are better; the missing piece is the Reconnect button.
- We cannot match Steam or Roblox joining without a service in the middle. No relay is hosted, so "finished" means: works at home, works outside when the router allows it, and says plainly which of the two it is.

## 3. FINISHED MEANS
| # | Statement | Checked by | Today |
|---|---|---|---|
| 1 | **Hosting:** from the main menu to standing in a hosted world in at most 4 clicks and no typing; port, router and size sit behind "More" | click count in a UI test, picture at 1280x720 and 150 % without scrolling | partly |
| 2 | **Joining at home:** a friend on the same network sees the game within 5 s and is in within 30 s; a game of another version is shown greyed with the reason | two processes, timed; picture | partly |
| 3 | **Joining from outside:** within 15 s of hosting, Tab and pause say one of: anyone can join, only your network, router said no (with the port), provider shares addresses | unit test of the text in all 4 states with no relay, then 3 real pairs of homes | not met |
| 4 | **Failed join:** every refusal gives a reason and a next step; none says only "disconnected" | `pl0a_join.sh` passes | met |
| 5 | **Dropping out:** after a lost connection one press on Reconnect brings you back, also for code joins; props, undo rights and ownership are yours again | process test: build, kill the client, rejoin, wait 3 minutes, count props and owner | not met |
| 6 | **Leaving:** a guest's build stays in a Sandbox world unless the host chose clean-up; round modes still clean up | same test with a rejoin after 10 minutes, and after a save and load | not met |
| 7 | **Host leaves:** the host is told "3 others are here"; guests read that the host closed the game | process test on the text | not met |
| 8 | **Host and admin tools:** kick, ban, unban, chat on/off, clean up one player's props and give admin work by button with 2 players online; admin on a dedicated server survives a rejoin | UI test per button with 2 clients | not met |
| 9 | **Saves:** each world shows name, map, mode, date; loading opens its own map; it can be hosted, renamed and deleted from one list; killing the server at any moment costs at most 2 minutes | `pl0a_savekill.sh` plus a test that loads a Yard save from the Meadow | partly |
| 10 | **Load:** 8 players, one spamming to the limit: 19 of 20 server steps stay under 16.7 ms, near props get at least 10 updates a second, everyone else can still spawn, and the spammer is told why | `net_storm` with 8 clients on a quiet PC | not met |
| 11 | **Dedicated server:** unzip, start, join in 5 minutes using only the README; 24 hours with bots without a crash or growing memory; a clean stop saves | one person who has never done it; soak log | unknown |
| 12 | **Chat:** readable at 75 and 150 %, muted players silent, joins and leaves shown as one quiet line, host switch works | UI test and picture; two clients | partly |

## 4. The gap, in the order players notice
| # | Work | Size | Files (under `game/` unless noted) |
|---|---|---|---|
| 1 | Prove, then fix ownership over a rejoin: remember the owner's identity, hand props, joints, undo and chips back on return; keep a leaver's things in Sandbox by default | medium | `props/prop_manager.gd`, `props/constraint_manager.gd`, `logic/logic_manager.gd`, `core/game.gd` |
| 2 | Reconnect button on the lost-connection message, 3 quiet tries, short codes in Recent | small | `ui/ui_root.gd`, `ui/dialog.gd`, `connect/server_book.gd` |
| 3 | Show the real router answer without a relay; ask the router when hosting for friends (not for solo Play) | small | `ui/join_share.gd`, `ui/host_dialog.gd` |
| 4 | Host and admins get real Kick and Ban with a confirm; vote kick only for the others | small | `ui/scoreboard.gd` |
| 5 | Host-left message and the "others are here" question | small | `core/game.gd`, `core/net.gd`, `ui/pause_menu.gd`, `ui/join_error.gd` |
| 6 | One world list: names, map, date, host, rename, delete; Load opens the right map | medium | `ui/spawn_menu.gd`, `ui/host_dialog.gd`, `connect/services.gd`, `connect/world_keep.gd` |
| 7 | Host screen in two parts: map, mode, world, players, password, Start; the rest under "More" | small | `ui/host_dialog.gd` |
| 8 | Fair shares under load: limit by cost, share grows when few are on, one player's overload slows only their things (already on the owner's list; measure first) | large | `props/prop_manager.gd`, `watchdog/tick_watchdog.gd`, `ui/refusals.gd`, with `NX_net` |
| 9 | Dedicated server: complete `server.cfg`, mode list made from the registry at build time, restart after a crash, `/stop` that saves, remembered admins, test of closing the window | medium | `packaging/*`, `connect/services.gd` |
| 10 | LAN list shows other versions greyed; join and leave lines in chat | small | `ui/server_browser.gd`, `core/game.gd`, `ui/chat_box.gd` |
| 11 | Evidence: 8-client load test, 24-hour soak, three pairs of homes | medium, needs people | `tests/int_soak.sh`, `tests/net_storm.sh` (in `NX_net`) |

Items 2, 3, 4, 5 and 10 are small and remove most of what feels unfinished. In the round now being built: weapon numbers in the version check, the Play with others screen fitting at 150 %, the player's own key name on the Tab screen. Nothing there touches the list above.

## 5. Cut, hide or simplify (proposals)
- Hide the **Internet** tab until a master server address is set. The master server code stays for groups that run one.
- Merge **LAN, Favourites and Recent** into one list: games on your network first, then the places you know.
- Hide **Port**, **UPnP** and **World size** (when the map has a fixed size) under "More".
- Do not show relay words or the `K7Q-M4D` example while no relay is set; the box then says "Address or code your friend gave you".
- Tab screen: one **...** button per player in place of four buttons on every row.
- Pause menu: move mode options, Game Master, Challenge night and Awards to one "Host tools" page.
- Leave the relay as it is: built, tested against simulated routers only, off. No more work until the owner wants to host one.
- Not needed for finished: voice chat, a friends list, accounts, encryption. Say in the server README that passwords travel unencrypted.

## 6. What only a person can judge
1. A friend in another house, no help: "Join my game. Tell me the first moment you did not know what to do."
2. The host of that evening: "Did you know before your friend tried whether they could get in?"
3. The owner: "When a friend leaves your Sandbox for good, should their machines stay until you remove them?" (proposed: yes)
4. The owner: "May hosting for friends ask your router to open the port by itself, with a switch to turn it off?" (proposed: yes)
5. Eight players in one messy evening: "Was there a moment when someone else's stuff spoiled it for you? What did you see?"
6. Someone who never ran a server, with only the zip: "Get this running and let me join." Watch, do not help.

## 7. Sources
Read (through a page reader):
1. https://steamcommunity.com/app/4000/discussions/1/1679189548072612072 (one Garry's Mod hosting problem)
2. https://help.freakhosting.com/games/garrys-mod/setting-up-falcos-prop-protection (prop protection settings)
3. https://www.gamingonlinux.com/2026/05/minecraft-java-finally-gets-a-friends-list-and-peer-to-peer-multiplayer/ (snapshot stage; later state not checked)

Search summary only, page not read:
- https://steamcommunity.com/app/4000/discussions/1/3819654644908815345 and similar threads (Steam peer-to-peer for listen servers)
- https://progameguides.com/minecraft/how-to-make-a-minecraft-lan-server/ (a LAN world ends with its host)
- https://devforum.roblox.com/t/server-disconnection-error-code-277/243359/64 (disconnect codes)
- https://www.minecraft.net/article/friends-list-for-java-edition (did not answer)

Own material: `docs/POLISH_PLAN.md`, `docs/RELAY.md`, `docs/TODO.md`, `packaging/README-SERVER.md`; pictures `PL1u/scratch/rev/pics/ui_host.png`, `ui_join.png`, `ui_scoreboard.png`, `ui_pause.png`; `NX_net/scratch/storm` (medians of 2 to 3 runs on a PC with other programs running); `NX_perf/docs/WEAK_PCS_BASELINE.md`. My three short runs gave no usable result.

## Corrections after review

A second reader challenged this document, and the whole plan was checked once more. Where the points below differ from the text above, the points below hold. The order of work and the waves are in `README.md` in this folder. Unless marked otherwise, new facts here were read in code by the reviewer, not shown in a run.

- **Timing:** prove the lost-build fault in a run in wave 0, and at once let a leaver's things stay in Sandbox. Ownership by a stable identity opens wave 2. Decide with network step A4 how kept things count against the 400-prop world limit (proposal: against the world, not against anyone's share).
- **Missed fault, save and load:** the save writes no owner and loading gives every prop owner 0, which anybody may change. After Continue or a restart any guest can remove what the host built. The fix covers rejoin, save, Continue and restart. Test: host builds, saves, continues; a guest is refused, the host is not.
- **Missed fault, "A new world":** with "Keep my world" on, hosting loads the last kept world of that map and autosaves over it. There are four kinds of save. Statement added: a new world never opens or overwrites an old one, tested by hosting the same map twice. The switch goes.
- **Failed join is partly, not met.** A host who quits gives guests "No word from the server for 30 seconds", which is false. Games of another version are hidden from the list (I confirmed `ui/server_browser.gd` line 121). One table of endings, one test per row, merged with "Host leaves".
- **Version breaks:** joining needs the same network version and the same content (I confirmed `core/game.gd` lines 168 and 169), and one tuned gun number changes the content. Every wave version must be installed by everyone. The update path is wave 1 work.
- **Permissions, added statement:** a guest trying to change another player's prop is told whose it is; the host can undo one player's block edits with the existing rollback.
- **Hosting statement:** a first-time host tells a friend the right address within 60 s of Start, without scrolling.
- **Struck as new:** three automatic reconnect tries, a give-admin button, remembered admins.
- **By us or with people:** one real pair of homes is enough; an overnight soak, not 24 hours. Update-rate numbers belong to the network plan. Network steps A2 and A5 are open owner decisions after measurement.
- The dedicated server is wave 4.
