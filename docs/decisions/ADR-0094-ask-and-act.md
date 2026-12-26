# ADR-0094: Ask and Act: the person's own models and agents (Ollama, Claude Code, Codex)

Status: Accepted (owner, 2026-12-26, with its slices; nothing is built yet) · Date: 2026-12-26 · Decider: owner (Q-77, Q-78
and Q-79 of 2026-12-26: remote models allowed, an agent may act on the system, before 1.0), design by the integrator ·
Related: cahier des charges § 6.15, § 12 (lot 13), § 13; ADR-0067
(D-net and D-4, amended here), ADR-0045 (OC-0: reuse Omarchy, do not fork it), ADR-0035 (the picker's one-time socket),
ADR-0052 and ADR-0074 (In Progress), ADR-0019 (run mode), R12 (security review), `docs/specs/command-palette.md`,
`docs/specs/security.md`, `docs/testing/ai-system-audit-2026-12-26.md` (the measurements) · Number: 0094 (0078
to 0093 are taken in open pull requests; first pushed as 0078 on 2026-12-26, renumbered the same day)

**Security-sensitive (R12).** This ADR lets text leave the machine and lets a program outside the shell change the session.
Slices 2 to 5 each need the dedicated security review before they merge.

## Context

The owner asked for AI as a part of the system that uses the models a person already has: Ollama, Claude Code, Codex. The
audit of 2026-12-26 found it feasible without a daemon or a mandatory dependency, and found one decision in the way: D-net of
ADR-0067, "Nothing leaves the machine … No cloud AI". The owner then decided:

- **Q-77**: remote models are allowed. The integrator proposed it with these conditions, and they are kept: off by default,
  turned on by an explicit choice, the text and its destination visible before each send.
- **Q-78**: an agent may act on the system.
- **Q-79**: this comes before the public 1.0. It is lot 13 of the cahier.

What the design rests on, observed on 2026-12-26 in a cloud container, never on a target machine:

- **Ollama is a model; Claude Code and Codex are agents.** An agent adds its own context to every request. For a message of 14
  characters, Claude Code 2.1.358 at its most restricted with a subscription-compatible mode sent about 2 KB and no tool; Codex
  0.180.0 sent about 26 KB and kept two tools, `message_user` and `view_image`.
- **Both agents take an MCP server.** `claude mcp add --scope user grassfield -- <command>` and
  `codex mcp add grassfield -- <command>` each registered a test server. Each agent names itself in `initialize`
  (`clientInfo`: "Claude Code", "Codex"). The name is declared, not proven.
- **The agent's own permission is not Grassfield's.** Claude Code refused a changing tool by default and ran it once the
  person had allowed it in the agent. Codex was not seen running one (not verified).
- **The catalogue of commands exists** (`shell/search/Commands.js`, `BuiltinCommands.js`): ids, availability, one `run`.

## Decision

### D-1. Two directions, two programs, nothing in between
- **Ask** (« Demander »): the system asks a model. Text goes in, plain text comes out. The model gets no tool of Grassfield's.
- **Act** (« Agir »): an agent the person started drives Grassfield, through a closed list of commands.

They share no code path. An answer to Ask can never trigger Act.

No standing service, no chat application, no key store. Grassfield never reads an agent's credential files
(`~/.claude/.credentials.json`, `~/.codex/auth.json`): it asks the agent for its status (`claude auth status`,
`codex login status`).

### D-2. D-net is amended
D-net now reads: **nothing leaves the machine unless the person chose the service that receives it.** For AI:

1. **Off by default, per provider.** A remote provider appears in Search only after the person turned it on in Settings. Its
   presence on the machine is not enough. Ollama keeps ADR-0067's rule (opt-in by presence): it stays on the machine.
2. **The destination is in words on the row, before Return**: "On this computer", "Sent to Anthropic", "Sent to OpenAI". Never
   by colour or symbol alone.
3. **The text is visible before Return.** What the person typed is already in the field. Anything else (the clipboard, a
   selection) is shown in full in the "text to send" view of slice A6 first.
4. **No silent change of destination.** When the chosen provider fails, the row says so. Grassfield never sends the text to
   another provider instead.

5. **No promise that has become false.** Settings › Search says today "What you type never leaves this computer"
   (`apps/settings/qml/SearchPage.qml`). The slice that ships the first remote provider changes this sentence in the same pull
   request, English and French.

Everything else D-net excluded stays excluded: currency rates, web search, icons fetched over https. Ollama's own cloud models
stay refused by `LocalModel.js`: that row says "On this computer".

### D-3. Ask: what is sent, by provider
| Provider | Path | What leaves the shell |
|---|---|---|
| Ollama | the shell, over loopback HTTP (ADR-0067 D-4, unchanged) | the text |
| Claude Code, Codex | `grassfield-ask`, a one-shot helper outside the shell | the text, plus the technical context the agent adds by itself |

ADR-0067 D-4 promised "only the typed text". **That promise cannot be kept with an agent**, so it is not made: Settings says
that the agent adds the system version, the date, the shell, the working folder's path and a device identifier. The "Never"
list of D-4 holds for every provider: no file, clipboard history, screen content, window title or menu item is ever added by
Grassfield.

`packaging/bin/grassfield-ask` (Python 3, standard library only, like the other helpers):

- runs the person's own, unmodified binary in a transient systemd user unit with limits on time and memory;
- works in an empty private folder under `$XDG_RUNTIME_DIR/grassfield/ask/`, so no project instructions are read and the path
  does not hold the person's name;
- passes the text on standard input, never as an argument (the process list is readable);
- starts from a chosen environment. A stray `ANTHROPIC_API_KEY` or `OPENAI_API_KEY`, or a variable that changes the
  server, is dropped: it would silently change who pays or who receives. Settings shows which account the agent reports;
- uses the agent's most restricted form. Claude Code: `--restricted --tools "" --strict-mcp-config
  --no-session-persistence`. Codex: read-only, `--ephemeral`, shell and other tools disabled;
- checks the agent's status before the first send, and probes the options it needs. A missing option removes the row and
  writes a journal line: it never falls back to a less restricted form;
- is stopped by Stop, by closing the view and by the lock.

The answer is `Text.PlainText`, never executed, never pasted without the person's choice (D-4, unchanged).

### D-4. Act: `grassfield-mcp`, a closed list
`packaging/bin/grassfield-mcp` (Python 3, standard library only) is an MCP server over standard input and output, started by
the person's agent. **Off by default**: one switch in Settings. The page shows the line to paste for each agent; Grassfield
does not write in the agents' own configuration.

| Class | Tools | Rule |
|---|---|---|
| Read | appearance, volume and mute, Calm, Night Light, Wi-Fi on or off (no network name) | the switch is enough |
| Ask first | the list of windows (application and display only, **no title**: a title names documents) | the person's agreement (D-5) |
| Ask first | set the appearance, step the volume, mute, media, Calm, Night Light, place a window, arrange windows, minimize | the person's agreement (D-5) |
| Never | power, log out, lock, Trash, Wi-Fi, Bluetooth, Airplane Mode, scripts, links, clipboard, application menus, any settings key by name | not in the list; an unknown name is refused |

**What Grassfield answers goes to the agent's provider**, usually a remote one. The switch says it. This is why the list is
short and holds no title, network name or file.

Two rules come from the catalogue as it is today:

- **A tool sets a state; it never toggles.** `sys.appearance`, `set.calm` and the others flip the current state: an agent that
  repeats a call would undo it. The tool takes the wanted state, reads the current one, and runs the command only when they
  differ.
- **A window tool names its window.** `win.*` acts on the window that was active when Search opened. For an agent this would
  be the terminal it runs in. The list of windows gives each one an opaque handle, valid for this connection only, and every
  window tool requires one.

Every change goes through `Commands.run` with the origin `agent`: one place runs a command, with its availability and lock
gates. The registry lives in `Search.qml` today; slice 2 makes it reachable while Search is closed.

### D-5. Grassfield asks, not the agent
The person may have allowed everything in their agent. So the shell shows its own request before the first change:

- It says what will happen in the command's own words, and which program asks: "A program that calls itself Claude Code". The
  declared name is cleaned like any untrusted text.
- **Don't Allow** (the default, and Esc), **Allow Once**, **Allow Until It Ends** (this connection). There is no "Always".
- Return and Space answer Don't Allow until the person moves the focus: the request can appear while they are typing.
- One request at a time; no answer in 30 s is a refusal; refused while the session is locked, and the lock ends every
  agreement.
- While an agreement lasts, In Progress shows it with Stop. The shell adds that entry itself: published by `grassfield-mcp`, it
  would carry the terminal's identity (ADR-0052 D2).
- Each change writes one journal line: the tool, the declared name, the result. Never a window title.

MCP has a way to ask the person through the agent (elicitation; both agents declare it). It is not used: the program that
asks for a right must not carry the answer.

### D-6. The channel
The picker's pattern (ADR-0035 D-6): `grassfield-mcp` creates a socket (0600, in a 0700 folder under `$XDG_RUNTIME_DIR`) and
calls one new IPC function, `agent open <id> <socket>`, which answers `accepted`, `off`, `busy`, `locked` or `refused`. The shell
connects. Requests and answers are JSON lines; the end of either side ends the connection and its agreement.

`docs/specs/security.md` says that no IPC function runs a command. `agent open` runs none, but it opens a path to some. Slice 2
adds it to the IPC table, rewrites that sentence and passes `tests/security/ipc_inventory.sh`. No function answers the request
of D-5, except a dev test hook refused in a real session.

### D-7. What this does not protect against
- **An agent with its own shell** can already run `hyprctl`, call `qs ipc` or edit files. Act does not contain it. It gives an
  agent a narrow, visible path, so the person does not have to grant a shell to get a window moved.
- **A program of the same user** can declare any name, or send keys to the request of D-5. This is the limit ADR-0052 already
  states.
- **A document that carries orders** can steer an agent. The closed list and D-5 bound what it gets from Grassfield, not what
  it does elsewhere.

### D-8. Terms of use: the legal review decides one path
Anthropic's terms forbid third-party developers to "route requests through Free, Pro, Max, or Ultra plan credentials on behalf
of their users", and say this does not stop a person from signing in "to the unmodified Claude Code binary with their own
Claude subscription". Whether **Ask** with a subscription falls on one side or the other is a question for D1c
(`docs/legal/d1c-review-packet.md`), not for this ADR. **The Claude row of Ask does not ship before that answer**, nor the
Codex row before the same answer for OpenAI. Act does not wait for it: the person runs their own agent. "Claude Code" is never a feature
name; the feature is Ask / « Demander ».

### D-9. Delegated choices (integrator, R-0.2)
- **The names**: Ask / « Demander ». One row in Search, the Mist, the horizon line while waiting (Q-53). No sparkle, rainbow
  gradient or character.
- **The default agent** comes from Omarchy when its command exists (`omarchy default agent`, not verified), else the only agent
  signed in, else the choice in Settings (OC-0).
- **Omarchy's local models** (port 11435 with a key, from its manual's extracts only) are added after its 4.6 is locked in
  `docs/upstream/` and read on a real machine.

## Slices (lot 13 of the cahier)
| # | Content | Needs |
|---|---|---|
| 1 | Detail pane (P11), Ask with Ollama (A2), its Settings page (E4), the fallback row (P14, A3) | ADR-0067's review of A2 |
| 2 | `grassfield-mcp` with the Read class, the switch, the channel (D-6) | R12 |
| 3 | The "Ask first" class, the request (D-5), the In Progress entry | slice 2, R12 |
| 4 | `grassfield-ask` with Claude Code; the "text to send" view and the text commands (A6) | slice 1, R12, D1c's answer (D-8) |
| 5 | `grassfield-ask` with Codex | slice 4, R12, D1c's answer (D-8), a test of `view_image` |

Slices 1 and 2 do not depend on each other. Codex comes last because two tools remain: if `view_image` can read a file while
restricted, Codex does not enter Ask, and stays available in Act.

## Tests
- **Unit**: the exact body sent to Ollama; the argument list and environment of each agent; no text in an argument; the text to
  send equals the text shown; the closed list (every "Never" id refused, unknown names refused); a repeated "set" changes
  nothing; handles of a closed window or of another connection refused; the declared name cleaned.
- **With fake agents** (a loopback server, a dummy key): what each new agent version really sends, and that no tool is
  offered. The suite runs **without network**: during the audit, an agent believed to be signed out found a credential and
  made a real call.
- **Nested (L1)**: the request of D-5 in light, dark, French, 1366 × 768, Reduce Motion, Increase Contrast; keyboard and screen
  reader; lock during an answer and during an agreement.
- **Gates**: P1 and P2 unchanged. Nothing runs at rest; an agent took about 135 to 145 MB, outside the shell, while it answered.
- **Owner's machine**: a real answer from each provider, and one Act session with each agent.

## Alternatives considered
1. **Keep D-net, local only.** Rejected by the owner (Q-77).
2. **Call the providers' APIs directly.** Rejected: Grassfield would have to store keys, and the person's existing
   subscription would not be used.
3. **One agent that both answers and acts.** Rejected: text pasted from anywhere would sit beside the commands.
4. **Give the agent the whole catalogue or the IPC.** Rejected: Empty Trash, power and scripts are in it.
5. **A standing AI service.** Rejected: idle cost (P1), and nothing here needs it.
6. **ACP, the agents' common protocol.** Not now: Claude's adapter needs Node 22 and Anthropic's SDK.

## Consequences
- D-net and D-4 of ADR-0067 are amended (note in that ADR). ADR-0067's "a model never calls tools" stays true for Ask.
- Two new helpers in `packaging/bin/`, one IPC function, one popup kind, new settings keys. No new dependency: each agent is
  optional, and its absence removes its row.
- The public 1.0 now also waits for lot 13. D1c receives two more questions.
- Each agent update can change its options: the probe of D-3 and the fake-agent suite are the guard, and need upkeep.
