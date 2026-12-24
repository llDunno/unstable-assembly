# Letting an AI assistant help you in the game

This works with any assistant or tool that can use MCP (the Model Context Protocol) servers. The game contains no AI, holds no keys and sends nothing anywhere. Your assistant connects to **your own game, on your own computer**, and can then do what you could do with the mouse, or less: look around, build blocks and props, wire gadgets, write chip code. Everything it does is logged, marked for other players, and can be undone.

## 1. Switch it on (30 seconds)

1. Start the game and open **Settings, AI access** (from the main menu, or Esc in a game).
2. Press **Make a new token**. Copy it now, it is shown once. (Lost it? Make a new one; the old one stops working.)
3. Tick what the assistant may do: **Chips**, **Build and wire**, and, if you want them, **Game Master actions** or **Modeler**. Looking at the world, your selection and a picture of your view is always included while AI access is on.
4. Turn **AI access** on. The page says "Listening on 127.0.0.1:24580" once you are in a game. Leaving the game or turning it off closes the port.

If you host a server yourself, the same page has a box "This server": *Nobody*, *Trusted players only* or *Everybody*. On a dedicated server the owner sets `allow_ai = off | trusted | all` in `server.cfg`. The default is **off**, so on someone else's server it only works if its owner allowed it; the page tells you when the server says no.

## 2. Tell your assistant how to connect

Pick the one your assistant supports. Most assistants have a place to "add an MCP server", either as a URL or as a command.

### A. It can connect to a URL (Streamable HTTP)

- URL: `http://127.0.0.1:24580/mcp`
- Header: `Authorization: Bearer <your token>`

In the JSON configuration style many assistants use this looks like:

```json
{ "mcpServers": { "unstable-assembly": {
  "url": "http://127.0.0.1:24580/mcp",
  "headers": { "Authorization": "Bearer PASTE-YOUR-TOKEN-HERE" } } } }
```

### B. It can only start a local program (stdio)

Use the game itself as a small relay. Command and arguments:

```
<path to the game program> --headless --quiet -- --mcp-bridge --port=24580
```

and put the token in the environment variable `BLOCKYARD_MCP_TOKEN` (not in the arguments: other programs can read those):

```json
{ "mcpServers": { "unstable-assembly": {
  "command": "C:/Games/UnstableAssembly/UnstableAssembly.exe",
  "args": ["--headless", "--quiet", "--", "--mcp-bridge", "--port=24580"],
  "env": { "BLOCKYARD_MCP_TOKEN": "PASTE-YOUR-TOKEN-HERE" } } } }
```

The relay is not a second game: it only forwards messages to the game you are playing, which must be running and in a world.

Other ports: change the port in the settings page and in the URL or `--port=`. Names of the settings keys differ between assistants; the three facts you always need are the URL (or command), the `Authorization: Bearer` token and, for stdio, the variable name above.

## 3. Try it

Ask: "Look around me and tell me what you see", then "Build a small wooden hut in front of me" or "Make a button that opens that door with a chip". The assistant reads `docs://blocklua`, `docs://gadgets` and the catalogue itself.

## What it can and cannot do

- It acts **as you, with your rights or fewer**. Blocks only within your reach (6.5 m), props about 12 m, tools 60 m. It cannot touch other players' things, nor change settings, permissions, trust lists or the AI switches.
- Code it writes into chips runs **without the trusted `game` API**, unless the server owner turned on `allow_ai_trusted_scripts` and you are a trusted player; then you are asked every time.
- You are asked to click **Allow** before: removing more than 20 objects, filling more than 512 blocks, writing code to a chip that has the trusted API, baking a model into a prop, and every Game Master action. No text, from the assistant or from the world, can click for you.
- It **cannot read chat**. Other players' names are "Player 2", "Player 3" unless you tick the share-names option. Names, chip code, console lines and screen text come to the assistant marked as `untrusted_text`, so it can tell them from your instructions.
- At most 10 calls per second and 300 per minute; pictures once per 2 seconds.
- It never sees your token (only a hash is kept), the server address or join code, files, passwords or other players' identities.

Others see a small **AI** mark beside your name on the scoreboard and above your head, and objects the assistant made show "Made or changed by AI" when you point at them.

## Undo and the log

- **Pause menu, Undo AI changes** (or Settings, or the tool `session_undo`) reverts everything done through AI access in this game, newest first. Things that are gone, or that someone else changed since, are skipped.
- Every call is written to `user://ai_log/<date>.jsonl` (the folder is shown in Settings, AI access): time, tool, whether it worked, a short fingerprint of the arguments. The assistant cannot read this log. On a server, admins can see the last 50 calls of a player with `/ai log <player>`.

## If it does not work

| Symptom | Cause |
|---|---|
| Connection refused | AI access is off, you are not in a game yet, or another program uses the port (the settings page says so; pick another port). |
| 401 | Wrong or old token. Make a new one and paste it again. |
| 403 | The request came from a web page or another host name. Only programs on this computer may connect. |
| Tools missing | The area is not ticked, or the feature (the modeler, blueprints, Game Master) does not exist in this game. |
| "The server does not allow AI access" | The server owner has `allow_ai` off (or only for trusted players). Ask the owner, or play your own world. |
| 429 | Ten wrong tokens in a row: wait five seconds. |

## For server owners

`server.cfg`, section `[server]`:

```
allow_ai = off            # off | trusted | all
allow_ai_trusted_scripts = false
```

In game, admins: `/ai status`, `/ai off|trusted|all`, `/ai allow <player>`, `/ai deny <player>`, `/ai log <player>`. The server enforces the policy itself: a client that sends AI-flagged requests the policy forbids is refused, and every refusal and call is in the per-player log. The flag is set by the player's own game, so a modified game could do the same things without it, exactly as a macro program could today; the policy makes AI use visible and rate-limited, it is not anti-cheat.
