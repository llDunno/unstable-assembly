#!/bin/sh
# Installs the join-code relay as a service. Run on the Linux server as root: sudo sh install.sh
# Expects the server program (*Server.x86_64) and its .pck (if your build has one), relay.cfg and unstable-assembly-relay.service next to it.
set -e
cd "$(dirname "$0")"
[ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo sh install.sh"; exit 1; }
BIN=$(ls *Server.x86_64 2>/dev/null | head -n 1)
[ -n "$BIN" ] || { echo "No *Server.x86_64 program is in this folder"; exit 1; }
PCK="${BIN%.x86_64}.pck"
id unstable-assembly-relay >/dev/null 2>&1 || useradd --system --home /opt/unstable-assembly-relay --shell /usr/sbin/nologin unstable-assembly-relay
mkdir -p /opt/unstable-assembly-relay
cp "$BIN" /opt/unstable-assembly-relay/unstable-assembly-relay.x86_64
[ -f "$PCK" ] && cp "$PCK" /opt/unstable-assembly-relay/unstable-assembly-relay.pck
[ -f /opt/unstable-assembly-relay/relay.cfg ] || cp relay.cfg /opt/unstable-assembly-relay/
chmod 755 /opt/unstable-assembly-relay/unstable-assembly-relay.x86_64
chown -R unstable-assembly-relay: /opt/unstable-assembly-relay
cp unstable-assembly-relay.service /etc/systemd/system/
systemctl daemon-reload
cat <<'MSG'
Installed. Two things are left:
  1. Open the firewall for UDP 24580-24709 (see README, step 4), also in your provider's web panel.
  2. Start it:  sudo systemctl enable --now unstable-assembly-relay
Then put  relay_address="THIS.SERVER.IP:24580"  into your game servers' server.cfg.
MSG
