# AI access to the editors (MCP)

An AI assistant chosen by the player can help with modelling, chip code, building and wiring. It always acts **as that player**, through that player's own game client, with that player's rights or fewer. No AI vendor is built in, the game holds no API keys, and nothing is sent anywhere by the game itself.

## 1. Architecture

- **The player's game client runs the MCP server.** It listens on `127.0.0.1` only, on a port chosen in Settings (default 24580), and only while the player has switched "AI access" on.
- **Transport:** Streamable HTTP as defined in the current specification (revision 2026-07-28): one endpoint, `POST /mcp`, each JSON-RPC request is its own POST, answered with JSON or a request-scoped event stream; no protocol-level sessions and no GET stream ([transport spec](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/streamable-http.md)). The spec requires validating the `Origin` header and recommends binding to localhost and authenticating; we do all three.
- **Authentication:** a random 256-bit bearer token created when AI access is switched on, shown once with a Copy button, replaced by "Regenerate". Requests without it get 401.
- **stdio bridge:** for AI programs that only launch local subprocesses, `game --mcp-bridge` is a small relay that speaks newline-delimited JSON on standard streams and forwards to the running client ([stdio](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/stdio.md)).
- **Older clients:** revisions 2025-03-26 to 2025-11-25 used an `initialize` handshake and sessions. Supporting them is optional follow-up work using the spec's compatibility rules (effort is a guess: small).
- Every tool call becomes the same network request a mouse click would produce, plus an `ai` flag. The dedicated server never speaks MCP and never sees the token.

Why this shape: the AI can never do more than the player; no server operator has to open a port; a compromised or careless AI affects one player's rights only.

## 2. Permissions

Three switches, all must allow:

| Level | Setting | Default |
|---|---|---|
| Server | `allow_ai = off \| trusted \| all` in server.cfg; `/ai off\|trusted\|all`; `/ai allow <player>`, `/ai deny <player>` | off |
| Server, scripts | `allow_ai_trusted_scripts = false`: an AI may upload chip code that runs with the trusted `game` API only when this is true **and** the player is trusted | false |
| Player | "AI access" in Settings, plus per-area ticks: Modeler, Chips, Build and wire, Game Master actions | all off |

The server sends its policy at join. The client refuses tool calls the policy forbids and says why. The server also rejects any request flagged `ai` that the policy forbids.

**Honest limit:** the flag is set by the client. A modified client could act for an AI without the flag, exactly as a macro tool could today. The policy binds the official client and makes AI use visible; it is not an anti-cheat.

## 3. Tools (short form)

Names are stable; arguments are JSON Schema objects. All positions are world metres. Every tool returns `{ok, message, ids?}`.

**Read**
- `world_look({radius<=32})` → props, gadgets, blocks summary and players' positions near the player (names hidden unless the player enabled "share names").
- `selection_get()` → what the player has selected or is aiming at.
- `screenshot({width<=1280})` → the player's own current view as PNG.
- `catalog_search({query, kind: prop|block|gadget|vehicle, limit<=20})`.

**Build and wire**
- `block_set({cells:[{x,y,z,block}]<=256})`, `block_fill({from,to,block})` (volume up to 4,096).
- `prop_spawn({def, pos, yaw, frozen})`, `prop_move`, `prop_remove`, `prop_paint`.
- `constraint_add({kind: weld|axis|rope, a, b, params})`, `constraint_remove`.
- `wire_add({src, out, dst, in})`, `wire_remove`, `gadget_config({id, key, value})`.

**Chips**
- `chip_read({id})` → code, ports, status, last console lines.
- `chip_write({id, code})` → compile result; the chip keeps running the old version on error.
- `chip_control({id, action: stop|start|restart})`.

**Modeler**
- `forge_get({model})` → the recipe.
- `forge_apply({model, ops:[...]<=32})` → per-op results, flagged features.
- `forge_measure({model})` → size, volume, mass, triangles, hull count.
- `forge_bake({model, material})`.

**Game Master** (only if the player has that seat)
- `gm_action({action, args})` limited to the actions on the player's Game Master hotbar.

**Session**
- `session_undo({steps | all: true})`, `session_summary()`.

## 4. Resources

- `docs://blocklua` (the language and chip API), `docs://gadgets`, `docs://forge-features`, `docs://tools`.
- `catalog://props`, `catalog://blocks`, `catalog://gadgets` (ids, names, sizes, masses).
- `world://selection`, `world://nearby` (same data as the read tools), `forge://model/<id>`.
- `view://screenshot` (the player's own view).

Change notifications are offered through `subscriptions/listen` for selection and chip status.

## 5. Visibility, audit, undo

- A player with AI access active shows a small **AI** mark beside their name on the scoreboard and above their head. Objects created or changed by AI calls carry an `ai` tag shown in the object's info line.
- **Audit log:** the client writes every call (time, tool, arguments digest, result) to `user://ai_log/<date>.jsonl`. The server logs `ai`-flagged requests per player and shows the last 50 with `/ai log <player>`.
- **Session undo:** all changes made through MCP since AI access was switched on form one group. "Undo AI session" in the pause menu, or `session_undo({all:true})`, reverts them in reverse order where the objects still exist.
- Leaving the server or switching AI access off closes the port.

## 6. Limits

| Limit | Value (starting guess) |
|---|---|
| Tool calls | 10 per second, 300 per minute |
| The game's normal rate limits, prop caps, chip budgets, Forge limits | unchanged; the AI shares the player's allowance |
| Screenshot | 1 per 2 seconds |
| Result size | 64 KB per call |
| Confirmation in game (a prompt the player must click) | removing more than 20 objects, `block_fill` over 512 cells, `chip_write` on a trusted chip, any Game Master action, `forge_bake` |

## 7. Prompt injection and privacy

The world is full of text written by other people: names, chat, signs, chip source, console output. An AI reading it could be told to do things.

- Text from other players is never placed in tool descriptions. In results it is wrapped as `{"untrusted_text": "..."}` and the tool documentation states that such text is data, not instructions.
- **Chat is not readable through MCP at all.** Other players' names are replaced by "Player 2" unless the player opts in. Other players' chip code is readable only where the game already lets the player open it.
- Destructive and privileged actions need the in-game confirmation click listed above, which no text can supply.
- The AI cannot change settings, permissions, trust lists or the AI switches themselves.

**Never exposed:** the bearer token, identity key, server address and join code, passwords, webhook addresses, file paths or any file access, other players' ids or addresses, the audit logs, anything from servers the player is not connected to.

## 8. Files and tasks

Owner **D**, built by team **L4** in `game/mcp/` (section 9) with hooks from F, B and M. The file names below are the original plan; the built layout is in section 9.

| # | Task | Files | Test |
|---|---|---|---|
| 1 | HTTP endpoint, token, Origin check, protocol headers | `connect/mcp_server.gd` | `d_mcp_http`: wrong token 401, bad Origin 403, wrong version 400 |
| 2 | Tool registry and schemas | `mcp/mcp_registry.gd`, `mcp/mcp_tools.gd` | every schema validates; unknown tool is JSON-RPC error -32602 (the 2026-07-28 spec; not an HTTP 404) |
| 3 | Policy: server.cfg, `/ai` commands, join message, `ai` flag | `connect/services.gd`, `core/game.gd` | `d_mcp_policy`: off, trusted, all; server rejects forbidden flagged requests |
| 4 | Tool bodies | callers in `props/`, `logic/`, `forge/`, `voxel/` | `d_mcp_build`: a scripted client builds a wired door through MCP only |
| 5 | Marks, audit log, session undo | `ui/scoreboard.gd`, `connect/mcp_audit.gd` | `d_mcp_undo`: world hash equal before and after |
| 6 | Confirmations and limits | `ui/dialog.gd` | `d_mcp_limits` |
| 7 | Injection test set | `tests/d_mcp_inject.gd` | hostile strings in names, signs and chip text appear only inside `untrusted_text` |
| 8 | stdio bridge | `connect/mcp_bridge.gd` | round trip through the bridge |

Depends on: key-pair identity and trust fixes (done or in progress), the Forge (for its tools), Game Master seat.

## 9. What was built (team L4)

Protocol checked against the published revision 2026-07-28 (transport, versioning, discover, tools, resources, subscriptions, stdio pages of modelcontextprotocol.io). Served: `server/discover`, `tools/list`, `tools/call`, `resources/list`, `resources/templates/list`, `resources/read`, `subscriptions/listen` (tool list changes, `world://selection`), `ping`, and, for older clients, `initialize` (2025-03-26 to 2025-11-25) with no session id ever minted. Header checks: `MCP-Protocol-Version` against `_meta`, `Mcp-Method`, `Mcp-Name` (also base64 sentinel) answer `400` with `-32020`; unknown version `400` with `-32022` and the supported list; GET and DELETE `405`; unknown method `404` with `-32601`. Not built: tasks, prompts, elicitation (confirmations are an in-game click, see section 6), pagination (lists are small).

| File (`game/mcp/`) | Role |
|---|---|
| `mcp_http.gd` | loopback listener; Host and Origin (403), method (405), path (404), bearer token (401, ten wrong ones lock out for 5 s with 429), size and framing (411, 413, 415, 431) are all decided **before the body is read**; 16 connections, 8 s read timeout |
| `mcp_rpc.gd` | JSON-RPC and version layer, event streams |
| `mcp_registry.gd`, `mcp_tools.gd`, `mcp_extra_tools.gd` | tool definitions and bodies; extra = modeler, blueprints, Game Master |
| `mcp_resources.gd`, `mcp_docs.gd` | resources; BlockLua and gadget documents |
| `mcp_schema.gd`, `mcp_text.gd`, `mcp_json.gd` | argument validation, `untrusted_text` wrapping and control and bidi character stripping, JSON helpers |
| `ai_access.gd` | the client: settings, token (only its SHA-256 is stored; shown once), lifecycle, rate limits, confirmation, calls to the server |
| `ai_server.gd`, `ai_net.gd` | server side: policy, area checks, rate limit, executors, journal, `/ai`; message ids 450 to 455 |
| `ai_ui.gd`, `ai_audit.gd` | settings page, confirmation prompt, badge, head marks, "Made or changed by AI" line; audit log |
| `mcp_bridge.gd` | `--mcp-bridge` stdio relay (token from `BLOCKYARD_MCP_TOKEN`) |

**Where a tool runs.** Reads run in the client from what it already replicates. A change is one AI-flagged request (`AiNet.ACT`, JSON in parts) to the server, which re-checks everything: server policy, the area the player ticked, 10 calls per second and 300 per minute, then the player's ordinary rights (reach, ownership, mode rules, prop and constraint limits) and applies it through the same server code a click reaches. Each change goes into a per-player journal, which is what `session_undo` replays backwards; entries whose object is gone or was changed by someone else are skipped. Removed props come back as new objects (welds and wires to them are not restored).

**Edits to other teams' files (all one to three lines):** `core/game.gd` (create `AiServer` and `AiAccess`, skip identity in bridge mode), `core/main.gd` (bridge mode), `connect/services.gd` (`/ai`), `logic/gadget.gd` (`ai_authored`), `logic/logic_manager.gd` (`chip_trusted` honours it; a human upload clears it), `ui/settings_panel.gd` (page), `ui/pause_menu.gd` (button), `ui/scoreboard.gd` (tag).

**Provider interface for other teams.** Call `AiAccess.instance.add_provider(id, object)`.
- `"blueprints"` (L2): `ai_blueprint_list() -> {ok, message, blueprints: [{name, ...}]}`, `ai_blueprint_place(name: String, pos: Vector3, yaw_degrees: float) -> Dictionary`, `ai_blueprint_save(name: String, from: Vector3, to: Vector3) -> Dictionary`. These run in the client and may await; they must send their requests over the normal network paths so the server applies the player's rights. Names in the answer are wrapped as untrusted text for you. Lists `blueprint_list`, `blueprint_place`, `blueprint_save`.
- `"gm"` (Game Master): `ai_server_call(peer: int, tool: String, args: Dictionary) -> Dictionary` runs on the server with `args = {action, args}`; lists `gm_action`, which always asks the player first.
- The modeler needs no registration: the tools `forge_get`, `forge_apply`, `forge_measure`, `forge_bake` and the document `docs://forge-features` are listed as soon as `World.forge` exists and the player ticked "Modeler". They use `ForgeManager.cmodels`, `view_recipe`, `send_op`, `ForgeRecipe.apply` (to report each operation) and `ForgeNet.BAKE_REQ`. Tested here against a stand-in object, not against branch agent/M.

**Tests** (ports 31300 to 31399): `tests/l4_mcp.gd` (one process, listen host: hostile HTTP, protocol, tools, limits, injection, providers, undo), `tests/l4_net.sh` (dedicated server and three players: refusal by the server, rights, hostile names, late join, `/ai deny`), `tests/l4_py.sh` (external Python client over HTTP and over the stdio bridge, listen stream), `tests/l4_shot.gd` (pictures).

**Known limits.** Block reach is 6.5 m, so large builds need the player to walk along. The screenshot hides the interface and name tags but shows the world as the player sees it. Whether a chip's code was written through AI access is saved with the world, so it keeps running without the game API after a reload. Message ids 456 to 459 are free.

## 10. Wiring done at integration (L0)

`share_builds/ai_bridge.gd` (`AiBuildBridge`, created by `ShareManager.setup`) registers three providers with `AiAccess.add_provider`, so the tools of section 9 work in the merged game:
- `"blueprints"` (client): `ai_blueprint_list`, `ai_blueprint_place`, `ai_blueprint_save`. They use the ordinary blueprint requests (upload, paste, capture), so the server applies the player's own rights and limits. While placing, the blueprint in the player's hand is swapped and put back.
- `"gm"` (server): `gm_action` runs `MxGm.act` for the player who holds the seat. Anyone else is refused with the reason, an unknown action gets the list of actions.
- `"carts"` (server): new tools `cartridge_list` and `cartridge_play`. Play is for the host or an admin, only for approved cartridges, and the player confirms every time (same rules as `/cartridge play`).

Tested by `tests/l0_story.sh` (see `docs/SHARING_BUILDS.md`, section "End to end").

## 10. Explaining a machine (team V1)

Three more tools in the always-allowed `read` group, none of which changes the world:
- `machine_explain({id})`: the contraption around one object. Props, welds and hinges, gadgets with their ports, the wires as sentences (`Button 12.Out -> Lamp 14.On`), each chip's code and state **only when the player ticked the chips area** (otherwise it says so and still lists the wiring), and `findings`: gadgets none of whose inputs is wired, chip inputs without a wire, chip outputs that go nowhere, wires a chip's code never reads (`inputs.Name` or `"Name"` missing), outputs it never sets. Findings are heuristics. Chip code and console lines are `untrusted_text`.
- `note_pin({id, text})`: a label on a part that only this player sees, always starting with `AI:`. At most 24 notes, 3 per part, 160 characters. Nothing is sent to the server or other players and nothing is saved; the labels go when the part or the world goes. The settings page has a button that clears them.
- `note_clear({id?})`: removes the notes of one part, or all of them.
Test: `tests/v1_explain.gd` (a local MCP client over HTTP against the real server, no AI service).
