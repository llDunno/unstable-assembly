# Running the join-code relay (for beginners)

The relay is a small service that lets friends behind ordinary home routers join a hosted game with a short code such as `K7Q-M4D`, without anyone forwarding a port. It is **optional**: the game works exactly as before until a relay address is configured.

**What it does.** A host registers and gets a code. A friend types the code; the relay tells each side the other's public address so their routers let each other in ("hole punching"). For most home connections that works and the relay is then out of the picture. When it does not work (strict routers, mobile data), the relay carries the game's packets itself. **What it never does**: no accounts, nothing stored on disk, no names, chat or addresses written to logs (it only prints counters). Be aware that while it carries a player's game packets they pass through the server unencrypted, so whoever runs the relay could in principle read them; it simply does not look or keep them.

## What you need
- A small Linux server with a public IPv4 address. 1 CPU and 512 MB RAM is plenty (any "cheapest VPS" will do). Ubuntu or Debian assumed below.
- The **Linux dedicated server** build of the game (the same file you use for dedicated game servers: `<GameName>Server.x86_64` plus its `.pck`, from the server zip).
- About 25 minutes the first time.

## Cost, measured
The game's packets are small. In a test with the relay forced to carry everything, a walking player cost the relay about **3.3 KB/s in both directions together** (12 MB per hour of play), plus roughly 40 KB once when joining the small Meadow world. Players whose routers allow a direct link cost nothing but the 1 KB handshake. Figures are for an almost empty Meadow; busy worlds with many props send more, so the relay caps each player at 3 MB/s (`relay_kbps_per_player`). Worked example: 20 friends playing 3 hours a week, all relayed: about 20 x 3 x 4.3 x 12 MB = 3 GB a month. Typical cheap servers include 1 TB or more, so traffic will not be what you pay for.

## 1. Rent the server and log in
Create the server at any provider, note its public IP address, and log in with SSH (`ssh root@YOUR.IP`). Create a normal user if you like; the commands below use `sudo`.

## 2. Copy the files
Unzip the **Linux server** package on your PC. It contains the server program (`<GameName>Server.x86_64` and its `.pck`) and a `relay` folder with `install.sh`, `unstable-assembly-relay.service` and `relay.cfg`. Copy all of those to the server (replace the address):
```
scp *.x86_64 *.pck relay/install.sh relay/unstable-assembly-relay.service relay/relay.cfg you@YOUR.IP:~
```
## 3. Install
On the server:
```
sudo sh install.sh
```
The script creates an unprivileged user called `unstable-assembly-relay`, puts the program in `/opt/unstable-assembly-relay`, installs the systemd service (so it **starts automatically** at boot and restarts if it crashes) and prints what is left to do. It does not change your firewall.

## 4. Open the ports
The relay uses **UDP only**, one range of ports (default settings):

| Port | What |
|---|---|
| 24580 | control: registering hosts and looking up codes |
| 24581 | data: relayed game packets from players |
| 24582 - 24709 | one port per player the relay carries (128 slots) |

With `ufw` on Ubuntu: `sudo ufw allow 24580:24709/udp` (and `sudo ufw allow OpenSSH` first, so you do not lock yourself out; then `sudo ufw enable`). Many providers also have a firewall panel on their website: add the same UDP range there.
Fewer slots? Set `relay_slots=32` in `/opt/unstable-assembly-relay/relay.cfg` and open `24580:24613`.

## 5. Start and check
```
sudo systemctl enable --now unstable-assembly-relay
sudo systemctl status unstable-assembly-relay
journalctl -u unstable-assembly-relay -f
```
You should see `listening: control UDP 24580 ...`. Every minute it prints one counters line (sessions, relayed players, kilobytes, rate-limited packets).

## 6. Tell the game about it
- **Game servers (dedicated)**: in `server.cfg` put `relay_address="YOUR.IP:24580"` (a host name works too). The server prints its code at start, `join code K7Q-M4D`.
- **Players hosting from the menu**: the *Host a game* screen shows the join-code option once the game knows the address. Players can enter it in `user://settings.cfg` as `relay_address` under `[user]`, or you ship it in your build: Project Settings, `blockyard/relay_address`.
- **Players joining**: they type the code in *Join*. A code from a relay that is not the built-in default is shown as `K7Q-M4D@YOUR.IP:24580`; typing it that way works with any build.

## Updating
Build or download the new server files, then:
```
scp *.x86_64 *.pck you@YOUR.IP:~
ssh you@YOUR.IP 'sudo systemctl stop unstable-assembly-relay && sudo cp *Server.x86_64 /opt/unstable-assembly-relay/unstable-assembly-relay.x86_64 && sudo cp *Server.pck /opt/unstable-assembly-relay/unstable-assembly-relay.pck && sudo systemctl start unstable-assembly-relay'
```
Games that are running keep going, and players connected directly are not affected. A restart of the relay drops all codes: hosts get a new code within seconds, and players who were carried **through** the relay are disconnected and must rejoin with the new code. Update at quiet times.

## Other settings (`relay.cfg`, `[server]` section)
`relay_port` (24580), `relay_slots` (128), `relay_bind` (`*`, or a single address), `relay_max_sessions` (2000), `relay_kbps_per_player` (24000 = 3 MB/s), `relay_log_stats` (true), `relay_stats_seconds` (60).

## Troubleshooting
- *Host sees "The join-code service did not answer"*: the UDP range is not open (check the provider's firewall too), or the address is wrong. Test from the host's PC with the game's own log: `[relay]` lines.
- *Friend gets "No game is using that code"*: wrong letters, or the host's game closed. Codes only live while the game runs.
- *Friend connects but it is laggy*: they are going through the relay and the server is far away. Rent one near your players.
- *Everything is relayed even for people with open routers*: the host's router may map the game port differently per destination ("symmetric NAT"); UPnP in the host dialog helps.
- Only the relay's counters are logged. To see more while debugging run it by hand: `./<GameName>Server.x86_64 --headless -- --relay`.

## Safety notes
Anyone can register with it, so it limits each address (8 registrations a minute, 5 sessions, 40 lookups a minute, a block after 12 wrong codes in a minute), caps total sessions, and answers short or malformed packets with nothing at all. Messages between a host and the relay carry a MAC made with a secret issued at registration, so a stranger cannot close, redirect or take over somebody's session. Bans: players carried through the relay all arrive from the relay's address, so the game can ban them only by their identity key, not by IP address. Someone with an old IP ban can come back through the relay with a new key; ban the new key too if that happens.

Traffic is **not encrypted**: someone who can read packets between you and the relay can take over a session. That is the same trust level as the game's own traffic.
