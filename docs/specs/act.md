# Act: the person's own agent, through a closed list

ADR-0094 D-4 to D-7. An agent the person runs (Claude Code, Codex…) reaches this session through `packaging/bin/grassfield-mcp`, and only for what
is in the list. **Off by default** (`agents.enabled`). It is another path than Ask: nothing here sends a text to a model.

What it does not protect against is in ADR-0094 D-7: an agent with a shell of its own can already do more, and any program of the same user can
give any name.

## 1. The channel (slice 7.1, built)
`shell/services/AgentLink.qml`, `AgentLink.js`; the class `Channel` of `grassfield-mcp`.

1. The program makes a one-time socket, `$XDG_RUNTIME_DIR/grassfield/agent/<random>.sock` (0600, in a 0700 folder), and calls `agent open <id> <socket>`
   through `qs ipc`.
2. The shell answers at once: `off` (first of all: a session without agents says nothing else), `locked`, `refused` (not the program's form), `busy`
   (four channels are open) or `accepted`.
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

## 2. The tools
None yet: slice 7.2 adds the Read class and the switch in Settings, slice 7.3 what is asked of the person first.

**Tests:** `tests/unit/tst_agentlink.qml`; `tests/shell/agent_link.sh` (the real program, `qs ipc` and shell; and programs that do not behave).
