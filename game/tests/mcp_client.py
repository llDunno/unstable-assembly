#!/usr/bin/env python3
"""A small, dependency-free MCP client for testing AI access over both transports.

  mcp_client.py http  --port 31320 --token T [--pos x,y,z] [--flags DIR]
  mcp_client.py stdio --port 31320 --token T --godot PATH_TO_GODOT_CONSOLE_EXE --game PATH_TO_game_FOLDER

HTTP: Streamable HTTP of revision 2026-07-28 (one POST per message, Mcp-Method and Mcp-Name headers, _meta in the body),
plus hostile requests and a subscriptions/listen stream. stdio: the --mcp-bridge relay, starting with a legacy
`initialize` as an older assistant would, then modern requests. Prints one 'ok' or 'FAIL' line per check.
"""
import argparse, base64, http.client, json, os, subprocess, sys, time

MODERN = "2026-07-28"
fails = 0
checks = 0


def check(what, cond, detail=""):
    global fails, checks
    checks += 1
    if cond:
        print("[py] ok   " + what)
    else:
        fails += 1
        print("[py] FAIL " + what + "  " + str(detail)[:300])


def meta():
    return {"io.modelcontextprotocol/protocolVersion": MODERN,
            "io.modelcontextprotocol/clientInfo": {"name": "mcp_client.py", "version": "1"},
            "io.modelcontextprotocol/clientCapabilities": {}}


class Http:
    def __init__(self, port, token):
        self.port, self.token, self.n = port, token, 0

    def post(self, body, headers=None, raw=None, token=True):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=20)
        data = raw if raw is not None else json.dumps(body).encode()
        h = {"Content-Type": "application/json", "Accept": "application/json, text/event-stream"}
        if token:
            h["Authorization"] = "Bearer " + self.token
        h.update(headers or {})
        conn.request("POST", "/mcp", body=data, headers=h)
        r = conn.getresponse()
        text = r.read().decode()
        conn.close()
        try:
            return r.status, json.loads(text) if text else None
        except ValueError:
            return r.status, text

    def rpc(self, method, params=None, **kw):
        self.n += 1
        p = dict(params or {})
        p["_meta"] = meta()
        h = {"MCP-Protocol-Version": MODERN, "Mcp-Method": method}
        if method == "tools/call":
            h["Mcp-Name"] = p["name"]
        if method == "resources/read":
            h["Mcp-Name"] = p["uri"]
        return self.post({"jsonrpc": "2.0", "id": self.n, "method": method, "params": p}, h, **kw)

    def tool(self, name, args=None):
        st, r = self.rpc("tools/call", {"name": name, "arguments": args or {}})
        return r["result"]["structuredContent"] if st == 200 and "result" in r else {"ok": False, "message": str(r)}


def run_http(a):
    c = Http(a.port, a.token)
    st, r = c.rpc("server/discover")
    check("discover", st == 200 and r["result"]["supportedVersions"] == [MODERN] and "tools" in r["result"]["capabilities"], r)
    check("discover carries instructions about untrusted text", "untrusted_text" in r["result"]["instructions"])
    st, r = c.rpc("tools/list")
    names = [t["name"] for t in r["result"]["tools"]]
    check("tools/list has read and build tools, no chips yet", "world_look" in names and "prop_spawn" in names and "chip_write" not in names, names)
    st, r = c.rpc("resources/read", {"uri": "docs://blocklua"})
    check("BlockLua docs readable", "on_input" in r["result"]["contents"][0]["text"])
    look = c.tool("world_look", {"radius": 10})
    check("world_look", look["ok"] and "you" in look, look)
    pos = look["you"]["pos"]
    sp = c.tool("prop_spawn", {"def": "proto_box_a", "pos": {"x": pos["x"] + 2, "y": pos["y"] + 0.6, "z": pos["z"] + 2}, "frozen": True})
    check("prop_spawn", sp["ok"] and sp["ids"], sp)
    cs = c.tool("catalog_search", {"query": "chair", "kind": "prop", "limit": 3})
    check("catalog_search", cs["ok"] and len(cs["results"]) >= 1, cs)
    check("chip tool refused: area not ticked", not c.tool("chip_read", {"id": 1})["ok"])
    check("session_undo", c.tool("session_undo", {"all": True})["ok"])
    # hostile
    st, _ = c.rpc("ping", token=False)
    check("no token: 401", st == 401, st)
    st, _ = c.post({"jsonrpc": "2.0", "id": 1, "method": "ping"}, {"Origin": "https://evil.example", "MCP-Protocol-Version": MODERN})
    check("foreign Origin: 403", st == 403, st)
    st, _ = c.post(None, raw=b"x" * 400000)
    check("400 KB body: 413", st == 413, st)
    st, _ = c.post(None, raw=b"{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"world_look\"}}", headers={"MCP-Protocol-Version": MODERN, "Mcp-Method": "tools/call", "Mcp-Name": "screenshot"})
    check("header/body mismatch: 400", st == 400, st)
    # subscriptions/listen: watch the tool list change when the player ticks the chips area
    conn = http.client.HTTPConnection("127.0.0.1", a.port, timeout=15)
    body = {"jsonrpc": "2.0", "id": 99, "method": "subscriptions/listen", "params": {"_meta": meta(), "notifications": {"toolsListChanged": True, "resourceSubscriptions": ["world://selection"]}}}
    conn.request("POST", "/mcp", json.dumps(body), {"Content-Type": "application/json", "Authorization": "Bearer " + a.token, "Accept": "application/json, text/event-stream", "MCP-Protocol-Version": MODERN, "Mcp-Method": "subscriptions/listen"})
    resp = conn.getresponse()
    check("listen opens an event stream", resp.status == 200 and "text/event-stream" in resp.getheader("Content-Type", ""))
    events = []

    def read_event():
        data = None
        while True:
            line = resp.fp.readline().decode()
            if line == "":
                return None
            if line.startswith("data:"):
                data = json.loads(line[5:])
            if line.strip() == "" and data is not None:
                return data

    ack = read_event()
    check("first message is the acknowledgement with the subscription id", ack and ack["method"] == "notifications/subscriptions/acknowledged" and ack["params"]["_meta"]["io.modelcontextprotocol/subscriptionId"] == 99, ack)
    if a.flags:
        open(os.path.join(a.flags, "flip"), "w").write("1")
        ev = read_event()
        check("tools/list_changed arrives when the player ticks an area", ev and ev["method"] == "notifications/tools/list_changed", ev)
        st, r = c.rpc("tools/list")
        check("and the list now has the chip tools", "chip_write" in [t["name"] for t in r["result"]["tools"]])
    conn.close()


def run_stdio(a):
    env = dict(os.environ, BLOCKYARD_MCP_TOKEN=a.token)
    p = subprocess.Popen([a.godot, "--headless", "--quiet", "--path", a.game, "--", "--mcp-bridge", "--port=%d" % a.port],
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=env, text=True, bufsize=1)
    lines = []

    def send(msg, wait=True):
        p.stdin.write(json.dumps(msg) + "\n")
        p.stdin.flush()
        if not wait:
            return None
        line = p.stdout.readline()
        lines.append(line)
        return json.loads(line)

    r = send({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-11-25", "capabilities": {}, "clientInfo": {"name": "old", "version": "1"}}})
    check("stdio: legacy initialize answered", r.get("id") == 1 and r["result"]["protocolVersion"] == "2025-11-25", r)
    send({"jsonrpc": "2.0", "method": "notifications/initialized"}, wait=False)
    r = send({"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
    check("stdio: legacy tools/list", any(t["name"] == "world_look" for t in r["result"]["tools"]), str(r)[:200])
    r = send({"jsonrpc": "2.0", "id": 3, "method": "server/discover", "params": {"_meta": meta()}})
    check("stdio: modern discover", r["result"]["supportedVersions"] == [MODERN], r)
    r = send({"jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": {"name": "world_look", "arguments": {"radius": 6}, "_meta": meta()}})
    check("stdio: tools/call world_look", r["result"]["structuredContent"]["ok"], str(r)[:200])
    r = send({"jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": {"name": "nope", "arguments": {}, "_meta": meta()}})
    check("stdio: unknown tool gives a JSON-RPC error", r["error"]["code"] == -32602, r)
    r = send({"jsonrpc": "2.0", "id": "text-id", "method": "resources/read", "params": {"uri": "docs://gadgets", "_meta": meta()}})
    check("stdio: string ids are echoed", r["id"] == "text-id" and "gadget_door" in r["result"]["contents"][0]["text"], str(r)[:200])
    check("stdio: standard output holds nothing but JSON-RPC lines", all(l.strip().startswith("{") for l in lines), lines)
    p.stdin.close()
    try:
        code = p.wait(timeout=15)
        check("stdio: bridge exits when its input closes", True)
    except subprocess.TimeoutExpired:
        p.kill()
        check("stdio: bridge exits when its input closes", False)
    # wrong token through the bridge is reported as a JSON-RPC error, not a hang
    env["BLOCKYARD_MCP_TOKEN"] = "wrong"
    p2 = subprocess.Popen([a.godot, "--headless", "--quiet", "--path", a.game, "--", "--mcp-bridge", "--port=%d" % a.port],
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=env, text=True, bufsize=1)
    p2.stdin.write(json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/list"}) + "\n")
    p2.stdin.flush()
    r = json.loads(p2.stdout.readline())
    check("stdio: wrong token gives an error answer", "error" in r and "401" in r["error"]["message"], r)
    p2.stdin.close()
    try:
        p2.wait(timeout=15)
    except subprocess.TimeoutExpired:
        p2.kill()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("mode", choices=["http", "stdio"])
    ap.add_argument("--port", type=int, default=24580)
    ap.add_argument("--token", default=os.environ.get("BLOCKYARD_MCP_TOKEN", ""))
    ap.add_argument("--godot")
    ap.add_argument("--game")
    ap.add_argument("--flags")
    a = ap.parse_args()
    (run_http if a.mode == "http" else run_stdio)(a)
    print("[py] %s: %d checks, %d failed" % ("PASS" if fails == 0 else "FAIL", checks, fails))
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
