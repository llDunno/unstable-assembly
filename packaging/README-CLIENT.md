# {{GAME}}

Build with blocks, spawn props, weld them together, play modes with friends. Start `{{FILE}}` (no install).

- The **first time** the game starts it goes straight into the Yard (no menu) with the physgun in your hand and a car and a stack of boxes in front of you; Esc opens the menu.
  After that the menu shows **Continue** (the world you played last) on top, then **Play with others** and **New world**. What you build in a Play world is saved by itself
  (every half minute after a change, when you leave, when you quit); the 10 newest quick worlds are kept, a new one makes room by removing the oldest, and `/save <name>` keeps a world for good.
  **Play with others** has **Join**, which lists games on your network, accepts a join code
  (`XXXXX-XXXXX`) or `ip:port`, and keeps favourites and recent servers, and **Host**, which opens your game to friends. When a join fails the game says why (nobody answers, wrong address, full, wrong password, banned, different version, lost while loading) and what to try.
- Hosting for the internet: tick UPnP, or forward UDP 24565 on your router. Share the join code from the Tab screen.

## Controls (rebind in Settings)
| Key | Action |
|---|---|
| WASD, Space, Shift, Ctrl | move, jump, sprint, crouch |
| Left / right mouse | break / place, or the main / second use of a tool |
| 1-9, mouse wheel | hotbar slot |
| Q (tap or hold) | spawn menu: click to put an item in your slot, right click spawns a prop |
| E | use / enter vehicle |
| R | rotate / reload / cycle variant |
| Z | undo |
| V | noclip (Sandbox) |
| C | first / third person |
| F | fire your thrusters |
| Physgun: hold left, wheel, right, R | grab, distance, freeze, unfreeze |
| Wire tool: left on two gadgets, right on a chip | connect them, edit its code |
| T or Enter | chat (`/help` lists commands) |
| Tab (tap to keep open) | scoreboard and join code |
| M | point the mouse at the vote options |
| F3 | net / performance overlay |
| I, G | inventory, drop the selected item |
| Right mouse (rifles), R | aim, reload |
| B, J, X | store, role and ability in modes that have them |
| F9 | save the last 30 seconds as a clip (edit and export from Clips in the main or pause menu) |
| Esc | pause menu |

## Clips and privacy
{{GAME}} keeps the last 45 to 60 seconds of what your game already knows (no chat, no addresses, no screen capture) in memory. F9 saves 30 s
to a clip on your computer; the clip editor turns it into an MP4 (rendered by a hidden second copy of the game at low priority, then encoded
by the bundled FFmpeg in the `ffmpeg` folder). Nothing is uploaded unless you press a share button for one clip. A server can switch recording
off (`allow_recording=false`); a camera icon on the Tab screen shows when it is allowed. This only controls this game: it cannot stop other
screen-recording software.

## Graphics and starting problems
- The first start measures how fast your computer draws (about two seconds) and picks Low, Medium or High; a line in the world says which. If the first world runs under 30 frames a second it steps down once more. Settings, Video has **Check again** and the level is yours to change: a level you pick yourself is never changed by the game.
- If the game did not get as far as drawing for a few seconds on two starts in a row (a crash, a driver problem), the next start uses safe graphics (the lightest settings) and says so.
- **{{GAME}} (safe graphics)** (a `.bat` next to the game on Windows, a `.sh` on Linux: if it does not start, run `chmod +x` on it and on the game file) starts the game with the compatibility renderer and the lightest settings. Use it when the normal start shows nothing, crashes, or is far too slow. It needs OpenGL 3.3, which very old integrated graphics (before about 2012) do not have. The same can be done by hand with `--rendering-method gl_compatibility -- --safe-graphics`.
