#!/usr/bin/env python3
"""The person's agreement (tests/shell/agent_link.sh; ADR-0094 D-5): what an agent may change, through grassfield-mcp and the real shell, with
the person's answers given through the dev session's hook.

agreement.py PROGRAM CONFIG_FILE SHELL_DIR: prints PASS or FAIL lines, exits 1 on any failure.
"""
import json
import os
import re
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common  # noqa: E402
from common import Agent, check, ipc, status, switch, until  # noqa: E402

NAME = "zqx-agent"


def sees():
    return json.loads(ipc("probe", "sees"))


def asked():
    said = ipc("agent", "asked")
    return None if said == "none" else json.loads(said)


def call(agent, tool, **args):
    agent.send("tools/call", {"name": tool, "arguments": args}, now=True)


def got(agent):
    r = agent.answer()
    return r["content"][0]["text"] if r["isError"] else r["structuredContent"]


def answered(agent, what, tool, **args):
    """What the call gives once the request is on the screen and the person said `what`."""
    call(agent, tool, **args)
    seen = until(lambda: asked() is not None)
    ipc("agent", "answer", what)
    return seen, got(agent)


def straight(agent, tool, **args):
    """What the call gives when no request is needed: one on the screen would keep the answer back."""
    call(agent, tool, **args)
    return got(agent)


switch(True)
a = Agent()
start = sees()
check("before anything: no request, no entry", (asked(), start["popup"], start["entries"], start["calm"]) == (None, "", [], False), start)

call(a, "set_calm", calm="on")
check("a change asks the person first", until(lambda: asked() == {"tool": "set_calm", "name": NAME, "title": "Turn Calm On"}), asked())
seen = sees()
check("the request is on the screen, nothing changed yet, no entry", (seen["popup"], seen["calm"], seen["entries"]) == ("agentRequest", False, []), seen)
ipc("agent", "answer", "once")
check("allowed once: done", got(a) == {"done": True, "changed": True} and sees()["calm"] is True, sees())
check("the request is gone, and once leaves no entry", (asked(), sees()["popup"], sees()["entries"]) == (None, "", []), sees())
check("what is so already is not asked", straight(a, "set_calm", calm="on") == {"done": True, "changed": False})

seen, said = answered(a, "no", "set_calm", calm="off")
check("not allowed: nothing changes, and the agent is told not to insist", seen and "did not allow" in said and sees()["calm"] is True, said)
check("asked again at once: refused, without a request", "did not allow" in straight(a, "set_calm", calm="off") and asked() is None)

b = Agent()
call(b, "set_calm", calm="off")
until(lambda: asked() is not None)
other = Agent()
check("another agent's request does not take its place", "something else open" in straight(other, "set_calm", calm="off") and asked() is not None)
ipc("probe", "popup", "notice")
check("another popup in its place is a refusal", "did not allow" in got(b) and asked() is None and sees()["popup"] == "notice")
check("and a request never takes the place of a popup", "something else open" in straight(other, "set_calm", calm="off") and sees()["popup"] == "notice")
ipc("probe", "popup", "")
b.end()

ipc("probe", "patience", "700")
call(other, "set_calm", calm="off")
said = got(other)
check("no answer in time is a refusal", "did not answer" in said and (asked(), sees()["popup"], sees()["calm"]) == (None, "", True), said)
time.sleep(0.8)
ipc("probe", "patience", "30000")

seen, said = answered(other, "session", "list_windows")
windows = said.get("windows", []) if type(said) is dict else said
check("the list: each window's app and display, no title", [(sorted(w), w["app"], w["display"]) for w in windows] == [(["app", "display", "window"], app, d) for app, d in (("zqpaper", "DP-1"), ("zqpaper", "DP-2"), ("zqmail", None))], said)
handles = [w["window"] for w in windows]
check("by handles that say nothing of the window", len(set(handles)) == 3 and all(re.fullmatch(r"w[0-9a-f]{8}", h) for h in handles), handles)
entry = sees()["entries"]
check("allowed until it ends: In Progress says so, with Stop", entry == [{"title": "An agent can change this desktop", "subtitle": "A program that calls itself “zqx-agent”", "app": "", "actions": [{"id": "stop", "label": "Stop"}]}], entry)
done = {"done": True, "changed": True}
check("and it is not asked again", [straight(other, "set_calm", calm="hour"), straight(other, "place_window", window=handles[1], place="left"), straight(other, "arrange_windows", window=handles[0], layout="quarters"), straight(other, "minimize_window", window=handles[0])] == [done] * 4 and asked() is None)
check("each change on the window of its handle", sees()["windows"] == ["tile a2 left", "arrange a1 quarters", "minimize a1"], sees()["windows"])
again = straight(other, "list_windows")
check("a window keeps its handle", [w["window"] for w in again["windows"]] == handles, again)
ipc("probe", "gone", "a2")
check("a window that closed, or a handle of nothing", all("No window has this handle" in straight(other, "minimize_window", window=h) for h in (handles[1], "w00000000")))
check("another agent's handle is nothing here", "No window has this handle" in straight(a, "minimize_window", window=handles[0]))
check("a computer without what it needs", all("cannot do this" in x for x in (straight(other, "step_volume", direction="up"), straight(other, "control_media", action="play"))))
bad = (("set_calm", {"calm": "forever"}), ("set_calm", {}), ("set_muted", {"muted": 1}), ("set_muted", {"muted": "true"}), ("place_window", {"window": "a1", "place": "left"}), ("place_window", {"window": handles[0], "place": "left", "app": "x"}), ("set_night_light", {"on": None}))
said = [straight(other, tool, **args) for tool, args in bad]
check("a value that is not in the list is refused", all(x == "The arguments are not those of the tool." for x in said), said)

check("Stop: the entry's own button", ipc("probe", "press", "") == "true" and sees()["entries"] == [])
check("then nothing more without a new request, which waits a while", "did not allow" in straight(other, "set_calm", calm="off") and asked() is None)
other.end()

c = Agent()
answered(c, "session", "set_calm", calm="off")
kept = sees()["entries"]
ipc("probe", "lock", "on")
check("the lock ends the agreement", len(kept) == 1 and until(lambda: sees()["entries"] == []), sees())
check("locked: refused", "locked" in straight(c, "set_calm", calm="on"))
ipc("probe", "lock", "off")
call(c, "set_calm", calm="on")
check("unlocked: it is asked again", until(lambda: asked() is not None))
ipc("probe", "lock", "on")
check("the lock takes a request away, as a refusal", asked() is None and sees()["popup"] == "" and type(got(c)) is str and sees()["calm"] is False, sees())
ipc("probe", "lock", "off")
c.end()

d = Agent()
call(d, "set_calm", calm="on")
until(lambda: asked() is not None)
d.line(json.dumps({"jsonrpc": "2.0", "method": "notifications/cancelled", "params": {"requestId": 99}}).encode())
time.sleep(0.3)
check("another request given up leaves this one", asked() is not None)
d.line(json.dumps({"jsonrpc": "2.0", "method": "notifications/cancelled", "params": {"requestId": d.n}}).encode())
check("a request the agent gives up goes", until(lambda: asked() is None) and sees()["popup"] == "")
check("without an answer, and the next one is asked", answered(d, "session", "set_calm", calm="on") == (True, done))
check("its end ends the agreement", len(sees()["entries"]) == 1 and d.end()[0] == 0 and until(lambda: sees()["entries"] == []), sees())

e = Agent()
call(e, "set_calm", calm="off")
until(lambda: asked() is not None)
e.p.stdin.close()
check("the agent's end takes its request away", until(lambda: asked() is None and sees()["popup"] == "") and e.p.wait(4) == 0 and e.p.stdout.read() == b"" and sees()["calm"] is True)
g = Agent()
call(g, "set_calm", calm="off")
until(lambda: asked() is not None)
g.p.kill()
g.p.wait(4)
check("so does the end of its program, with nothing said", until(lambda: asked() is None and sees()["popup"] == "") and sees()["calm"] is True)
f = Agent()
answered(f, "session", "set_calm", calm="off")
kept = sees()["entries"]
switch(False)
check("the switch turned off ends the agreement", len(kept) == 1 and until(lambda: sees()["entries"] == []), sees())
for agent in (a, f):
    agent.end()
check("nothing is left", until(lambda: status()["channels"] == []) and sees()["entries"] == [] and asked() is None)
common.leave()
