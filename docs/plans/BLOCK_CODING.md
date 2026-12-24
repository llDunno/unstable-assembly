# Block coding: a block view of BlockLua

Status: steps 1 to 5 of section 11 and the layout parts of step 8 are built (branch agent/next_blocks, 2026-12-23): the reader `BLOutline`, the block view with the Blocks | Text | Both switch, editing with undo, field checks, the block table and list, the PORTS rows, hints, drafts and the start page of recipes. Steps 6 and 7 (live values, trace), 9 (gamepad, touch; touch is dropped by the owner) and 10 are plan only. Sections 16 and 17 say what was built, what was measured and what differs from the plan.
To-do entry: docs/TODO.md line 40. Sibling plans: docs/plans/SCRIPT_UI.md (section 6), docs/plans/MOBILE.md (section 7).
Checked against the code by a second reader on 2026-12-23; what changed is in section 15.
"Research finding N" refers to a research note that is not in the repository.

## 1. The design in short

1. **The BlockLua text is the only program.** It is what is uploaded, saved and shared, exactly as today. The block view is a second way to look at and edit that same text. There is no block file format.
2. **Statements are blocks. Expressions are typed one-line fields** with checking and a suggestion list. No block for `+`, `and` or a number.
3. **Every block edit is one small text replacement** in the same buffer the text view edits. Lines nobody touched stay as they were, byte for byte, comments and `--@inputs` lines included. One undo history serves both views.
4. **Switching between Blocks, Text and Both is instant and always allowed**, also in the middle of an edit and also when the code is broken.
5. **Text with no matching block becomes a "Lua text" block**: a plain block holding the original text, editable in place. Nothing is ever dropped or rewritten.
6. **Live values come from the server at a low rate, only to the chip's owner (or an admin) while the editor is open.** Scripts still run only on the server.
7. **Dragging is never the only way.** Every action works with click or key: pick up, then place.
8. **Written by us in GDScript.** No code from Blockly, Scratch, Snap or MakeCode: they are web programs, and Snap and Scratch are AGPL, which the owner's rule forbids without asking (research finding 20, licences not re-checked here).

## 2. What the code does today (verified by reading)

| Fact | Where |
|---|---|
| Tokens carry a line, no column or offset. Comments are skipped, never stored | `game/logic/bl_lexer.gd:12-14`, `55-63` |
| The parser stops at the first error by jumping to the end | `game/logic/bl_parser.gd:40-42` |
| `function a.b()` becomes an assignment; a minus before a number is folded into it | `bl_parser.gd:212-226`, `262-272` |
| Nesting limit 40 | `bl_parser.gd:5` |
| The compiler turns each statement into one closure; there is no per-statement line record at run time (`c.line` is set on calls and errors only) | `game/logic/bl_compiler.gd:34-73`, `game/logic/bl_ctl.gd:15`, `bl_vm.gd:87-91` |
| The parser and lexer are plain classes with no server-only parts, so a client may run them to check text | `bl_parser.gd`, `bl_lexer.gd` (whole files) |
| Editor: a full-screen modal `CanvasLayer` at layer 70 with a `CodeEdit`, 2-space indent, examples list, console, status. It is not inside the `GameScreen` slots | `game/logic/code_editor.gd:32-34`, `62-135`, `96` |
| The editor closes without asking, unsent edits are lost | `code_editor.gd:167-173` |
| Upload: text in parts of 3000 bytes, at most 100 parts and 300,000 bytes, 40 messages per second | `logic_manager.gd:5`, `26`, `67`, `843-868`; `code_editor.gd:249-255` |
| Server compiles, keeps the running version on any error, keeps `state` across a good upload | `logic_manager.gd:667-722` |
| Code limit 16,384 characters by default, x4 for trusted | `game/logic/logic_perm.gd:19`, `72-76` |
| Opening a chip (`CODE_REQ`) makes the sender a watcher. **Anyone** may open and read any chip's code. The editor lets only the owner or an admin upload; the server also lets everyone in shared-prop modes (`_may_modify`, `logic_manager.gd:789-791`) | `logic_manager.gd:870-884`; `code_editor.gd:151` |
| Watchers get status and new console lines every 0.5 s. They do **not** get the new code when someone else uploads: `CODE_DATA` is sent only as the answer to `CODE_REQ` | `logic_manager.gd:288-290`, `749-760`, `870-884` |
| Watchers are removed on "unwatch", when the player leaves, when the chip is removed | `logic_manager.gd:934-936`, `131-139`, `250-259` |
| Chip removal broadcasts `STATUS` with state -1 | `logic_manager.gd:259` |
| Events a chip can define: `on_input`, `on_tick` (20 Hz), `on_use`, `on_timer`, `on_game` (trusted) | `logic_examples.gd:7-8`; `logic_manager.gd:125-128`, `298`, `399`, `508` |
| Only declared outputs are read after an event. Writing `outputs.Typo` does nothing and says nothing | `logic_manager.gd:577-587` |
| Ports come from `--@inputs` / `--@outputs` comments, 16 each, names pass Godot's `is_valid_identifier`, which is wider than the language (keywords such as `end` pass and then cannot be written as `inputs.end`). Every line of the file starting with `--@inputs` counts, not only the first | `game/logic/gadget_defs.gd:119-141`; `bl_lexer.gd:24`, `53-56` |
| A new chip has no ports, so nothing can be wired to it before its first upload | `gadget_defs.gd:8`; `logic_manager.gd:798-801` |
| An empty chip is filled with `TEMPLATE` when it is opened | `code_editor.gd:261` |
| Every text change runs an auto-dedent on the caret's line, also changes made by code | `code_editor.gd:211-232` |
| The editor does not clear `ui_modal` when it is freed while open (other panels do, for example `gate_dialog.gd:93-105`), and `_loaded_text` is not updated after an upload | `code_editor.gd:144-173`, `260`, `264-268` |
| `line` in an error is exact for run-time faults, but for budget, time and memory faults it is whatever native call ran last (`begin_event` does not reset it) | `bl_ctl.gd:27-31`, `44-60`; `bl_vm.gd:91` |
| `vm.tostr` can run script code (`__tostring`) | `bl_vm.gd:151-166` |
| In this language 0 counts as true, and ports are numbers | `bl_vm.gd:185-186` |
| Script functions: `timer`, `timer_stop`, `time`, `blocks.get/set`, `chip`, `inputs`, `outputs`, `state` | `game/logic/logic_api.gd:21-39` |
| `timer(name, seconds, repeat, fn?)`; 8 timers, 64 trusted | `logic_api.gd:114-125` |
| `game.*`: 37 functions, trusted only, re-checked on every call | `game/logic/logic_game_api.gd:16-36` |
| Today's script UI: `game.hud`, `game.timer`, `game.announce`, `game.team_score` | `logic_game_api.gd:359-373` |
| Messages 140 to 159 belong to logic. 149 is the only free number in the range (a search for a constant 149 in `game/` found none) | `logic_manager.gd:5-23` |
| Interface size 75 to 150 % is the window content scale, so sizes are logical pixels | `game/comfort/comfort.gd:68-79`, `game/ui/screen.gd:15` |
| Reduced motion: one function to ask | `comfort.gd:25-26` |
| No gamepad input, and no touch controls. The only touch code is a drag in two previews | `share/item_preview.gd:67`, `wardrobe/screen/preview.gd:99` |

**Assumed, not verified:** the `gfx.*` and `factory.*` function lists; the time a trace mark or a re-read of the file costs; that Godot's `TextEdit` sends `text_changed` deferred (from knowledge of the engine, matters in 4.3).

## 3. What a player sees

The editor opens as today (wire tool, right mouse button on a chip). The top bar gains a three-way switch **Blocks | Text | Both**. A new or empty chip opens in Blocks with a start page of recipes (today it gets `TEMPLATE`; that stays as the "Template" button). A chip with code opens in the view used last.

Look: dark neutral rows, thin left edge in the group's colour, a small icon and the real Lua word on every block. No jigsaw shapes. Amber is used only for the cursor and the selection. Group is shown by icon and label too, never by colour alone. Fields are inset, in the editor's mono font. That inset mono style is the only place where text written by a player appears.

### Screen A: the door controller in Blocks, running

```
 Chip #412                         [Blocks|Text|Both]  [Stop] [Upload] [Close]
+- Palette --------+- Program -----------------------------+- Side ---------+
| search: _        | PORTS  in  Button=1  Keypad=0   [+]   | RUNNING        |
|                  |        out Open=1               [+]   | 212 ops        |
| Events           | -- Opens while a button or keypad ... | trusted: no    |
| Ports and state  | local  OPEN_TIME = [ 3 ]              |                |
| Timers           |                                       | Hints          |
| Decide and loop  | WHEN INPUT CHANGES (name, value)    * |  none          |
| Variables        |  | if [ value ~= 0 ] then           * |                |
| World            |  |  | set output [Open v] = [ 1 ]   * | Timers         |
| Game (trusted)   |  |  | stop timer [ "close" ]        * |  close  -      |
| Lua              |  | else if [ inputs.Button == 0 and   |                |
|                  |  |          inputs.Keypad == 0 ]      | Console        |
|                  |  |  | start timer ["close"] [OPEN_T.] |  -- uploaded   |
|                  | >                                     |  (script text) |
|                  | WHEN TIMER FIRES (name)               |                |
|                  |  | if [ name == "close" ] then        | Lua of the     |
|                  |  |  | set output [Open v] = [ 0 ]     | selected block |
+------------------+---------------------------------------+----------------+
```

- `*` marks statements that ran since the last sample (a steady mark with reduced motion, a short fade otherwise).
- `>` is the cursor: a place between two blocks. Typing a letter there opens the search.
- `[Open v]` is a pick list filled from the PORTS block, so a port name cannot be mistyped.
- Port values in the PORTS block and the timer list are live.

### Screen B: code the view cannot show, and a typo

```
 | WHEN INPUT CHANGES (name, value)
 |  | LUA TEXT                                          [edit]
 |  |   outputs.Out = (a and b and 1 or 0
 |  |   ! line 7: ')' expected (to close '(' at line 6)
 |  |     near 'print'. A bracket is still open.
 |  | print [ name, value ]
```

Only the broken part is a Lua text block. Everything before and after it stays as normal blocks and stays editable. The error text comes from the client's own run of the same parser; the server's answer after Upload is still the only judge. The parser stops at its first error, so only one block carries a message; other text blocks just say "not readable". The common messages (`=` for `==`, open bracket, missing `end`, missing quote) get one plain sentence after the parser's words.

### Screen C: placing a block by keyboard

```
 >  ti_
    +--------------------------------------------------+
    | start timer  ["name"] [seconds]     timer(...)    |
    | repeat every [seconds] as ["name"]  timer(...)    |
    | stop timer   ["name"]               timer_stop    |
    | WHEN TIMER FIRES (name)             on_timer      |
    | game: countdown on screen  NEEDS TRUST  game.timer|
    +--------------------------------------------------+
    Enter places, Tab moves to the next field, Esc closes
```

Every row shows the block's wording and its Lua name. A trusted-only block says so here, before anything is uploaded; its tooltip says what that means: "An admin of this server must trust you first."

## 4. How the view is made from text

### 4.1 A second reader, on the client only

New class `BLOutline` (client only, the server never loads it). It has its own small scanner that keeps what the server's lexer throws away: the start and end offset of every token, and comments. It does **not** parse expressions. It finds statements:

- kind, by the first word (`if`, `while`, `for`, `repeat`, `function`, `local`, `return`, `break`, `do`) or else assignment or call;
- the character range of the whole statement, of each header field (the text between `if` and `then`, the names and values of a `local`, the arguments of a call split at top-level commas) and of each body;
- comments directly above a statement, and a comment after it on its last line, belong to it and move with it; other comments are comment blocks;
- a lone `;` belongs to the statement before it;
- a function written as an argument or a value (`timer("t", 1, false, function() ... end)`, `p.on_close = function() ... end`), at any argument position, is found too, so its body shows as blocks inside the statement.

Every character of the file belongs to exactly one node or to the blank space between nodes. This is what makes the round trip safe.

The server's lexer and parser are not changed for this. A test (section 10) proves the two agree.

### 4.2 Text with no matching block

| Case | What the player sees |
|---|---|
| Any valid statement | A generic block of its kind. Lua is small: the generic rows of 5.1 cover the language, so valid code never goes grey |
| A valid statement that matches a friendly pattern (section 5.2) | The friendly block. If a later edit breaks the pattern, it falls back to the generic block. The text does not change either way |
| An expression of any size | Text in a field. Long fields wrap; a multi-line table stays multi-line in the field |
| A statement the reader cannot bound (unclosed bracket, missing `end`, bad token) | A **Lua text** block from the start of that statement to the next line that starts a statement at the same or a smaller indent. With a missing `end` that is usually the whole function. Editable in place; re-read after each edit |
| More than 40 levels of nesting | Lua text block for the inner part (the server refuses it anyway) |
| A file the scanner cannot read at all (unfinished long string) | One Lua text block for the rest of the file from that point |

Lua text blocks can be moved, copied, deleted and edited like any block. Target, checked by a test: **zero** Lua text blocks in all built-in examples.

### 4.3 Editing

- Insert: text made from the block's template, indented two spaces per level like the text editor does (`code_editor.gd:96`), put at the cursor.
- Delete, move, duplicate: cut and paste of the statement's range with its attached comments; only leading spaces are changed, never the inside of strings or long comments.
- One-line bodies (`if x then a = 1 end`, common in the built-in examples): inserting into or next to one puts a line break on both sides of the new statement. New text never goes on a line after a `--` comment.
- Two rules of the language the editor must keep: nothing can be placed after `return` or `break` in a body (`bl_parser.gd:101-105`; the cursor skips that place), and a statement starting with `(` gets a `;` before it, or it would become a call of the line above (`bl_parser.gd:346`).
- After each block edit the outline must show the same blocks as before except the edited one. If not, the edit is undone and the editor says why.
- Field edit: replaces the field's range. The check has two parts, because `return <text>` alone accepts `1, 2`, `1;`, an empty field and `x -- note` (which would comment out the `then` behind it): the field may hold no `--` comment and its brackets must close inside it, and `BLParser` must accept `return (<text>)` (without the brackets for lists of values). A bad field stays in the text, is underlined, and its block stays a block as long as the reader can bound it.
- All of these go through the `CodeEdit` buffer as one undo step each, so Ctrl+Z works the same in both views. `_on_text_changed` must skip its auto-dedent for these edits, or it re-indents a line nobody touched; a plain flag around the edit is not enough if the signal comes deferred, so the handler asks "was this a block edit?" and clears the mark itself.
- A read-only chip: the block view offers no edits at all (`code.editable` does not stop edits made by code).
- After every change the outline is read again (whole file in the first version, 0.15 s after the last key). Step 1 measures this: on a listen host the main thread also runs the server. Files over 65,536 characters open in Text and are read into blocks only on request, also because anyone may open another player's chip.

### 4.4 Lost work

- Closing with unsent changes asks: Upload, Keep draft, Discard. "Unsent" is a comparison with the last text the server accepted, which `on_result` must record.
- When the editor is freed while open (map change, kick, quit) it saves the draft without asking and clears `ui_modal`.
- Drafts are plain `.lua` text files in `user://chip_drafts/`, the last 10, each at most 262,144 characters (the client does not know the server's limit), only for chips this player may edit. Fold state is kept in memory only and is safe to lose.

## 5. Block list, first version

About 50 blocks. Everything else is reachable by search as a generic `call` block with the function name filled in, or by typing in a field.

### 5.1 Generic blocks (one per statement kind, always available)

| Block | Lua |
|---|---|
| PORTS header (fixed at the top, plus and minus buttons, type list) | `--@inputs`, `--@outputs` |
| comment | `-- text` |
| local | `local a, b = x, y`, `local a` |
| set | `a, b.c = x, y` |
| call | `f(args)`, `obj:m(args)` |
| if / else if / else | `if .. then .. elseif .. else .. end` |
| while | `while .. do .. end` |
| repeat until | `repeat .. until ..` |
| count | `for i = a, b, step do .. end` |
| for each | `for k, v in expr do .. end` |
| function (local or not, also `a.b` and `a:b`) | `function name(params) .. end` |
| return, break, do | as written |
| Lua text | anything else |

### 5.2 Friendly blocks (patterns on top of the generic ones)

| Group | Blocks | Lua pattern |
|---|---|---|
| Events | when input changes; every tick; when used; when timer fires; on game event (trusted) | `function on_input(name, value)`, `on_tick(dt)`, `on_use(player)`, `on_timer(name)`, `on_game(name, data)` |
| Ports and state | set output; remember; start value; change by | `outputs.X = v`; `state.k = v`; `state.k = state.k or v`; `state.k = (state.k or 0) + n` (also matches `state.k + n`, which halts the chip while `k` is empty) |
| Timers | start timer; repeat every; stop timer | `timer("n", s, false)` or `timer("n", s)`; `timer("n", s, true)`; `timer_stop("n")` |
| Decide and loop | repeat N times; for each item; for each key | `for i = 1, N do`; `for i, v in ipairs(t) do`; `for k, v in pairs(t) do` |
| Console | print | `print(...)` |
| World | set block | `blocks.set(x, y, z, "name")` (block name from a list; default place `chip.x, chip.y + 1, chip.z`, since these are world positions and more than 12 m away halts an ordinary chip) |
| Game (trusted) | for each player; announce; chat; screen text; countdown; set score; team score; end round; teleport; damage; heal; kill; set team; respawn; freeze; spawn prop; set block; explode | `for _, p in ipairs(game.players()) do`; `game.announce`, `game.chat`, `game.hud`, `game.timer`, `game.set_score`, `game.team_score`, `game.end_round`, `game.teleport`, `game.damage`, `game.heal`, `game.kill`, `game.set_team`, `game.respawn`, `game.freeze`, `game.spawn_prop`, `game.set_block`, `game.explode` |

Arguments of the game rows (read in `logic_game_api.gd:72-383`; `p` = player table, id or name):
`announce(text, r, g, b, seconds, id)`, `chat(text)`, `hud(key, text, id)`, `timer(seconds, label, id)`, `set_score(p, n)`, `team_score(team, n)`, `end_round(title, text, {ids})`, `teleport(p, x, y, z, yaw)`, `damage(p, n, attacker id, reason)`, `heal(p, n)`, `kill(p, reason)`, `set_team(p, 0..2)`, `respawn(p)`, `freeze(p, on)`, `spawn_prop(id, x, y, z, yaw, frozen)`, `set_block(x, y, z, "name")`, `explode(x, y, z, radius, damage)`.
Traps for the templates: `freeze(p)` without `true` *unfreezes*; `teleport` takes yaw in radians, `spawn_prop` in degrees; a missing player halts the chip, so the player hole defaults to a player variable in scope and the palette says "put this inside *for each player* or *when used*" when there is none.

**Events.** Each event exists once. In Lua a second `function on_input` silently replaces the first, and people coming from Scratch will place two. Choosing an event that already exists jumps to it instead. Events are placed at the top level only.

Values are not blocks. The field's suggestion list offers `inputs.X` and `state.k` (from this file), `time()`, `chip.x/y/z`, `blocks.get`, and the `math`, `string`, `table`, `vec`, `bit`, `gfx`, `factory` names.

### 5.3 The block table

One row per block in `block_defs.gd`: id, group, wording with holes, Lua template, match pattern, field kinds (expression, name, port list, timer-name list, block-name list, number with range), defaults, `needs` ("", "trusted", later "ui", section 6), sort weight, `retired` (still matched, no longer offered). Row ids never reach a player's file, so renaming a row cannot break a saved chip.

### 5.4 Hints (client side, shown in the side panel and on the block)

- The same event or function is defined twice at the top level: only the last one runs.
- An `if`, `while` or `until` tests a bare input (`if inputs.Button then`): 0 counts as true here, write `~= 0`.
- A name is used that is not a local in reach, not set anywhere and not a known function. This also catches a block moved above or out of the place its variable is made (from the `global` nodes of the client's parse).
- A timer is started without its own function and there is no `on_timer`, or `on_timer` exists and no timer is started.
- An output is written that PORTS does not declare (today this fails silently, see section 2).
- A declared output is never written; a declared input is never read. Only when the port's name appears nowhere else in the code, also not in a string, and the code never uses `outputs[...]` or `inputs[...]`: Counter reads its inputs by name in `on_input`, Traffic light writes `outputs[p[1]]`.
- `while true` with no `break` or `return`: the chip will be halted by the instruction budget.
- A `game.*` block while the server says you are not trusted (needs `LIVE`, so it comes with step 6; until then the block only carries its mark).
- "A wire would do": the whole program only copies one input to one output.
- A port is renamed or removed while a wire uses it (the client has the wire list, `logic_manager.gd:35`).

Hints state facts. No scores, streaks, rewards or reminders to come back.

### 5.5 Recipes

Start page of a new chip, also under the existing Examples list: Counter, Door controller, Traffic light, Gate logic (exist, `logic_examples.gd:19-86`), plus new Trap and Score counter (work without trust) and Round timer (trusted, says so). Each recipe names the gadgets it wants beside the chip.

A beginner's order is PORTS, Upload, then wire, because ports exist only after the first upload. After the first good upload the result line says so: "Running. Now use the wire tool to connect Button and Open." PORTS names must be plain ASCII names and not Lua words; the field refuses others. PORTS edits change the first `--@inputs` or `--@outputs` line; further ones show as comment blocks marked "also ports".

Lesson 3 (`game/lessons/lesson_chip.gd`) teaches chips through text. It must keep working with either view; its three programs join the tests.

### 5.6 Left for later

- Reading values of local variables while running.
- Stepping and breakpoints.
- "Make this a function" refactor; rename everywhere.
- Value blocks that can be dropped into fields.
- Touch dragging and a full gamepad pass (section 7).
- Blocks for the SCRIPT_UI API (section 6), `gfx.*` and `factory.*` friendly blocks.
- Re-reading only the changed part of large files.
- Sharing recipes between players.

## 6. Blocks for the SCRIPT_UI plan

SCRIPT_UI.md now names an API (its section 3). It is a plan too, so rows are written when it is built.

- Its calls work on day one as generic blocks: `local shop = ui.panel("shop", {...})` is a local, `shop:button("buy", "Buy", function(player) ... end)` is a call with a body. Nothing in the block editor has to change for SCRIPT_UI to ship.
- Panel rows are method calls on a variable. Their pattern is "any object, method `button`, 2 or more arguments", and the object hole is a pick list of the variables made with `ui.panel`. A method of the same name on another object would match too; that is harmless, the text is the same.
- The function is not always the last argument (`button(key, text, fn, opts)`), and `p.on_close = function(player, reason) ... end` is an assignment; the reader handles both (4.1).
- Marks: most of `ui` needs **no** trust there. "Needs trust" goes on `game.hud_part`, `game.hud_label` and `to = "all"`; whether the server allows `ui` at all is a flag in `LIVE` (section 8).
- Calls with a table of named options show it as a small form when the row lists the option names; unknown options stay as text in one more field.
- The editor never draws a script's UI. A script window cannot open over the chip editor (SCRIPT_UI.md section 4, rule 2).
- Message numbers do not clash (640 to 649 there, 149 here). Both plans change `upload_code`, `player_left` and `_on_prop_removed`: build one after the other, not at the same time.

```
 local [ shop ] = panel [ "shop" ]  title [ "Mushroom stand" ]  kind [window v]
 [shop v] button [ "buy" ] text [ "Buy key" ]  when clicked (player)
  | change [state.keys] by [ 1 ]
 WHEN USED (player)
  | [shop v] show to [ player ]
```

## 7. Mouse, keyboard, gamepad, touch

| Action | Mouse | Keyboard | Gamepad (through Godot focus and `ui_*` actions) | Touch |
|---|---|---|---|---|
| Move cursor | click between blocks | Up, Down; Right opens or enters a body; Left folds an open header, else goes to the parent | D-pad | tap between blocks |
| Insert | drag from palette, or click a palette row | type a letter or Space for search, Enter | X opens palette, A places | tap palette row |
| Edit a field | click | Tab / Shift+Tab, Enter | A on a field; pick lists first, system keyboard for text | tap; system keyboard |
| Pick up and place | drag, or click handle then click target | Ctrl+X picks up, arrows, Enter or Ctrl+V drops, Esc cancels (a plain letter would clash with the search) | Y picks up, A drops | tap handle, tap target; drag after a 0.3 s hold |
| Delete, duplicate | right click menu, also a visible menu button on the block | Delete, Ctrl+D | menu button | menu button |
| Fold | click the triangle | Left | shoulder button | tap the triangle |
| Undo, redo | buttons | Ctrl+Z, Ctrl+Y | buttons | buttons |
| Switch view | top bar | Ctrl+B | top bar | top bar |
| Upload | button | Ctrl+Enter, also from a field (today only the text box handles it, `code_editor.gd:184`) | button | button |

Esc closes the innermost thing first: search, field, picked-up block, then the editor. The parts must accept the key themselves, since `_unhandled_input` closes the editor at once (`code_editor.gd:175-178`).

Rules that keep all four possible: nothing needs hover, nothing is right-click only, row height is one constant (32 logical pixels with mouse and keyboard so a program fits the screen, 48 or more with touch, as MOBILE.md section 5 asks), pick lists are offered wherever a name is expected.

First version: mouse and keyboard complete. Gamepad and touch are designed for but not built, because the game has no gamepad input and no touch controls today (section 2).

Layout: the editor stays the full-screen modal it is now. It is not part of the `GameScreen` slots and does not need to be: while it is open it covers the game. Inside it the three columns are containers, so they cannot overlap. Below 1100 logical pixels of width (small window or 150 % size) the palette folds into a button and the side panel moves under the program. Motion: only the "ran" fade and drag following; both are replaced by steady marks with reduced motion.

## 8. Network messages and limits

No new upload path. Blocks produce text; text goes through `CODE_PART` (140) as today with the same size and rate limits. The server never sees blocks.

| Message | Direction | Content | Limit |
|---|---|---|---|
| `CHIP_CTL` 148, new commands `live`, `live_off`, `trace`, `trace_off` | client to server | `[pid, cmd]` (existing schema) | existing 6 per second |
| `LIVE` 149 (new) | server to one client | `[pid, code_hash, flags, ins, outs, state, timers, hits]` | 4 per second per chip, only when something changed |

`LIVE` fields:
- `code_hash`: `g.code.hash()` of the running text. The client compares it with the text it loaded or last had accepted. An upload counter would not do: neither `CODE_DATA` nor `RESULT` carries one, so the client could not know which number its text has. If the hash is unknown, someone else changed the chip (an admin, a shared-prop player, an AI assistant through `mcp/ai_server.gd:423`): marks and values stop and a bar offers "Load the running version" or "Keep mine".
- `flags`: bit 0 this player's uploads are trusted, bit 1 trace is compiled in, bit 2 values were cut, bit 3 refused because the server is at its cap (all other fields empty), bit 4 nobody can be trusted here (`script_trust` is "none"), bit 5 reserved for `ui`.
- `ins`, `outs`: values in declared port order, at most 16 each.
- `state`: up to 12 top-level keys of `state` as `[key, text]`; tables shown as `{n items}`. Only the first 64 keys are looked at and sorted as text, because keys can be of mixed types and a trusted table can hold 40,000.
- `timers`: up to 8 `[name, seconds left]`. Seconds left alone do not count as a change; the client counts down.
- `hits`: one bit per source line on which a statement ran since the last sample, at most 2048 lines (256 bytes). Two statements on one line share a mark. Empty without trace.
- Every value, key and timer name is text cut to 48 characters. Values are formatted by a small function of our own, **never by `vm.tostr`**: that would run a script's `__tostring` outside an event, without a fresh budget. A full message is about 4 KB of plain text and can be more with non-Latin letters; over 6 KB `state` is left out and bit 2 set. A typical one is under 200 bytes.
- An empty, held or removed chip has no VM or `state` table (`logic_manager.gd:261-263`, `1040-1050`): send ports only.

Rules:
- **Who:** only the chip's owner or an admin, checked again at every send against the prop's current `owner_peer` (`g.owner` is only refreshed on upload, `logic_manager.gd:729-732`). This is stricter than `_may_modify`, which also lets everyone in shared-prop modes change a chip (`logic_manager.gd:789-791`); `state` can hold things like door codes. Other players keep what they have today: read-only code, status, console.
- **Per player:** live on one chip, the one in the open editor. Asking for a second turns the first off. `live_off` and `trace_off` are handled before the permission check, like `unwatch`.
- **Per server:** at most 16 live chips at once. Past that the server answers once with bit 3; the editor says "live values are busy" and works without them.
- **Trace:** a flag per chip, on while any live viewer wants it. The mark is set by `_block` (`bl_compiler.gd:35-52`), which already loops over the statements: a traced variant sets the line's bit before each call. Wrapping every statement in one more closure would cost a call per statement. The buffer belongs to the new VM, set before `load_source`, so it is fresh after each upload and goes with `dispose()`. Turning trace on takes effect at the next Upload or Restart (the editor says so; a restart clears the timers). Marks do not count as instructions, but their time counts toward the chip's limit (1 ms per event for ordinary chips), so a chip near its limit can halt because of trace. The editor names trace as a possible cause when a traced chip halts on time.
- **Late joiners:** nothing to sync. The block view is made from text that `CODE_REQ` already sends; live is per open editor.
- **Hot swap:** a good upload changes the hash, starts with empty marks and sends a fresh sample. A failed upload changes nothing; the old code and its marks keep running, and the editor shows live values as "from the running version".
- **Unsent edits:** live line numbers belong to the uploaded text. The editor keeps that text and maps lines through the edits made since; a block changed since upload shows no live mark.
- **Clean up:** live and trace for a player end on `unwatch` (editor close), on leaving, and when the chip is removed; these three places already clear watchers (`logic_manager.gd:131-139`, `250-259`, `934-936`). When the last live viewer goes, the trace flag is cleared so the next compile is plain; until then the running code keeps its marks and their small cost. Neither flag is saved with the world. On `STATUS` state -1 the client's editor closes and offers to keep the text as a draft (today it stays open on a dead chip).
- **Errors:** a run-time fault marks the block of its line. For budget, time and memory faults the line is unreliable (section 2): the message goes to the chip's status, not to a block. The line comes from the `STATUS` text; `on_status` shows that text but does not use the number today.
- **Dedicated and listen server:** the same path; `Net.send` to peer 1 is delivered locally on a listen server (`game/core/net.gd:111-114`).

## 9. Permissions and abuse

- The server trusts nothing new. It gets text and compiles it under the same limits, trust rules and approval of foreign saves as now.
- Scripts never run on a client. The client runs only the reader and, for checking, the parser. It never runs the compiler or the VM for the editor.
- Live data is new information leaving the server, so it is owner and admin only, capped in size, rate and count (section 8).
- Trace cannot be used to slow a server: owner and admins only, one chip each, inside the chip's own time budget. Trusted chips on a `script_unlimited` server have a 2 s limit with or without it.
- A player cannot make the editor lie to another player. Text from a script or player (comments, strings, port and timer names, console lines, error text, draft names) is drawn as plain text with no markup (the console already has markup off, `code_editor.gd:126`), one style, inside fields or the console, cut to the field. Control and text-direction characters are drawn as a small box, so code cannot look different from what it is. Error text can quote a whole script string: cut it to 200 characters. Block wording and buttons come only from our table.
- No block, hint or recipe asks for a password or shows a system-like dialog. The SCRIPT_UI "Screen" blocks inherit that plan's rules.
- `game.*` blocks are visible to everyone but marked "needs trust"; the mark turns into a hint when the server says the player is not trusted. Where `script_trust` is "none" (flag bit 4, step 6) the group is folded and says why.
- No rewards, streaks, timers that nag, or counters of time spent. Minors may play.
- Drafts are local text files, capped at 10, each capped at the code limit.
- Reading other players' chips in block view is the same access as reading them as text today.

## 10. How it fits the existing files

New, all client side, in `game/logic/blocks/`:

| File | Job | Rough size |
|---|---|---|
| `bl_outline.gd` | scanner with offsets and comments; statement outline; recovery | 450 lines |
| `block_defs.gd` | the block table (data) | 250 |
| `block_match.gd` | pattern to friendly block, block to text, indent handling | 300 |
| `block_view.gd` | the program column: draws rows itself, one shared floating field for editing (`LineEdit`, or a small `TextEdit` for values of several lines), cursor, pick up and place | 700 |
| `block_palette.gd` | groups, search, start page | 300 |
| `block_lint.gd` | hints | 150 |
| `block_live.gd` | holds the last sample, maps lines through edits | 150 |

`block_view.gd` draws rows itself instead of making a control per block, so a 16,384-character program stays cheap and the layout scales with the interface size.

Changed:

| File | Change |
|---|---|
| `game/logic/code_editor.gd` | view switch; hosts the block view beside `code`; palette also usable beside the text view; close question and drafts, `_exit_tree`; `on_live`; close on removed chip; no auto-dedent on block edits; start page instead of `TEMPLATE`; `on_result` records the accepted text; selecting a block highlights its lines in the text |
| `game/logic/logic_client.gd` | register the `LIVE` handler, pass it to the editor |
| `game/logic/logic_manager.gd` | `const LIVE := 149`; four `CHIP_CTL` commands; `_live_flush` every 0.25 s; caps; clean up in `player_left`, `_on_prop_removed`, `_sv_chip_ctl`; the trace flag handed to the new VM in `_new_vm` |
| `game/logic/bl_compiler.gd`, `bl_vm.gd` | optional trace: when the VM has a hit buffer, `_block` builds the variant that sets the line's bit. Off by default, no cost when off |
| `game/logic/logic_examples.gd` | three new recipes; a list of which examples are recipes |
| `game/logic/gadget_defs.gd` | none expected; `parse_header` is reused by the PORTS block |
| `game/tests/f_blocks.gd` (new), `game/tests/f_logic.gd` | tests below |
| `docs/TODO.md` | status of the entry |

Not changed: `bl_lexer.gd`, `bl_parser.gd`, upload, saving, trust, `game/ui/screen.gd`.

## 11. Build steps

Each step ends in something that can be tested on its own.

| # | Step | Ends with | Rough size |
|---|---|---|---|
| 1 | `BLOutline` | Test: every built-in example is covered range-exact and agrees with `BLParser`; time for 16,384 and 65,536 characters is written down | 450 + 250 test |
| 2 | Read-only block view and the switch | Open any example, see blocks, zero Lua text blocks, switch back, text unchanged | 600 |
| 3 | Editing with mouse and keyboard, undo, field checking, close question and drafts | Change, move and delete blocks in the door controller, undo all of it, upload runs; a draft survives a restart | 850 |
| 4 | Block table, friendly blocks, palette, search, PORTS block, one-of-each events | Build the door controller from an empty chip without the text view; table test passes | 800 |
| 5 | Hints, recipes, start page | Each hint fires on a prepared script and none on the examples | 300 |
| 6 | Live values (`LIVE`, no trace) | Press a wired button, see the port value change in the editor of the owner only; the trust hint and the folded Game group work | 350 + test |
| 7 | Trace marks and error on the block | The block that ran is marked; a run-time error marks its block; trace cost measured before it is offered | 250 + test |
| 8 | Narrow layout, 75 to 150 %, reduced motion pass | Screens checked at 75, 100, 150 % and 1024 px wide | 150 |
| 9 | Gamepad focus pass, touch pass | Later, when the game has that input | 300 |
| 10 | "Screen" rows for SCRIPT_UI | Later, when that API is fixed | data only |

Steps 1 to 5 need no server change at all. About 3,750 lines of GDScript and 900 of tests for steps 1 to 8. Steps 1 and 2 are safe to ship alone (nothing can be damaged); 3 and 4 belong together for players, since 3 has no palette yet.

## 12. Tests

In `game/tests/f_blocks.gd` (no network needed) unless noted:

1. **Coverage:** for every string in `LogicExamples`, the arcade and robot examples and the three programs of lesson 3, the outline's ranges joined in order give back the source, byte for byte.
2. **Agreement:** for the same sources, statement kinds and line numbers from `BLOutline` equal those from walking the `BLParser` tree (with `function a.b()` counted as a function on both sides).
3. **No grey:** zero Lua text blocks in all built-in examples.
4. **Edit and undo:** move a block and move it back, delete and undo, duplicate and delete: text identical to the start.
5. **Untouched lines:** after one field edit, every other line is identical, comments and `--@` lines included, also with the caret on a wrongly indented `end`.
   **Hard edits:** insert into a one-line `if`; insert after a line ending in a comment; place after `return` (refused); move a statement starting with `(`; fields `1, 2`, `1;`, empty, `x -- note`, `a) + (b` (all refused).
6. **Recovery:** 30 broken variants of the examples (cut a line, drop an `end`, add a bracket): no crash, all statements before the broken one still blocks, source still reproduced.
7. **Random text:** 2,000 random strings and random cuts of examples: no crash, no hang, source reproduced.
8. **Table:** every row's template parses with `BLParser`; inserted then re-read it matches its own row; every function a row names exists in a fresh VM (trusted for `game.*`).
9. **Hints:** one prepared script per hint, and the built-in examples give none (Counter and Traffic light are the hard ones).
10. **Fake chrome:** comments and strings containing markup or block-like wording render as plain field text.
11. **Live, in `f_logic.gd`:** owner gets `LIVE`, another player does not, also in a shared-prop mode; rate at most 4 per second; a second chip turns the first off; the 17th live chip gets the busy flag; values, keys and timer names cut to 48; `code_hash` changes on upload; a `__tostring` that never ends is not called; mixed keys in `state`; an owner change or lost admin right stops it; nothing sent after unwatch, leave, chip removal.
12. **Trace, in `f_logic.gd`:** traced and plain compile give the same outputs and the same instruction count on all examples; hit bits match the lines that ran; trace flag gone after the last viewer left and the next upload.
13. **Upload unchanged:** the existing `f_logic.gd` and `int_logic.gd` still pass.
14. **By hand:** five or so beginners build the door recipe with blocks before the palette is widened (research finding 15).

## 13. Risks

| Risk | What we do |
|---|---|
| The second reader disagrees with the server's parser | Tests 1, 2, 7. The reader only bounds statements; the server stays the judge. A disagreement can only show a wrong block, never run wrong code |
| Recovery guesses the end of a broken part wrongly | It only decides how much is shown as text; the source is never altered by reading. Test 6 |
| Drawing our own rows costs accessibility that real controls give | Own cursor and full key map from step 3; fields are real text controls; revisit in step 9 |
| Trace slows chips or pushes one over its time limit | Off unless the owner asks; marks are set in the existing statement loop; measure in step 7 and drop to "events that ran" only if it is too slow |
| Live values leak secrets held in `state` | Owner and admin only, test 11 |
| Friendly blocks multiply and go stale against the API | One table, test 8, `retired` flag, small first palette |
| Blocks felt as "not real code" by older players | Real Lua names on every block, Both view, the Lua of the selected block always visible |
| Expression fields are still a wall for true beginners | Pick lists, defaults in every hole, suggestions; value blocks are on the later list if the hand test shows the need |
| Nobody uses it (Godot's own visual script: 0.5 %) | Recipes first, hand test before more blocks, steps 1 to 5 are cheap and need no server change |
| SCRIPT_UI changes shape late | Generic `call` and function-in-call blocks cover it without rows; rows are data |
| Large files make re-reading slow | Limit is 16,384 characters (65,536 trusted); re-read is debounced, the time is measured in step 1, over 65,536 only on request; partial re-read is on the later list |

## 14. Decisions for the owner

1. Live values only for the chip's owner and admins, not for everyone in shared-prop modes. Proposed: yes.
2. Trace needs an Upload or Restart to start, and its time counts against the chip. Proposed: yes.
3. First version is mouse and keyboard; gamepad and touch come when the game itself has them. Proposed: yes.
4. A new chip opens in Blocks with recipes; a chip with code opens in the last used view. Proposed: yes.
5. Other players may look at a chip in block view, as they may read its text today. Proposed: keep.
6. Message number 149 for `LIVE`, the last free one in the logic range.
7. Which comes first, this or SCRIPT_UI? They change the same three server functions. Proposed: steps 1 to 5 here at any time (client only), step 6 onward after SCRIPT_UI steps 1 and 2.

## 15. What the check changed, and what stays open

Changed after comparing with the code:
1. **Live values:** the upload counter could not work (the client never learns its text's number); now a hash of the code. Values are never formatted with `vm.tostr` (could run script code without a budget). Message size, timer changes, mixed or huge `state`, chips without a VM, current owner and the busy answer are defined. One live chip per player instead of two.
2. **Trace:** set in `_block`, not one closure per statement; buffer on the VM; "behaves the same" was too strong; budget and time faults have no reliable line.
3. **Edits:** the `return <text>` check let through fields that break the block; one-line bodies, comments at line ends, `return` last and `(` at line start had no rule; auto-dedent would have touched other lines.
4. **Beginner traps:** two blocks of one event, 0 counts as true, undefined or moved names, `change by` on an empty value, `freeze` without `true`, yaw in two units, port names, "upload before wiring". Two hints would have fired wrongly on built-in examples.
5. **Removed:** "Start from this gadget" (a new chip has no ports, so it never has wires).
6. **Order:** step 3 promised a build from an empty chip before palette and PORTS exist; the trust hint needed step 6; drafts moved to step 3.
7. **Keys:** M for pick up clashed with typing to search.
8. **Facts:** who may upload, some line numbers, two previews do read touch drags; SCRIPT_UI section rewritten to its real plan; touch size taken from MOBILE.md; argument lists of the game rows read and listed.

Open:
- Cost of re-reading a file and of trace marks: not measured (steps 1 and 7).
- Whether `text_changed` is deferred in this engine version: check first in step 3.
- `gfx.*` and `factory.*` names for suggestions: read them in step 4 (`arcade/arcade_api.gd`, `factory/factory_chip.gd`).
- The research note behind the numbered findings is not in the repository; licences and the 0.5 % figure were not re-checked.
- Two small existing faults worth fixing on their own: `ui_modal` stays set when the editor is freed while open, and a budget fault can name a wrong line.

## 16. Built: steps 1 and 2 (agent/next_blocks, 2026-12-23)

Also fixed first: `ui_modal` stayed set when the editor was freed while open (`CodeEditor._exit_tree` now clears it and gives the mouse back).

Files (all client side, `game/logic/blocks/`):
- `bl_outline.gd` (`BLOutline`): own scanner with offsets and comments, finds statements, function values in arguments, comments after a statement and directly above it, and recovers an unreadable statement as a Lua text node from its first token to the next line that starts at the same or a smaller indent. Guards: nesting 40 like the server, a step limit that turns the rest of the file into one Lua text node, so random text cannot hang it. `reassemble()` and `validate()` prove that every character is in a node or in white space.
- `block_rows.gd` (`BlockRows`): the rows the view draws. A few display-only friendly wordings (the five events, set output, remember, timers, print) are already there; the real block table of step 4 is not. Every word of ours is in `WORDS`; text from scripts goes through `clean()` (control and text-direction characters become a small box, tabs two spaces, cut to 1,500 characters and 40 lines) and is only drawn as plain text. It runs the client's own `BLParser` once to put the parser's message, with one plain sentence for the common mistakes, on the Lua text block that holds the broken statement (the nearest one at or before the error line, since the parser notices a missing bracket at the next line).
- `code_block_view.gd` (`CodeBlockView`, not `BlockView`: that name is taken by `gfx/block_view.gd`): draws its own rows, scroll bar, click and keys (Up, Down, PageUp, PageDown, Home, End, Esc, Ctrl+Enter, Ctrl+B). Dark neutral rows, a thin edge in the group colour, a drawn icon per group, the Lua word on the right. Amber only on the selected row.
- `code_editor.gd`: the switch (also Ctrl+B), blocks and text side by side, or stacked in a narrow window; selecting a block lights its lines in the text; the text is re-read 0.15 s after the last key; the view used last is kept in the setting `code_view`. Programs over 65,536 characters open as text and are read into blocks on a click.
- Narrow layout (window under 1100 logical pixels, which is 150 % on a 1600 wide window): the side panel is 230 instead of 300 wide, "Upload" and "Close" lose their key hints (they stay in the tooltips), Both stacks blocks over text.

Decisions taken from the plan's proposals: (3) mouse and keyboard only, no gamepad or touch (phones are dropped by the owner); (5) other players may look at a chip in block view, as in text. For (4): the plan opens a new chip in Blocks with a start page of recipes; that start page is step 5, so for now a chip opens in the view used last and the default is Text (the block view cannot edit yet). Nothing in section 8 to 10 (live values, trace, server changes) is built.

Measured (this PC, headless, other jobs running; `tests/f_blocks.gd` prints it): reading 16,384 characters takes 22 ms for the outline and 70 ms with the rows and the parser run; 65,536 characters take 93 ms and 259 ms (2,586 rows). A re-read after a pause in typing at the normal limit is therefore well under a frame budget of concern, and the 65,536 limit for opening in blocks is about right. Worst case found: 400 unclosed `if` lines at one indent take 0.37 s (the nesting limit makes every level fail and be re-read). On a listen host the main thread also runs the server; the 0.15 s pause before re-reading stays.

Tests of section 12 done: 1 (coverage), 2 (agreement with BLParser), 3 (no Lua text blocks in all built-in examples and the three lesson programs), 6 (recovery: 36 broken variants, the statements before the broken one stay blocks, and 30 cut programs), 7 (2,000 random strings, 400 random cuts, deep nesting), 10 (markup, control and text-direction characters stay plain text) and the editor switch, the layout inside its width at four widths, the fit of the top bar and panel at 75, 100 and 150 %. Not done, because they belong to later steps: 4, 5, 8, 9, 11, 12, 13 (13: `f_net.sh`, the real editor round trip over a network, was run and passes; `f_logic.gd` still does not compile, as before), 14 (nobody has built the door recipe with blocks yet, there is no editing).

Differences from the plan: the class is `CodeBlockView`; `BlockRows` exists as a file of its own so that the rows can be tested without drawing; the block table (`block_defs.gd`), `block_match.gd`, palette, lint and live files are not started.

## 17. Built: steps 3 to 5 and the layout parts of step 8 (agent/next_blocks, 2026-12-23)

No server change. The text stays the only program: every edit is a few replacements of character ranges in the text, put into the `CodeEdit` as one undo step, and the blocks are read again from the new text. Text nobody touched stays byte for byte the same (test 5, also with CR LF and a wrongly indented `end`).

Files (client side, `game/logic/blocks/` unless named):
- `block_edit.gd` (`BlockEdit`): the surgery. Delete, duplicate, move (also into another body), insert a clip, set a field, add else / else if, PORTS plus and minus. Whole lines are taken or put; a block that shares a line (`if x then a = 1 end`) gets a line break on both sides of what is put next to it; leading spaces are changed but never inside a long string or long comment; a line that starts with `(` gets a `;`; nothing goes after `return` or `break`; the line breaks the program already uses (LF or CR LF) are kept. **Every result is checked before it is handed out:** the count of every node kind in the new text must be the old count plus the clip minus the cut, and a program that the parser accepted must still be accepted. If not, the edit is refused with a sentence and nothing changes. This is the net under all the rules above (it catches for example a statement that would turn into a call of the line above).
- Field checks (`check_field`): an expression field may hold no `--` comment, its brackets must close inside it, and `BLParser` must accept `return (text)`; list fields (`return text`) may not hold a `;`; name, names, parameters, function name, call name, target and port fields have their own rule (a port is `Name` or `Name:number|string|vector`, plain ASCII, not a word of the language, no name twice in one kind, at most 16). The test list of section 12 (`1, 2`, `1;`, empty, `x -- note`, `a) + (b`, ...) is in `tests/f_blocks_edit.gd`.
- `block_defs.gd` (`BlockDefs`): the block table, 52 rows in 8 groups (two of them are else and else if, which go onto the selected if) (Events, Ports and state, Timers, Decide and loop, Values and functions, Console, World, Game needing trust). Id, group, wording, Lua name, template, the word it shows once placed, `needs`, `top` (top level only), `once` (event made once), `ports`, `branch`, search words. The Game rows use the argument lists of section 5.2; `freeze` is made with `true`, the `p` of the player rows is noted in the result line when the block is not inside a for-each-player or when-used block.
- `block_palette.gd` (`BlockPalette`): the list. Type to search (every typed word must start a word of the wording, the Lua name or the search words), Up and Down, Enter or a click places, Esc closes. No animation.
- `block_hints.gd` (`BlockHints`): the hints of 5.4 that need no server: a function or event defined twice, a bare input in a test (0 counts as true), a name that is made nowhere (from the client's own parse), a timer with no `on_timer` or `on_timer` with no timer, an output that PORTS does not declare, an output that nothing writes, a program that declares inputs and never reads one, `while true` without a way out, a program that only copies one input to one output, a wire on a port that the text no longer declares. A hint is a sentence about the text, shown as an amber mark on the block (tooltip) and in the side panel; no scores, no streaks. **The built-in examples, the three recipes added now and the three programs of lesson 3 give none** (test 9).
- `chip_drafts.gd` (`ChipDrafts`): plain `.lua` text files in `user://chip_drafts/`, the 10 newest, at most 262,144 characters each, only for chips this player may edit.
- `block_rows.gd`: items that can be edited carry their range and kind; rows carry the outline node and the slot (list, index, body, owner) they sit in; new friendly wording START VALUE and CHANGE ... BY (`state.k = state.k or v`, `state.k = (state.k or 0) + n`); the function names and parameters, the call name and the comment text are fields too.
- `code_block_view.gd`: the editing. Click a field (or Enter / F2 on the block) to type into it in place: Enter keeps it, Esc leaves it, Tab keeps it and goes to the next field of the block, Shift+Enter is a new line. A refused field stays open and the reason is shown at the bottom. Delete, Ctrl+D (duplicate), Alt+Up and Alt+Down (move), Ctrl+C / X / V (copy, cut, paste a block), Ctrl+Z / Ctrl+Y (undo, redo, the same stack as in Text), Insert or just typing a name opens the list. Mouse: drag a block by its row onto another row (upper half: before, lower half: after or into a block that is open, a closing row: end of the block or behind it); an amber line shows where. The PORTS rows have the fields of their names and a plus and a minus. The unreadable Lua text block can be edited in place (Shift+Enter keeps it). Foot rows and empty bodies can be selected: they are where "behind this block" and "inside this block" are chosen.
- `code_editor.gd`: the button bar (Add block, Duplicate, Delete, Move up, Move down, Undo, Redo; shorter words when narrow), the list, the start page, the close question, drafts, the hints in the side panel, and the check that an edit never re-indents a line nobody typed on (the auto-dedent now only runs when the change is a key typed on the caret line, so undo, redo and block edits never touch it; this answers the open question "is `text_changed` deferred" by not depending on it).

How a new block is placed: a block that is open (if, while, for, function...) gets it inside at the top; any other block gets it behind; a closing row puts it behind the whole block; an empty body gets it inside. Events and functions go to the top level, behind the top-level block the selection is in. An event that exists is selected instead of made again (a second `function on_input` would silently replace the first). A PORTS line that exists is selected; PORTS IN goes to the top, PORTS OUT behind PORTS IN. Else and else if go onto the selected if (refused behind an else).

Unsent changes: the editor remembers the last text the server accepted (the text it received, or the text of the last good upload). Closing with a different text asks Upload / Keep draft / Discard / Keep editing (Esc asks again to keep editing); Upload closes after the server says yes and stays open if it says no. A draft is also saved every 5 seconds while the text differs, and when the editor is freed while open (map change, kick, quit), without a question. The next time that chip is opened the draft is back, the result line says so, and a button throws it away for the server's text. A good upload clears the draft. The title says "(unsent)".

Start page: a chip whose program on the server is empty opens on a page of recipes (name, one line, the gadgets it wants beside the chip, "(trusted)" where it needs trust): Door controller, Counter, Traffic light, Gate logic, and the new Trap, Score counter and Round timer (trusted). Also "Blank program", "Plain template" and "Write it as text". A chosen recipe opens in Blocks. After the first good upload of a chip with ports and no wires the result line adds "Now use the wire tool to connect In and Out."

Layout: the view reserves a 28 px column at the right for the hint marks; at 150 percent (window under 1100 logical pixels) the button bar uses short words and a smaller font and stays on one line, the recipe cards wrap their text, the side panel is narrower and Both is stacked, as in section 16. The start page, the list and the question are plain game panels (the list and the question are anchored in the middle and follow their own size; a test checks that they and the panel fit at 75, 100 and 150 percent) (dark neutral, amber edge); none of them imitates a system or password dialog. Nothing animates (reduced motion needs nothing), the interface size follows the 75 to 150 percent setting because everything is drawn from the font sizes. The default view of a player who never chose one is now Both (it was Text while the view could not edit).

Differences from the plan:
- A bad field is refused and stays in its edit box with the reason, instead of staying in the text underlined: the text is never made unreadable by a field edit.
- "Also ports" marking of a second `--@inputs` line is not needed: `parse_header` reads all of them, so every PORTS row is a real one.
- The `;` before a line that starts with `(` is put at the front of that line, so the outline reads it as the end of the line above.
- Not built: the hint "a `game.*` block while the server says you are not trusted" (needs `LIVE`, step 6), tests 11 and 12 (live values, trace), the by-hand test 14. The machine version of test 14 is `_build_door` in `tests/f_blocks_edit.gd`: the door controller built from an empty chip with the list and the fields only (no text typed), compiled, and run on a fresh VM against the recipe (same outputs for press, release and timer). `tests/f_net_client_blocks.gd` (run with `tests/f_net_blocks.sh`) does the same over a real server: start page, blocks only, upload, wire, button, lamp.
- `f_logic.gd` still does not compile (stale `FFakes.set_blocks` signature, noted before this work), so test 13 is covered by `f_lang.gd` (352 pass) and the two network runs.

Tests: `tests/f_blocks_edit.gd` (526 checks: delete, put back, duplicate, move and move back, every example moved down and up, CR LF, untouched lines, hard edits, every field rule, the table (each template parses, is read back as its own block with no unreadable part, each function it names exists), search, each hint on a prepared script and none on the examples, the editor with undo of five edits in a row and redo, refused fields, drag, PORTS, else and else if, an event made once, typing rules kept, drafts on disk, the close question and all its buttons, the start page, the list, the door built from nothing). `tests/f_blocks.gd` (461 checks) still holds for the reader and the view. Pictures: `tests/f_blocks_shot2.gd`.

## 18. The review of steps 3 to 5, and what was done about it (agent/next_blocks, 2026-12-23)

A review of section 17 found five major and five minor faults. Each was shown first (the review's own scripts, run again on the build that was reviewed), then fixed, then given a check in `tests/f_blocks_fix.gd` (117 checks). Phones are dropped by the owner, so nothing here touches touch or mobile.

Major:
1. **An edit at the very start of the program corrupted the rest.** `BlockEdit._lc` called `text.count("\n", 0, pos)`, and in Godot a `to` of 0 means "to the end", so a change that started at character 0 selected the wrong range. Now offset 0 is line 0, column 0. A second net: after every edit the editor compares what is in the `CodeEdit` with what was worked out; if they differ the edit is undone and the player is told ("That change did not land the way it was worked out"). Checks: delete, move, rename, duplicate and insert at offset 0 through the real editor; 300 random old/new text pairs through `apply_to`; and a random edit run (move, drop, duplicate, delete, list; 6 recipes and 2 hard programs, with undo back to the start) through the real `CodeEdit`.
2. **A value being typed was lost.** Upload, Close, a switch of view, the button bar and the block list now put the open field in first (`CodeEditor._commit_open_field`); a refused value stops the action and shows the reason, and stays in the field. An open changed field counts as unsent (title, close question), and drafts (the 5 second one, "Keep draft", and the one made when the editor is freed) hold the value. Ctrl+Enter in a field commits and uploads. Leaving the field with focus (a click into the text pane) commits it. Reading the same text again no longer closes an open field.
3. **Renaming 'change by' and 'start value'.** The name field now carries both places (`rng2`) and one edit renames both: `state.score = (state.score or 0) + 1` stays a CHANGE row.
4. **Drafts of another game.** A draft now keeps beside it (`.json`, next to the `.lua`) the map, the mode, the run and session of the game and a hash of the server text it was made from. It comes back by itself only for the same world (same run and session) or the same map with the same, non-empty server text. Otherwise the chip opens normally (the start page stays) and a button offers the draft. A draft from before this change has no such record and is only offered. Still open: a new game on the same map in a later run, where the chip number is reused and the server text is empty, is told from the old one only by the offer; there is nothing else on the client that names a world.
5. **The default if.** It tests `value ~= 0` inside an input event, else the first declared input, else the first declared output, else `true`; no input name is made up. New hint: `inputs.X` is read but not in PORTS IN (or there is no PORTS IN line). Not built, and stays open: the pick list of port names for fields and the suggestion list (`inputs.X`, `state.k`) of sections 3, 5.2 and 7.
6. **Hints froze the chip for up to 14 s.** `set_hints` indexed rows by line with a loop per hint; now one table per call, at most `BlockHints.MAX` (50) hints are made and placed, and a viewer who cannot edit gets none. 65,536 characters with thousands of possible hints: 13.6 s before, under 1 s now (measured 0.4 to 0.9 s on a busy PC, together with the read into blocks).

Minor:
- **One edit took 0.4 s / 1.7 s.** The edit check now reuses the parse of the old program and hands the new outline and parse to the re-read right after it (`res.pre`), the row layout is cached by what it depends on, and the old text is no longer parsed again. One Duplicate: 16,384 characters 131 ms, 65,536 characters 499 ms (best of three, busy PC; before 399 ms and 1703 ms). Limits in the test: 250 ms and 1000 ms. The rest is reading the new text once (outline plus parse), emitting rows and the hints.
- **'nothing slow' was red.** The outline reader cannot close a block statement that has no `end` (or `until`) anywhere after it, and now says so at once instead of reading the body to find out (and again from every level above). 400 unclosed ifs: 5 ms (was 450 ms, 92,000 steps); the result is 400 unreadable-text blocks instead of one. The limit is the same. Not solved: 400 unclosed ifs with exactly one `end` at the end still run into the step budget (about 0.4 s), as before.
- **Start page.** Blocks, Text and Both leave it with the plain template in that view; Upload is off while it is open; picking a recipe does not change the saved view.
- **Close question.** The editor closes after Upload only if the text is still the text that was sent; the flag is cleared by any edit and by a normal Upload.
- **Call and return.** One list field (empty too) for call arguments and return values, so a second argument is no longer refused; a function value among the arguments keeps its separate items. `return` and stop loop are checked before they are placed or moved: "This must be the last block here".
- **Drawing.** The box cache now has the fill colour in its key (closing bars have their own colour); the unsent mark is at the front of the title ("(unsent)", "*" when narrow, a smaller title font); the note bar is drawn 4 px past the view edge so no sliver of a row shows at 150 percent; the field editor is as tall as its row for a one-line value.

Tests changed because the behaviour they pinned was the fault: `f_blocks_edit.gd` (the if placed in an input event tests `value`), `f_net_client.gd` and `f_shot.gd` (a new chip opens on the start page, where Upload is off, so they leave it first, as `f_net_client_blocks.gd` already did). Pictures: `tests/f_blocks_shot2.gd` (all states at 75, 100, 150 percent) and `tests/f_blocks_shot3.gd` (the new fields, a hint, the start page with an offered draft).
