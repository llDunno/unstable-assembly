# Script UI: letting BlockLua chips put things on the screen

Status: steps 1 to 7 of section 8 are built on agent/next_ui (see game/docs/DESIGN.md "Script UI"); decisions 1 and 2 of section 11 were built as the plan proposed them (ordinary chips may show UI to linked players, the seven parts may be hidden) and are not yet confirmed by the owner. Phones were dropped by the owner, so nothing here is touch work. The text below is the plan as written 2026-12-23 from the code in the `agent/plans` worktree and the research notes on how other
games do this; the two collector bugs of section 12 were confirmed by a run and fixed first. Checked a second time against the code the same day; section 12
lists what that changed.

Short version: a chip gets a `ui` table. It declares **panels** made of **typed elements** (text, bar, timer, icon, button, list)
and names a **screen slot** or a **thing in the world**. The server keeps the state, sends only what changed, and the client draws
it with the game's own theme inside the slot system. The client also draws a frame the script cannot change ("Script: name, by
player"), owns Close, focus and animation, and hides all script UI while a real dialog is open. Scripts still run only on the
server; only clicks cross the network.

---

## 1. What is there today (verified in code)

| Fact | Where |
|---|---|
| `game.hud(key, text, id?)`, `game.timer(seconds, label?, id?)`, `game.announce(...)` exist only in the `game` table, which is attached only to trusted chips and re-checks trust on every call | `game/logic/logic_game_api.gd:26` (list), `:29-36` (`_ok`), `:136-142`, `:358-368` |
| HUD text store: 8 lines, 80 letters, keys of 16 letters, keyed by text only, one store for all and one per peer. Two chips with the same key overwrite each other | `game/share_builds/share_manager.gd:48-53`, `:361-366` |
| Any change marks all dirty; every 0.2 s the full set goes to every ready player. A late joiner asks with `SYNC_REQ` | `share_manager.gd:149-150`, `:374-387` |
| HUD lines of a chip are never removed when the chip stops, errors or is deleted: only `logic_game_api.gd:361,367` call the store, and `_on_prop_removed`, `halt`, `stop_chip` do not touch it. Only a leaving *viewer* is cleaned | `logic_manager.gd:250-264`, `:589-598`, `:734-737`; `share_manager.gd:75` |
| The client draws these lines on its own CanvasLayer (layer 9) at fixed anchors, outside the slot system | `game/share_builds/cart_hud.gd:14-33` |
| Two more fixed layers outside the slots: script/upload toasts (layer 61, top centre) and share messages (layer 62) | `game/logic/toast_layer.gd:7-15`, `game/share_builds/share_client.gd:69-73` |
| The slot system: named slots in containers (`toast left left_low banner score card announce end warn feed right right_low hint hotbar low_right`), `adopt(slot, control)`, `card(key, ...)` with `CARD_MAX 2`, `warn(key, ...)` with `WARN_MAX 3`, and `_adapt()` that drops things in steps when the window is short | `game/ui/screen.gd:5-22`, `:23-24`, `:142-151`, `:230-237`, `:303`, `:421` |
| Interface size 75 to 150 % is the window's content scale, so anything built from Controls scales by itself | `game/comfort/comfort.gd:68-79` |
| Reduced motion is asked in one place | `game/ui/motion.gd:1-14` |
| Real prompts: `Dialog.ask_password`, `ask_choice`, `show_message`: centred 560 px panel over a 55 % black dim | `game/ui/dialog.gd:14-22`, `:43-59` |
| Mouse and hotkeys: `UIRoot._input` returns at once while `Engine.get_meta("ui_modal")` is set or a dialog is open; `_modal()` lists pause, settings, dialog, wardrobe, store. About 25 other files (gate, holo, machine, inventory, mode shops, ...) set `ui_modal` themselves and handle Esc. It is one shared true/false: nobody knows who set it, and any panel that closes clears it for all | `game/ui/ui_root.gd:392-394`, `:405`, `:438-449`; `game/gate/gate_dialog.gd:93-105` |
| Text shown to others is cleaned: no control characters, none of `[]<>`, length cap | `game/ui/interface_msg.gd:26-29` |
| World text already has a no-overlap layout that keeps clear of the banner and hotbar | `game/ui/world_labels.gd:1-21`, `:30-39` |
| Chips: events run through `run_fn`, start to end in one go. `busy` is only true while the chip's own code is on the stack, so the queue of 16 fills only when a native causes another event of the same chip. A click from the network never meets a busy chip | `logic_manager.gd:525-562` |
| The collector (`BLVm.gc`) follows `nvm.roots` one level: functions and tables directly in a rooted Array or Dictionary, and Arrays in Arrays. It does **not** look into a Dictionary inside an Array. So `g.rules` (name -> function) is safe, but the functions in `g.timers` (an Array of Dictionaries) are not marked | `bl_vm.gd:300-347`; `logic_manager.gd:692`; `logic_api.gd:123` |
| An uncaught `c.fail` in an event stops the whole chip (`halt`). `game.*` calls also fail that way where nobody is near | `logic_manager.gd:548-549`; `logic_game_api.gd:30-37` |
| `Gadget.owner_name` is who placed the prop. Who uploaded the running code is only kept as `author_uid`; with shared props or as admin that can be someone else | `logic_manager.gd:221`, `:789-791`, `:863` |
| Hot swap builds a new VM, runs its main, and on failure puts the old VM back; `state` survives, functions do not | `logic_manager.gd:668-722` |
| E on a chip calls `on_use(player)` when the player is within 9 m | `logic_manager.gd:110`, `:125-128` |
| Method calls `obj:method()` are in the language | `game/logic/bl_parser.gd:217-225`, `:248` |
| Limits per trust tier live in one dictionary | `game/logic/logic_perm.gd:67-76` |
| Hubs under LogicManager (arcade, exhibit, gates, holo) each have `setup` and `player_left`; only arcade is synced from `SYNC_REQ`, which the listen host never sends | `logic_manager.gd:40-43`, `:79-82`, `:131-135`, `:910-911`; `logic_client.gd:37-38` |
| Message handlers carry a schema and a rate; the bucket holds `rate * 2 + 2` messages. Reliable messages over the rate count as violations: 20 within 10 s **kick** the player | `game/core/net.gd:98-101`, `:177-178`, `:202-217` |
| Cartridge and round modes send chips the events `player_joined player_left player_spawned player_killed score phase round_end`, with the player as `peer`, `victim` or `attacker` | `game/modes/round_mode.gd:172-209` |
| On a listen host `Net.send(1, ...)` calls the host's own client handler directly | `net.gd:4-7` |

Assumed, not verified:
- Message ids **640 to 659 are free**. A search for `const NAME := NNN` across `game/` found nothing from 631 to 659 (630 is `PULSE`,
  660 is taken). Ids defined in another form would not show up in that search; check again before reserving.
- No gamepad or touch input today (0 matches for joypad or screen-touch in `project.godot` and `core/input_setup.gd`).
- No visual block editor exists in the code (only `docs/TODO.md` mentions one; `game/blocklogic/` is signal blocks in the world).
  Its plan is `docs/plans/BLOCK_CODING.md`: any `ui` call works there as a generic call block; special blocks come later.
- Icons: `Marks.Kind` (`game/ui/marks.gd:12`) has only five signs (usable, danger, goal, unbreakable, teammate); `UIKit.item_texture`
  (`ui_kit.gd`) gives a picture for items and blocks and may return nothing. Enough for a first version, but no coin, clock or heart.

---

## 2. What players and authors see

### 2.1 The player

- A script panel looks like the game: dark neutral panel, the game's font, amber only for the one accent. It always has a thin
  header the script cannot change or hide: a chip mark, the word SCRIPT, the title and "by <who uploaded the code>".
- HUD panels sit in the rails (left or right of the screen) or as a card under the banner. They never cover the hotbar, the health
  bar, chat, warnings, the big announcement or the result panel, because they live in the same containers as everything else.
- A window (a panel with buttons) frees the mouse. It has Close in the same corner every time, and Esc closes it at once without
  asking the server. It is not dimmed and not centred like the game's own dialogs, so it cannot pass for one.
- While a real dialog, the pause menu, settings or another game panel is open, script UI is not visible and not clickable.
- Pause menu, new row "Script panels": a list of the scripts now showing something (title, author), each with "Hide" and "Hide all
  from this player", and "Hide all". Hidden stays hidden for the session. "Show standard HUD" brings back any HUD part a script hid.
- World panels hang on the chip or prop they belong to, like the "Chip running" labels do now, get shorter with distance and then go.
  They start with the chip mark, and show the author's name when you stand near.

### 2.2 Three examples

**A. Shop stand (ordinary player's chip, no trust needed).** E on the chip opens a window for that player.

```lua
--@outputs Sold
local shop = ui.panel("shop", {title = "Mushroom stand", kind = "window"})
shop:text("gold", "")
shop:list("goods", {"Red cap  3", "Glow cap  8", "Giant cap  20"}, function(player, i)
  outputs.Sold = i                      -- a wire carries it on (the same number twice is one signal)
  shop:set_for(player, "gold", "You chose item " .. i)   -- only this player sees it
end)
shop:button("bye", "Done", function(player) shop:hide(player) end)

function on_use(player) shop:show(player) end
```

```
            +--------------------------------------------+
            | [chip] SCRIPT  Mushroom stand   by Rowan  [x]|
            |--------------------------------------------|
            |  You chose item 2                          |
            |  > Red cap  3                              |
            |    Glow cap  8                             |
            |    Giant cap  20                           |
            |                                  [ Done ]  |
            +--------------------------------------------+
              Esc closes. Arrow keys and Enter work.
```

**B. Round HUD for a scripted mode (trusted chip in a cartridge).** Everyone sees it; the standard banner is hidden while the chip
runs. `score` is an event the round modes really send.

```lua
local hud = ui.panel("round", {title = "Mushroom hunt", slot = "right", to = "all"})
hud:timer("left", 180, {label = "Time"})
hud:bar("team", 0, {label = "Basket", color = "green"})
hud:text("mine", "You: 0")
game.hud_part("banner", false)

function on_game(name, data)
  if name == "score" then
    state.total = (state.total or 0) + 1
    hud:set("team", state.total / 40, {over = 0.4})            -- the client eases the bar
    hud:set_for(data.peer, "mine", "You: " .. data.score)      -- one player's own value
  end
end
```

```
                                                   +-----------------------+
                                                   | [chip] SCRIPT         |
                                                   | Mushroom hunt by Rowan|
                                                   |  Time        2:41     |
                                                   |  Basket  [#####-----] |
                                                   |  You: 7               |
                                                   +-----------------------+
                                                     (right rail, under the kill feed)
```

**C. A sign in the world (ordinary chip).** Hangs over the chip, seen by anyone near.

```lua
--@inputs Level
local sign = ui.panel("tank", {at = "chip", range = 20})
sign:text("name", "Water tank")
sign:bar("lvl", 0, {color = "blue"})
function on_input(name, v) if name == "Level" then sign:set("lvl", v / 100) end end
```

```
                 [chip] Water tank
                 [######----]          <- placed by WorldLabels: never over the banner,
                     |                    never on top of another label
                  (the chip)
```

---

## 3. The API, first version

One new global, `ui`, on every chip (what it may do depends on trust, section 6). Trusted chips also get two calls in `game`.

### 3.1 Panels

`ui.panel(id, opts) -> panel`. Calling it again with the same id returns the same panel and updates its options in place; declaring an
element again with the same key updates it and replaces its function. So a script that builds its panel inside `on_use` is fine.
A panel cannot be kept in `state` (functions and methods do not survive a new upload): make it at the top of the script.

| Option | Values | Default | Notes |
|---|---|---|---|
| `title` | text, 32 letters | `"Chip"` (chips have no label of their own today) | shown in the fixed header after SCRIPT |
| `kind` | `"hud"`, `"window"` | `"hud"`, or `"world"` when `at` is given | |
| `slot` | `"left"`, `"right"`, `"left_low"`, `"right_low"`, `"card"` | `"right"` | hud only; names of `GameScreen` slots. A window has one fixed place |
| `to` | `"all"`, `"users"`, a player id or table | `"users"` | `"all"` is trusted only. `"users"` = players who pressed E on the chip (section 6) |
| `at` | `"chip"`, a prop id, `{x,y,z}` | none | makes a world panel; a free point is trusted only |
| `range` | 4 to 40 m | 20 | world only; chip labels today stop at 26 m (`world_labels.gd:19`), script labels bring their own number |
| `priority` | 0 to 9 | 5 | trusted only; who stays when a slot is full |

Panel methods:

| Call | Does |
|---|---|
| `p:text(key, text, opts?)` | a line of text. opts: `size` `"small" "normal" "large"`, `color` (palette name), `right` (a second text at the right edge, for "label   value") |
| `p:bar(key, value 0..1, opts?)` | a bar. opts: `label`, `color`, `text` (shown on the bar) |
| `p:timer(key, seconds, opts?)` | counts down on the client from an end time. opts: `label`, `up = true` to count up. Turns red under 10 s like the cartridge timer does now (`cart_hud.gd:54-58`) |
| `p:icon(key, name, opts?)` | a picture from the fixed set (the five mark names, items and `block:` ids) with optional `text` beside it |
| `p:button(key, text, fn, opts?)` | **window only.** `fn(player)`. opts: `enabled`, `style` `"normal" "primary" "danger"`. Buttons declared one after another share a row (at most 3) |
| `p:list(key, rows, fn?, opts?)` | rows = array of texts. Without `fn` it is display only and allowed in a hud panel. With `fn(player, index, text)` it is window only. Scrolls by itself. opts: `selected` |
| `p:set(key, value, opts?)` | changes an element in place for everyone. `value` is the text, the 0..1 number, the seconds, the icon name or the row array. opts may carry `enabled`, `visible`, `color`, `label`, `over` (seconds the client takes to ease a bar) |
| `p:set_for(player, key, value, opts?)` | the same, but only that player sees it, until the next `set_for` or `p:clear_for(player, key)`. A call of its own, because a player and `opts` are both tables and could not be told apart in `set` |
| `p:remove(key)` | removes one element |
| `p:show(player?)` | shows it (a window needs a player). Returns `"ok"` (sent, not yet seen), `"cooldown"`, `"busy"` (that player has another chip's window open), `"refused"` (also: the player is gone), `"hidden"` or `"off"` at once; it never waits for the client |
| `p:hide(player?)` | hides it for one player or for all |
| `p:close()` | removes the panel everywhere |
| `p.on_close = function(player, reason) end` | reason: `"player"` (Esc or Close), `"busy"` (the client could not open it), `"away"` (walked 12 m off, or left the game), `"hidden"` (Hide in the pause menu) |

A `player` is the table an event hands over, or a player id. A player who has just left is never an error: the call does nothing.
Without that rule a normal leave would stop the chip.

Mistakes get a plain message with the fix, because an error stops the chip: `shop.text("a", "b")` says "use shop:text(...) with a
colon"; `button` on a HUD panel says "buttons need kind = 'window'"; an unknown colour or slot lists the allowed ones. A bar or timer
value that is not a finite number (0/0) counts as 0. Using a closed panel does nothing and writes one console line.

Elements stack top to bottom in the order they were first declared. There is no position, size in pixels, layer or font.

Colours are names: `white muted amber green red blue`, and `team1`, `team2`. The client maps them to the theme and, for players who
chose a colour-blind palette, to that palette.

### 3.2 One-call helpers (built on a window)

| Call | Does |
|---|---|
| `ui.confirm(player, text, fn(player, yes))` | text and two buttons. Closing, busy or refused counts as no, so `fn` always runs once, unless the chip stops |
| `ui.choose(player, title, options, fn(player, index, text))` | a list of up to 12 choices |
| `ui.notify(player or "all", text, kind?)` | a short line in the toast slot, always with the chip mark and title in front so it cannot pass for a system message. kind `"info" "good" "bad"`. Ordinary chips: linked players only, one per 3 s each. `"all"` is trusted only |

### 3.3 Other

| Call | Does |
|---|---|
| `ui.budget()` | returns bytes left this second, panels left, elements left: a script can see its own limits |
| `ui.users()` | the players now linked to this chip |
| `game.hud_part(name, on, id?)` | trusted. Shows or hides a part of the standard HUD for all or one player: `banner score feed hint hotbar ammo crosshair`. Undone when the chip stops. Two chips: hidden while any of them hides it |
| `game.hud_label(name, text, id?)` | trusted. Other words for `"title"` and `"objective"` in the banner (a scripted mode names itself). 40 letters. Two chips: the last call wins |

`game.hud`, `game.timer` and `game.announce` keep working unchanged for the script author. Inside, `game.hud` becomes a
panel owned by the chip and `game.timer` a timer owned by the chip (section 8, step 1), so they also get cleaned up.

### 3.4 Not in the first version

- **Text or number entry.** When it comes: never a masked field, always with the fixed line "The script sees what you type. Never
  type a password here.", and only in a window.
- Sliders, checkboxes, tabs, two-column layout, tables with columns.
- Binding on the client ("this bar follows my health", "this marker follows prop 12", compass and radar marks).
- Buttons on HUD panels picked with number keys; buttons on world panels picked by aiming.
- Windows for a player seated on a control seat wired to the chip.
- Images from a script (pixel art rows as `gfx.image` has), sounds tied to UI.
- Gamepad and touch: the client already owns focus order, so this is client work only.
- A visual block editor: one block per call in 3.1 to 3.3.
- Never, in any version: pixel positions or a free canvas on the HUD, rich text, links, clipboard, running chat commands from a
  button, a window that cannot be closed, hiding health, chat, warnings, votes, the result panel or the pause menu.

---

## 4. Rules the client keeps, whatever the script says

1. **The frame.** Header with chip mark, SCRIPT, title, author. The author is the player who **uploaded** the running code: a new
   `Gadget.author_name`, set where `author_uid` is set (`logic_manager.gd:863`) and saved with the chip. Not `owner_name`: with shared
   props somebody else can put code on your chip, and the frame would blame you. Unknown author (foreign save, cartridge): "by unknown".
   Only chips the game itself places say "by the game". Never "by server", which reads like an official message.
2. **Real dialogs win.** While `UIRoot._modal()` is true or `ui_modal` was set by another panel, a script window closes ("busy") and HUD
   panels are hidden. The view does this itself: `Hud.dim` covers only the five menus of `_modal()`, not `ui_modal` (`ui_root.gd:457`).
   To know who set the flag, the script window sets `ui_modal` to `2` instead of `true`. All readers only test it as yes/no, so they
   keep working; another panel writes `true` over it, and the window sees "not 2 any more" and closes without touching the flag. A script window never opens over chat typing, the spawn menu,
   the chip editor, a vote or the result panel: the client answers "busy" and shows nothing.
3. **One window at a time** for all scripts together. A second one from another chip gets `"busy"` and is not kept for later (a window
   that pops up long after its reason is worse than none); from the same chip it replaces.
4. **Esc and Close are local.** The window goes at once, then the server is told. Esc is handled in `_unhandled_input`, as
   `gate_dialog.gd:110` does: in `_input` the flag could be cleared before `UIRoot._input` sees the same key, and the pause menu opens.
   **No stray clicks:** buttons and Enter do nothing for the first 0.3 s, since a trusted chip can open a window while somebody shoots.
5. **Cooldown.** After a player closes a window, that chip cannot open one for that player for 10 s; each further close within a
   minute doubles it, up to 5 minutes. The player's own E on the chip always opens it. The server keeps this too.
6. **Focus.** Keyboard only from day one: arrows move, Enter presses, Esc closes. If the focused button goes away or is disabled,
   focus moves to the next one, else to Close.
7. **Size, theme, motion.** Built from `UIKit` controls inside containers, so interface size applies. Bars ease through `Motion`;
   with reduced motion they jump. No blinking, no shaking, no script-chosen animation.
8. **Text.** Every string goes through `IMsg.clean` on the server and is shown in a plain `Label` (never rich text).
9. **Short windows.** Script HUD panels are the first thing `GameScreen._adapt()` drops when the window is too short, before any
   of the game's own cards. Its levels 0 to 4 have fixed meanings (`screen.gd:418-445`, `hud.gd:72`), so this is a step of its own
   **before** level 1: hide the script rooms, remember their height, and bring them back only when that height fits again. A script
   must not push the game to level 1, which would cost the player a warning.
10. **Slots stay full-size for the game.** A rail shows at most 2 script panels and a script card counts toward `CARD_MAX`, where a
    mode's own card always pushes a script card out, never the other way round.

---

## 5. Network

Ids 640 to 649 (to be confirmed free, section 1). All on the reliable control channel.

| Id | Dir | Payload | When |
|---|---|---|---|
| 640 `UI_PANEL` | S->C | `[pid, panel id, version, head {title, kind, slot, at, range, author name}, elements [[key, type, value, opts], ...]]` | a panel appears for this viewer, its layout changed, or a late joiner syncs |
| 641 `UI_SET` | S->C | `[pid, panel id, version, [[key, field, value], ...]]` | values changed; only the latest value of each field |
| 642 `UI_DROP` | S->C | `[pid, panel id]`, `""` = every panel of that chip | hidden, closed, chip gone |
| 643 `UI_PARTS` | S->C | `[hidden part names, labels {name: text}]` | the merged result of all `game.hud_part` and `hud_label` for this viewer |
| 644 `UI_CLICK` | C->S | `[pid, panel id, version, key, index]` | a button (index 0) or list row was pressed. Rate 6/s; the client itself sends at most 4/s |
| 645 `UI_CLOSED` | C->S | `[pid, panel id, reason]` | the player closed it, or the client was busy. Rate 4/s; the client sends at most 2/s and holds the rest back |
| 646 `UI_MUTE` | C->S | `[pid, scope, on]`, scope 0 this chip, 1 all chips of its author, 2 all scripts | Hide in the pause menu. Rate 2/s |
| 647 `UI_SYNC` | C->S | `[]` | after loading, on `Game.session_ready` (as `share_client.gd:54-55` does), also from the listen host. Rate 1/s |
| 648, 649 | | | spare |

How sending works:
- The server store is keyed by **(chip pid, panel id)**, elements by key. Nothing is keyed by title or by anything a client sends.
- The client's own limits matter: a reliable message over its rate is a violation, and 20 of those in 10 s kick the player
  (`net.gd:212-217`). Without them a mashed Enter key, or a chip that makes the client answer "busy" again and again, would kick an
  honest player.
- `version` goes up when the set of elements changes (added, removed, reordered) **and when the rows of a clickable list change**, else
  a click on row 2 could buy what has just moved to row 2. Other value changes do not change it.
- Nothing is sent from inside a script call, only in the hub's own tick. On a listen host `Net.send(1, ...)` runs the client handler
  at once, and its answer would come back while the chip is still busy.
- Changes are collected per panel and flushed **10 times a second**. Ten `set` calls on one bar in one tick send one value.
- Each viewer gets only the panels addressed to them. Per-player values are stored as an overlay on the shared value and sent
  only to that player.
- A timer is sent as "ends in N seconds"; the client counts. A bar with `over` is sent once with its target.
- World panels go only to players within `range + 10 m` of the anchor, checked twice a second; leaving sends `UI_DROP`.
  A panel can arrive before its prop is there: the client keeps it until the prop comes.
- **Late joiner:** `UI_SYNC` sends `UI_PANEL` for every panel that
  viewer should see, then `UI_PARTS`.
- **Listen host:** the server store and the client view are two objects; the client handler does not skip on the host, because the
  view is not state the server already changed (`net.gd:4-7`).

Limits (new keys in `LogicPerm.limits`, each with a `script_ui_*` setting in server.cfg):

| Limit | Ordinary chip | Trusted chip |
|---|---|---|
| Panels per chip | 2 | 8 |
| Elements per panel | 12 | 32 |
| Text length | 80 | 200 |
| All text of one panel, bytes | 2 kB | 8 kB |
| List rows / row length | 12 / 40 | 50 / 80 |
| Per-player overlays per panel | 8 players | all players |
| Bytes out per second, per owner (size x viewers) | 2 kB, burst 8 kB | 16 kB, burst 64 kB |
| `show` attempts per player per minute | 6 | 20 (all chips together: one per second per player) |
| Clicks handed to one chip per second | 5 | 20 |
| Viewers of one hud panel | linked users only, at most 8 | all |

Over the byte budget: changes stay queued (latest value only) and go out when the budget refills; a new panel waits
the same way, viewer by viewer. It is not dropped: 3 kB to 32 players is more than one burst, and a fair panel would vanish. After 2 s
of waiting the owner gets one console line. Over a count limit: the call fails with a normal script error
("too many panels (2)"), like "too many timers" does (`logic_api.gd:122`). On a viewer, at most 6 script panels in total show at
once; beyond that the lowest priority and then the oldest waits.

Clicks on the server (`_sv_ui_click`), all must hold or the click is dropped without a word:
1. The sender is a ready player (the peer id comes from the connection).
2. That panel exists, is of that version, and is now shown to that player.
3. The key is a button or a list with a callback, visible and enabled for that player; the index is inside the list.
4. For a window of an ordinary chip: the player is still within 12 m of the chip (the keypad's rule is 10 m, `logic_manager.gd:900`). The
   hub closes the window ("away") at the same distance, so a player never presses a button that does nothing.
5. The per-chip click rate is fine, the chip is running, and its owner's instruction budget for this second is less than half used.
   `run_fn` **halts** the chip when that budget is gone (`logic_manager.gd:533-534`): without this check visitors could stop a shop by
   clicking.

Then `lm.run_fn(g, fn, [player table, index, row text], 0)`. The chip is never busy at that moment
(section 1), so clicks do not queue. The script gets the player from the server, never an id the client wrote.

Clean-up, one function `ScriptUiHub.drop_chip(pid)` that removes the chip's panels, callbacks, HUD parts, labels and links and
sends `UI_DROP [pid, ""]`. Cooldowns and Hide stay until the chip prop is gone: else a restart, which any owner can do, resets them.

| Event | Hook |
|---|---|
| Chip prop removed | `_on_prop_removed`, `logic_manager.gd:250`, before `_dispose_chip` (`:256`) |
| The prop a world panel hangs on is removed, changes owner or moves out of reach | removal: `_on_prop_removed` **above** the early return for props that are no gadget (`:254`); the rest: hub tick |
| Chip halts on an error | `halt`, `:589` |
| Chip stopped by owner or admin | `stop_chip`, `:734` |
| Author loses trust | `_refresh_trust`, `:621` (runs once a second; every trusted `ui` call also asks `chip_trusted` itself, as `game` does): panels to `"all"`, HUD parts and labels go; what an ordinary chip may have stays |
| Viewer leaves | `player_left`, `:131`: links, overlays, cooldowns of that peer; `on_close(player, "away")` |
| Session change | the hub lives under LogicManager, which is rebuilt with the world; the client view clears on `Game.session_started` |
| Player unlinks (walks 40 m away, or Hide) | hub tick, twice a second |

**Hot swap** (`upload_code`, `:668-722`): UI calls made while the new VM's main runs go to a staging store. If the upload fails,
staging is thrown away and the old panels and callbacks stay (the old VM is put back, `:703-709`). If it succeeds, staging replaces
the old set: panels with the same id are updated in place by diff, so nothing flickers and an open window stays open; panels the
new code no longer declares are dropped. Callbacks are functions of the new VM. They and the panel tables (for
`on_close`) go into **one flat Array** `g.ui_roots` that is part of `nvm.roots` (`:692`) and is only changed in place. Not in
dictionaries per element: the collector would not find them there (section 1), and buttons would go dead after the first collection.

Chips that sleep because nobody is near (`anchors.chip_may_run`, `:515`) keep their panels; nothing changes until they wake.
`on_game` and clicks still reach a sleeping chip, so `ui` calls must **not** use `LogicGameApi._ok()`: it fails, and so stops, a chip
where nobody is near (`logic_game_api.gd:34-36`). `ui` checks trust only. `game.hud_part` and `hud_label` keep the `game` rule.

---

## 6. Permissions and abuse

Tiers:

| Tier | Who | May |
|---|---|---|
| 0 | any chip | world panels on its own chip or on a prop of the same owner within 12 m (the ordinary `block_range`, `logic_perm.gd:70`) |
| 1 | any chip | a window for a player who pressed E on it in the last 30 s; a hud panel for linked users |
| 2 | trusted chip | hud panels to `"all"` or any player; windows without E (still under busy, cooldown and attempt limits); `ui.notify` to all; a world panel at a free point |
| 3 | trusted chip | `game.hud_part`, `game.hud_label` |

"Linked" = the player pressed E on the chip. The client says once, in the warn slot: "This chip can now show a panel. Pause menu:
Script panels". Today E does nothing on a chip without `on_use` (`logic_manager.gd:126`); a chip that declared a panel for `"users"`
must take the E too, else a chip that only has a HUD panel can never be linked. The link ends when they walk 40 m away, hide it, or the chip stops. The owner is not linked by default either.

server.cfg `[server]`, read in `LogicPerm.load_config`:
- `script_ui = "all" | "trusted" | "off"` (default `"all"`): who gets the `ui` table at all.
- `script_ui_world`, `script_ui_hud`, `script_ui_windows`, `script_ui_hud_parts` = true/false, one switch per kind.
- `script_ui_bytes`, `script_ui_panels`, `script_ui_elements`: the numbers of section 5.
- Admin chat: `/chips` (exists, `logic_manager.gd:983-988`) lists chips per player in one line that is cut at 200 letters (`:612`). It
  gains panels and bytes per second **per player**, busiest first; per chip does not fit.
  `/chipstop` already stops a player's chips and so clears their UI.
- League robots, and AI-written chips where the server does not trust those, are ordinary chips here (`chip_trusted`, `:182-185`).

Abuse and what stops it:

| Abuse | Stop |
|---|---|
| A fake password or "system" dialog | No text entry in v1. Fixed SCRIPT header with author name; notes and world panels carry the chip mark too. Never dimmed, never centred, closed while any real dialog is up. Real dialogs draw above |
| Covering the game's own UI | Slots only; containers push, never overlap. No centre slot for scripts except one card |
| Trapping the player | Esc and Close are local; one window at a time; pause menu Hide and Hide all |
| Nagging (reopen until they give in), pressure on children | Cooldown that doubles; attempts counted, not only successes; no script-made countdown can close or auto-press anything; Close is always in the same place; no blinking |
| Flooding the network | Byte budget per owner times viewers; latest-value merging; 10 Hz flush; count limits |
| Flooding the server with clicks | `Net.on_server` rate, per-chip click rate, version and visibility checks |
| Impersonating another chip or player | Keys are (pid, id); the frame shows the uploader's name as the server knows it, in its own place; titles are never identity |
| Rude or misleading text | `IMsg.clean`; same chat rules as `game.chat`. Reporting stays with the existing moderation; the pause list names title and author so a player can tell an admin |
| Hiding the HUD to grief | Trusted only, named parts only, never health, chat, warnings, votes, results, pause; undone on stop; "Show standard HUD" in the pause menu wins locally |
| UI left behind | `drop_chip` on every exit path (section 5) |
| Getting an honest client kicked for flooding | The client holds its own clicks and "closed" answers below the server's rate; `show` is limited per player over all chips |
| Stopping somebody's chip by clicking | Clicks are dropped, not run, when the owner's instruction budget is half used |
| Hidden chip, so the author places another | Hide works per author too |
| A stuck mouse | The window sets and clears `ui_modal` in one place, also on `tree_exiting` and on session change, as `gate_dialog.gd:93-105` does |
| Server cost hidden from the admin | `/chips` shows UI cost per chip |

---

## 7. Where it goes in the code

New files (folder `game/scriptui/`):

| File | Side | Holds |
|---|---|---|
| `sui_msg.gd` | both | message ids 640 to 649, element type names, colour names, limits that both sides need |
| `script_ui_hub.gd` (`ScriptUiHub`) | server (+ creates the client view) | the store, staging for hot swap, flush, budgets, links, cooldowns, click checks, `drop_chip`, `sync_to(peer)`, `player_left(peer)`. A hub under LogicManager beside arcade, exhibit, gates, holo |
| `logic_ui_api.gd` (`LogicUiApi`) | server | the `ui` table and panel method table for one chip, attached like `ArcadeApi` |
| `script_ui_view.gd` | client | receives 640 to 643, owns the panel controls, puts them in slots, applies HUD parts |
| `script_ui_panel.gd` | client | builds one panel from `UIKit` parts: frame, header, elements, in-place updates |
| `script_ui_window.gd` | client | the one window: mouse, `ui_modal`, focus order, Esc, busy check, Close |
| `script_ui_list.gd` | client | pause menu page "Script panels" |

Changes to existing files:

| File | Change |
|---|---|
| `game/logic/gadget.gd` | `author_name`, `ui_roots` |
| `game/logic/logic_manager.gd` | `author_name` set in `_sv_code_part` and put back when the upload fails (`:862-867`), saved and loaded (`:1015`, `:1026`, not from a foreign save); `var sui: ScriptUiHub` and setup (`:40-43`, `:79-82`); calls to `sui.drop_chip` in `_on_prop_removed`, `halt`, `stop_chip`, `_refresh_trust`; `sui.player_left` in `player_left`; staging begin/commit/discard around `run_main` in `upload_code`; `g.ui_roots` in `nvm.roots`; note the link in the chip branch of `on_use` (`:125-128`) before the `has_function` test |
| `game/core/proto.gd` | `VERSION` 6: an old client would show no script HUD at all and send the old request |
| `game/tests/l2_unit.gd:365-376`, `l2_listen.gd:126-127` | they use `hud_text`, `_hud_for` and `CartHud` directly: move to the hub in step 1 |
| `game/mcp/mcp_docs.gd`, `docs/SHARING_BUILDS.md:37` | the API text AI helpers and cartridge makers read |
| `game/logic/logic_api.gd` | `LogicUiApi.attach(lm, g, vm)` after `ArcadeApi.attach` (`:38`) |
| `game/logic/logic_game_api.gd` | `hud_part`, `hud_label` added to the list (`:18-26`); `f_hud` and `f_timer` (`:358-368`) call the hub instead of `share` |
| `game/logic/logic_perm.gd` | `script_ui*` settings; `ui_*` keys in `limits()` |
| `game/share_builds/share_manager.gd` | remove `hud_text`, `hud_timer`, `_hud_for`, `_flush_hud`, `HUD` (`:23`, `:48-53`, `:359-387`) once step 1 is in; `SYNC_REQ` (438) only sends the HUD, so it and `share_client._sync` go too |
| `game/share_builds/cart_hud.gd`, `share_client.gd:15,43,51` | CartHud goes; its timer look (`cart_hud.gd:54-58`) moves into the timer element; `game.timer` shows in the `score` slot, under the banner where it is now |
| `game/ui/screen.gd` | `script_room(slot)`: a sub-container at the end of each rail slot so script panels come after the game's own; script panels counted in `_adapt()` as the first thing to go; a script card never pushes a mode card |
| `game/ui/hud.gd` | `set_parts(hidden, labels)`: visibility of banner, score, feed, hint, hotbar, ammo, crosshair (today without a variable, `:65`) goes through one place that also keeps the HUD's own reasons to hide them (`:72`, `:166`, `:302`) |
| `game/ui/ui_root.gd` | owns the script window node; `_modal()` unchanged (the window uses `ui_modal`); tells the view when a real overlay opens |
| `game/ui/pause_menu.gd` | button "Script panels" (shown only when something is there) and "Show standard HUD" |
| `game/ui/world_labels.gd` | a third kind `SCRIPT` and a source that is not a `Label3D`: lines plus an optional bar, placed by the same layout; `RANGE` is per kind today, script labels need their own |
| `game/logic/toast_layer.gd`, `share_client.gd:69-79` | moved into the `toast` slot (step 1), so `ui.notify` has a slot to use |
| `game/logic/README.md`, `game/logic/logic_examples.gd` | the API text and the three examples of this plan |
| `docs/TODO.md:39` | mark the item as planned, then done per step |

Panel methods: one shared method table per VM, set as `__index` of each panel table (metatables exist, `bl_vm.gd:269`), so a panel costs
the script's memory limit a few entries, not fifteen. A method finds its panel by the chip and the `id` in the table; a script that
fakes the table reaches only its own panels.

Not touched: the interpreter (`bl_*.gd`) and `Net`. The ids live in `sui_msg.gd` like `IMsg` does for 360 to 379.

---

## 8. Build steps

Each step ends in something a person or a test can check. Sizes are lines of GDScript, rough.

| # | Step | Ends in | Size |
|---|---|---|---|
| 1 | **Old HUD into the slots, keyed by chip.** Hub with a store keyed (pid, id), 640/641/642/647, 10 Hz merged flush, late join, `drop_chip` on all exit paths, `author_name`, **hot-swap staging** (needed from the first step: once lines belong to a chip, a new upload must clear the old ones and a failed one must not). `game.hud` becomes a hud panel in the left rail, `game.timer` a timer in the `score` slot. Old l2 tests moved. CartHud and the two toast layers move into slots | A cartridge that uses `game.hud` looks right at 75, 100 and 150 %; two chips with the same key no longer clash; deleting the chip clears its lines; a late joiner sees them; a failed upload keeps the old lines | 550 new, 120 removed |
| 2 | **`ui.panel` with text, bar, timer, icon in HUD slots, trusted, `to = "all"` or one player.** Client frame and panel builder, per-player overlays, limits, `ui.budget`, pause menu page with Hide and 646 (panels for everybody need the off switch from the first day) | Example B without `hud_part` runs; changing the code while it shows does not flicker; a failed upload keeps the old panel; Hide all works and stays | 600 |
| 3 | **Windows: button, clickable list, `show`/`hide`/`on_close`, `ui.confirm`, `ui.choose`.** 644/645, all click checks, client-side send limits, busy, cooldown, one window at a time, keyboard focus, hidden under real dialogs | Example A runs for a trusted chip; Esc closes with the server stopped; a forged click is ignored | 600 |
| 4 | **Ordinary chips.** Tiers 0 and 1: link on E, the one-time notice, unlink by distance, ordinary limits, `script_ui*` settings, `/chips` numbers | Example A runs from an untrusted player's chip; a second player sees nothing until they press E; walking off closes the window | 250 |
| 5 | **World panels.** `at`, `range`, interest by distance, the `SCRIPT` kind in WorldLabels | Example C; ten signs side by side do not overlap and stay clear of the banner | 300 |
| 6 | **HUD parts and labels.** `game.hud_part`, `game.hud_label`, 643, undo on stop, "Show standard HUD" | Example B in full; stopping the chip brings the banner back in the same second | 200 |
| 7 | **Docs and examples.** Each step adds its calls to the README and `mcp_docs.gd` when it lands; here: three entries in `logic_examples.gd`, admin notes for server.cfg | The examples load from the editor's example list and run | 100 |

Steps 1 to 3 are useful alone for the host's own scripted modes. Step 4 is the one that opens it to everybody and can wait for a
decision (section 11). Order of 5 and 6 does not matter.

---

## 9. Tests

Follow the existing pattern in `game/tests/` (a headless `.gd` unit, a `.sh` that starts a server and clients, a shot script).
None of these was run for this plan.

| Test | Kind | Checks |
|---|---|---|
| `sui_unit.gd` | headless, no network | store keyed by (pid, id); limits give script errors; text cleaning; merge of repeated `set` into one value; version rises only on layout change; overlay for one player does not leak to another; byte budget queue and refill; cooldown doubling; staging commit and discard; **callbacks still work after `vm.gc()`**; a player who left is no error; a bar set to 0/0; the message for `.` instead of `:` |
| `sui_clean.gd` | headless | every exit path leaves the store empty: remove prop, halt by error, stop, untrust, viewer leaves, session change; `on_close` reasons |
| `sui_net.sh` + server and two clients | network | A sees a panel for `"all"`, B joins late and gets the same; per-player value differs; click from A calls the callback with A; world panel appears and goes with distance |
| `sui_abuse.gd` (in `sui_net.sh`) | network | forged clicks: wrong version, hidden panel, disabled button, index out of range, panel of another player, a row that has just moved: no callback runs. 200 forged clicks a second: that client is kicked (`net.gd:217`), server tick time stays flat. A person mashing Enter in the real window, and a chip that opens windows nonstop: no kick. Clicking a costly button nonstop does not halt the chip; a chip that sets 1000 values a tick sends under its byte budget |
| `sui_swap.gd` | headless | hot swap with same ids: no `UI_DROP` sent, open window stays; swap that drops a panel sends one drop; failed upload sends nothing |
| `sui_ui_unit.gd` | client controls, headless with `Motion.force` | a script panel in each allowed slot does not intersect any other slot's rectangle at 1280x720 and 1920x1080 and at 75/100/150 %; with a short window script panels go first; a mode card pushes a script card out; focus moves to Close when the focused button is removed; window closed while `Dialog` is visible, and when another panel sets `ui_modal` to true (which must then stay true); one Esc does not also open the pause menu; `ui_modal` is false after every way of closing |
| `sui_shot.gd` | screenshots for a person | the three examples, light and dark sky, 75 and 150 %, reduced motion on; a script window beside the real password dialog so the difference can be judged by eye |
| extend `x_ui_unit.gd` or `pl1u_screen.gd` | existing | the old `game.hud` lines now in a slot: nothing overlaps |
| `int_soak.sh` with a HUD cartridge | existing soak | p95 tick time unchanged with 8 viewers and a panel updated every tick (target 16.6 ms, `docs/TODO.md:116`) |

By hand, once: a child-eye check of the frame (does a script window look like the game asking for something?), and keyboard only
play of example A.

---

## 10. Risks

| Risk | How likely | What to do |
|---|---|---|
| Step 1 changes how existing cartridges look (lines get the frame and move into the left rail; the timer stays under the mode box) | certain | Screenshots before and after to the owner; keep the timer's big amber digits |
| `game.hud` keys become per chip. A cartridge that used two chips writing the same key on purpose now shows two lines | low | Search the stock cartridges for it in step 1; say so in the README |
| The rails are 22 % wide (`screen.gd:20`): at 150 % interface size on a 1280 px window a rail is about 190 logical px. Bars and "label value" rows must wrap or shorten | high | Design the panel for 180 px first; `sui_ui_unit.gd` checks it |
| Script HUD panels compete with the kill feed, team panels and ammo fallback for rail height | medium | Script panels are first to go in `_adapt()`; cap of 2 per rail |
| A click is dropped (old version, rate, budget) and the player sees nothing happen | low | The client shows the press at once and lets the button go again after 0.5 s |
| `ui_modal = 2`: a reader I missed may compare it with `true` | low | A search over `game/` found only yes/no readers; `sui_ui_unit.gd` opens other panels over the window |
| Moved toasts: slot toasts vanish while the pause menu or settings is open (`Hud.dim`); the old layers did not | medium | In step 1 look for messages sent from those menus (saving a copy, approvals) and keep them visible |
| Hot-swap staging touches `upload_code`, the most delicate function of the logic system | medium | Staging is a separate object with begin/commit/discard; `sui_swap.gd` before anything else in step 1 |
| The window and `ui_modal`: a missed clear leaves the mouse free or the hotkeys dead | medium | One owner of the flag; test every closing path; clear on session change |
| A real dialog opened by a module that does not use `UIRoot.dialog` or `ui_modal` would not hide script UI | medium | In step 3, list every modal in the game (gate, holo, machine, inventory, forge, emote wheel set `ui_modal`; the rest go through `_modal()`); add a test that opens each with a script window up |
| Ordinary players' chips showing UI is new attack surface on public servers with minors | medium | Its own step (4), its own setting, default decided by the owner; tiers 0 and 1 are opt-in by pressing E |
| World panels in WorldLabels: the layout now reads `Label3D` nodes every frame; a second source type may cost time with many signs | low to medium | Same range and occlusion rules as chip labels; cap of 24 script world panels drawn per viewer, nearest first |
| Byte accounting needs the encoded size of a message, which `Net` does not report | low | Estimate from string lengths plus a fixed cost per field; it is a budget, not a bill |
| Message ids 640 to 649 turn out to be taken | low | Check once before step 1; any free block of 10 works |
| Scope creep toward a layout language | medium | The "never" list in 3.4; new element types only as typed widgets |

---

## 11. Decisions for the owner

1. **May ordinary (untrusted) players' chips show UI at all?** Plan: yes, but only world panels, and windows or HUD panels for
   someone who pressed E on the chip (step 4, default `script_ui = "all"`). The cautious choice is default `"trusted"`.
2. **Which standard HUD parts may a trusted script hide?** Plan: banner, score, kill feed, hint line, hotbar, ammo, crosshair.
   Never health, chat, warnings, votes, results, pause menu.
3. **Text entry later, or never?** Plan: not in the first version; later only unmasked and with a fixed warning line.
4. **`game.hud` keys become per chip**, the lines move into the left rail and get the SCRIPT header. A small change in look and
   behaviour for existing cartridges.
5. **Wording of the fixed header**: "SCRIPT  <title>  by <who uploaded it>", and "by unknown" for cartridges and foreign saves. It is on every panel forever, so it should read right.
6. **Reserve message ids 640 to 649** for this, and raise the network version to 6 (old and new builds then cannot play together).

---

## 12. What the check changed, and what stays open

Checked by reading the code; nothing was run.

Wrong and corrected:
- Callbacks were said to be safe in `nvm.roots` "as timers are". Timer functions are not (section 1). UI callbacks now use a flat Array.
- "Clicks queue behind a busy chip": they cannot. That rule and its risk are gone.
- `set(key, value, [opts], [player])` could not tell a player table from an options table. Now `set_for(player, ...)`.
- Example A lacked `--@outputs Sold` (the wire would carry nothing); example B used an event `pickup` that does not exist.
- The frame showed `owner_name`, which can be the wrong person. Now the uploader. "By server" is gone.
- `Hud.dim` does not react to `ui_modal`, and `ui_modal` has no owner. Rule 2 now says how the window finds out.
- `/chips` reports per player and is cut at 200 letters; message 438 has no other user; `Marks` has five signs.

Holes closed: honest clients kicked by their own answers, a chip halted by other people's clicks, clicks on moved list rows, `ui.notify`
without a mark, cooldown reset by a restart, Hide avoided with a second chip, stray clicks on a window that pops up, HUD chips without
`on_use` that could never be linked, world panels on a removed prop, big panels to many players dropped for good.

Order: hot-swap staging moved from step 2 to 1, Hide from step 4 to 2. The two old tests, `mcp_docs.gd` and `Proto.VERSION` were missing.

Two bugs that exist today, found by reading, not confirmed by a run. Best fixed on their own before step 1:
- `timer("x", 1, true, function() ... end)`: the collector empties the function's captured variables, because it does not look into the
  timer dictionaries (`bl_vm.gd:332-342`, `logic_api.gd:123`). A repeating timer that uses a `local` from outside should break after the
  first collection. Test: such a timer, then `vm.gc()`, then let it fire.
- `run_fn` collects before it runs its queue (`logic_manager.gd:552-561`), so tables in queued arguments can arrive empty. Rare.

Review fixes (agent/next_ui, see game/docs/DESIGN.md "Review fixes"): the "6 script panels at once, lowest priority and then the oldest waits" rule is built on the client (`ScriptUiView._rank`); the owner's console line after 2 s of waiting for the byte budget is built; `show` attempts count per player and chip and an E on the chip skips them; ui.confirm and ui.choose have one panel per player. The `int_soak.sh` run with a HUD cartridge (`--hudchip`) ran functionally, but its timing is not valid on a busy PC (see docs/TODO.md).

Open:
- The decisions of section 11.
- Ids 640 to 659: a second search for these numbers in `game/` found none in use (nearest: 630 and 660). Look again before step 1.
- Whether a rail of about 190 px is enough for the header with title and author; only a picture can tell.
- Whether 2 kB/s is right for ordinary chips; measure with `--net-stats` in step 4.
