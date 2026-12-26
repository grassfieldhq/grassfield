# Say

ADR-0094 D-10: a sentence in Search ("work mode: dark, Calm, Files on the left") becomes a list of actions from a closed list. Search shows
them, Return runs them, Undo All puts back what was there. This page says what a local model is asked, how its answer is read, and how a
model is measured, then what the person sees. The actions and Undo All are section 3.9 of `docs/specs/command-palette.md`.

## 1. The request (`shell/search/Say.js`)
`POST /api/generate` of the Ollama on this computer, one sentence at a time, without a conversation:
- **`prompt`** is the person's sentence: one line, 2 to 300 characters. **`system`** is `Say.INSTRUCTIONS`, the same for everyone: the names
  of the actions, their values and a few examples. **Nothing of this computer is in the request**: no installed app, open window, file or
  state. The tests compare whole bodies.
- **`format`** is a JSON schema (`Say.schema`): the server holds the model to the names and values of the list. `think` is off, the
  temperature is 0 and the seed fixed: the same sentence gives the same answer.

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
- What comes out is a list of steps of section 3.9, each checked again by `Steps.valid` before it runs.

## 3. How a model is measured
`tests/fixtures/say/sentences.json` holds **100 sentences**, 50 in English and 50 in French, each with the steps it asks for; 16 of them ask
for something Grassfield must refuse. A sentence is right when the steps are exactly those asked, whatever their order. **A model passes
with 95.** An answer outside the list counts as wrong; it cannot run, by section 2.

```
scripts/dev/say-score.sh MODEL      # a name of `ollama list`
```

The tool sends the sentences to the Ollama of this computer with the very request and the very checks of Search, prints each sentence as
it is answered and one `RESULT` line, and changes nothing. It exits 0 when the model passes, 1 when it does not, 2 on an error.
`tests/shell/say_score.sh` tests it against a stand-in for Ollama.

**The request is written with other sentences.** `tests/fixtures/say/practice.json` holds 80 of them, with other apps
(`SAY_SENTENCES=tests/fixtures/say/practice.json`). Change `Say.INSTRUCTIONS` with those, then run the 100 once: a request adjusted to the
sentences it is measured on measures nothing. A change of the request, or of the form, asks for a new measure of every model below.

### Results (2026-12-26)
Ollama 0.40.25 in a container, 4 processor cores and no graphics card; files of 4-bit weights. One run of the 100 with the request as it is now.

| Model | English (50) | French (50) | All | Passes | Median time | The 40 fresh sentences |
|---|---|---|---|---|---|---|
| **Qwen 3.5 4B** | 49 | 47 | **96** | **yes** | 9.1 s | 39 |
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
  alone is long, and a graphics card should bring it down.

## 4. In Search (`shell/search/Say.qml`)
- **The row.** Group "Say", just before Ask, only with a model that passed (`Say.PASSED`, by its name in Ollama's library) and while Settings >
  Search shows System Commands. The query has two words or more, does not end with a question mark, and is not already a text command or the
  diagnosis. Its title is the sentence, word for word; its subtitle says where it goes and that it shows the actions. Like Ask, it is never
  chosen for the person: ↓ then Return, or a click.
- **The list.** The detail view shows a line for each action, in the words of its command, and "Nothing has changed yet." A line that cannot
  be undone (an app or a page that opens, another track) says so there, before anything runs.
- **All of it, or none of it.** An app that is not there, a word that can be several apps, no window in front, or a thing this computer does not
  have now: the line says so and there is no Run.
- **Run** is what Return does, once the list has been there for `panel.alertArmMs`, and never from a key held down: a Return meant for something
  else runs nothing. Just before, the apps and the windows are looked for again; when one is gone the list is shown again with what is missing.
- **Then** Search stays open and says what was done, a line for each action, with **Done** (Return, so that a second Return cannot undo the
  first), **Undo All** ("Undo" for one action) and **Keep…** (`docs/specs/keep.md`; the name starts with what stands before a colon in the
  sentence). Undo and Keep are about this list only: when another one ran since, they do nothing, and Undo says so.
- **What it cannot do** is said in one sentence, with Ask, which puts the same sentence to the model as a question.
- **It ends** like Ask, with Stop, a new query, its view closed, Search closed and the lock; a list that already runs goes on. Nothing is kept,
  and no sentence is in the journal.
- **Settings > Search > Ask** says whether the chosen model does this, and names one that passed when it does not.

Tests: `tests/unit/tst_searchsay.qml`; `tests/shell/search_say.sh` (the real Search, curl and services against a stand-in for Ollama: the list, Run,
Undo All, Keep, what is refused, and what was sent); `tests/unit/tst_settingssearch.qml`.
