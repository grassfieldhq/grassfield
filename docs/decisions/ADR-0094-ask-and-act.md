# ADR-0094: Ask, Say and Act: the person's own models and agents (Ollama, Claude Code, Codex)

Status: Accepted (owner, 2026-12-26; extended the same day with D-10 to D-15 and the 26 slices) · Date: 2026-12-26 · Decider:
owner (Q-77 to Q-82 of 2026-12-26: remote models allowed, an agent may act on the system, before 1.0, the extended plan, a
model may propose actions, a failed slice does not hold the 1.0; Q-140 of the same day: the open legal question does not hold back
the merge of 8.1 and 8.2), design by the integrator ·
Related: cahier des charges § 6.15, § 12 (lot 13), § 13; ADR-0067
(D-net and D-4, amended here), ADR-0045 (OC-0: reuse Omarchy, do not fork it), ADR-0035 (the picker's one-time socket),
ADR-0052 and ADR-0074 (In Progress), ADR-0019 (run mode), R12 (security review), `docs/specs/command-palette.md`,
`docs/specs/security.md`, `docs/testing/ai-system-audit-2026-12-26.md` (the measurements) · Number: 0094 (0078
to 0093 are taken in open pull requests; first pushed as 0078 on 2026-12-26, renumbered the same day) · **Amended by ADR-0123 (José)**: D-1, D-3, D-9, D-13
and "Out of the 1.0"

**Security-sensitive (R12).** This ADR lets text leave the machine and lets a program outside the shell change the session.
Every slice marked R12 in the table below needs the dedicated security review before it merges.

## Context

The owner asked for AI as a part of the system that uses the models a person already has: Ollama, Claude Code, Codex. The
audit of 2026-12-26 found it feasible without a daemon or a mandatory dependency, and found one decision in the way: D-net of
ADR-0067, "Nothing leaves the machine … No cloud AI". The owner then decided:

- **Q-77**: remote models are allowed. The integrator proposed it with these conditions, and they are kept: off by default,
  turned on by an explicit choice, the text and its destination visible before each send.
- **Q-78**: an agent may act on the system.
- **Q-79**: this comes before the public 1.0. It is lot 13 of the cahier.
- **Q-80**: the lot grows: say what you want done, ask why the computer is slow, ask about a part of the screen, keep a request
  as a command, find by content, reach the menus of the apps. All of it is planned for the 1.0.
- **Q-81**: a model may **propose** actions; only the person's Return runs them. This changes the first rule of D-1.
- **Q-82**: a slice that misses its threshold or its review is left out, and the 1.0 ships without it.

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

### D-1. Three directions, never mixed
- **Ask** (« Demander »): the system asks a model. Text goes in, plain text comes out. The model gets no tool of Grassfield's.
- **Say** (« Dire »): the person says what they want done, the model picks actions in a closed list, Grassfield checks them and
  shows them, Return runs them (D-10).
- **Act** (« Agir »): an agent the person started drives Grassfield, through a closed list of commands.

**A model proposes; only the person runs** (Q-81). An answer to Ask is text and is never read as an action. A Say answer is
never run without the Return pressed on the list that is shown, and Act keeps its own request (D-5). Say and Act share the
commands that set a state (D-10), and nothing else.

No standing service, no chat application, no key store. Grassfield never reads an agent's credential files
(`~/.claude/.credentials.json`, `~/.codex/auth.json`): it asks the agent for its status (`claude auth status`,
`codex login status`).

### D-2. D-net is amended
D-net now reads: **nothing leaves the machine unless the person chose the service that receives it.** For AI:

1. **Off by default, per provider.** A remote provider appears in Search only after the person turned it on in Settings. Its
   presence on the machine is not enough. Ollama keeps ADR-0067's rule (opt-in by presence): it stays on the machine.
2. **The destination is in words on the row, before Return**: "On this computer", "Sent to Anthropic", "Sent to OpenAI". Never
   by colour or symbol alone. (Amended on 2026-12-31, Q-193, ADR-0123 D-13: "On this computer" or "Over the internet"; who receives it is named in Settings, where it is chosen.)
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
| Ollama | the shell, over loopback HTTP (ADR-0067 D-4, as slice 1.2 amended it: `curl`, which follows no redirect) | the text |
| Claude Code, Codex | `grassfield-ask`, a one-shot helper outside the shell | the text, plus the technical context the agent adds by itself |

ADR-0067 D-4 promised "only the typed text". **That promise cannot be kept with an agent**, so it is not made: Settings says
that the agent adds the system version, the date, the shell, the working folder's path and a device identifier. The "Never"
list of D-4 holds for every provider: no file, clipboard history, screen content, window title or menu item is ever added by
Grassfield.

`packaging/bin/grassfield-ask` (Python 3, standard library only, like the other helpers):

- runs the person's own, unmodified binary in a transient systemd user unit with limits on time and memory;
- works in a box made by bubblewrap, already a dependency of the session (ADR-0067): the system's folders read-only, the agent's program, the
  folder of its account with everything but the account hidden, and an empty working folder. No file and no instructions of the person are there, whatever
  the agent does, and no path holds the person's name. *As built in 8.1; the first form, an empty folder under
  `$XDG_RUNTIME_DIR/grassfield/ask/`, left the person's files within reach of the agent;*
- passes the text on standard input, never as an argument (the process list is readable);
- starts from a chosen environment. A stray `ANTHROPIC_API_KEY` or `OPENAI_API_KEY`, or a variable that changes the
  server, is dropped: it would silently change who pays or who receives. Settings shows which account the agent reports;
- uses the agent's most restricted form. Claude Code: `--restricted --tools "" --strict-mcp-config
  --no-session-persistence --disable-slash-commands`, the last one because a text that starts with "/" would otherwise run a
  command of the agent (found while building 8.1). Codex: read-only, `--ephemeral`, shell and other tools disabled, each by its
  name. *As built in 8.2: `view_image` can be turned off, and the box has no file for it to read, so Codex enters Ask;*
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

Every change goes through `Steps.apply` (`shell/search/Steps.qml`, slice 2.1): one place checks the step against the closed
list, whether the machine has what it sets, and the lock. The rows of Search go through it too. It works while Search is closed.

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

`docs/specs/security.md` says that no IPC function runs a command. `agent open` runs none, but it opens a path to some.
Slice 7.1 adds it to the IPC table, rewrites that sentence and passes `tests/security/ipc_inventory.sh`. No function answers the request
of D-5, except a dev test hook refused in a real session.

### D-7. What this does not protect against
- **An agent with its own shell** can already run `hyprctl`, call `qs ipc` or edit files. Act does not contain it. It gives an
  agent a narrow, visible path, so the person does not have to grant a shell to get a window moved.
- **A program of the same user** can declare any name, or send keys to the request of D-5. This is the limit ADR-0052 already
  states.
- **A document that carries orders** can steer an agent. The closed list and D-5 bound what it gets from Grassfield, not what
  it does elsewhere.

### D-8. Terms of use: one path is a question for the legal review
Anthropic's terms forbid third-party developers to "route requests through Free, Pro, Max, or Ultra plan credentials on behalf
of their users", and say this does not stop a person from signing in "to the unmodified Claude Code binary with their own
Claude subscription". Whether **Ask** with a subscription falls on one side or the other is a question for D1c
(`docs/legal/d1c-review-packet.md`), not for this ADR, and so is the same question for Codex and OpenAI. **Both questions are open: neither
has an answer.** This section first said that the two rows would not ship before it. The owner decided otherwise on 2026-12-26 (Q-140): slices
8.1 and 8.2 are merged without waiting for the answer. Both services stay off by default, and if the answer is no, a later change takes them
out. The other conditions stand: the dedicated security review, and Q-82.

**Amended on 2026-12-30 (Q-178).** The owner extends that choice to lot 14, which comes before the 1.0 (Q-180), when more than the typed question may go to the
person's own Claude Code or Codex (`docs/release/jose-plan.md`): the work does not wait for the two companies, and a refusal **turns that service off**. So
one place must be enough to turn a service off everywhere, and nothing else may depend on it. Nothing changes in what is sent today: only the typed
question goes to a service (`docs/specs/ask-services.md` section 1). Each new kind of text needs its own decision, written here before its code, and R12.

Act does not depend on it: the person runs their own agent. "Claude Code" is never a feature name; the feature is Ask / « Demander ».

### D-9. Delegated choices (integrator, R-0.2)
- **The names** (amended on 2026-12-30, Q-179): the system's AI is **José**, in every language; the rows' groups are Ask José / « Demander à José » and
  Tell José / « Dire à José ». It is a name and nothing more: no face, no sentence in the first person (a spoken answer is planned in lot 14, off by default), and the row still says
  where the text goes, without naming the model since Q-193 (ADR-0123 D-13). Ids, settings keys and this ADR keep Ask and Say. An agent (Act) keeps its own name. Before that: Ask / « Demander ». One row in Search, the Mist, the horizon line while waiting (Q-53). No sparkle, rainbow
  gradient or character.
- **The default agent** comes from Omarchy when its command exists (`omarchy default agent`, not verified), else the only agent
  signed in, else the choice in Settings (OC-0).
- **Omarchy's local models** (port 11435 with a key, from its manual's extracts only) are added after its 4.6 is locked in
  `docs/upstream/` and read on a real machine.

### D-10. Say: a closed list, shown, then run, then undone
"Work mode: dark, Calm, Files on the left" becomes a list of actions. Nothing has happened yet. Return runs the list; one action,
**Undo All**, puts back what was there.

- **What the model receives**: the person's sentence and the list of action names with their values. **Never** the installed
  apps, the open windows, the names of files or the current state. For an app or a window it gives back the person's own word,
  and Grassfield finds the app with Search's own ranking. Two candidates, or none: the line says so and nothing is run.
- **What it gives back**: JSON of a fixed form, asked of Ollama as a schema and then checked by Grassfield all the same. An
  unknown action, an unknown value, a field too many or more than 8 steps refuses **the whole answer**: a request half
  understood is not run.
- **The commands set a state, they never toggle**: appearance, volume, mute, media, Calm, Night Light, open an app, open a
  Settings page, place, arrange or minimize a window. They are entries of the catalogue, so they also serve without a model and
  serve Act (D-4).
- **Undo All** keeps the state read just before each step, in memory, for the last run only. It goes back in reverse order and
  leaves alone what the person changed since. A step that cannot be undone (an app opened, a track skipped) says so on its line
  **before** Return.
- **The Never list of D-4 holds**, application menus excepted (D-14). Deleting, sending, power and network are not in the list.
- **On this computer only** in the 1.0: the row exists for Ollama and for no remote provider.
- **The threshold**: 100 sentences, French and English, in `tests/fixtures/`, with a tool that scores a model on the person's
  machine. Say ships when a model that runs on an ordinary computer proposes the right actions **at least 95 times in 100**, and
  never one outside the list. The row is offered only with a model that passed; Settings says when the chosen one was not
  measured.

Voice adds nothing here: Dictation writes in the field of Search like in any other field. Slice 2.6 only makes
sure that it does, and that it never presses Return.

### D-11. Why: measures first, words after
"Why is it slow?" is answered from what the machine measures: processor, memory, disk, battery, network, recent crashes.

- **The diagnosis has no model.** It is a list of findings, each with its measure and its threshold, and it is useful alone.
- With Ollama, the findings are given to the model to be put in words. The person sees the measures beside the text, and the
  text is told apart from them: a model can be wrong about a cause, a measure cannot be invented here.
- **On this computer only**: names of programs and networks are in the measures. No remote provider is offered.
- The answer changes nothing. A finding can carry one existing command (open Activity, open the Settings page).

### D-12. A text, or a part of the screen, that the person hands over
- **The text commands** (Summarize, Improve, Translate, Explain) work on the clipboard or a typed text, shown in full before
  Return (D-2.3).
- **A part of the screen**: the person draws it with the capture's own selection. Its text is recognised on the computer and
  shown before Return like any other text. The image itself goes to a model only when that model is local and reads images, and
  the image is what is shown then.
- **Never** a permanent reading of the screen, never a capture that the person did not draw, never while locked. Nothing is
  written on the disk.

### D-13. Keep, find
- **Keep** turns a Say request that ran into a command of the person's own (`commands.json`), with its checked list of actions
  and a shortcut. It then runs **without a model**, always the same way. Editing the file by hand gives no more: the list is
  checked again at each run.
- **Find** ("the quote of last week") turns the sentence into words, a kind and dates, which Files' own search uses. The filters
  are shown and can be changed. A result is a file, never an answer. Mail and messages are out of the 1.0.
- **Ask about a found file**: the passages chosen on the computer are shown before Return, and cited beside the answer. Local
  first; a remote provider only as D-2 says.

### D-14. The menus of the active app
The menu bar already reads them (`docs/specs/menu-bridge.md`). Search lists them without a model first (palette slices M1 to M3).
Say may then propose **one** menu item of the app that was active when Search opened:

- the labels are given to a **local** model only: they can name documents;
- the item's full path is on the line, with "cannot be undone";
- an item whose menu changed since is refused; nothing is stored, and Keep (D-13) refuses a list that holds one;
- GTK 4 apps have no menu to read. The line does not appear for them.

An agent (Act) never gets this: D-4 is unchanged.

### D-15. Every part without a model stands alone
The setting commands, Undo All, the diagnosis, the kept commands, the menus and the search by content work with no model
installed. A person who never turns AI on gets them all the same, and this is what each slice is tested on first.

## Slices (lot 13 of the cahier)
One pull request each. "R12" is the dedicated security review.

| # | Content | Needs |
|---|---|---|
| 1.1 | Detail pane (P11) | |
| 1.2 | Ask with Ollama: the row, the answer as it comes, Stop, Copy, Paste (A2) | 1.1, R12, ADR-0067's review of A2 |
| 1.3 | Its Settings: on or off, the model, the memory it takes (E4) | 1.2 |
| 1.4 | Ask when Search finds nothing (P14, A3) | 1.2 |
| 2.1 | **Built.** Commands that set a state: appearance, volume, mute, media, Calm, Night Light (D-10) | |
| 2.2 | **Built.** Open an app or a Settings page; place, arrange, minimize windows (D-10) | 2.1 |
| 2.3 | **Built.** Undo All (D-10) | 2.1 |
| 2.4 | **Built**, measured in a container (`docs/specs/say.md` section 3). The 100 sentences and the tool that scores a model (D-10) | 2.2; the measure on the owner's machine |
| 2.5 | **Built.** Say (D-10) | 1.1, 2.3, 2.4 passed, R12 |
| 2.6 | **Built.** Dictation in the field of Search | |
| 3.1 | **Built.** The diagnosis, without a model (D-11) | 1.1 |
| 3.2 | **Built.** "Why is it slow?" in words, on this computer (D-11) | 1.2, 3.1, R12 |
| 4.1 | **Built.** The text commands and the "text to send" view (A6, D-12) | 1.2, R12 |
| 4.2 | **Built.** Ask about the text of a part of the screen (D-12) | 4.1, R12 |
| 4.3 | **Built.** Ask about an image, with a local model that reads images (D-12) | 4.2, R12 |
| 5.1 | **Built**, its keyboard shortcut too (`docs/specs/keep.md` section 3; ADR-0097, amendment of 2026-12-27). Keep (D-13) | 2.3; its action on a Say list comes with 2.5 |
| 5.2 | **Built.** Find by content, date and kind (D-13) | pull requests #147 and #148 |
| 5.3 | **Built.** Ask about a found file (D-13) | 4.1, 5.2, R12 |
| 6.1 | **Done** (`docs/specs/command-palette.md`, "M1 report"), in a container. Reading real menus: time and side effects (palette M1) | |
| 6.2 | **Built.** The menus of the active app in Search (palette M2, M3) | 6.1 |
| 6.3 | **Built, and on by the owner's decision** (Q-187, 2026-12-31; until then its gate was closed by Q-82). Say proposes a menu item (D-14), with the model of this computer that passed the closed list (2.5). It got 67 of 100 over menus, and 95 were asked for (`docs/specs/say.md` section 5). `Say.MENUS_OFFERED` empty closes it again. The security review is still due | 2.5, 6.2, R12 |
| 7.1 | **Built.** The channel of Act (D-6) | R12 |
| 7.2 | **Built.** `grassfield-mcp`, the Read class, the switch in Settings (D-4) | 7.1, R12 |
| 7.3 | **Built.** The "Ask first" class, the request (D-5), the In Progress entry | 2.2, 7.2, R12 |
| 8.1 | **Built** (`docs/specs/ask-services.md`). `grassfield-ask` with Claude Code (D-3). Merged without waiting for D1c's answer, still open (Q-140, D-8) | 4.1, R12 |
| 8.2 | **Built** (`docs/specs/ask-services.md`). `grassfield-ask` with Codex (D-3). Merged without waiting for D1c's answer for OpenAI, still open (Q-140, D-8) | 8.1, R12, a test of `view_image` |

Steps 1, 2 and 7 do not depend on each other before 2.5 and 7.3. Codex comes last because two tools remain: if `view_image` can
read a file while restricted, Codex does not enter Ask, and stays available in Act.

**Out of the 1.0**: mail and messages, conversations that go on (A4, A5), a permanent listening, a continuous reading of the
screen, AI inside Files and Memos.

## Tests
- **Unit**: the exact body sent to Ollama; the argument list and environment of each agent; no text in an argument; the text to
  send equals the text shown; the closed list (every "Never" id refused, unknown names refused); a repeated "set" changes
  nothing; handles of a closed window or of another connection refused; the declared name cleaned.
- **Say**: every refusal of D-10 (unknown action, value, field, too many steps); two apps with near names; Undo All in reverse
  order, after a change made by the person, after a step that failed; no app, window, file or state in the request's body; the
  same sentence without a model installed shows no row.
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
3. **One agent that both answers and acts.** Rejected: text pasted from anywhere would sit beside the commands. Say (D-10) takes
   only the sentence the person typed, never a pasted document or a screen.
4. **Give the agent the whole catalogue or the IPC.** Rejected: Empty Trash, power and scripts are in it.
5. **A standing AI service.** Rejected: idle cost (P1), and nothing here needs it.
6. **Run a Say answer at once, and offer Undo.** Rejected: a wrong action is seen after it happened, and some have no way back.
7. **ACP, the agents' common protocol.** Not now: Claude's adapter needs Node 22 and Anthropic's SDK.

## Consequences
- D-net and D-4 of ADR-0067 are amended (note in that ADR). ADR-0067's "a model never calls tools" stays true: with Say it
  returns names from a list, and Grassfield runs them after Return.
- Two new helpers in `packaging/bin/`, one IPC function, one popup kind, new settings keys. No new dependency: each agent is
  optional, and its absence removes its row.
- The public 1.0 now also waits for lot 13, but not for a slice that missed its threshold or its review (Q-82): that slice is
  left out, with no row, no setting and no promise in the notes. D1c receives two more questions, and 8.1 and 8.2 do not wait for
  their answer (Q-140).
- Each agent update can change its options: the probe of D-3 and the fake-agent suite are the guard, and need upkeep.
