# Say

ADR-0094 D-10: a sentence told to José, in her panel or in Search ("work mode: dark, Calm, Files on the left"), becomes a list of actions from a closed list. José shows
them, Return runs them, Undo All puts back what was there. This page says what a local model is asked, how its answer is read, and how a
model is measured, then what the person sees. The actions and Undo All are section 3.9 of `docs/specs/command-palette.md`.

## 1. The request (`shell/search/Say.js`)
`POST /api/generate` of the Ollama on this computer, one sentence at a time, without a conversation:
- **`prompt`** is the person's sentence: one line, 2 to 300 characters. **`system`** is `Say.INSTRUCTIONS`, the same for everyone: the names
  of the actions, their values and a few examples. **Nothing of this computer is in the request**: no installed app, open window, file or
  state. The tests compare whole bodies.
- **`format`** is a JSON schema (`Say.schema`): the server holds the model to the names and values of the list. `think` is off, the
  temperature is 0 and the seed fixed: the same sentence gives the same answer. `options.num_batch` is 128 (`LocalModel.js` `BATCH`): Ollama then keeps more of the request from one sentence to the next
  (audit IA-06): on the bench below a sentence went from 11 to 32 s to about 6 s, and the 100 sentences gave the same score.

The answer is `{"possible": true, "actions": [{"action", "value"}, …]}`; `place`, `arrange` and `minimize` also carry `app`, the person's own
word for it, or `""` for the window in front. Some words are the model's, not the list's, because small models read them better; `Say.read` gives
them back their names:
- `up` and `down` for the volume: a sentence says "louder", not a level;
- `start` and `stop` for Calm and Night Light: to end Do Not Disturb is a stop, and models wrote `on` for it.

## 2. The answer is checked again (`Say.read`, `Say.steps`)
- An unknown action or value, a field too many or missing, more than 8 actions, or anything that is not this form refuses **the whole
  answer**. A request half understood is not run.
- `possible: false` means that a part of the request is not in the list ("dark mode and empty the trash"), or that it is a question: nothing
  is run.
- **Grassfield finds the app itself** (`Steps.findApp`, Search's own ranking) from the person's word. No app, or two that match as well: the
  line says so, and nothing is run. A word to open that is no app's and is the name of a page of Settings shows that page ("open the display
  settings" often comes back as an app named "displays").
- What comes out is a list of steps of section 3.9 of the palette, each checked again by `Steps.valid` before it runs.

## 3. How a model is measured
`tests/fixtures/say/sentences.json` holds **100 sentences**, 50 in English and 50 in French, each with the steps it asks for; 16 of them ask
for something Grassfield must refuse. A sentence is right when the steps are exactly those asked, whatever their order. **A model passes
with 95.** An answer outside the list counts as wrong; it cannot run, by section 2.

```
scripts/dev/say-score.sh MODEL      # a name of `ollama list`
```

**Claude and Codex have the same measure**: `scripts/dev/say-score.sh claude` or `codex`, on the computer of a person who is signed in, sends the 100 sentences through `grassfield-ask` with the closed list written in the
text, since a service cannot be held to a form. Its answer may stand in a code fence (`Say.unfenced`) and is checked as any other. **Neither has been measured, and both are offered** by the owner's decision (Q-187,
`Say.SERVICES_OFFERED`). They get the same request as one text, and nothing of this computer goes with it. The measure is still to be run.

The tool sends the sentences to the Ollama of this computer with the very request and the very checks of José, prints each sentence as
it is answered and one `RESULT` line, and changes nothing. It exits 0 when the model passes, 1 when it does not, 2 on an error.
`tests/shell/say_score.sh` tests it against a stand-in for Ollama.

**The request is written with other sentences.** `tests/fixtures/say/practice.json` holds 80 of them, with other apps
(`SAY_SENTENCES=tests/fixtures/say/practice.json`). Change `Say.INSTRUCTIONS` with those, then run the 100 once: a request adjusted to the
sentences it is measured on measures nothing. A change of the request, or of the form, asks for a new measure of every model below.

### Results (2026-12-26, Qwen again on 2026-12-30)
Ollama 0.40.25 in a container, 4 processor cores and no graphics card; files of 4-bit weights. One run of the 100 with the request as it is now.

| Model | English (50) | French (50) | All | Passes | Median time | The 40 fresh sentences |
|---|---|---|---|---|---|---|
| **Qwen 3.5 4B** | 49 | 47 | **96** | **yes** | 6.2 s (9.1 s before `num_batch`) | 39 |
| Gemma 4 E2B | 47 | 43 | 90 | no | 1.7 s | 36 |
| Ministral 3 3B | 44 | 41 | 85 | no | 2.6 s | not run |

- **Nothing outside the list** came from any of them. A miss is another action of the list, or a list that is too short.
- What Qwen misses: "put files on the left" (nothing), "remets le son" (the volume at 60 %), "réduis spotify" and "réduis firefox" (the volume, since
  "réduire" says both). Each is on the screen before Return, and Undo All takes it back.
- **How far to trust 96.** A first run gave 89, 89 and 82, and its misses had been read when the request was rewritten, though the examples it
  gained are other sentences. So 40 more were written afterwards, by an agent that had seen neither the request nor the sentences
  (`tests/fixtures/say/fresh.json`), and run once: 39.
- **To do before the release:** the same measure on a real computer with the model of Ollama's own library, `qwen3.5:4b`. The file measured here is the
  same model at the same precision (Q4_K_M) from another source, since that library could not be reached. The time counts too: 9 s on a processor
  alone is long, and a graphics card should bring it down. The two others were not measured again with `num_batch`: neither had passed.

## 4. What the person sees (`shell/search/Say.qml`, `shell/jose/`)
- **In Search, the row.** Group "Tell José" (Q-179; the id stays `say`), just before Ask, with a model that passed (`Say.PASSED`, by its name in Ollama's library; without a choice of the
  person's, one that passed is the model Search uses) and while Settings >
  Search shows System Commands. The query has two words or more, does not end with a question mark, and is not already a text command or the
  diagnosis. Without such a model, a row for each service that is on and signed in (Q-187). Its title is the sentence, word for word; its subtitle says where it goes and that it shows the actions. Like Ask, it is never
  chosen for the person: ↓ then Return, or a click. It opens José's panel with the sentence (`docs/specs/jose.md`).
- **In José's panel**, a sentence that would have this row shows Show Actions first, then Ask. With a service it is the other way round when the sentence has no word of an action (`Say.likely`): "explain the tides" is
  a question, and Show Actions stays beside Ask.
- **The list.** The panel shows a line for each action, in the words of its command, and "Nothing has changed yet." A line that cannot
  be undone (an app or a page that opens, another track) says so there, before anything runs.
- **All of it, or none of it.** An app that is not there, a word that can be several apps, no window in front, or a thing this computer does not
  have now: the line says so and there is no Run.
- **Run** is what Return does, once the list has been there for `panel.alertArmMs`, and never from a key held down: a Return meant for something
  else runs nothing. Just before, the apps and the windows are looked for again; when one is gone the list is shown again with what is missing.
- **Then** the panel stays open and says what was done, a line for each action, with **Done** (Return, so that a second Return cannot undo the
  first), **Undo All** ("Undo" for one action) and **Keep…** (`docs/specs/keep.md`; the name starts with what stands before a colon in the
  sentence). Undo and Keep are about this list only: when another one ran since, they do nothing, and Undo says so.
- **What it cannot do** is said in one sentence, with Ask, which puts the same sentence to the model as a question. The model of this
  computer first looks in the menus of the app in front (section 5).
- **It ends** with Stop, New Conversation, another sentence and the lock; a list that already runs goes on, and so does one that is awaited while the panel is folded. Nothing is kept,
  and no sentence is in the journal.
- **Settings > José** says whether the chosen model does this, and names one that passed when it does not.

Tests: `tests/unit/tst_searchsay.qml`; `tests/shell/search_say.sh` (the real Search, José, curl and services against a stand-in for Ollama: the list, Run,
Undo All, Keep, what is refused, and what was sent); `tests/unit/tst_settingsjose.qml`.

## 5. A command of the menus (ADR-0094 D-14)
**On by the owner's decision (Q-187), below the threshold**: the model of this computer that passed section 3 got 67 of 100 here (`Say.MENUS_OFFERED`). About one sentence in eight showed another command than the one meant, so the
person reads it before Run. An empty list closes this part again.

"Hide the line numbers" is nothing of the closed list, but it is in the menus of the text editor in front. When the model answers that the closed list cannot do
the sentence, and Search has the menus of the application it opened over (`shell/search/Menus.qml`, docs/specs/command-palette.md M2), a **second request** looks for
**one** command there. Search says so while it waits: "Looking in the menus of Kate…".

The menus are looked in too when the closed list would only place, arrange or minimize the window in front (`Say.looksInMenus`): "two pages side by side" and "go to
the end" are read as places of a window, and the application may do them inside it. Its command comes first; when it has none, the closed list's actions are shown.

- **What is sent** (`Say.menuBody`): `Say.MENU_INSTRUCTIONS`, the menus as text, one command a line ("View › Borders › Show Line Numbers" with ` > ` between), and
  the sentence. The labels can name documents: **they go to the model of this computer and to no other**, neither to a service nor to a program that holds Ollama's port (`Models.js`, `menus`), only after a sentence the person chose the row of, and only
  when the closed list had nothing. Hidden and disabled commands are not sent, nor a submenu of more than 24 commands (encodings, colour themes). More than 400
  commands, or more text than the model has room for: nothing is sent.
- **What comes back** (`Say.readMenu`): one line of those that were sent, or "none". Anything else refuses the answer.
- **What the person sees**: the application and the place of the command in full, "Kate: View › Borders › Show Line Numbers (can’t be undone)", then what running it does when
  it is a thing that is on or off: "It is on now: running this turns it off." The same command shows and hides, and small models mix the two up ("show" for "hide", or a
  wrong reading of what is on), so the model is neither told nor asked: Grassfield says it from the menu's own state. Then Return, after the same time to read as a list.
  Nothing here can undo what an application does.
- **The window of the sentence**: "this window", the menus and the model are those of the moment the sentence left. José's panel can fold and open over another window before the answer is read: the command is then
  not looked for there, and she says that another window is in front (`Say.qml` `from`).
- **What runs**: the command is looked for again by its place and label. When it went or was disabled, Search says so and nothing is chosen. Else Search closes and the
  menu bar's bridge sends the choice, as for a row of the menus.
- **Never**: two commands, a command beside an action of the closed list, a command of another application, one that Keep saves (Search closes, so there is no Keep), or
  one for an agent (D-4). Nothing is kept, and no label is in the journal.
- An application whose menus cannot be read (GTK 4, Firefox) is not mentioned: the answer is the sentence of section 4.

### Results (2026-12-26)
`tests/fixtures/say/menus.json` holds 100 sentences, 50 in English and 50 in French, over the menus of three applications that do not exist (a writer, a picture
editor, a music player), written by an agent that had not seen the request. `SAY_SENTENCES=tests/fixtures/say/menus.json scripts/dev/say-score.sh MODEL` asks both
requests, as Search does. The threshold is the one of section 3: 95.

| Model | English (50) | French (50) | All | Passes | Median time | 64 other sentences, over the menus of Kate, Okular and Konsole |
|---|---|---|---|---|---|---|
| Qwen 3.5 4B | 36 | 31 | **67** | **no** | 14.6 s | 52 (81 %), 9 wrong commands shown |
| Qwen 3.5 9B | not run | not run | — | no | 32.5 s | 55 (86 %), 6 wrong commands shown |

- The 100 were run once, after the request was finished. The 64 are practice sentences and were read while it was written: they flatter both models.
- Of the 33 misses, 13 found nothing where a command does it ("the horizon is crooked", Straighten), 12 showed another command ("un liseré blanc tout autour",
  Rulers), and 8 stayed with the closed list ("more bass", the volume).
- The meaning is what fails, not the form: every answer was a line of the menus or "none". A person who says a thing in the words of the menu finds it without a
  model, typed in Search (docs/specs/command-palette.md M2).
- Naming the three closest lines before choosing gave the same misses on 27 of the 64, and was dropped.
- **Still due**: the security review (R12), and a model that gets 95 on a computer a person has. A changed request asks for 100 new sentences.

Tests: `tests/unit/tst_searchsay.qml` (whole bodies, every refused answer); `tests/shell/search_say_menu.sh` (the real Search, curl and `MenuBridge` against stand-ins for
Ollama and for the bridge: what each was told, what is refused, the lock, and the labels looked for in the log and in the shell's folders).

## 6. In Grassfield's apps (ADR-0123 D-8)
Three more actions of the closed list. **None deletes, sends or changes anything that is there, and none can be undone**: each line says so before Return.

| Action | Value | What it does |
|---|---|---|
| `folder` | `home`, `desktop`, `documents`, `downloads`, `pictures`, `music`, `videos`, `trash` | shows that folder in the person's file manager (`gio open`); the folder is the one of the session, whatever its name |
| `memo` | the text, 1 to 300 characters | opens a new memo that holds it (`docs/specs/memos.md`, MM22) |
| `capture` | `screen`, `window`, `area`, `record`, `color`, `ruler`, `draw` | opens the toolbar of the capture in that mode, or that tool: **the person takes the picture**, José takes none (`docs/specs/capture-suite.md`) |

- **A request of its own** (`Say.APPS_OFFERED`). The request gains the names of the actions, two rules and a few examples (`Say.APP_INSTRUCTIONS`), and the form their values. Only the models and the services
  of that list receive it; for every other one the request and the form stay, byte for byte, those of section 1.
- **A sentence goes with the longer request only when it may be about these three** (`Say.forApps`): one that has the words of the older actions, and none of a folder, a memo or a capture, goes with the request of section 1. The longer one
  makes a small model a little worse at the older actions: 93 of the 100 of section 3 instead of 96.
- **A memo holds the person's words.** What the model gives must stand in the sentence, in that order, whatever the case and the spaces; else the whole answer is refused. A model writes nothing of its own on the person's behalf.
- "Open my pictures" can come back as an app nobody has: it is then the folder of that name.
- **A folder is shown only when the sentence names it** (`Say.js` FOLDER_WORDS): for "the Work folder" a model answers with the nearest of the eight. Nothing is offered then.
- **What begins with "note:", "remember:" or "retiens :" is a memo of the words that follow**, whatever the model makes of them (`Say.noted`): they can name something to do.
- **The words of a memo leave by the standard input** of `grassfield-memos --new`, never in its arguments, which every program of the session can read. When Memos fails, a notice gives the words back.
- **Kept or by itself**: a list with a memo is not kept (the same words every time are no note), and neither a memo nor a capture runs by itself (`docs/specs/keep.md` section 4).
- An agent (`docs/specs/act.md`) is offered none of the three.

### Its measure
The request was written with the 84 sentences of `apps-practice.json`. Three sets were written by an agent that had read neither the request nor the code nor the other sets; whoever wrote the request saw what each set missed only from its run on,
and nothing of `apps-fresh.json`. A model passes with 95 of `apps.json` or `apps-fresh.json`, and with 95 again on the 100 of section 3.

```
SAY_APPS=1 SAY_SENTENCES=$PWD/tests/fixtures/say/apps-fresh.json scripts/dev/say-score.sh MODEL
SAY_APPS=1 scripts/dev/say-score.sh MODEL
```

`qwen3.5:4b`, 2026-12-30, on a processor alone, 4 to 5 s a sentence:

| Set | What was measured | Right | Another action would have run |
|---|---|---|---|
| `apps.json` (100) | the first request | 91 | 4 |
| `apps-fresh.json` (100) | the request as it is now, for every sentence | 97 | 1 |
| section 3 (100) | the same | **93** | 4 |
| `apps-fresh.json` (100), again | with `Say.forApps`, as José would send them | 95 | 1 |
| section 3 (100) | the same | 96 | 3 |
| `apps-more.json` (40) | the same, on sentences written after that last change, more indirect | **32** | 3 |

It passes the two sets of 100 at the limit, and falls to 32 of 40 on new sentences: **the pass was not solid**. The three are on all the same, by the owner's decision (Q-187), for this model, Claude and Codex, which were not measured. What it missed there:
- three things said without their name ("stuff I grabbed off the web", "mon dossier utilisateur", "warmer colours"). For the first two, the rule that a folder must be named (`FOLDER_WORDS`) may be what refused: it should refuse only a folder that has
  another name;
- "snap the window I'm in", read as a place for the window; "sound off", read as a volume; "le navigateur", whose app is found in no list; "the spreadsheet", taken for an app (nothing would have run).

**To go on**: correct that rule, or measure a larger model, then write a new set: these four have been used. `apps-more.json` can join the practice.

Tests: `tests/unit/tst_searchsay.qml`, `tst_searchsteps.qml`; `tests/shell/jose_acts.sh` (the real actions and services against stand-ins for Memos and the file manager), `tests/shell/say_score.sh`;
`tests/unit/tst_memos.qml`, `tests/unit/memos/tst_memosinstance.cpp`.
