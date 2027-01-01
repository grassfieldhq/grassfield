# A question to a service on the internet

ADR-0094 D-2, D-3 and D-8 (slices 8.1 and 8.2), ADR-0123 D-2, D-3 and D-13. José sends a question to a service the person chose, through the agent they
already have and are signed in to, and shows the answer in her panel (`docs/specs/jose.md`). What may go to a service is the table of its section 3, and nothing else
of Grassfield is sent by this path. **Dedicated review R12 required.** Whether the terms of each service allow it is an open question of the legal
review (`docs/legal/d1c-review-packet.md`); the owner decided on 2026-12-26 not to hold the merge back for its answer (Q-140, D-8). If the
answer is no, a later change takes the row out.

Files: `packaging/bin/grassfield-ask` (runs the agent), `shell/search/AskService.js` (what it says, read), `AskService.qml` (the helper's
processes), `Models.qml` (which service is there, the words of an end), `Asking.qml` (one question at a time), `Search.qml` (`mkAsk`), `shell/jose/Jose.qml`, `apps/settings/qml/JosePage.qml`.

## 1. What the person sees
- **Nothing until they choose it** in Settings › José, under Who Answers: this computer, or one service (`jose.answersWith`, Q-193). A service that is not chosen is never run; Settings only looks whether its file is
  there, to offer the choice.
- **In the conversation, neither the service nor its company is named** (Q-193): José answers. What is said is that the question leaves the computer, "Over the internet", since that is about the person and not about the service.
- **In José's panel**, "Over the internet" under her name (`docs/specs/jose.md` section 2). It never answers because the model of this computer stopped, nor the other way round.
- **In Search, the one row of "Ask José"**: the text that will be sent, word for word, and "Over the internet". It is there when the agent is signed in and can be limited to a question. It is never chosen for
  the person: Return right after typing sends nothing.
- **A text that the row does not show whole is not sent by it**, a long one or one of several lines: choosing the row puts it in José's field, and nothing leaves before a Return there, which answers once the place has been written under it for a moment
  (`panel.alertArmMs`): a second quick Return sends nothing. The row shows a line break as a space (`Search.qml`, `whole`).
- **A text the person gave** (selected, or read in a file they named) is shown whole in the panel first, with "This text leaves your computer when you choose Send, and not before." and Send under it (Q-183).
- **What was said before goes along** when it went to the same service (`docs/specs/jose.md` section 5); Settings says so beside the choice. What was asked on this computer never does.
- **Never**: a picture, the menus, the diagnosis, the text of the day, a message, a notification or a memo. The text commands of Search and its file rows go to a model of this computer or nowhere.
- **Actions (Say)**: a service can choose among them (Q-187), though neither was measured (`docs/specs/say.md` section 3). It gets the closed list and the sentence; Grassfield checks the answer and the person runs it.
- **The answer** comes as it is written (Claude Code) or whole (Codex, which gives nothing before the end), with Stop, then Copy, Paste and Try Again, as in section 3.8. Under a whole answer: "José can be wrong.". Try Again goes to the same service.
  When José answers from another place by then (another service, one instead of this computer, another program that holds Ollama's port), one press sends nothing: the question is back in the field, and the panel says that she answers another way now. A text the person gave is shown whole again, with Send.
- **A refusal is said, and nothing goes elsewhere**, not even to this computer. What Settings can put right has one sentence and Open Settings…; the reason is there, with the name of the service: signed out, set up for another server, a version that cannot be limited, the account refused,
  its limit reached, no network, three minutes passed. The service's own words are not shown.
- **Installed with mise or asdf only**, a service keeps its row in Settings, without a button to choose it, with why and what to do: its maker's installer or a package.
- **Settings** says who receives the question, what the agent adds by itself (each line of the table of section 2 that is about the person or their
  computer), and which account it is signed in with, in the agent's words (Codex says
  only whether it is ChatGPT or an API key). The page
  no longer says that what is typed never leaves the computer: it stays there unless the person chose a service, and says that everything they ask then goes to it.

## 2. What is sent
| | |
|---|---|
| By Grassfield | the question; the earlier questions and answers of the conversation that went to this same service, at most 6 and 24,000 characters; the text the person gave with it, after they read it whole; and one fixed instruction (`INSTRUCTIONS`: answer briefly, in the question's language, in plain text) |
| By Claude Code, by itself | the date, the platform and version of the system, the name of the shell, the path of its working folder (always `/question`), the name of the model, a random identifier of this installation and of the question |
| By Codex, by itself | its version, the platform and version of the system, the time of the question, random identifiers of this installation and of the question, the name of the model, the description of its own tools |

Measured (`tests/shell/ask_agent_real.sh`) for a question of 20 characters: one request of 2.3 KB with Claude Code 2.1.358, no tool in it; one of 14.6 KB with
Codex 0.180.0, almost all of it the description of tools that answer nothing (section 3).

## 3. `grassfield-ask`
A program that runs for one question. `AGENT` is `claude` or `codex`. `--find AGENT` says whether it is installed, without running it; `--status AGENT` asks
the agent how it is; `AGENT` alone reads a question on its standard input and prints events, one JSON object a line. The states and the ends are in its header.

- **Which program:** `claude` or `codex` in one of a few fixed places (a package's, its installer's, npm's), never by PATH, and only a file that nobody but
  root or the person can write. It is run as it is. A shim of a version manager (mise, asdf) is not one: it does not work without the person's settings.
  When nothing else is there, the state is `shim` and not `absent`: a shim in `~/.local/share/mise/shims` or `~/.asdf/shims`, or a link to one or to the manager in one of
  the places. It is only looked at, never run. A manager whose folder was moved (`MISE_DATA_DIR`, `ASDF_DATA_DIR`, `XDG_DATA_HOME`) is not recognized: the agent is then
  "not installed". Nor is one that has another name (a copy or a hard link of `mise` called `claude`): it is run in the box like any program there, and the state is `error`.
- **How it is run:** a transient user unit (`systemd-run --user`), at most 180 s, 1 GB and 64 tasks (Claude Code took 124 MB and 11).
- **In a box where the person's files are not** (bubblewrap, which `grassfield-desktop` depends on already; `box` in the program). It holds `/usr`, `/etc`
  and `/opt`, read-only; the agent's own program, read-only (one file, or the `node_modules` folder that holds its packages, never the folder that one is
  in, which can be the home folder); an empty working folder; the network. Of the person it holds the folder of the agent's
  account alone, in which every file and folder but the account is hidden: the instructions, the settings, the skills, the past conversations. So a file is
  out of reach whatever the agent, or a new version of it, does with a text. The agent's status is asked in the same box.
- **Claude Code's other file, `.claude.json`,** holds its account beside settings, variables and the names of the person's projects. The box has a
  copy with four fields (`known` in the program: `oauthAccount`, `primaryApiKey`, `userID`, `machineID`), read-only, and nothing else of it.
- **The account's folder is the real one and can be written**, because the agent renews its sign-in there by replacing a file, under a lock that the person's
  other agents share. With the file shown alone, Codex asked for a renewal 23 times and could not keep one, which can sign the person out.
- **The environment is chosen, not inherited:** a home folder that does not hold the person's name, a fixed PATH, the language. `CLAUDE_CONFIG_DIR` and
  `CODEX_HOME` say which folder of the account is shown; without them, Omarchy does when an account was chosen in its panel (`omarchy-agent-account-home`, audit IA-05). Only a
  folder of its own accounts is taken (`~/.local/state/omarchy/agents/accounts/`, the person's, closed to others). One that is chosen and cannot be found ends the question: no other account is used in its place.
  Settings then names it after Codex's own words: "ChatGPT · work". `ANTHROPIC_API_KEY`, `ANTHROPIC_BASE_URL` and the like do not pass: they would change who pays or who receives.
- **Claude Code's options:** `-p --restricted --tools "" --strict-mcp-config --no-session-persistence --disable-slash-commands`. No tool, no server, no hook, no
  settings nor instructions of the person or of a project, nothing kept.
- **Codex's options:** `exec --ephemeral --ignore-user-config --ignore-rules --sandbox read-only --web-search disabled --no-subagents --no-read-memories`; 23
  features off by name (`off` in the program: the shell, `view_image`, the browser, the hooks, the plugins, the helper that would stay…); and settings: no
  instructions of a project, no list of skills, no history, its logs and state in the box's memory. It still names four tools to the model. Two run a
  program the model writes, and answer "code-mode host is disabled"; two speak to the person, who is not there.
- **`view_image` reads nothing**, which is the test D-3 asks for before Codex enters Ask: off, a call answers "unsupported call: view_image", and the box has no
  file of the person's to read.
- **A text is never a command of the agent.** Without `--disable-slash-commands`, a question that starts with "/" runs one: `/heapdump` wrote the
  agent's memory in the home folder, `/init` sent a long instruction. The option is there, and the text goes after a line break, which is enough by
  itself. "@name" makes the agent send the file of that name from its working folder: that folder is empty.
- **Checked before each question:** the agent's help must name every option, and Codex must say that each of those features is off; its status must say that it is
  signed in, and Claude Code's that it is to its own service (Codex's options leave out the person's settings, which could name another). An
  organization's settings (`/etc/claude-code`, `/etc/codex`) that name another server count as another service, and so does a variable for one in the
  `env` of the person's `.claude.json`: they set their agent up for another service, so their question is not sent to this one. Without bubblewrap, or where no box can be
  made, the agent is not run at all. If one check fails, nothing is sent and no less restricted form is tried; the row goes away and a line of the journal
  says which state it was.
- **Checked again while it answers:** Claude Code lists its tools and servers in its first event; Codex lists none, but says each one it uses. If one lists a
  tool, does not list them, or uses another than those four, it is stopped, and no question goes to it until the shell starts again (`AskStopped`, which outlives Search).
- **The question is on standard input**, never in an argument, and in no journal.
- **It ends** with Stop, a new query, its view closed, Search closed and the lock, or when the shell is gone: the helper kills the whole unit.
- **Claude Code asks a service that refuses three times**, not eleven as it does by itself (more than a minute). Codex has no such option for its own service: a
  refused account is said after about 10 s, a service that is down or out of reach after 30 s.

## 4. Settings and the shell
`jose.answersWith`: `computer` as shipped, `claude` or `codex` (Q-193). It took the place of two switches, `search.askServices.claude` and `.codex`, which let a service answer beside this computer, chosen again in the panel at each session. They are
retired: read by nothing, and **a service that was switched on is not chosen by itself**, since that would send everything to who got one question at a time. `on` below is true for the one that is chosen. Settings asks the running shell, `search askServices`, which answers `[{id, on, state, account}]` and sends no
question. "ready" is used again for an hour, any other state for a minute; both are asked again after a question that ended on them.

A development session asks no service: `AskService.qml` runs only the helper that `GRASSFIELD_ASK_AGENT` names, which tests set.

## 5. Tests
- `tests/shell/ask_agent.sh`: the helper against stand-ins of the agent, bubblewrap, `systemd-run` and `systemctl`: what it gets, where, who is not
  asked, every end; an agent's own file that names another service.
- `tests/shell/ask_agent_box.sh`: the real box, with a program in the agent's place that looks for the person's files, writes where it can and
  renews its account. Skipped where no box can be made.
- `tests/shell/ask_agent_real.sh`: the person's real Claude Code and Codex against stand-ins for their services, **in a network without a way out** and
  with a dummy key: what is really sent; nothing of the person's; nine texts that look like commands or files; for Codex, the tools its service could name
  all the same; settings of the person that name another service, in every file either agent reads them from. **To run at each new version of an agent**, which can change its options. Skipped without an agent or bubblewrap.
- `tests/shell/search_ask_service.sh`: the real Search, José and helper with the stand-in agent, from the choice in Settings to the answer and to a question that follows it.
- `tests/unit/tst_searchaskservice.qml`, `tests/unit/tst_models.qml`, `tests/unit/tst_settingsjose.qml`.

**Not verified:** a real answer from either service (no test may ask it), and the unit under a real user manager, whose stand-in runs the same
command without its limits. Both are on the list for the owner's machine.

## 6. What this does not protect against
- **What the service does with the question.** It is the person's account and its terms.
- **An agent changed by its maker.** A new version could add to what it sends. The checks see its options and its tools, not its words to its service;
  `ask_agent_real.sh` does, when it is run.
- **The system's own folders** are readable in the box: what a person put in `/etc`, `/opt` or `/usr` is there.
- **A program that runs as the person** can replace the agent in the home folder, as it can read the agent's account there.
