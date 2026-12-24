# Unstable Assembly logic: BlockLua chips, gadgets and wires

## BlockLua
Lua 5.1 style, written from scratch (`bl_lexer`, `bl_parser`, `bl_compiler` closure tree, `bl_vm`, `bl_std`).
nil/bool/number/string/table/function, closures, varargs, multiple returns, `pcall/error/assert`, metatables
(`__index __newindex __call __tostring`), `goto` and integer division are not supported. Lua patterns are not
supported: `string.find` is plain, use `split`, `replace`, `trim`, `format`.
Libraries: `math` (+`clamp lerp sign round`), `string`, `table` (`insert remove concat sort unpack copy clear`), `vec`
({x,y,z} helpers), `bit`, `print` (to the chip console), `tostring tonumber type pairs ipairs next select unpack`.

## Chips
```
--@inputs A B:number Name:string      port types: number (default), string, vector ({x,y,z})
--@outputs Out Speed
function on_input(name, value) ... end   -- a wired input changed
function on_tick(dt) ... end             -- 20 Hz, only runs if defined
function on_use(player) ... end          -- E on the chip
timer("blink", 0.5, true)                -- repeat; function on_timer(name); timer_stop(name); optional 4th arg callback
inputs.A      outputs.Out = 1      state.count = ...   (state survives a hot swap; functions inside it do not)
blocks.get(x,y,z) / blocks.set(x,y,z,"stone")   within 12 m of the chip, only where the mode allows it, 10 writes/s
chip.x chip.y chip.z chip.owner chip.id   time()
factory.count(depot, item?) factory.rate(machine, item?) factory.net_power(gadget?) factory.orders()   -- read-only, any chip; ids are prop ids
```
Outputs written during an event reach connected inputs on the next logic step (50 ms). Chains of more than 40
hops without an outside cause are loops: the wire is cut and the owner is told.

## Trusted chips (`game` API)
server.cfg `[server]`: `script_trust = "none" | "admins" | "all"` (default admins; listen host is admin),
`script_unlimited = true` lifts every budget for trusted chips (2 s wall-clock watchdog stays).
Admins: `/trust name`, `/untrust name`, `/trustlist`, `/scriptmode none|admins|all`, `/chipstop [name]`, `/chips`.
```
game.players() game.player(idOrName) game.damage(id, n, attackerId?, cause?) game.heal game.kill game.teleport(id,x,y,z,yaw?)
game.impulse(id,x,y,z) game.set_team(id,team) game.set_loadout(id,{items}) game.announce(text,r,g,b,seconds,id?) game.chat(text)
game.change_session(map, mode) game.spawn_prop(defId,x,y,z,yawDeg?,frozen?) game.remove_prop(pid) game.props(defId?)
game.set_block / get_block / fill(x1,y1,z1,x2,y2,z2,key) game.explode(x,y,z,radius,damage)
game.rule("can_damage", function(att, vic) return false end)   -- nil = no decision; any GameMode hook name
function on_game(name, data) end                                -- game events, player_joined, player_left
game.mode() game.mode_call("set_time", 30) game.mode_get/mode_set(prop) game.set_phase(phase, secs) game.end_round(title, text, {ids})
game.set_score(id,n) game.set_player(id, "health"|"score"|"kills"|"deaths"|"team"|"noclip", n) game.freeze(id,on) game.respawn(id)
game.hud(key, text, id?) game.timer(seconds, label?, id?) game.team_score(team, n) game.teams(on)   -- HUD text (8 lines), a countdown, team score, team play (docs/SHARING_BUILDS.md)
                                                                  -- game.hud and game.timer are panels of the chip now (see "Script panels"): they go when the chip stops
```
`mode_call` only reaches methods the mode's scripts define; `mode_get/mode_set` only properties they define.

## Pixel screens, control seats, robot parts
`gfx` (every chip): draw on the pixel screens the chip's outputs are wired to (a wire to the screen's `Link` input). `gfx.size() screens() use(n) clear(c) pixel(x,y,c) get(x,y) rect(x,y,w,h,c) box(x,y,w,h,c) line(x0,y0,x1,y1,c) disc(x,y,r,c) text(x,y,s,c) image(x,y,w,rows) idle()`, colours 0 to 15 (`gfx.color.red` ...). Control seat outputs: `X Y Jump Fire Alt Seated Player`. Robot parts: `wheel` (`Drive`), `gyro` (`Heading Tilt Speed Turn X Y Z`), `radar` (`Seen Distance Bearing Closing`). See `docs/ARCADE_AND_ROBOTS.md`.

## Script panels: `ui` (every chip, docs/plans/SCRIPT_UI.md)
A chip puts things on the screen with the `ui` table. It declares **panels** made of typed elements; the game draws them with its own theme in its own slots,
under a header the script cannot change ("SCRIPT", the title, "by <the player who uploaded the code>"). The server keeps the state and sends only what changed. Scripts never
run on a client; only clicks and "closed" go back. There is no position, size, layer or font to choose.
```lua
local hud = ui.panel("round", {title = "Mushroom hunt", slot = "right", to = "all"})   -- kind "hud" (default) or "window"; slot left right left_low right_low card
hud:timer("left", 180, {label = "Time"})            -- counts on the client; red under 10 s; {up = true} counts up
hud:bar("team", 0.4, {label = "Basket", color = "green", text = "16 / 40"})   -- 0..1
hud:text("mine", "You: 7", {size = "large", color = "amber", right = "x2"})   -- size small normal large; colours white muted amber green red blue team1 team2
hud:icon("flag", "goal", {text = "Flag"})           -- usable danger goal unbreakable teammate, a palette icon (bolt flame drop ...) or an item such as "block:stone"
hud:set("team", 0.6, {over = 0.4})                  -- change a value (and options enabled visible color label over text selected right); a bar eases
hud:set_for(player, "mine", "You: 8")               -- only that player sees it, until hud:clear_for(player, "mine")
local shop = ui.panel("shop", {title = "Mushroom stand", kind = "window"})    -- a window frees the mouse; Esc and Close are local; one window at a time
shop:list("goods", {"Red cap  3", "Glow cap  8"}, function(player, index, text) end)   -- clickable list (window only); without a function it just shows rows
shop:button("bye", "Done", function(player) shop:hide(player) end, {style = "primary"}) -- up to 3 buttons in a row; enabled = false greys one out
shop.on_close = function(player, reason) end         -- "player" (Esc or Close), "busy" (the client could not open it), "away", "hidden" (the pause menu's Hide)
local r = shop:show(player)                          -- "ok" "cooldown" "busy" "refused" "hidden" "off"; it never waits for the client
ui.confirm(player, "Really?", function(player, yes) end)     ui.choose(player, "Pick", {"a", "b"}, function(player, index, text) end)
ui.budget() ui.users()                               -- what is left; the players who pressed E on the chip
ui.notify(player, "Basket is full", "good")          -- one line in the toast slot, always "SCRIPT <title>: ..."; kind info good bad; ui.notify("all", ...) is trusted only
local sign = ui.panel("tank", {at = "chip", range = 20, title = "Water tank"})   -- a world panel (kind "world", given by `at`): hangs over the chip, a prop id, or {x=, y=, z=} (trusted)
sign:text("name", "Water tank"); sign:bar("lvl", 0.5, {color = "blue"})        -- text, bar, timer, icon and display lists; no buttons. range 4 to 40 m (default 20)
game.hud_part("banner", false)   game.hud_label("title", "Mushroom hunt")     -- trusted: hide a part of the standard HUD (banner score feed hint hotbar ammo crosshair), or give the banner other words (title objective, 40 letters)
```
`panel:name(...)` takes a colon. **Ordinary chips** (any player's) may use all of this except what is marked trusted: their panels show only to players who pressed E on the chip ("linked", at most 8; the link ends at 40 m, on Hide, or when the chip stops), a window only within 30 s of the E and within 12 m, and a player is told once, in fixed words, that the chip can show a panel and where to hide it (pause menu, Script panels). They have 2 panels, 12 elements, 80 letters, 2 kB a second; a world panel only on the chip itself or a prop of the same owner within 12 m. Trusted chips may also show to `"all"` or chosen players, use the centre `card` slot, `priority`, free points in the world, `ui.notify("all")` and `game.hud_part` / `game.hud_label` (both undone when the chip stops; the player's own "Show standard HUD" in the pause menu wins). `p:hide(player?)`, `p:close()`, `p:remove(key)`. `to` is `"all"`, `"users"` (players who pressed E on the chip; default), a player or a list of players.
Texts are cleaned (no `[ ] < >`, no control characters) and shown as plain text. Limits (trusted): 8 panels per chip, 32 elements, 200 letters, 50 list rows, 16 kB a second out per owner;
a window can be shown to a player 20 times a minute per chip, once a second over all chips; after a player closes a window it waits 10 s (twice as long each time within a minute, at most 5 minutes). A player's own E on the chip always opens its window (no limit, no wait). `ui.confirm` and `ui.choose` ask one player each: two players can be asked at once, asking the same player again answers the first question with no. `game.hud_part` and `game.hud_label` also work when nobody is near the chip. A new upload replaces what the old code hid in the HUD: delete the line and the banner is back. At most 6 script panels show on one player's screen (priority, then the oldest).
Panels follow the chip: they go when it stops, fails, is deleted or loses its owner's trust, and a new upload updates panels with the same id in place (an open window stays). A player can Hide a script's panels in the pause menu.
server.cfg `[server]`: `script_ui = all|trusted|off` (who may draw panels at all), `script_ui_hud`, `script_ui_windows`, `script_ui_world`, `script_ui_hud_parts` (true/false, one switch per kind), `script_ui_bytes` (bytes a second per owner), `script_ui_panels`, `script_ui_elements` (ordinary chips). Admin `/chips` lists chips per player with their panels and bytes a second, the busiest first. Examples in the chip editor: Script UI shop stand, round HUD, sign in the world.
