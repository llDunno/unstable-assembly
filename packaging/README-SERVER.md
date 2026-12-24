# {{GAME}} dedicated server

## Start it
- Windows: double-click `start_server.bat`.
- Linux: `sh start_server.sh` (the zip does not keep the executable bit; the script sets it).

Settings live in `server.cfg` (documented inside). Command line options win over the file:
`--port=25000 --map=arena --mode=brawl --max_players=8 --password=secret --admin_password=secret`.

## Ports (forward these on your router)
| Port | Protocol | What |
|---|---|---|
| 24565 | UDP | game (change with `port=`) |
| 24566 | UDP | LAN beacon, only needed for LAN discovery (no forwarding needed) |
| 24570 | TCP | master server, only if you run `--master` |

The server prints its **join code** on start (`XXXXX-XXXXX`). It encodes the address and port; players type it
into *Join*. A code made from a LAN address only works inside the same network. For the internet either forward
the UDP port and set `public_ip=` in `server.cfg`, or set `upnp=true` and let the server open the port.

## Join codes without port forwarding (optional)
Set `relay_address="your-relay:24580"` in `server.cfg` and the server also gets a short code (`K7Q-M4D`) that works from anywhere:
friends' routers are opened by the relay, or the relay carries the game. You run the relay yourself, see `relay/README.md` (UDP 24580-24709 on the relay machine).

## Admin commands
Type `/admin <admin_password>` in the in-game chat (set `admin_password` in `server.cfg`), then:

| Command | Effect |
|---|---|
| `/help` | list the commands |
| `/players` | who is online |
| `/kick <name or id>` | disconnect a player |
| `/ban <name or id>` | ban the player's IP (saved in `bans.json`) |
| `/unban <name or ip>` | remove a ban |
| `/map <map> [mode]` | load another map |
| `/mode <mode>` | switch the mode |
| `/restart` | reload the current map and mode |
| `/cleanup` | remove all props |
| `/save <name>` / `/load <name>` | save the world / restart with a saved world |
| `/gm <name or off>` | give the Game Master seat to a player (they direct the round with 14 actions; everything they do is announced) |
| `/night [stop]` | start (or end) a challenge night: six rounds, a twist each, points 5/3/2/1, podium and a plaque in the Sandbox |
| `/awards` | contraption awards and the best-build vote (Sandbox) |
| `/ballot` | open a rule ballot now (one opens by itself about 40 percent into a round) |
| `/mutator <twist or none>` | choose the twist of the next round; `/mutator now <twist>` adds one at once |
| `/option <key> <value>` | change a mode option (the same keys as in `server.cfg` below) |

Everyone can type `/propose <twist>` to put a rule change on the next ballot.

## Master server (server list)
The same program runs the list service: `{{FILE}}Server.console.exe --headless -- --master --master_port=24570`.
It answers `GET /list` and accepts `POST /announce`; entries disappear 90 s after the last announce.
Game servers join a list by setting `master_url="http://your-host:24570"`; players enter the same address on the
*Internet* tab of the Join screen.

## Files
`saves/` world saves and autosave (when `persist=true`), `bans.json` banned IPs.
