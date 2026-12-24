# Player identity (protocol 3)

Before: the client token was `sha256(random local secret | server address)`, so the same person was two people when
they arrived by LAN address and by join code, and a host whose IP changed lost its `/trust` list.

Now: each player owns an RSA-2048 key pair (`user://identity_main.key`, generated once in a background thread; with
`--no-save` the key lives only in memory). `uid = first 32 hex of sha256("blockyard-uid|" + public key PEM)`, the same
on every server and from every address. It is never sent to other clients. Clients instead receive `alias`, a per-server
pseudonym (`sha256(server salt + uid)`), which is what mutes and blocks are stored under.

Handshake: server connects, sends `CHALLENGE` (32 random bytes); the client signs
`"blockyard-auth|<version>|<challenge hex>|<host:port as dialled>"` (SHA-256, PKCS#1 v1.5) and sends it in `HELLO` with its
public key. The server rebuilds the text, verifies it and derives the uid. A bad signature is kicked ("Identity check failed").

**Relay attack.** A malicious server M could hand a joining player the challenge it received from a real server S.
The player's signature then names M's address, which S does not own, so it is useless. S accepts addresses it knows are
its own: loopback, its LAN addresses, the external address (UPnP or `public_ip`), names in `public_names`
(comma list in server.cfg) and the listen port or `public_port`. A client that dialled something else is still let in but
marked **unbound**: it gets no stored `/trust`, cannot become admin, and code it uploads has no author. Bans work for both.

**Migration.** Old uids (address-derived) cannot be mapped to keys. Effects on first start of this version:
- `user://logic_trust.json`: old entries match nobody; `/trust` each player again. (Harmless stale entries; delete the file.)
- `bans.json`: IP bans keep working. New bans also store `uid:<uid>`.
- Saved worlds from before this version carry no signature; their chips start stopped until the host approves them
  (see `/approvechips`), once.
- Everybody must update: `Proto.VERSION` is 3.
- Server-list and beacon version numbers follow `Proto.VERSION`.

Privacy: a server learns your public key (so your uid) on every server you join; your private key stays on your PC. The
key file is plain PEM, protect it like a password; delete it to become a new person.

## server.cfg keys added with this wave (`[server]`)
- `public_names = "play.example.org, friends.example.net"` names clients may dial; they count as this server's own address.
- `public_port = 0` external UDP port when it differs from the listen port (port forwarding 5000 -> 24565).
- `public_ip` (existing) also counts as an own address.
- `chat = true` set `false` to start with player chat off (admins and the host can still talk; `/chat on|off` switches it live).

Moderation (client keeps mutes and blocks in `user://social.json` under the per-server alias; the server never sees them):
`/votekick <player>` (3+ players who have been online for `votekick_min_age` seconds, default 60; majority of those within 30 s, never the host or an admin, 2 minute cooldown
for the server and 5 minutes per target, a vote-kicked identity cannot rejoin for 10 minutes), `/report <player> [reason]`
(server log and `reports.log` next to the saves), `/chat on|off`, `/approvechips`.
