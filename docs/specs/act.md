# Act: the person's own agent, through a closed list

ADR-0094 D-4 to D-7. An agent the person runs (Claude Code, Codex…) reaches this session through `packaging/bin/grassfield-mcp`, and only for what
is in the list. **Off by default** (`agents.enabled`). It is another path than Ask: nothing here sends a text to a model.

What it does not protect against is in ADR-0094 D-7: an agent with a shell of its own can already do more, and any program of the same user can
give any name.

## 1. The channel (slice 7.1, built)
`shell/agent/AgentLink.qml`, `AgentLink.js`; the class `Channel` of `grassfield-mcp`.

1. The program makes a one-time socket, `$XDG_RUNTIME_DIR/grassfield/agent/<random>.sock` (0600, in a 0700 folder), and calls `agent open <id> <socket>`
   through `qs ipc`.
2. The shell answers at once: `off` (first of all: a session without agents says nothing else), `locked`, `refused` (not the program's form), `busy`
   (eight channels are open) or `accepted`.
3. Accepted, it connects. The program removes the socket's file, writes who it is, and the shell says that it is ready:

```
program  {"hello": "<id>", "name": "Claude Code"}
shell    {"ready": 1}
program  {"n": 1, "tool": "…", "args": {…}}
shell    {"n": 1, "result": {…}}      or  {"n": 1, "error": "unknown"}
```

- One JSON object per line, in ASCII, 8,192 characters at most. **Anything else closes the channel**: another field, another type, a line that does
  not end, no first line within 2 s.
- **The channel ends** with the program, when the session locks, when the switch is turned off, and with the shell. A program opens another one
  when it needs it.
- The name is shown to the person as "a program that calls itself …": one line of 64 characters at most, without what does not draw or reorders the
  text.
- The journal says that a channel opened or closed and how many are open: neither the name nor what was asked.

| Error | What it means |
|---|---|
| `unknown` | the tool is not in the list |
| `locked` | the session is locked |

`grassfield-mcp --check` opens a channel, says in words what the session answered, and closes it.

## 2. The program an agent starts (slice 7.2, built)
`grassfield-mcp` is a Model Context Protocol server over standard input and output, one JSON message per line. The agent starts it; it opens the
channel when a tool is called for the first time, keeps it, and opens it again if the shell ended it (the lock, a restart).

- **Both forms of the protocol**: revision 2026-07-28 (`server/discover`; each request carries its version) and the four before it (`initialize`).
  Tools only: no resource, prompt or notification.
- The list of tools is the same whether or not the switch is on. A refusal is said when a tool is called, in words the model reads: the switch is
  off, the session is locked, Grassfield is not running.
- An agent may start its servers with a few variables only (Codex does). Without `XDG_RUNTIME_DIR` the program takes `/run/user/<uid>`; without
  `WAYLAND_DISPLAY` it asks Quickshell for the shell of any display, by the package's path.

## 3. The tools
| Tool | What it answers | Class |
|---|---|---|
| `read_desktop` | `appearance` (light, dark, auto), `dark_now`, `volume` (0 to 100), `muted`, `calm`, `calm_until`, `night_light`, `wifi` (on or off) | Read: the switch is enough |

A state the computer does not have is `null`. `shell/agent/Desktop.qml` holds them all: no network name, window, file, app or clipboard. The shell
refuses a name that is not in its own list, whatever the program says. Slice 7.3 adds what is asked of the person first.

## 4. Settings
Settings › Privacy & Security › Agents (`apps/settings/qml/AgentsPage.qml`): the switch `agents.enabled`, what an agent can read, where that goes, and
the line to paste for each agent, with Copy. **Grassfield writes nothing in an agent's own settings.** The two lines were checked with
`claude mcp add` and `codex mcp add` (Codex 0.180.0).

**Tests:** `tests/unit/tst_agentlink.qml`; `tests/shell/agent_link.sh` (the real program, `qs ipc` and shell: programs that do not behave, then the two
forms of the protocol); `tests/unit/tst_settingsagents.qml`, `tst_settingsprivacy.qml`.
