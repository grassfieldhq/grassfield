# Commands a person keeps

ADR-0094 D-13: a list of actions that ran becomes a command of the person's own. It runs without a model, always the same way, and it does
nothing that the closed list of `docs/specs/command-palette.md` section 3.9 does not allow. Tests: `tests/unit/tst_searchkept.qml`,
`tests/shell/search_keep.sh` (the real Search, store and services).

## 1. Keep, run, rename, delete
- **Keep as a Command…** (`sys.keep`: "keep", "new command") is offered once a list ran in this session. Under it: what the last list did.
  **Keep…**, under a list that Say ran, does the same (`docs/specs/say.md`), and the name starts with the sentence's own ("work mode: …").
  Search stays open and the field asks for the name; the one row under it says what Return will do. **Escape gives up**, and nothing is
  written.
- The name starts as what the list does, selected, so that typing replaces it; it is one line of at most 80 characters. The name of a command that is there **replaces** that
  command, and the row says so before Return. When renaming, another command's name is refused.
- A kept command is a row of Search like any other: its name, and what it does under it. Its Actions (Tab) are **Rename…** and
  **Delete Command**; both keep Search open.
- **All of it runs, or none of it.** Before the first step, Search checks that the apps are installed, that the windows are there (or that an
  earlier step opens their app) and that the computer has what each step sets. If not, a line says which one is missing and nothing is run.
- **Undo All** puts it back like any other list.

## 2. In the file
`commands.json` gets a list `kept`: `[{"id": "kept.<32 hex digits>", "name": …, "steps": […]}]`, 1 to 8 steps.
- A step is a step of section 3.9 and is checked by the same function, with one difference: a window has no address in the file, as it means
  nothing after a restart. The window is that of an app (`app`), or the one in front when the command runs (`"front": true`).
- **Editing the file by hand gives no more than the list allows.** The steps are checked when the file is read and again when they run; one
  step that is not in the list refuses the whole file, which stays as it is, as for every other list of `commands.json`.
- The Settings app's requests (`addItem`, `updateItem`, `removeItem`) cannot write in `kept`. **Import** adds the kept commands of a file whose
  id is new: nothing of it runs until the person runs it.

## 3. Not here yet
- The keyboard shortcut comes with the palette's own (`docs/specs/command-palette.md`, P7 and P8: the recorder, the bindings and `search run`), as
  one more row of that list. Until then the name typed in Search is the shortcut.
