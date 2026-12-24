# Joining without port forwarding (team L3)

Code: `game/connect/relay_*.gd`. Operating guide: `relay/README.md`. Off until an address is configured (`relay_address` in server.cfg or on the command line, the player's `relay_address` setting, or project setting `blockyard/relay_address`).

## Why not noray
Evaluated [noray](https://github.com/foxssake/noray) (netfox): MIT licence, TCP control channel plus UDP relay, orchestrates punch-through; about 118 stars and 74 commits on its page, no releases listed, runs on bun (JavaScript). Not used because (1) the owner wants one small thing to run from the dedicated server binary, not a second runtime and a Godot add-on on each client; (2) its TCP control path and a fixed relay port per host do not fit our rule that a join code is six symbols and everything is one UDP protocol we can fuzz; (3) we need the session key, MAC and rate limits in the protocol itself. Ideas borrowed (ordinary technique, no code): register, learn the public endpoint, punch from the same local port the game then uses. MIT would have allowed using it; it is a design choice.

## How it works
- **Relay** (`RelayServer`, `--relay`): UDP control port (default 24580), data port +1, one slot port per relayed player after that.
- **Host** (`RelayHost`): REGISTER, gets code + 16 byte session key. Sends a PROBE *from the game's own ENet socket* (`ENetConnection.socket_send`), so the relay learns the public address of the game port. KEEPALIVE every 8 s; all later messages carry an 8 byte HMAC-SHA256 tag.
- **Client** (`RelayClient`): JOIN from a UDP port Q, receives the host's public game address and a ticket, sends punching packets, closes the socket and lets ENet connect **from the same port Q** (`ENetMultiplayerPeer.create_client(..., local_port)`), so the router mapping is the one just opened. The relay tells the host (MAC'd PUNCH) to send packets to the client at the same time.
- **Fallback**: if ENet is not connected after 4.5 s (`Services._relay_tick`), the client asks for a relay slot. The relay opens a slot socket; the host sends a MAC'd HOST_HELLO to it (opens the host's router and authenticates the host side), the client sends a ticket hello to the data port. After that the relay forwards raw ENet datagrams. The host's ENet sees the slot address as the client.
- Identity: relayed players sign `<code>.relay:1` as the dialled address; the server accepts its own current code as an own address, so they are bound like any other player. Bans: relayed players share the relay's IP, so only their key (uid) is banned.
- Codes: six symbols from 28 (no vowels, no look-alikes), 482 million values; typed as `K7Q-M4D`, `K7Q-M4D@host:port` for a relay that is not the default.

## Threats considered
Forged or replayed host messages (MAC, sequence numbers), code guessing (12 misses a minute then 2 minute block, plus per-IP lookup limits), ticket theft (bound to the requesting address), slot injection (host side needs the MAC'd hello, client side needs the ticket hello from its own address), amplification (requests must be at least 64 bytes, answers are at most 45), floods (per address and global token buckets, hard table sizes, per-player byte cap), hostile parsing (every field read after a size check; 60,000 random and mutated packets in `l3_relay_security.gd`). Not covered: an attacker who can read the network path between a host and the relay sees the session key (no encryption on this channel); the relay operator can see the game's packets in relay mode (they are not encrypted either). IPv6: addresses are 16 bytes on the wire and sockets are dual stack; only IPv4 on loopback was tested, IPv6 encoding is unit tested.

## Honest limits
Hole punching cannot work when the host's router is symmetric (maps a new port for each destination) or when both are port-restricted and one is symmetric; the tests show which pairs go direct (`l3_relay_nat.gd`: 11 of 16 router pairs direct, 5 relayed). CGNAT and mobile networks usually end up relayed. A direct attempt that is merely slow costs 4.5 s before the relay is tried.

## Tests
`l3_relay_proto` (unit), `l3_relay_nat` (16 simulated router pairs), `l3_relay_security` (hostile packets), `l3_relay_e2e.sh` (real game: relay, dedicated server, a direct client, a forced-relay late joiner), `l3_relay_listen.sh` (listen host with its own code).
