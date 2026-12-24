class_name McpDocs
extends RefCounted
## Text resources for docs://. Kept in code so exported games carry them.
const BLOCKLUA := """# BlockLua (chip scripts)

BlockLua is a small Lua 5.1 style language. A chip is a gadget prop that runs one script on the server. Use chip_write to upload code, chip_read to see ports, state, errors and console output.

## Ports
The first lines of the code declare the chip's ports. Each name has a type: number (default), string or vector.

    --@inputs A B:number Name:string
    --@outputs Out Text:string

At most 16 inputs and 16 outputs. Wire them to other gadgets with wire_add (outputs of one gadget to inputs of another).

## Events (define any of these as global functions)
- on_input(name, value): an input changed.
- on_tick(dt): about 20 times per second.
- on_use(player): a player pressed E on the chip. `player` is a table with id, name, team, health, alive, score, kills, deaths, admin, ping, yaw, pitch, position {x,y,z}.
- on_timer(name): a timer started with timer() fired.
The main chunk runs once when the code is uploaded.

## Globals
- inputs.Name reads an input, outputs.Name = value writes an output (numbers, strings, or vec tables). state is a table that survives re-uploads.
- timer(name, seconds, repeat) starts or restarts a timer (minimum 0.05 s, at most 8 per chip); timer_stop(name); time() returns seconds of logic time.
- blocks.get(x, y, z) returns a block key; blocks.set(x, y, z, "stone") places one (use "air" to remove). Within 12 m of the chip, at most 10 sets per second, only where the owner may build.
- chip.id, chip.owner (a name), chip.trusted.
- print(...) writes to the chip's console (at most 12 lines per event). Console text is returned by chip_read as untrusted_text.

## Language
local variables, functions and closures, if/elseif/else, while, repeat/until, numeric and generic for (pairs, ipairs), break, return, tables ({} with array and hash parts), strings with .. concatenation and # length, operators + - * / % ^ == ~= < <= > >= and or not. No goto, no integer division operator, no io, os, require or load: scripts cannot touch files or the network.
Libraries: math (floor, ceil, abs, min, max, sqrt, sin, cos, tan, asin, acos, atan, atan2, random, randomseed, clamp, fmod, exp, log, pow, sign, lerp, round, deg, rad, pi, huge); string (len, sub, upper, lower, format, rep, find, split, byte, char, reverse, trim, replace; also as methods, s:upper()); table (insert, remove, concat, sort, unpack, copy, clear); vec (new, add, sub, mul, dot, cross, len, dist, normalize, lerp); bit (band, bor, bxor, lshift, rshift, bnot). Base: type, tostring, tonumber, pairs, ipairs, next, select, unpack, error, assert, pcall, rawget, rawset, rawequal, setmetatable, getmetatable.

## Limits
Ordinary chips: 20000 instructions per event, about 1 ms per event, 200000 instructions per second, 8 running chips and 60 wires per player, 16384 characters of code. A chip that exceeds a limit stops with an error that chip_read shows. Compile errors are returned by chip_write ("line N: ...") and the chip keeps running its old code.

## The game API
Chips whose author is trusted also get a `game` table (players, damage, teleport, spawn_prop, set_block, fill, end_round, ...). Code written through AI access gets it only when the server allows it (allow_ai_trusted_scripts) and the player is trusted. Do not rely on it.

## Script panels: the `ui` table
Every chip has a `ui` table that puts panels on the players' screens (the server may limit it to trusted chips or switch it off): `local p = ui.panel("id", {title = "Score", slot = "right", to = "all"})` then `p:text(key, text)`, `p:bar(key, 0..1)`, `p:timer(key, seconds)`, `p:icon(key, name)`, and `p:set(key, value)` / `p:set_for(player, key, value)` to change them (call them with a colon). `kind = "window"` panels have `p:button(key, text, function(player) end)` and `p:list(key, rows, function(player, index, text) end)` and are opened with `p:show(player)`. The game draws every panel under a fixed header that says SCRIPT, the title and who uploaded the code; texts are plain, there are no positions, and a player can hide any script panel. Panels disappear when the chip stops. An ordinary (not trusted) chip's panel shows only to players who pressed E on the chip, and its window opens only for one who pressed E in the last 30 s. `ui.panel("id", {at = "chip", range = 20})` hangs a panel over the chip (or a prop of the same owner) in the world: text, bar, timer and icon only. `ui.notify(player, text, kind)` shows one line. Trusted chips can also show a panel to everybody (`to = "all"`), hide parts of the standard HUD with `game.hud_part(name, false)` (banner score feed hint hotbar ammo crosshair) and give the banner other words with `game.hud_label("title" or "objective", text)`; both are undone when the chip stops. Never ask players to type secrets into one. Details: `game/logic/README.md`.

## Example: a door that opens while a button is pressed
    --@inputs Button
    --@outputs Open
    function on_input(name, value)
      outputs.Open = value ~= 0 and 1 or 0
    end
Wire a Button gadget's Out to the chip's Button, and the chip's Open to a Door gadget's Open.
"""

static func gadgets() -> String:
	var lines := PackedStringArray(["# Gadgets", "", "Gadgets are props. Spawn one with prop_spawn (def gadget_<kind>), wire ports with wire_add, set options with gadget_config.", ""])
	var kinds: Array = GadgetDefs.KINDS.keys()
	kinds.append_array(ArcadeKinds.KINDS.keys()); kinds.append_array(RobotKinds.KINDS.keys())
	for k: String in kinds:
		var d: Dictionary = GadgetDefs.def_of(k)
		lines.append("## %s (def gadget_%s)" % [d.name, k])
		lines.append(KeyNames.apply(str(d.get("desc", ""))))
		lines.append("Inputs: %s" % (", ".join(GadgetDefs.ins_of(k).map(func(p: Array) -> String: return "%s:%s" % [p[0], p[1]])) if not GadgetDefs.ins_of(k).is_empty() else "none"))
		lines.append("Outputs: %s" % (", ".join(GadgetDefs.outs_of(k).map(func(p: Array) -> String: return "%s:%s" % [p[0], p[1]])) if not GadgetDefs.outs_of(k).is_empty() else "none"))
		var cfg := GadgetDefs.cfg_of(k)
		if not cfg.is_empty(): lines.append("Settings: " + ", ".join(cfg.map(func(f: Array) -> String: return "%s (%s, default %s)" % [f[0], f[1], str(f[2])])))
		lines.append("")
	return "\n".join(lines)

static func tools(access: AiAccess) -> String:
	var lines := PackedStringArray(["# Tools you can call now", ""])
	for t: Dictionary in access.tool_list():
		lines.append("- **%s**: %s" % [t.name, t.description])
	lines.append("")
	lines.append("Limits: %d calls per second and %d per minute, screenshots one per 2 seconds, results up to %d KB. The player confirms removing more than 20 objects, filling more than 512 blocks, writing code to a chip with the trusted API, baking models and every Game Master action." % [int(AiNet.CALLS_PER_SECOND), AiNet.CALLS_PER_MINUTE, AiNet.MAX_RESULT / 1024])
	return "\n".join(lines)
