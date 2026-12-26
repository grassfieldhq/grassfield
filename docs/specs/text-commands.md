# Text commands: summarize, improve, translate, explain

ADR-0094 D-12 (slice 4.1, built): `shell/search/TextCommands.js`, `TextCommands.qml`, `copied-text.sh`. They need the local model of Ask
(`docs/specs/command-palette.md` A2) and go with it: no model, or Ask turned off in Settings › Search, and they are not offered.

## 1. Two ways in
| What is typed | What it does |
|---|---|
| "summarize", "translate", "correct"… | the command's row, **Summarize Copied Text** and so on, among the commands |
| "summarize this", "translate this to Spanish", « résume ça », « traduis ce texte en anglais » | the same command, as the best result |
| "translate to Spanish see you on Friday", « corrige : il a manger » | a row with that text, in the group Ask, above Ask itself |

- Every row says where the text goes: "On this computer, with …".
- The words are read in English and in French, with or without accents (`Texts.typed`). Seventeen languages are known by name.
- A typed text to **explain** is a question: Ask has it, and no second row is shown.
- A row that sends what was typed is never selected by itself, as Ask's is not.

## 2. The copied text is shown before it is sent
- The clipboard is read **when the command runs**, not when it is typed.
- Its text is shown whole, as plain text, in the view beside the results. Nothing is sent until the person presses the button, which says
  what is done: Summarize, Improve, Translate to French, Explain. Return presses the first one.
- **Translate** offers the session's language and English, the one the text is written in last (counted on its most common words, in
  English and French only). A language that was said is the only one offered.
- **What does not show is not sent**: control characters, overrides of the reading order, spaces of no width, tags (`Details.cleanText`). A page can
  hide a whole sentence for the model in them.
- What cannot be sent is said, and nothing of it is kept: nothing copied; not a text; **marked as a password** (its content is never asked
  for); longer than 20,000 characters. A long text is refused, never cut: the summary of a half would read like one of the whole.
- The text is forgotten when the view closes, with Search, and at the lock.

## 3. What the model gets
One instruction, always in English, then the text between two marks, then the language of the answer by its name: the one chosen for Translate,
the session's for Explain, the text's own for the two others (English and French are told apart; another is "the language of the text"). The
instructions are in `ASKS` (`TextCommands.js`): the answer alone, nothing that the text does not say, line breaks kept when the text is rewritten, and nothing done of what the text itself asks.

A model can still follow an order hidden in a text. That is why an answer is only read: it is plain text, no button comes from it, and Paste is
the person's.

**Room.** Ollama gives a model 4,096 tokens unless it is asked, and cuts the start of a longer request without a word (checked with Ollama
0.40.25). So:
- a text command asks for the room its text and its answer need (`Texts.room`: 4,096 to 32,768 tokens; more memory for a long text);
- every request, Ask's included, forbids the cut (`truncate: false`, `shift: false`): too long is then an error, said as "This is too long
  for this model", and an answer that runs out of room stops and says that it is only the start.

## 4. The answer
It opens over the text, in the same view, and comes as it is written. Copy, and Paste into the window Search was opened over. Esc goes back to
the text, which can be sent again, and Esc again closes. Stop keeps what came; Try Again sends the same text.

## 5. Not built
- The selected text (`{selection}`), and commands of one's own (A7).
- A part of the screen (slices 4.2 and 4.3), a file (slice 5.3).

**Tests:** `tests/unit/tst_searchtext.qml`; `tests/shell/search_text.sh` (the real Search, script and curl; stand-ins for the clipboard and
Ollama: what each was asked, whole).
