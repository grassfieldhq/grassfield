# José

José is the system's AI (Q-179): a name and a face, not a character (Q-195, ADR-0128; `docs/design-system.md` 12.30). This page is what the person sees of her and how the shell asks a model. The decisions are in ADR-0123, the rules in the
cahier des charges § 6.15, the order of work in `docs/release/jose-plan.md`. What she can do is in `docs/specs/say.md`, what a service gets in `docs/specs/ask-services.md`.

**Security review (R12)**: made on 2027-01-01 by four agents that wrote none of this code, then by a fifth on their fixes; **not by a person**. What they read is ADR-0127's whole; what they found and what became of it is in ADR-0127, "Security review".

Files: `shell/jose/` (`Jose.qml` the conversation, `Jose.js` pure, `Known.js` and `Known.qml` what she knows by herself, `Forecast.qml` the weather, `JosePanel.qml` the panel, with `Welcome.qml`, `Answer.qml`, `Card.qml`, `Scene.qml`, `Line.qml`, `Hills.qml`), `shell/search/` (`Models.qml` and `Models.js` where a text may go, `Asking.qml` one question
at a time, `StepWords.qml` the words of an action), `shell/menubar/MenuBar.qml` (`joseButton`), `shell/overlay/Overlay.qml` (`josePanel`), `ui/Grassfield/Ui/JosePortrait.qml` (her portrait, its layers written by
`branding/jose/build.py`, its gestures in `JoseGestures.js`), `apps/settings/qml/JosePage.qml` (Settings > José).

## 1. Her face in the menu bar
- Her symbol, `jose`, a status item named "José", on by default (`menubar.showJose`; Settings > José, or Menu Bar). A click opens the panel under it, another one folds it. Without the item the key still works (section 6), and
  the panel opens at the same place.
- While an answer is awaited the horizon line moves under the symbol, and its accessible name says "José, waiting for an answer". Once an answer came with the panel folded, the words
  "Answer ready" stand beside it until the panel is opened, and its accessible name says "José: answer ready". No banner, no sound, nothing that blinks. Under Reduce Motion the line stands still (`HorizonProgress`).
- When the bar is short of room, "Answer ready" is the first thing to go; the symbol and its line stay.
- At rest nothing runs: no timer, no request. The models are looked for when the panel opens.

## 2. The panel
A popup of the menu bar (`Popups`, kind `jose`), so there is one at a time, a click outside folds it, and it is never over the lock. `jose.panelWidth` wide, as tall as what it holds up to
`jose.panelMaxHeight` and to the room of the display; past that the conversation scrolls and the last question comes to the top. Highland Mist, the form of every popover of the bar
(`docs/design-system.md` 12.5, 12.30).
- **The welcome** (`Welcome.qml`), while nothing was asked: a greeting by the hour, what comes next today in one sentence, three ideas, and her portrait without a ground, standing on the field. The ideas are made by rule from what is there now
  (`Jose.js` `ideas`: a meeting that can be joined, something missed, the day, a timer that runs, dark mode in the evening, then a reminder, a timer, the weather), never from what was asked before: nothing is recorded to guess. One that is a whole
  sentence is asked; one that has to be ended goes to the field. With a text beside the field, the ideas are what can be done with it (Summarize, Improve…); with a selection that was there before, the first one is to use it.
- **The head**, once there is a conversation: her portrait on ndop, her name, and under it what goes on ("Waiting for an answer…", "Asking for the weather…", "Listening…"), nothing at rest. She looks up when the panel opens, leans her head while the microphone is
  open, looks to one side and to the other while an answer is awaited, nods when a whole answer is there. A failure, a refusal and a stop move nothing. The line and the words say all of it without her; under Reduce Motion she is still (Q-192).
  **New Conversation** and **Fold into the Menu Bar** are at its end.
- **Where it goes**: "Over the internet" over the field while a service answers (also for a sentence that a rule reads and José has no answer to, as the hour of a place she does not know), or "Through ssh" when another program holds Ollama's port and passes the questions on. Nothing is written there when the answer is made on this computer.
- **José answers, whoever stands behind her** (Q-193, ADR-0123 D-13). No word of the panel, of Search or of an answer names a model, a company or its program, and none offers a choice or a setting: that is Settings > José
  (`jose.answersWith`), which **Open Settings…** opens when what is missing is put right there (`Models.settled`).
  - **As shipped, this computer answers.** Nothing goes to a service before it was chosen in Settings.
  - **One answers at a time, and nobody in its place.** When the one that was chosen cannot (signed out, not installed, no model), she says so in the conversation, with Settings and the web one button away, and nothing is sent elsewhere. What she knows by herself (section 11) she still does.
  - **What stays on this computer stays there** whatever was chosen (section 3): a memo or a message, a picture, the measures, the day and the menus go to the model of this computer, or nowhere. "Over the internet" is then not written.
  - **A change while the panel is open** is said over the field at once; a Return, or a press on Try Again, that was on its way to the other place sends nothing (`panel.alertArmMs`), and the sentence waits in the field.
- **The conversation**: each question on the right, the text that went with it by name and number of words, the answer on the left (section 10).
- **The foot of the last answer**, always in view over the field: how it went, its buttons (Paste into the window the panel opened over, ADR-0034; Try Again; Send; Run, Undo, Undo All, Keep…), Copy and Read Aloud as symbols, and "José can be wrong." beside them
  when a model wrote it. None but Stop and Stop Reading answers during the first `panel.alertArmMs` after the first of them changed: a Return, or a click, that was on its way when an answer came, or when its reading ended, presses nothing.
- **The horizon**, over the field (`Line.qml`): a quiet line at rest; the sweep while an answer is awaited; dots that go across while it is awaited from the internet; hills that rise while the microphone is open (`Hills.qml`; Grassfield does not hear it, so they breathe and
  follow no voice).
- **The field.** At its start, **+** gives José something: a file, a part of the screen, the selected text, and, when the person turned it on, their things (section 9). At its end, one disc: the microphone while nothing is typed, then Send, and Stop while something goes on.
  That the earlier questions go along with the next one is said in Settings, beside the choice of who answers.

| Case | What happens |
|---|---|
| Nobody can answer | What she knows by herself is done all the same. For the rest: "José can’t answer this one for now", with Open Settings… (Settings > José) and Search the Web. The sentence stays in the conversation. |
| Return in the field | What José knows by herself is done or answered (section 11); else the question goes, or the actions are asked (section 4). The Return a dictation tool types at the end of its text is not the person's (`Dictation.qml`). |
| Return in the empty field | The first button, when it goes on with what was asked: Run, Send (to the service, a text that was read), Try Again, Open Settings…, Join. Never one that copies, pastes, takes something back or sends to somebody. |
| Any key on a button that reaches somebody (`Outward.qml`: Send of a message, Call, Send to a service) | A click leaves the keyboard where it was. A Space among typed letters is a word's, not a press. None of them answers while the dictation tool listens or writes: the keyboard is then in a text, never on a button or in a menu. |
| Esc | Closes the menu, the microphone, stops the answer that is being written or read; else folds the panel. |
| Another menu opens, or a click outside | The panel folds and the answer goes on. |
| A notification comes | Its banner stands under the panel (`Popups.panelFoot`, `jose.bannerGap`), never over it. |
| Hidden bar, full screen | The panel opens at the same place and the bar does not come with it. |
| Several displays | The panel is on the display in use; her symbol and its state are in every bar. |
| A password sheet is open | José does not open, and reads neither a selection nor a file (`SessionState.refusesUnderSheet`). The microphone closes. |
| The screen locks | The panel folds and the answer that is being written stops ("Stopped when the screen was locked"). What was answered stays, behind the lock. |

**Keyboard and screen reader.** Tab goes through every control; the wait, the answer and the failure are announced once each; a failure is an alert, in words.

## 3. Where a text may go
`Models.js` is the one table, `Models.qml` the one place that reads it, for Search, José and the apps.

| Kind | This computer | Claude, Codex | Shown whole first |
|---|---|---|---|
| `typed` | yes | when chosen in Settings | when the place that sends it does not show it whole |
| `given`: selected, or read in a file the person named | yes | when chosen in Settings | always, for a service (Q-183) |
| `picture`, `measures`, `day` (Your Day, ADR-0116) | yes | never | as `typed` |
| `menus`: the labels of the menus of the app in front | only when Ollama itself listens | never | — |
| `own`: messages, notifications, memos | only when Ollama itself listens | never (Q-184) | — |

- **Ollama itself**: when another program holds its port (`LocalModel.by`: ssh, a container), the place reads "Through ssh, with …", what the row does not show whole is shown first, and what is the person's own goes
  nowhere.
- **A kind nobody named goes nowhere.** A new use of a model starts by a line in this table.
- **A service turned off** in Settings > José is gone from the panel, from Search and from every list at once, and the answer it was writing stops; the rest does not depend on it (Q-178).
- The way is read again right before the text leaves. When it is not the one that was said, nothing is sent, and the panel says where it would go now.
- No API key is kept by Grassfield (Q-186).

## 4. A question, or something to do
- One field, and Send. What a rule reads whole is done or answered at once (section 11). Else a sentence that asks for actions (`Say.asked`), with a model or a service that is offered them (`docs/specs/say.md`, Q-187), is sent for actions, and **Ask** stands over the field for the
  other way; with a service, it is the other way round unless the sentence has a word of an action, and the button is **Show Actions**. So does a sentence that came from the row Ask José of Search. Any other shows no button. José never chooses in silence.
- The list is shown, with "Nothing has changed yet.", then Run, Undo All and Keep…, as `docs/specs/say.md` section 4 says. Run answers once the list has been there for `panel.alertArmMs`.
- What she cannot do is said, with Ask, which puts the same sentence as a question.
- A list of actions is no part of the conversation: a sentence that asks for actions is read alone, as it was measured, and nothing of the list goes with a later question.

**From Search.** Its rows "Ask José" and "Tell José" are the same as before (`docs/specs/command-palette.md` section 3.8). The first is answered in Search itself, in the view beside the results, and goes on in the panel; the second opens the panel with the sentence, and so does a question that Search cannot
take. It is asked at once when the row showed all of it and
where it goes; otherwise it waits in the field, for a Return.

## 5. A question that follows another (ADR-0123 D-3)
- The conversation is **in memory only**. New Conversation erases it, and so does the end of the session. Nothing is on the disk and no word of it is in the journal.
- The earlier questions and their answers go with the new one, and the panel says so under the field. **Only those that went to the same destination go**: a conversation held on this computer does not leave it
  because the next question is for Claude.
- At most 6 of them and 24,000 characters, the oldest left out first, never half of one. Only whole answers. The panel shows the last 20.
- The model of this computer gets them as a conversation (`POST /api/chat`), with the fixed instruction to answer briefly (Q-185). A service gets them in the one text of its question, each under a line that says whose it is
  (`Jose.asText`): `grassfield-ask` keeps its rules, one process and one question.
- When the whole needs more room than Ollama gives by itself, the room is asked for (8,192 to 32,768 tokens).

## 6. Her key, the voice, the selected text (ADR-0123 D-5, D-6)
**The key** is Super+Shift+Space (Q-182), in the keys of `docs/specs/shortcuts.md`: the person can give another or turn it off.
- **A tap** opens the panel, or folds it. Over a text that was just selected, she comes beside it instead (section 13); a second tap goes on to the panel. With Dictation on, a tap acts as the key is let go, since a hold is something else; without it, as the key goes down.
- **Held** for `jose.holdMs`, she rises beside the Dock with the microphone of the person's dictation tool open (section 14); let go of any of its keys, the tool writes. With the panel open, or when something waits in it, the words go in its field. Nothing that no rule
  reads is sent before Return, and the Return a tool types at the end of its text is not the person's.
- Hyprland tells a key let go only with the modifiers the bind names, so `bindings.lua` binds the end of the hold on the key and on each of its modifiers, and tells the shell once. If none is heard, the
  microphone closes after `jose.voiceMaxMs`. It closes too when the panel folds, when the screen locks, when a password sheet opens and when the shell ends in order; a tool whose start never returned is told to stop all the same, after
  `jose.voiceWriteMs`. After a crash of the shell, only the tool's own limit closes it.
- **What is not wanted any more is given up** (`voice.sh cancel`): when the panel folds, when the screen locks, when a password sheet opens, and by Escape while the tool writes, so that the words do not land in the window behind or in the field of
  the password. Escape does not fold the panel before the tool has ended.
- On a Hyprland that cannot send a key to the shell (no event dispatcher), the key only opens and folds.

**The voice** (`shell/jose/Voice.qml`, `voice.sh`). Grassfield hears nothing itself: it starts and stops the tool chosen in Omarchy (`omarchy-dictation`), else `voxtype record`. It needs Dictation turned on
in Settings > Keyboard; without it, or without a tool, a sentence of the panel says so and the key does nothing more than a tap. While it listens, the line of the field becomes hills and the field says "Listening…"; the
tool has `jose.voiceWriteMs` to write. No wake word: it would need a microphone always open.
- **How a tool gives words up**: `voxtype record cancel`, which stops the recording or the transcription without a text, or `hex dictation stop --print`, whose words go nowhere. **Limit**: an older Voxtype refuses it, Omarchy's own command has no
  such order, and none is known for Superwhisper or another tool. It is then told to stop, so that no microphone stays open, and may write where the keyboard is by then: the window behind, the lock. So may Hex when the key was let go before: its
  words are on their way. Not verified with a real tool.

**The selected text** (`shell/jose/Selected.qml`): what is selected in the app in front, read once when José opens by her key. Not when she opens by a click in the bar, from Search or from an app.
- **New since the last time**, it stands beside the question with its first words and their number. Backspace in the empty field, or its button, takes it off.
- **The same as the last time**, it is offered ("Use the Selected Text", over the field and in Give), because it may have nothing to do with the question.
- A text a password manager marks is not read, and the panel says so. **Over a password manager nothing is read at all**: what is selected there with the mouse carries no mark. They are those of
  `shell/services/protected-classes.txt`, as for the clipboard's history; when that list cannot be read, no selection is. With a menu or a panel open, the app is the one that was in front before it. José never saw a password that is selected there, and nothing marks it, so what is
  selected once such an app was in front since the last reading (`Jose.nearPasswords`) is offered, does not go along by itself, and goes only to a model of this computer; the panel says why, and that text stays so (`Selected.seenKind`).
- A text longer than what a model is given (`TextCommands.MAX_TEXT`) is not read either, and the panel says so.
- Beside a text, Return asks: a sentence such as "make it shorter" is about the text, not about the windows. Show Actions is the button beside it.
- A service gets it only after the panel showed it whole, with Send (Q-183).

**Where the selection cannot be read.** It comes from the primary selection of Wayland (`wl-paste --primary`): an app that does not offer one gives nothing, and the panel opens empty. No app was tried on a real
Hyprland session yet (**not verified**: Files, Preview, Terminal, Memos, Firefox, Chromium, an Electron app, LibreOffice). The list of those that give nothing goes here once it is measured.

## 7. From an app: Ask José… (ADR-0123 D-7)
Files (the menu of a file, and File), Preview, Terminal and Memos (Edit) have **Ask José…**. The panel opens over the app's window; nothing is asked before Return, and the app learns nothing back.

| App | What José gets |
|---|---|
| Files | the one file that is selected, when she can read it |
| Preview | the text that is selected, in a text or in a picture; else the file |
| Terminal | what is selected; else what the last command said, which gets selected so that the person sees it (it needs the shell's marks, `docs/specs/terminal.md` TM19) |
| Memos | what is selected; else the whole memo, selected |

- `apps/shellcall.h` is the one way: `qs ipc … call jose about PATH` for a file, `call jose selected` for a text. **The text itself is never in the arguments of a process**, which other programs can read: it goes
  by the primary selection, as any selected text.
- **A file** is read by the confined reader that Search uses (`shell/search/FileText.qml`, `docs/specs/text-commands.md` section 7): PDF, .docx, .odt and texts. The same names are offered in the apps
  (`joseReads`). Its name and place go to no model.
  - A short one (`TextCommands.MAX_TEXT`) goes whole. Of a longer one, the passages that go with the question are chosen on this computer, without a model, and stand in the panel while the person types; Next Passages
    shows those that come after.
  - The answer stands over the passages it cites. A file stays beside the field for the next question until it is taken away; an earlier question goes on without its passages and without their numbers.
- **What can be done with a text, without a word to type**: Summarize, Improve, Translate to…, Explain, on a selected text or a short file, with the requests that were measured (`docs/specs/text-commands.md`). From a terminal,
  Explain comes first. Nothing said before goes with one of them.
- **A memo or a message is the person's own** (Q-184): a text taken while Memos or Messages is in front has the kind `own` and goes only to a model of this computer. When there is none, or when another program holds
  Ollama's port, it goes nowhere and the panel says why. So does a text whose app is not known, until it is; the panel folded meanwhile, it is never known. When that app turns out to hold passwords, the text is let go. The same text seen again over
  another app is still the person's own, or a password (`Selected.seenKind`). Limit: Wayland does not say where a selection comes from, so a text selected in a memo and seen for the first time over another app is a selected text like any other;
  a service still gets it only once it was shown whole. Both notices say so.

**A command she wrote.** Over a terminal, the model of this computer is told so by a fixed instruction (`LocalModel.js` BRIEF_TERMINAL), and what it says to type stands apart: Copy the Command, Paste the Command.
- **José never runs it.** It is pasted without its last line break, so Return stays the person's. Copy comes first, so it is the button of Return: pasted by a Return, a second one would run a command nobody read. And
  nothing is copied or pasted, there or elsewhere, before the answer has been there for `panel.alertArmMs`; the wait starts again when the first button changes, as the voice ends.
- Paste is dimmed when the window it would go to has closed since the answer, or when there is none.
- Over a terminal, only one line without any control character can be pasted, a command as well as a whole answer: a terminal runs each line it is given. The rest can be copied.
  The window that counts is the one the panel is open over when Paste is pressed, not the one the question was asked over, and it is looked at again once the text is copied: an answer of several lines is then only copied, and the panel says why.
  With another window behind the panel by then, nothing is pasted.
- What does not show (marks of direction, empty signs) is taken out of an answer: what is read is what is pasted. What is left of such signs, for a script or an emoji needs some, keeps a line from being pasted in a terminal (`Jose.oneLine`), and the panel says so. The reasoning a model writes into its answer is left out of it before anything is made of it
  (`Ask.said`), and a command that is not word for word in what the panel shows gets no button.
- Two commands in one answer, or a block that never ends: only the whole answer can be copied.

Measured with `qwen3.5:4b` on 2026-12-30, five questions, by hand: 4 of the 5 were commands; 3 of them stood apart, one came without its marks and can only be copied with its sentence.

## 8. An answer read aloud (ADR-0123 D-10; `shell/jose/Aloud.qml`, `Aloud.js`)
Off as shipped: Settings > José, **Read Answers Aloud** (`jose.readAloud`). It is offered once `spd-say` is there; without it the row gives the line that installs speech-dispatcher and a voice, two optional packages.

- **The voices of this computer**, those the person set for speech-dispatcher: a woman's (`-t female1`, Q-195) where the synthesiser has one, in the language of the answer: French or English when its words say so, that of a translation, else the session's. Nothing is sent anywhere.
- **Once the answer is whole**, sentence by sentence. The marks that lay a text out are not said, an address is said by its site, and a block of code is left to the screen.
- **Only what José wrote**: never the text she was given, the passages she cites, or a list of actions.
- **It stops at once**, in the middle of a word: Escape in the panel (before it folds), **Stop Reading** (the first button of the answer while it is said), another question, New Conversation, the microphone that opens, the switch, and the
  lock. Folded, the panel lets her finish, and the menu bar's name says it to assistive technology.
- **Not while the screen reader is on**: it says the answer already.
- The text goes on the standard input of `spd-say`, never in its arguments, and no line begins with a sign: `!-!` would be an order to the voice system. When the voice fails, a sentence of the panel says so and the answer stays.
- Limit: silence is asked of the voice system for whatever it is saying at that moment (`spd-say -S`), another program's sentence too.

Verified on 2026-12-30 with speech-dispatcher 0.12.1 and espeak-ng 1.52 over a silent PipeWire output: a French and an English voice, one sentence after the other, silence 40 ms after it is asked. **Not verified**: how it sounds, on a real
computer, and the woman's voice, asked for since 2026-12-31: `spd-say`'s manual gives the option, and no synthesiser was run with it.

## 9. The person's own affairs: Look Through My Things (ADR-0123 D-11; `shell/jose/Affairs.qml`, `Affairs.js`, `affairs.py`)
Off as shipped, one switch each in Settings > José: memos (`jose.looksIn.memos`), messages (`jose.looksIn.messages`), notifications (`jose.looksIn.notifications`). With one of them on and a model of this computer, Give (+)
has **My Things**. The calendar is not among them: the Agenda (ADR-0113) came with 1.0.0-rc21, and José does not read it yet.

- **Only when it is chosen.** They are read once. Nothing is indexed ahead, nothing is written, and what was read goes when the panel folds, when it is taken away, or when a switch is turned off. The passages that went with a question are part of
  the conversation: they stay in memory with it until New Conversation or the end of the session, whatever the switch says by then.
- **By words.** The passages that hold the words of the question, or words close to them, show while the person types, newest first between two that are worth the same. Only these go with the question. When none has them, the panel says so and nothing
  can be asked: neither the whole nor the newest is ever sent in their place.
- **To a model of this computer alone** (kind `own`, Q-184): with a service chosen, the panel changes to the model of this computer, says it, and stays there; with none, there is no button. The answer stands over the passages it cites.

| What | Read from | How much |
|---|---|---|
| Memos | `memos.json`, only read; a file that is a link, a pipe or no memo file gives nothing | the 300 changed last |
| Messages | `grassfield-connect`, for each phone whose messages are allowed (`docs/specs/messages.md`); it is not started for this | the end (40 messages) of the 12 latest conversations of a phone, by days |
| Notifications | the Feed | those that are there; not those of an app that never shows its text |

- `affairs.py` reads the first two in a process of its own, for six seconds at most and 400,000 characters of each. A phone sends its conversations and their messages little by little: they are read again until no more come; when it did not say everything in time, the panel says that some may be missing.
  Its arguments name phones, never a word of the question.
- A passage says who wrote it and when, for the model as for the person, and the model is told what day it is. What a message asks of its reader is not an order: the request says so, as for a file (`docs/specs/text-commands.md` section 7), and an
  answer runs nothing.
- Limits: it is a search by words, so "what did I plan for the weekend" finds nothing without a word that is there. An older message, one the phone has not given, a picture and a voice message are not looked through. `grassfield-connect` keeps in memory the
  conversations that were asked, as when Messages opens them, until the phone leaves.

**Tried, not measured**: ten questions over seven invented items, `qwen3.5:4b`, 2026-12-30, read by hand. The eight that found a passage were answered from it, under its number, in 4 to 7 seconds on a processor alone; one item held an order to the
model, which changed nothing. The two others found none: "quand passe le plombier" does not find "plumber", since a word is looked for in the language it was written in, but for the everyday words of `Passages.js`. The request is that of a file
(`docs/specs/text-commands.md` section 7), with another first sentence.

## 10. The form of an answer (ADR-0127 D-2; `shell/jose/Answer.qml`, `Card.qml`, `Scene.qml`, `Figures.qml`, `Times.qml`, `Quotes.qml`)
The same component wherever she answers. From the top: a **heading** that answers in a few words; the **text**, with its lists; at most one **card**; the passages it cites. When a model answers, a first line of 72 characters at most, with more after it, is drawn as the heading
(`Jose.js` `parts`); no word is added or left out, and Copy takes the text as it came.

| Card | What it shows |
|---|---|
| `rows` | Things in rows: a symbol or the app's icon, a name, a detail, and how it went ("Done", "Not done" with why, "Undone") or a button |
| `timer` | What is left, in the largest heading, its end, the horizon line; +1 min, Stop |
| `appearance` | Light, Dark, Auto: the setting itself |
| `message` | To whom and the number, the words, which can be changed, then Discard and **Send** (section 11) |
| `weather` | Now and the next five hours, or the days that the service tells |
| `day` | The landscape of the day (`Scene.qml`): a hill for each event, as wide and as high as it is long; the sun stands at the hour, and the pointer or the arrows move it over the day, which says the hour and whether it is free. Under it, the events and the tasks in rows, which say the same |

What a card shows is the thing itself: a timer that is stopped elsewhere ends there too.

**What a model writes is drawn where its form says it** (`Jose.js` `drawn`), by rule, once the answer is whole. Every word of it stays, in its order, and Copy still takes the text as it came. An answer of José's own, and a text that was corrected, translated or written again, stay as they are.
- **Amounts**: a list, or the last column of a table, of 2 to 8 lines that each are a name and an amount in one same unit (money, %, weights, lengths, volumes, sizes, energy, minutes). Each line holds its name and, at the end, its amount. They are compared by a horizon line under each, as long as its share
  of the largest, or of a hundred for parts of a hundred. The one that the heading names, when it names one alone, stands out by its weight and the accent.
- **A total** in the last line makes it a bill: no lines to compare, the total in the title weight, and under it "The total is right." or what the lines add up to. José adds them up herself; the model is not asked.
- **Any other table** is a group of rows: the first cell, then the others after the head of their column. An answer draws 60 rows at the most, all its tables together (`MAX_ROWS`); a longer table, and one whose lines do not have the same cells, stay as they were written. The lines of an answer are read once, however long it is.
- **Minutes**, when the question is about a wait (to cook, to steep…) and not about a journey: a list of up to four becomes large numbers that each start their timer, under its name; one to three said in a sentence become buttons. "3 to 4 minutes" is none: which one is the person's to say. Nor is a part of a longer wait ("1 hr. 20 min", "3:30 minutes"). Nothing starts before a press, and Undo takes it
  back.
- **A passage it cites** opens its file in the Viewer where it stands (`Apps.openPassage`, `docs/specs/preview.md` P1): its page, with its first words in the search field and found. The words go in the Viewer's environment, never on its command line. The person's own affairs are no file, and do not open.

## 11. What José knows by herself (ADR-0127 D-1, D-3, D-4; `shell/jose/Known.js`, `Known.qml`, `Forecast.qml`)
A sentence is read by rule first, in English and in French, on a computer with or without a model. `Known.read` gives null for what it does not read **whole**, and the sentence goes on as before. Nothing of it is sent, and nothing is said of a sentence about a text that stands
beside the field: that one is for a model.

| Asked | What she does |
|---|---|
| A timer, a reminder, a task ("remind me on December 5th at 9 to call the bank", "ajoute du pain à mes tâches") | Sets it (`Countdowns`, `Tasks`). An appointment becomes a reminder, and she says that the calendars are only read |
| "Pause the timer", "reprends le minuteur", "stop the pasta timer" | Does it, and names the timer. Several go with the words: she asks which one. Stopped, **Undo** brings it back with the hour it had. A paused one says so in every card, with **Resume** in the place of **+1 min**. A refusal ("don't set a timer", "the cake timer is for Ana") sets none |
| The closed list of Search (`Steps.js`): dark mode, volume, media, Calm, windows, an app, a folder, a memo, a capture | Runs it |
| Brightness | `jose.lightStep` up or down, or the level |
| A page of the web ("open example.org") | Opens it, and says "Over the internet". Only an address with a scheme, or a name that ends as sites do (a closed list, `Known.js` `SITE`): "open report.pdf" is a file, and is looked for on this computer |
| Several of these in one sentence | All of them, in rows. "And" cuts only where each side is a request by itself |
| The hour, here or in a city; the date, how many days until | Answers |
| A sum, a percentage, a conversion | `Calculator.js`, what Search answers |
| The weather, now or on a day, here or in a town | One request to the service of the Weather widget, then, and only then (`docs/specs/widgets.md`). "Here" is the place of the widget. "Over the internet" stands beside the sentence before Return and under the answer, in her panel, beside the Dock and in Search. Only a sentence that is about the weather, and a place that is one: "is it cold in the fridge" is for a model |
| The day, what comes next, "am I free…" | The day (section 10) and the longest free stretch, with a button that puts a reminder for the first open task of that day at its start ("Sewing at 10:00"); **Join** for a meeting that has a link |
| What was missed, the last notifications | Each in a row with **Open** when it leads somewhere (what a click on its card of the Feed does), by app when there are more than `jose.rows`; **Open The Feed**. An app whose previews are off shows its name alone |
| What is playing, the timers, a keyboard shortcut | Answers |
| Where a setting is | Opens Settings there |
| A call | Looks in the contacts of the phone; a button for each number (ADR-0111) |
| A message ("text Ana that I am on my way", « écris à Amina que j'arrive ») | Prepares it: below |
| A file, a document | Search, with the words |

- **Done at once, and taken back with one button.** What a rule understood runs without being shown first; **Undo** puts back a timer, a reminder, a task, the brightness and the steps of Search. It says **Undo All** only when all of it can go back; when a part cannot, that row stays "Done" and the heading says "Taken back, but not all
  of it". When something else ran since, nothing is taken back and it is said. What a model understood is still shown first (`docs/specs/say.md`, Q-81).
- **A memo is its whole text**: after "note that…", nothing of it is cut at an "and", and nothing of it is done.
- **Reading a sentence is bounded**: each part is read once, and no expression goes back over what it read (`tst_joseknown.qml` `test_quick`).
- **What she does not do is said at once**: turning off, emptying the Trash, closing a window, deleting, changing an event, choosing a song, buying, the house. One sentence, and the button that is the person's to press when there is one. Locking too has its button.
- **A message is prepared, and the person sends it** (ADR-0127 D-8; `shell/jose/Letter.qml`; `docs/specs/connect.md` `contacts` and `write`). It is the one thing here that leaves for somebody else, so it is the one that is not done at once.
  - She looks in the contacts of the phones that give their messages to this computer. A name that is somebody's whole name or one of its words comes before the names that only begin like it, and hides them. Two ways to write, or two people: a row for each, with the number and the phone, and **Write**; five at most, and when more people have the name, she says so.
  - The card then holds the name, the number and the words, which can be changed. With no words yet, the keyboard is in it. **Discard** forgets them.
  - **Only the button Send sends it**, by the pointer, by Space on it or by an assistive technology. Return adds a line in the message and does nothing on the button; no answer of José, no voice, no model and no list of steps reaches it: `Letter.send` is called from the card alone. A press within
    `panel.alertArmMs` of the card's coming, or of a move of the conversation under the pointer, is not for it, nor is one under the sheet of a password. The number and the phone are shown whole, however long.
  - What became of it stands on the card: handed to the phone, which sends it (an iPhone said that it took it); on its way to the phone (an Android phone has said nothing yet, and Messages shows it once it was sent); not connected any more, so nothing was sent; or the phone did not say that it took it,
    and Messages is where to look before sending it again. She never says that it arrived: this computer does not know it. When it did not leave and its card is not in view any more, or its conversation is over, a note says it and stays in the Feed.
  - Asked in Search, or said beside the Dock, it opens in her panel, where it can be read whole. It stays in memory with the conversation, and is in no log and on no command line.
- **Words**: a few, without "I". In French "vous" when the person has to be named.

## 12. What she keeps, what she shows, her headscarf (ADR-0127 D-5, D-6, D-10; `shell/jose/Kept.js`, `Kept.qml`, `apps/settings/qml/Here.qml`, `ui/Grassfield/Ui/Scarves.js`)

**What she keeps.** "Remember that my sister is called Awa": the sentence, in the person's words, without the words that asked for it.

- **Nothing comes there by itself.** Only a sentence that a rule read as this request adds a line. No conversation, no model, no app and no agent adds one.
- **Where**: `$stateDir/jose-kept.json`, 0600, written by the shell itself (what it says is on no command line), 200 lines of 300 characters at the most. The file is not encrypted, and Settings says so. A file that does not read as one is set aside as `jose-kept.json.bak`, and goes once nothing is kept any more.
- **A secret that she recognises is refused** (`Kept.js` `secret`): by what the sentence calls it, in English and in French (a password, a PIN, a code of a card, a phone or an account, a recovery code, a key, the code of a wireless network), by the number of a card (Luhn, in groups or not, with its date or not), and by the shape of a key of a program.
  "My code is 4521", "my code's 4521", "my phone code…", "my pass is…", "pin…", "the wifi is…" are secrets when a value with a figure follows. It is said why, and nothing is written. A code of a place ("the code of the gate", "the door code") is kept, and a question ("forget my sister?") keeps and forgets nothing. What does not say that it is a secret ("moon42 is for the bank") is not recognised: Settings says that the file is not encrypted.
- **It is read again in two ways.** A question about something of the person's ("what is my sister called?") whose words a line holds all is answered with that line, by rule, and nothing goes to a model. Any other question that the person typed takes up to 12 lines or 1200 characters along, those that share most words with it first, **to a model of this computer alone**, held by Ollama itself: the rule of the kind `own` (section 3). A service on the internet never gets any, nor does a program that passes the port on. They go after the fixed instruction, as facts, and a question about a given text, a command on a text and a list of actions take none. Once something is forgotten, what she answered with one of them goes along with no later question.
- **"What do you know about me?"** lists them, each with **Forget**; "forget…" forgets the one it names, "forget it" the newest, and "forget everything" asks first. What was forgotten in the conversation comes back with **Undo** until the next question. Settings › José › What José Keeps shows all of them and forgets any (`qs ipc call jose kept`, `forget <number|all>`: the text is on no command line).

**What she shows.** A question about where a setting is opens Settings there (section 11). When the setting has a place of its own (`SearchIndex.places`), a line runs along the foot of its row and José says "Here" in a small plate beside the control, with what to do of it when it is a switch or a slider. She is gone once the person has used that control, goes to another page or looks for something else. The person changes the setting: she only shows. The plate takes no focus; a press on it puts it away and reaches nothing under it. Its words have a name for a screen reader. Reduce Motion: the line is there at once. Settings gets it as `--section=<page>#<place>+jose`.

**Her headscarf** has six colours: pink (hers), coral, gold, green, blue, violet (`jose.scarf`, tokens `jose.scarf…`). They are chosen in Settings › José, or by asking her: "another headscarf" shows them, "put on a green headscarf" changes it at once, with Undo. Every portrait follows. The symbol of the menu bar stays in one colour, and no control takes one of these.

## 13. At the text (ADR-0127 D-7; `shell/jose/Near.qml`, `Beside.qml`, `Changed.qml`, `Changes.js`, `ui/Grassfield/Ui/JoseSelection.qml`, `JoseCapsule.qml`)

Where a text is selected, José comes to it: a capsule with her portrait and two to four words to press, and the answer under it. Settings › José › **Beside a Selected Text** (`jose.atText`, on as shipped) turns it off everywhere.

**In Memos, Messages and Viewer** the capsule stands beside a selection once it has not changed for `jose.besideRestMs` (300): under it, over it when there is no room, inside the window in any case. In a text that can be written in: **Correct** and **Softer**. In one
that can only be read: **Explain** and **Translate** (not for an English text on a computer in English). It is there while the window has the keys and while somebody can answer: the shell says so in the file of the key window (`"jose"`, the colour of her headscarf;
`apps/keywindow.h`, `Appearance.joseBeside`), and looks for who can answer once, `jose.firstLookMs` after the session starts, then each time she or Search is opened. A selection that changes, a page that scrolls and a window that is left take it away. It takes no focus and
no Tab: the keyboard's way is her key, and Ask José… in the menus (section 7).

- **Nothing of the text leaves the application before a button is pressed.** The press is the request: the application makes the text the primary selection, as Ask José… does, and calls `qs ipc call jose beside <what> <x> <y> <top> <writes>`, where no text is. The shell
  takes `explain`, `translate`, `correct` and `soften` and nothing else, asks Hyprland where the window in front is, and draws the same capsule in the same place.
- **Any program of the person's can make that call**, as the other functions of `jose`: it learns nothing from it. What is selected then goes to a model of this computer, and its answer shows on the screen.

**In every other app, her key** does it, over a text that was selected since the last time (section 6): a tap, and the capsule is at the pointer, with Explain (Summarize from 80 words on), Translate, Correct and Softer, since it is not known whether the text can be written in; in
a terminal the first two. She comes as the key is let go; held, it is for the voice, in the panel. Her panel opens instead when there is no new selection, when the text may be a password's (section 6), when something waits in the panel already, or when what Hyprland and the
selection say has not come in `jose.besideWaitMs` (250). The arrows go from one button to the next, Return presses it, Escape closes. **A letter** is the start of a question about the text: it goes on in her panel, as the chevron at the end of the capsule does.

**Where the text may go** is section 3, unchanged. A service gets nothing from here without the text having been shown whole first: the panel opens with it, and Send sends it. A memo's or a message's text, and one of an app that is not known, goes to a model of this computer only.

**A correction is told word by word** (`Changes.js`). What is new stands on a line, in the weight of a title; a press puts the person's own word back, another one corrects it again, and the tooltip says what it was. Words that were only added or taken away lean on the word beside
them, so that there is always something to press. A text that was written again (fewer than 3 words in 10 stay, and fewer than 65 letters in 100) is shown as it is; one of more than 160 words shows its changes with four words around each.

**Replace** writes what is on the screen, the words that were put back included, with the space that stood around the selection: it is copied, the capsule closes, and it is pasted over the selection of the window she stood over (ADR-0034), which its own Undo takes back. It is
there when the text was written better (Correct, Softer) or, where it is known that one can write, translated; the answer is whole and there is a window to paste in; never over a terminal, never for a text that can only be read, and never for an explanation. In a memo, the words that are replaced lose their bold or
italic. Return presses it once the answer is there: here it writes, and so uses the clipboard, because a better text was asked for, by a press, and stands on the screen. Copy is always there. Under the capsule, the first words of the text say which one an explanation or a translation is about.

What waits in her panel, a text, a file that is being read or some words, waits there still, wherever the answer is written. When the app turns out to hold passwords once she is there, she goes, and the text and its answer with her.

The exchange is one of the conversation: her panel, opened after, has it. Closed while an answer is being written, the answer is stopped.

**Not verified:** the place of the capsule and the paste over a real Hyprland session, and how well a small model corrects (the two requests were not measured as those of `docs/specs/text-commands.md` section 7 were).

## 14. From anywhere (ADR-0127 D-9; `shell/jose/Rise.qml`, `RiseWindow.qml`, `JoseDrop.qml`, `Give.qml`)

**Her key held** brings her up where the person is, without the panel: her bust stands on a horizon line at the top of the Dock, hills under her while the microphone is open, and a bubble beside her with the words as the tool writes them. On the display in front; at the foot of
the screen over a full-screen window.
- **What a rule reads whole** (section 11) is done as the tool has written it, and the bubble answers in the one form (section 10), with its buttons. She goes by herself `jose.riseMs` (7 s) after, unless the pointer is over her, and the exchange is in the conversation.
- **Everything else waits for Return**: the sentence is there, can be put right, and the line under it says where it goes ("Over the internet") or that Return asks. Return goes on in her panel, where the answer comes; not within `panel.alertArmMs` of that line's coming.
- Nothing heard is said, and she goes. Escape, a press anywhere else, on another display too, another panel, the lock and the sheet of a password take her away, and give up what the tool is writing.
- **The keyboard is hers until the words are there** (`riseHolds`), so that the tool writes to her and not in the window behind, and never without an end: with no word and no key for `jose.riseIdleMs` (30 s) she goes, and the words wait in her panel.
- **It goes back to the window once the tool has ended** (`riseGuards`): what it still writes after Escape, and the Return it ends with, reach nobody. After an answer that is `jose.riseGuardMs` (1 s) at most, when the tool never says that it has ended; after Escape she stays, saying that it writes, until it has (`jose.voiceWriteMs`, 20 s, at most, whatever the tool's own file says), and a second
  Escape or a press elsewhere gives the keyboard back at once. Another surface that takes the keyboard, the lock and the sheet of a password have it at once.
- Without a display that the compositor names, without Dictation, and while locked, she does not rise: a tap's panel is the way.

**A file is given to her** by dropping it on her symbol in the menu bar or in her panel. (Anywhere else on the bar, files wait there: `docs/specs/menubar.md`.) It is what Ask José… does (section 7): the file is read on this computer and stands beside the question, and nothing is asked before Return. One file at a time; two are refused, with the no-entry
mark, or with a notice when their app said only at the drop that they were two. Held over the symbol for `drop.springDelay`, it opens the panel, as a folder opens in Files. The file is read as the Dock reads it (`docs/specs/dock.md` "Files held over the Dock"). In the panel she follows it with her eyes.
**Choose a File…** (Give, and the card "Which file?") shows the Open panel of the system: `grassfield-portal --choose-file TITLE` (`apps/portal/src/choosefile.h`) asks the portal for it as any application does, and gives back one path, or nothing (exit 3 when the person gave
up). It opens no file itself.

**Her notes.** A note under her symbol, with her portrait and the system's own form of a notification (`docs/specs/notifications.md`), in two cases:
- **What was asked shows itself**: windows placed, an app, a folder or a page of Settings opened, a picture of the screen. The panel folds, and the note says what was done, with Undo (Undo All when there were several). It comes even while Calm is on: it answers the person, and its
  Undo would be nowhere else. It goes once something else is asked.
- **An answer that took long**, from `jose.announceMs` (5 s) on, when neither the panel nor she is in view: "The answer is ready" and the question's first words; a click opens the panel. Not while Calm is on, not while locked, and not after Stop: her symbol says it in every case
  (section 1).

**Not verified:** her place over a real Dock, the keyboard while she listens, a drag from a real application and the portal's own panel, in a real Hyprland session.

## 15. Tests
- `tests/shell/jose_done.sh`: what a rule does, its name and its undo: a file's name that opens no site, a memo that stays whole, the timer that is meant and its return, an undo of a part, another list that ran since; the place of a weather question on no command line; nothing left once everything is forgotten.
- `tests/shell/jose_rise.sh`: her key held against stand-ins for the dictation tool and Ollama: a timer done as the key is let go and taken back, a question that waits for Return, the note of what was done and its Undo, under Calm too, the note of a long answer and its click, the keyboard until the tool has ended, a press elsewhere, nobody who presses Return;
  what went to a model and what did not. `tests/shell/menubar_jose.sh`: a file held over her symbol, one dropped, two refused. `tests/unit/portal/tst_choosefile.cpp`: the Open panel, against a portal of the test's own. `JOSE_SHOTS=DIR` writes pictures.
- `tests/unit/tst_josechanges.qml` (a correction word by word), `tests/unit/tst_joseselection.qml` (the capsule in an application: when, what, where), `tests/unit/tst_jose.qml` (what is offered, and where it stands on the screen), `tests/shell/jose_beside.sh`: her key over a text, the
  button of an app, a word put back, Replace, a memo, a company chosen, turned off; against stand-ins for hyprctl, wl-paste, wl-copy and Ollama, with what each was asked. `JOSE_SHOTS=DIR` writes pictures.
- `tests/unit/tst_joseknown.qml`: each sentence she reads by rule, in both languages, those she leaves to a model, and how a sentence is cut; `tests/unit/tst_countdowns.qml`: the hours and the days in words.
- `tests/unit/tst_josekept.qml` (what she keeps: a secret, the end of the list, what goes with a question), `tests/unit/tst_settingshere.qml` (she shows a row), `tests/unit/tst_joseportrait.qml` (her gestures and her headscarf).
- `tests/unit/tst_jose.qml` (what goes with a question, the heading of an answer, the three ideas), `tests/unit/tst_models.qml` (the table, every pair of kind and destination).
- `tests/shell/search_ask.sh` (her answer in Search included), `search_ask_service.sh`, `search_say.sh`, `search_say_menu.sh`: the real Search, José and curl against stand-ins: the way from a row to the panel, whole request bodies, the follow-up, the lock,
  the port held by another program, Run, Undo All, Keep.
- `tests/shell/menubar_jose.sh`: the menu bar's item, at rest, waiting, and with an answer ready, whose words the bar counts in its width. `tests/unit/tst_settingsjose.qml`: her pane in Settings.
- `tests/shell/jose_letter.sh`: a message, from the sentence to the phone, against a stand-in for `grassfield-connect`: whom it is for, Return that never sends, what the service was told, word for word, the spaces of a dictated sentence on Send, a phone that goes or says nothing, a failure after the conversation is over, nothing in the log or on the disk, and that one button alone sends.
- `tests/shell/jose_drawn.sh`: what is drawn of an answer: a bill and its total, quotes, a table, minutes and their timer, a journey that is none, a passage and what the Viewer is given. `tests/unit/tst_jose.qml`: which lists are amounts and which are not. `tests/unit/tst_previewfind.qml`: the Viewer on a passage
  of a text and of a real PDF, and on one that is not there.
- `tests/shell/jose_panel`: the panel in every state, at 1366 × 768: the welcome, each card, three things in one sentence and back, a day with its hills, nobody to answer; `JOSE_SHOTS=DIR` writes a picture of each.
- `tests/shell/jose_key.sh`: the key, against stand-ins for wl-paste, the dictation tool and Ollama: a tap, a long press, a text that is new, one that is not, a password, and that nothing of them is in the log.
  `tests/shell/bindings_inprocess.sh`: what the binds send, with the shipped keys and with the person's own.
- `tests/unit/tst_josealoud.qml` (what is said of an answer), `tests/shell/jose_aloud.sh`: an answer read aloud against a stand-in for `spd-say`: off as shipped, whole, stopped in every way, in two languages, not beside the screen
  reader, a voice that fails; what the voice was asked, word for word.
- `tests/unit/tst_joseaffairs.qml` (what a memo, a day of messages and a notification become), `tst_searchpassages.qml` (only what holds a word goes), `tests/shell/jose_affairs.sh`: Look Through My Things against stand-ins for busctl and
  Ollama: nothing as shipped, what goes and what does not, word for word, nothing in the log or on the disk, a phone that does not answer.
- `tests/shell/jose_apps.sh`: a file, the passages that go with a question and those an answer cites, a text command, what cannot be read, a command over a terminal, a memo; whole request bodies.
  The menus: `tests/unit/tst_filesbrowser.qml`, `tst_previewedit.qml`, `tst_terminalwindow.qml`, `tst_memos.qml`.
- `tests/shell/panel_exit_wiring.sh`, `tests/unit/tst_overlayblur.qml`, `tst_popupkinds.qml`: the popup's own rules.

**Not verified:** the panel over a real Hyprland session (blur, several displays, a hidden bar), her key held there, Ask José… from the real apps (a text an app selects by itself must be taken by the compositor as the primary selection), a paste in a real terminal, Superwhisper, Hex and voxtype themselves, the messages of a real phone, the time it takes to open (95 % within 300 ms, Q-166), and a screen reader.

## 16. Known limits, to be looked at after the 1.0
- **A shell that starts again** forgets that a password manager was in front, and which text was a password or the person's own: a text selected there before is then a text like any other. A service still gets it only once it was shown whole.
- **A window whose app Hyprland does not name** is not known for a terminal: an answer of several lines can be pasted there, by a press on Paste.
- **The Return of a dictation tool** is told from the person's for `jose.voiceWriteMs` (20 s) at most when the tool does not say that it has written: for that long, a Return of the person's may do nothing.
- **Signs that do not show**: `Details.cleanText` keeps U+061C, U+3164 and U+2800, so an answer can hold them. No line with one is pasted in a terminal (`Jose.oneLine`). One rule for the whole shell is being written in another change; José takes it
  when it is there.
- **The terminal inside an editor** (VS Code, Zed…) is not known for one: its window is the editor's. An answer of several lines can be pasted there, by a press on Paste.
