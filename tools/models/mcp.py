"""Tiny stdio MCP client for Roblox Studio's StudioMCP proxy, so long batches can run from a script."""
import json, subprocess, itertools

BIN = "/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP"


class Studio:
    def __init__(self, place_name):
        self.p = subprocess.Popen([BIN], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        self.ids = itertools.count(1)
        self._rpc("initialize", {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "models-batch", "version": "1"}})
        self._send({"jsonrpc": "2.0", "method": "notifications/initialized"})
        studios = json.loads(self.call("list_roblox_studios", studio=False))["studios"]
        match = [s for s in studios if s["name"] == place_name]
        assert len(match) == 1, f"need exactly one Studio named {place_name}, found {len(match)}"
        self.studio_id = match[0]["id"]

    def _send(self, msg):
        self.p.stdin.write(json.dumps(msg) + "\n")
        self.p.stdin.flush()

    def _rpc(self, method, params):
        i = next(self.ids)
        self._send({"jsonrpc": "2.0", "id": i, "method": method, "params": params})
        while True:
            line = self.p.stdout.readline()
            if not line:
                raise RuntimeError("StudioMCP closed")
            msg = json.loads(line)
            if msg.get("id") == i:
                return msg

    def call(self, tool, studio=True, **args):
        """Returns the tool's text result; errors come back as text too (generate_avatar says 'Request timeout' but keeps running)."""
        if studio:
            args["studio_id"] = self.studio_id
        msg = self._rpc("tools/call", {"name": tool, "arguments": args})
        if "error" in msg:
            return "ERROR " + json.dumps(msg["error"])
        return "".join(c.get("text", "") for c in msg["result"].get("content", []))

    def luau(self, code):
        return self.call("execute_luau", code=code, datamodel_type="Edit")
