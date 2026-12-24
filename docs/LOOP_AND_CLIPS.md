# Loop and clips: build spec

Companion to `VISION.md`. Numbers are starting values to tune with real players. "Guess" marks anything not measured or not confirmed in documentation. Paths are relative to `game/`.

## A. The game loop

Rule for every mechanic: it must be fun in the minute it happens, and it must never punish a player for being away. No streaks, no timed offers, no random or paid rewards, no unlock grind.

### A1. Timing budget

| Item | Value |
|---|---|
| Blaster Brawl | 5 min or 15 kills (was 8 min / 20) |
| Sky Stack | 2:30 build + 10 s shake |
| Fort Wars | 3 min build + 5 min fight |
| Prop Hunt | 20 s hide + 3 min hunt |
| Respawn | 2 s |
| End screen | 12 s: highlight replay (8 s) plays behind scores and the vote |
| End of round to playing again | 25 s at most, including map load |
| Warm-up when 2+ players are already in | 5 s (15 s only on a fresh server) |
| Longest time without control of your character | 20 s |
| Target gap between notable events in a round | 20 to 30 s (pickup spawn, hazard, mutator beat) |

The vote always lists "Rematch" first and pre-selects it; an untouched vote restarts the same mode on the same map. *Why they stay: the next round has started before anyone decided to stop.*

### A2. Mutators

From the second round of a session, each round has one mutator. The end screen offers three drawn from the list; players vote; ties pick at random. Beta list (12): low gravity, one-hit blasters, giant props, slippery floor, no jumping, double speed, explosive barrels rain every 30 s, physgun only, tiny pads (Sky Stack), fog, everyone is a barrel (Brawl), swap places every 45 s. Each is a rule override in one file. Hosts can turn mutators off. *Why: the same mode is never quite the same evening twice, and the group chose it.*

### A3. Records: the server remembers

- **Personal bests** in `user://records.json`: per mode and map (tallest stack, fastest core kill, longest hider survival, longest punt kill, best kill run).
- **Server records** in `records.json` next to saves: same categories, with name and date, shown on the Tab screen and on a physical board at spawn.
- Beating a record shows one line to everyone: "Ana took the Stackpads height record from Ben (14.2 m)".
- **Tonight** line on the scoreboard: head-to-head wins between you and each other player this session.

*Why: a visible number with a friend's name on it is an open invitation.*

### A4. Challenge night

`/night` (host or admin) starts a playlist of six rounds (about 35 minutes) across the modes, mutators on. Points per round 5/3/2/1. After the last round: podium, the three best highlights, and a dated plaque prop placed at spawn in the persistent sandbox world. Nothing is lost by missing one. *Why: it gives a group a reason to agree on an evening.*

### A5. Contraption awards

In Sandbox, `/awards` or the host's "end session" button computes: tallest structure, fastest vehicle with a rider, longest airtime, most welds in one machine, biggest collapse. Then one open vote, "best build", one vote each, not for yourself. Winners are written to the server records. *Why: builders get an audience.*

### A6. First ten minutes alone

1. Play loads the **Yard**: a small saved world with five working machines (door with keypad, catapult, lamp counter, car on a ramp, drone target) instead of an empty meadow.
2. Three prompts, each one sentence, each completed by doing: "Fire the catapult", "The door is miswired: fix it", "Weld two things and drive them off the ramp".
3. At minute 6 the spawn board offers a solo Sky Stack par run (2:30) and shows the par.
4. At minute 9: "Host this world for a friend" with the join code and the result of the reachability check.

*Why: the first session ends with something made and a number to beat.*

### A7. Showing off

Highlight on the end screen, F9 clip key (section B), awards, plaques and the records board. *Why: making someone else laugh is the real reward.*

## B. Clips

### B1. What Godot 4.8 allows

- The built-in Movie Maker is offline rendering. It cannot be toggled while the game runs; it is started with `--write-movie` and `--fixed-fps`, which exported projects support, and the docs suggest launching a second instance with `OS.execute()` to record. Sound is written into the file. The docs say it is not meant for capturing live gameplay ([Godot docs: Creating movies](https://docs.godotengine.org/en/stable/tutorials/animation/creating_movies.html)).
- Writers: AVI (MJPEG video, uncompressed audio, 4 GB limit), PNG sequence + WAV, and OGV. The docs state OGV can only be recorded in editor builds, so an exported game has AVI or PNG. A custom `MovieWriter` can be added through GDExtension (same page).
- AVI/MJPEG is not accepted by chat apps or social platforms, so a transcode to MP4 or WebM is needed.
- A rolling video buffer would need a viewport read-back every frame (`get_texture().get_image()`), which stalls the renderer, plus encoding and roughly 100 MB or more of memory for 30 s (guess; not measured). Rejected for beta.

### B2. Decision

**Beta: replay-based capture.** The client keeps the last 45 s of what it already receives, and a clip is re-rendered afterwards by a second, hidden instance of the game with Movie Maker, then transcoded by a bundled FFmpeg.

Reasons: almost no cost during play; any camera, slow motion and aspect ratio after the fact; vertical video is re-framed, not cropped; audio comes for free because the replay re-triggers sounds; the same replay data powers the end-screen highlight, ghosts and several moonshots.

**Later:** a GDExtension `MovieWriter` that pipes frames straight to the encoder (no AVI step), and an optional live "exactly what I saw" buffer for players with spare GPU.

Open point to prove first: that a second instance can render with a minimised or off-screen window on Windows and Linux (guess: yes with a small borderless window; headless mode does not render).

### B3. Replay data (`.byr` file)

- Start keyframe: compressed chunks (100 to 200 KB per PLAN.md), prop table, players, mode state. A new keyframe every 15 s; the buffer holds four.
- Stream: every received prop and player snapshot, block changes, prop add/remove, constraint and wire changes, hit and explosion effects, sound events, and the local camera at 30 Hz.
- Never stored: chat, passwords, addresses, player uids.
- Size: under 2 MB for 45 s (guess from the 18 KB/s worst-case snapshot rate).
- Cost while playing: under 0.3 ms per frame and 24 MB of memory. No GPU read-back.

### B4. Highlight detection (server scores, clients are told)

| Event | Trigger | Score |
|---|---|---|
| Big explosion | 8+ props moved or 30+ blocks removed by one blast | 5 |
| Multi-kill | 3 kills by one player within 5 s | 6 |
| Collapse | 12+ props of one connected group exceed 3 m/s within 2 s, or a stack loses 4 m | 7 |
| Tall stack | new server record | 6 |
| Long punt kill | thrown prop kills from 25 m or more | 8 |
| Airtime | vehicle with rider airborne for 2 s or more | 4 |
| Round decider | core destroyed, last hider found | 5 |

The best event of the round is replayed on the end screen. When an event involves you, a toast says "F9 saves that". F9 always saves the last 30 s.

### B5. Clip editor

One screen, reachable from the toast, the pause menu and the main menu (clips list).

- **Trim:** in and out handles, 3 to 30 s.
- **Camera:** my view, follow a player, follow a prop, orbit a point, or a free camera with up to four keyframes.
- **Speed:** one marked section at 0.5x or 0.25x.
- **Caption:** 80 characters, top or bottom.
- **Watermark:** game name, bottom right, 40% opacity, on by default, can be switched off. Off automatically for a TikTok-bound file, because TikTok's guidelines forbid apps adding branding to shared content ([TikTok content sharing guidelines](https://developers.tiktok.com/docs/en/content-sharing-guidelines)).
- **Format:** 16:9 at 1280x720 or 1920x1080; 9:16 at 1080x1920; 30 fps.
- **Audio:** game sound effects only. No voice, no interface sounds.

| Preset | Bitrate | 15 s file |
|---|---|---|
| Discord (720p) | 4 Mbit/s | about 8 MB |
| HD (1080p) | 8 Mbit/s | about 15 MB |
| Vertical (1080x1920) | 8 Mbit/s | about 15 MB |

Rendering runs at low priority while the player keeps playing; a 15 s clip should finish within 60 s on a mid-range PC (guess). The AVI intermediate is deleted afterwards.

### B6. Encoder and licence

Ship an unmodified **LGPL** build of FFmpeg as a separate executable, called as a process. Obligations: do not use a build made with `--enable-gpl` or `--enable-nonfree` (that rules out libx264), include the licence text, credit FFmpeg, and link the exact build and its source ([FFmpeg legal](https://www.ffmpeg.org/legal.html)). H.264 through the operating system's encoder on Windows (`h264_mf`) and a WebM (VP9) fallback elsewhere: both are guesses to verify against the chosen build. I did not verify the patent position of shipping an H.264 encoder; using the OS encoder avoids shipping one. Without FFmpeg present, the game keeps the AVI and says so.

### B7. Privacy

- Server setting `allow_recording` (default true), sent at join. When false the client keeps no buffer, F9 explains why, and no end-screen replay is shown. This binds our client only; it cannot stop external screen recorders, and the README must say that.
- **Hide names** option at render time replaces other players' names with "Player 1, 2…". Default on for servers joined through a public list, off for LAN and password servers.
- Chat is never in a replay or a clip.
- A small camera icon shows on the scoreboard when the server allows recording.

## C. Sharing

Rules: every share is one explicit action for one clip, after a preview that shows the video, the text and the destination. Nothing is posted automatically. Tokens and webhook addresses live in `user://share.cfg` on the player's PC, are never sent to a game server, and can be deleted from Settings.

| Channel | Works without our own service? | Requirements found | Decision |
|---|---|---|---|
| Save to folder, "Show in folder" | Yes | none | Beta |
| Copy file to clipboard | Yes on Windows through a system call (guess for Linux) | Godot's clipboard API is text only, so a helper is needed | Beta, Windows first |
| Discord webhook pasted by the player | Yes | Multipart upload to the player's own webhook; Discord's free file limit is reported as 20 MB since August 2026, older reports show 8 to 10 MB, so target under 10 MB ([Discord file FAQ](https://support.discord.com/hc/hi-in/articles/25444343291031-File-Attachments-FAQ)) | Beta |
| YouTube | Yes, after owner setup | Desktop apps are public clients; Google says their client secret is not confidential and recommends PKCE with a loopback address ([Google OAuth for native apps](https://developers.google.com/identity/protocols/oauth2/native-app)). Uploads from API projects that have not passed YouTube's audit are locked to private ([quota and compliance audits](https://developers.google.com/youtube/v3/guides/quota_and_compliance_audits)). Default 100 uploads per day for the whole project ([videos.insert](https://developers.google.com/youtube/v3/docs/videos/insert)) | Three months, if the owner wants it |
| TikTok | No | Unaudited apps: private posts only, five users per day; the audit expects a widely used app; Login Kit expects the client secret on a server ([guidelines](https://developers.tiktok.com/docs/en/content-sharing-guidelines), [desktop login](https://developers.tiktok.com/docs/en/login-kit-desktop)) | Do not integrate. Offer the vertical file and open TikTok's upload page |
| Instagram | No | Professional account; local-file upload only with Facebook Login for Business, otherwise the video must sit on a public URL ([content publishing](https://developers.facebook.com/docs/instagram-platform/content-publishing/)) | Do not integrate |
| X | Not for free | Pay-per-use credits bought by the developer; a post costs about $0.015 ([X API pricing](https://docs.x.com/x-api/getting-started/pricing.md)) | Do not integrate; open the compose page |
| Reddit | Unclear | Installed apps get no secret, which suits us, but I found no official documentation for video upload through the API | Do not integrate; open the submit page |

**Only the owner can do this:** choose the final name before any watermark ships; for YouTube, create a Google Cloud project, configure the consent screen, accept the API terms, and apply for verification and the YouTube audit (weeks, and a privacy policy page is required: guess based on Google's usual process). Decide whether to bundle FFmpeg.

## D. Task breakdown

Same rules as `docs/DESIGN.md`: edit only your own files, typed GDScript, each task has a test that exits 0 or 1. New owner **H (replay and clips)**: folders `replay/`, `clips/`, `tests/h_*`, message ids 160-179, ports 256xx. Tasks in one wave run in parallel unless a dependency is named.

### Wave 0: before beta

| # | Task | Owner | Files | Test | Depends |
|---|---|---|---|---|---|
| 0.1 | Key-pair identity: server challenge, client signs challenge + address | core | `core/config.gd`, `core/game.gd` | `core_identity`: wrong signature kicked; same uid from two addresses | none |
| 0.2 | Loaded chips start stopped and untrusted until the host approves | F | `logic/logic_manager.gd` | `f_save_trust` | none |
| 0.3 | Mute, block, host chat-off, kick vote | D | `connect/services.gd`, `ui/scoreboard.gd` | `d_mute` | none |
| 0.4 | Yard example world and three prompts | A + F | `maps/yard.gd`, `logic/logic_examples.gd` | `a_yard` loads with zero errors | none |
| 0.5 | Timings, Rematch default, 5 s warm-up | E | `modes/round_mode.gd`, mode files | `e_mode_round` with new times | none |
| 0.6 | Records (personal, server, board, Tonight line) | E, UI by D | `modes/records.gd`, `ui/scoreboard.gd` | `e_records` | none |
| 0.7 | Reachability text after UPnP result | D | `ui/host_dialog.gd` | `d_discovery` | none |
| 0.8 | Final name | **owner** | | | |

### Wave 1: first month

| # | Task | Owner | Files | Test | Depends |
|---|---|---|---|---|---|
| 1.1 | NAT traversal client and join code v2 | D | `connect/nat_client.gd`, `connect/join_code.gd` | `d_nat` against a local relay | **owner: a public host running the relay** |
| 1.2 | Replay recorder and player | H | `replay/recorder.gd`, `replay/player.gd` | `h_replay`: replayed prop poses within 5 cm | none |
| 1.3 | Highlight scoring and end-screen replay | H, hooks by E | `replay/highlights.gd`, `ui/round_panel.gd` | `h_highlight` | 1.2 |
| 1.4 | Clip render (second instance), FFmpeg call, F9, folder, clipboard, Discord webhook | H | `clips/render.gd`, `clips/share.gd`, `packaging/` | `h_clip`: file exists, duration within 0.2 s | 1.2; owner decision on FFmpeg |
| 1.5 | `allow_recording`, hide names | H + core | `core/game.gd`, `clips/render.gd` | `h_privacy` | 1.2 |
| 1.6 | Blueprint strings | B | `props/blueprint.gd` | `b_blueprint` round trip | 0.2 |
| 1.7 | Signal x-ray | F | `logic/wire_view.gd` | `f_shot` | none |
| 1.8 | Game Master seat | E, UI by D | `modes/gm_seat.gd` | `e_gm` | none |
| 1.9 | Mutators (12) | E | `modes/mutators.gd` | `e_mutators`: each runs one round | 0.5 |
| 1.10 | One extra map per round mode | A | `maps/` | `a_maps` | none |

### Wave 2: three months

| # | Task | Owner | Depends |
|---|---|---|---|
| 2.1 | Cartridges: bundle format, vote entry, chip HUD text | E + F | 0.2, 1.6 |
| 2.2 | Rule ballot (mid-round mutator vote) | E | 1.9 |
| 2.3 | Challenge night and contraption awards | E | 0.6, 1.3 |
| 2.4 | Lesson worlds | A + F | 0.4 |
| 2.5 | Server tick watchdog | core + B + F | none |
| 2.6 | Clip editor: cameras, slow motion, caption, vertical | H | 1.4 |
| 2.7 | YouTube upload | H | 2.6; **owner: Google project and audit** |
| 2.8 | Custom MovieWriter extension | H | 1.4 |

### Wave 3: moonshot

| # | Task | Owner | Depends |
|---|---|---|---|
| 3.1 | Break-off debris | A + B | 2.5 |
| 3.2 | Arcade screens | F | Control Seat idea, 2.1 |
| 3.3 | Robot league | E + F | 2.1 |
| 3.4 | Take the world home | D + core | 0.1, 0.2 |

Critical path: 0.1 and 0.2 unblock everything shared; 1.2 unblocks highlights, clips and ghosts; 1.1 waits only on the owner's relay host.
