# ADR-0123: José, one place and one path

Status: Accepted (Q-178 to Q-187, Q-193) · Date: 2026-12-30, D-8 amended and D-13 added on 2026-12-31 · Amended by: ADR-0126 (D-1: her symbol in the bar in the place of her name; her own pane in Settings; Q-191) · Decider: owner (the place, the key, what may leave); the lead, by delegation, for the way ·
Amends: ADR-0094 (D-1, D-3, D-9, D-13, "Out of the 1.0") · Related: ADR-0067, ADR-0045 (OC-5), ADR-0052, ADR-0097 ·
**Needs the dedicated security review (R12)** for D-2, D-3, D-5, D-6, D-8, D-9 and D-13 before it is merged

## Context

Ask and Say live in the detail view of Search. Closing Search ends the answer, no question can follow another, and a spoken request has nowhere to show what was
understood. Three parts of Search ask a model each in its own way, and nothing outside Search can ask at all. The owner wants the system's AI, José, present in every part of
Grassfield before the 1.0 (Q-180), in the menu bar (Q-181).

## Decision

### D-1. A panel under her name in the menu bar
José is a popup of the menu bar (`Popups`, kind `jose`), not an application and not a window: one popup at a time, closed by a click outside, never over the lock. That gives the cases
of `docs/release/jose-plan.md` section 2 by themselves: another menu opens, and the panel folds.

- **What José knows lives outside the panel** (`shell/jose/Jose.qml`): the question, the answer, the wait. The panel only draws it, so folding it stops nothing.
- Folded, her name in the bar says the state: the horizon line under it while an answer is awaited, "José: answer ready" once it is there. No banner, no sound.
- Search keeps its two rows. They open the panel with the sentence.
- Rejected: a layer of its own that leaves the pointer to the windows. It would need its own focus, blur, lock and full-screen rules, for a scroll under the panel.

### D-2. One path to a model
`shell/search/Models.qml` is the only place that knows the models and the services. Search, José and the apps ask it which destinations a text may take, and put the question
through it. A service that is turned off there is gone everywhere, and nothing else depends on it (Q-178).

What may go where is one table in `Models.js`, read by that one place and tested:

| What the text is | This computer | Claude, Codex |
|---|---|---|
| Typed or dictated | yes | when turned on |
| Selected, or read in a file the person named | yes | when turned on, after it was shown whole (Q-183) |
| A picture, the measures of the diagnosis, the text of the day (ADR-0116) | yes | never |
| The labels of an app's menus | yes, **and only through Ollama itself** (amended with Q-187) | never |
| Messages, notifications, memos | yes, **and only through Ollama itself** | never (Q-184) |

"Only through Ollama itself": when another program holds Ollama's port (`LocalModel.by`: ssh, a container), the text may leave this computer. The person's own affairs then go nowhere.

A service answers only once the person chose it: in the session as first built, in Settings since D-13. The model of this computer is never replaced by one: when it stops, the panel says so.

No API key is kept by Grassfield (Q-186).

### D-3. A question that follows another
- The turns are kept **in memory**, never on the disk. New Conversation erases them, and so does the end of the session. The lock folds the panel and stops the answer that is being written; what was
  answered stays, behind the lock.
- The earlier turns go with the new question, and the panel says how many. **Only those that went to the same destination go**: a conversation held on this computer does not leave it because the next
  question is for Claude.
- At most 6 turns and 24,000 characters, the oldest left out first, never half of one.
- A service receives them in the one text of its question, each under a line that says whose it is. `grassfield-ask` does not change its rules: one process, one question, nothing kept.
- Acting never looks back: a sentence that asks for actions is read alone (ADR-0094 D-10), as it was measured.

### D-4. Ask or do
The panel has one field. A sentence that asks for actions (`Say.asked`) shows two buttons, **Show Actions** first and **Ask**; any other shows Ask alone. José never chooses in silence, and
nothing runs before the list is shown (Q-81).

### D-5. The key, and the voice
- **Super+Shift+Space** (Q-182), beside the one of Search. A tap opens the panel, or folds it. Held for `jose.holdMs`, it starts the dictation tool chosen in Omarchy; let go, it stops it. The words land in the
  field, and **nothing is sent before Return**.
- Grassfield starts and stops a tool the person installed and hears nothing itself. Without a tool, holding does nothing more than a tap. No wake word: it would need a microphone always open.
- `omarchy-dictation start|stop` when Omarchy names a tool, else `voxtype record start|stop`. Never in a dev session.
- When the panel goes before the words are there, the tool is told to drop them, where it can (Voxtype, Hex).

### D-6. The selected text
- Read when José opens by the key, once, never while the panel is closed. A text that a password manager marks is not read.
- It is attached only if it is **new since the last time José opened**: an old selection must not follow a question it has nothing to do with. Otherwise it is offered.
- Its start is shown with the number of its words, and one key takes it off. Before a service gets it, it is shown whole, with Send.

### D-7. From an app
Files, Preview, Terminal and Memos have **Ask José…** in their menus. The app gives the shell the path of a file, or nothing: the selection is read as in D-6. It gets no answer back and cannot ask by itself: the
IPC function opens the panel and sends nothing. The passages of a file are chosen on the computer and shown (ADR-0094 D-13).

José never runs a command in a terminal. A command she wrote is pasted without its last line break, so that Return stays the person's.

### D-8. Acting in the apps
New actions join the closed list with a measure of their own: 95 sentences in 100, for each model, in `tests/fixtures/say/`. Until a model passes, they are not offered (`Say.js`, as for the menus).
The same measure opens "Tell José" to Claude and to Codex: `scripts/dev/say-score.sh` scores them on the owner's machine.

**Amended on 2026-12-31 (Q-187).** The owner turned on, without the measure, the actions in the apps (95 and 96 of 100, then 32 of 40), a command of the menus (67 of 100; ADR-0094 D-14) and "Tell José" with Claude and
Codex (never measured). What holds them is unchanged: the closed list, the answer checked whole, the list read by the person before Run. Two things came with it:
- the menus go to Ollama itself or nowhere: with another program on its port, José looks in none, for the labels can name documents and the person saw only their sentence;
- with a service, Return in the panel asks for the answer first, unless the sentence has a word of an action: what people ask a service is mostly questions and texts.

`Say.js` has one list for each part (`SERVICES_OFFERED`, `MENUS_OFFERED`, `APPS_OFFERED`): emptying it closes the part.

### D-9. What starts by itself
A kept command (ADR-0094 D-13) can carry **one** trigger: a time with its days, or a display that is connected or taken away. It runs without a model, only what the closed list allows, and never what
cannot be undone except opening an app. It does not run while the session is locked, and a time that passed meanwhile is not made up for. A notice says what ran, with Undo.
At rest there is one timer, for the next time due.

### D-10. An answer read aloud
Off as shipped. `spd-say`, of speech-dispatcher, the voice system the screen reader uses: the person's voices, on this computer. It is an optional package, not a dependency. The answer is read once it is whole; Esc, a new question
and the lock stop it. It never reads a text that José did not write.

### D-11. The person's own affairs
Notifications, messages and memos are looked through **on demand**, by words, on this computer. The passages found are shown, and only they go to the model. Nothing is indexed ahead and nothing is kept.
Off as shipped, one switch for each. The calendar is not read: Grassfield had no app for one when this was decided, and the Agenda (ADR-0113) came meanwhile.

### D-12. A short answer (Q-185)
The model of this computer now receives a fixed instruction to answer briefly, as the services already do. The promise of ADR-0067 D-4 becomes: the typed text and a fixed instruction.

### D-13. José answers; Settings says who stands behind her (Q-193, 2026-12-31)
The owner asked that José melt into the system: the choice of a model, its configuration and its name have no place in the conversation, nor in an answer.

- **One setting, `jose.answersWith`**: `computer` as shipped, `claude` or `codex`. Search, the panel and the apps ask `Models.goes(kind)`, which gives the one that was chosen for what may go there (the table of D-2) and this computer for the rest.
- **Nobody in the place of the one that was chosen.** It is signed out or has no model: José says that she can't answer for now, and opens Settings, where the reason is, by name.
- **What is named, and where.** No model, company or program of AI in the panel, in Search or in an answer. Settings > José names them all, with what each receives, before the choice.
- **What stays said**: that a question leaves the computer ("Over the internet"), that a program passes it on ("Through ssh"), that a given text leaves with Send, that José can be wrong. These are about the person's text, not about the model:
  ADR-0094 D-2 (the destination in words before Return) holds in this form, and the receiver's name moves to Settings.
- **A choice that lasts.** It was asked again at each session; it now holds until it is changed. The word under her name is what reminds of it at each question.
- **An older settings file**: the two switches of a service are retired and not carried over. A switch meant "offer it"; the setting means "everything goes there", so the person says it once themselves.
- Rejected: to keep a small mark or a menu in the panel (it is still a choice in the conversation); to say nothing when a question leaves (the person could not tell, and the cahier asks for it, Q-77); to fall back to this computer when the
  service fails (an answer of another quality under the same name, with no word of it).

## Consequences
- `shell/jose/` is new. No service, no daemon, no new dependency; speech-dispatcher is optional.
- ADR-0094's "Out of the 1.0" loses messages, conversations and AI in Files and Memos. It keeps the permanent listening and the continuous reading of the screen.
- A slice that misses its measure or R12 is left out, and the 1.0 does not wait for it (Q-82). Q-187 lifts the measure for the three parts of D-8, not R12: that read was made on 2026-12-31 by agents other than the author, twice, and by no person (#304).
- `PRIVACY.md` changes with D-3, D-6, D-9 and D-11.
