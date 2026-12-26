#!/usr/bin/env python3
"""grassfield-mcp as an agent's MCP server (tests/shell/agent_link.sh): the program over its standard input and output, in both forms of
the protocol, with the real shell behind it.

mcp.py PROGRAM CONFIG_FILE SHELL_DIR: prints PASS or FAIL lines, exits 1 on any failure.
"""
import json
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common  # noqa: E402
from common import META, NOW, Agent, check, ipc, status, switch, until  # noqa: E402

check("the switch is off", switch(False))
old = Agent()
hello = old.ask("initialize", {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "zqx-old", "title": "Zqx Old", "version": "1"}})
check("the handshake keeps the agent's version", hello["protocolVersion"] == "2025-06-18" and hello["capabilities"] == {"tools": {}} and hello["serverInfo"]["name"] == "grassfield", hello)
old.line(b'{"jsonrpc": "2.0", "method": "notifications/initialized"}')
check("a ping is answered, a notification is not", old.ask("ping") == {})
tools = old.ask("tools/list")
names = [t["name"] for t in tools["tools"]]
shells = json.loads(ipc("agent", "tools"))
check("the tools of the shell's own list, in its order", names == list(shells) and list(tools) == ["tools"], (names, list(shells)))
told = {t["name"]: {k: v.get("enum", [True, False] if v["type"] == "boolean" else "handle") for k, v in t["inputSchema"]["properties"].items()} for t in tools["tools"]}
check("with the shell's values, all of them needed, nothing else", told == {k: v["args"] for k, v in shells.items()} and all(t["inputSchema"].get("required", []) == list(told[t["name"]]) and t["inputSchema"]["additionalProperties"] is False for t in tools["tools"]), told)
check("what only reads says so, and nothing says it destroys", [t["name"] for t in tools["tools"] if t["annotations"]["readOnlyHint"]] == ["read_desktop", "list_windows"] and not any(t["annotations"].get("destructiveHint") for t in tools["tools"]))
off = old.ask("tools/call", {"name": "read_desktop"})
check("off: the tool says so, to the model", off["isError"] is True and "turn it on in Settings" in off["content"][0]["text"], off)
check("and no channel opened", status()["channels"] == [], status())

switch(True)
got = old.ask("tools/call", {"name": "read_desktop", "arguments": {}})
state = got.get("structuredContent")
schema = tools["tools"][0]["outputSchema"]
check("on: the same agent reads the states", got["isError"] is False and json.loads(got["content"][0]["text"]) == state, got)
check("the states of the list, all of them and nothing else", sorted(state) == sorted(schema["properties"]) == sorted(schema["required"]), state)
kinds = {"string": str, "boolean": bool, "integer": int, "null": type(None)}
check("each in its form", all(type(state[k]) in [kinds[x] for x in (v["type"] if type(v["type"]) is list else [v["type"]])] for k, v in schema["properties"].items()) and state["appearance"] in ("light", "dark", "auto"), state)
ipc("probe", "calm", "on")
again = old.ask("tools/call", {"name": "read_desktop"})["structuredContent"]
check("what it is now, not what it was", (state["calm"], again["calm"], again["calm_until"]) == (False, True, None), again)
ipc("probe", "calm", "off")
check("one channel, kept, under the agent's name", status()["channels"] == [{"name": "Zqx Old", "greeted": True}], status())

for params, code in (({"name": "run_command", "arguments": {}}, -32602), ({"name": ["read_desktop"]}, -32602), ({}, -32602)):
    check("not a tool: %s" % params.get("name"), old.ask("tools/call", params).get("code") == code)
check("a tool gets no other argument", old.ask("tools/call", {"name": "read_desktop", "arguments": {"key": "x"}})["isError"] is True)
check("a method that is not there", old.ask("resources/list").get("code") == -32601)
for raw, code in ((b"open the door", -32700), (b"[]", -32600), (b'{"jsonrpc": "2.0", "id": {}, "method": "ping"}', -32600), (b"[" * 100000, -32700)):
    old.line(raw)
    said = old.read()
    check("not a request: " + raw[:20].decode(), said["id"] is None and said["error"]["code"] == code, said)

ipc("probe", "lock", "on")
said = old.ask("tools/call", {"name": "read_desktop"})
check("locked: said, nothing read", said["isError"] is True and "locked" in said["content"][0]["text"] and "structuredContent" not in said, said)
ipc("probe", "lock", "off")
check("unlocked: the channel opens again by itself", old.ask("tools/call", {"name": "read_desktop"})["isError"] is False)
ipc("probe", "end", "")
check("ended by the shell between two calls: the next one opens another", old.ask("tools/call", {"name": "read_desktop"})["isError"] is False)
ended = old.end()
check("the agent's end ends it, with nothing more said", ended == (0, b"", b"") and until(lambda: status()["channels"] == []), ended)

new = Agent()
found = new.ask("server/discover", now=True)
check("no handshake: the server says what it is", found["supportedVersions"][0] == NOW and found["resultType"] == "complete" and found["ttlMs"] > 0 and found["cacheScope"] == "private" and found["_meta"]["io.modelcontextprotocol/serverInfo"]["name"] == "grassfield", found)
listed = new.ask("tools/list", now=True)
check("the same tools", listed["tools"] == tools["tools"] and listed["resultType"] == "complete" and "ttlMs" in listed, listed)
got = new.ask("tools/call", {"name": "read_desktop", "arguments": {}}, now=True)
check("and the same states", got["resultType"] == "complete" and got["structuredContent"] == state, got)
check("under the name each request carries", status()["channels"] == [{"name": "zqx-agent", "greeted": True}], status())
later = new.ask("tools/list", {"_meta": dict(META, **{"io.modelcontextprotocol/protocolVersion": "2031-01-01"})})
check("a version to come is refused, with those it has", later["code"] == -32022 and later["data"]["requested"] == "2031-01-01" and NOW in later["data"]["supported"], later)
bare = new.ask("tools/list", {"_meta": {"io.modelcontextprotocol/protocolVersion": NOW}})
check("a request without the agent's capabilities is refused", bare["code"] == -32602, bare)
new.end()

# An agent that starts its servers with a few variables only: no display, no language. The runtime folder is then the user's own, which a
# test must not touch: it is kept here.
few = {k: os.environ[k] for k in ("PATH", "XDG_RUNTIME_DIR", "GRASSFIELD_DEV", "GRASSFIELD_SHELL_DIR")}
poor = Agent(few)
check("without a display in its environment", poor.ask("tools/call", {"name": "read_desktop"}).get("isError") is False)
poor.end()
switch(False)
common.leave()
