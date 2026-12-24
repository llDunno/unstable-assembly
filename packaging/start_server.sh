#!/bin/sh
# Starts the {{GAME}} dedicated server. Edit server.cfg first; extra options may be added, e.g. ./start_server.sh --port=25000
cd "$(dirname "$0")" || exit 1
chmod +x ./{{FILE}}Server.x86_64
exec ./{{FILE}}Server.x86_64 --headless -- --server "$@"
