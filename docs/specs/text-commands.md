# Text commands: summarize, improve, translate, explain

ADR-0094 D-12 (slices 4.1 to 4.3, built): `shell/search/TextCommands.js`, `TextCommands.qml`, `copied-text.sh`; `About.qml` for sections 5 and 6. They need the local model of Ask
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

## 5. A text on the screen
**Ask About Text on the Screen…** is a command of Search, there with the same model.

1. Search leaves the screen, and the person draws an area with the capture's own selection. Esc gives up, and nothing comes back.
2. The text of the area is read **on this computer** (tesseract, ADR-0066 D-7), by `grassfield-capture text --print`: it hands the text to
   the shell and writes, copies and announces nothing. QR codes are not read. It runs in a scope of its own, out of the memory of the shell.
3. Search opens again with the whole text beside the results. **Nothing was sent.** The field now asks about this text: its placeholder says
   so, and the only row is the question.
4. Return with a question puts it to the model, with the text that is shown. With an empty field the buttons are Explain, Summarize and
   Translate, as for a copied text. Translate is not there when the text is in that language already.

The answer opens over the text. Typing another question, or Esc, goes back to the text. Esc there clears the question, then closes Search.

**What cannot be read** is said, with Choose Another Area: no text there; too much of it (the limit of section 2); recognition not installed
(`tesseract` and its languages are optional packages); a capture that failed.

**Never:** without the person drawing, more than one picture for each area, while locked (the lock also gives up an area that is being
drawn), or once Search was opened again meanwhile. The picture and the text are not written on the disk. The text is forgotten when Search closes.

**What the model gets** (`Texts.about`): the text between its marks, then what to do with it, then the question and the language of the answer.
That order is measured, with twelve questions put to three small models (Qwen 3.5 4B, Gemma 4 E2B, Ministral 3 3B; Ollama 0.40.25, no graphics
card):
- With the instructions before the text, all three followed an order hidden in it. After the text, Qwen and Gemma only reported it. Ministral still obeyed.
- Free to use what they know, they advised to delete a system's file for an error message. They are now told that the facts are the
  text's, and to say so when it does not say what to do.

A small model still reads a table wrongly at times, and letters can be misread. The text stays one Esc away from the answer, to check it.

## 6. A picture on the screen
**Ask About a Picture on the Screen…** is the same for what is not text: a chart, a drawing, a photo. The steps and the refusals are those of
section 5, with these differences.

- **Only a model of this computer that reads pictures** gets it: one that says so (`vision` in the `capabilities` Ollama gives). It is the chosen one
  if it does, else the first that does, and the row names it. Without one the command is not there. No other provider ever gets a picture.
- **What is shown is what is sent**: the picture itself, whole, in the view (`grassfield-capture picture --print`, a PNG in base64, held in
  memory). The desktop's pixels are doubled when the area is small, and made fewer when it is large, to 1.5 million at most.
- With an empty field the button is **Describe**.
- Under an answer: "A model can misread a picture. Escape shows it again."

**Why the area is enlarged.** Measured on what grim gives, six tries each, with Qwen 3.5 4B and Ollama 0.40.25: the year and the unit in the title
of a chart of 350 × 218 pixels.

| Pixels for each of the desktop's | Year read right | Unit read right | Time |
|---|---|---|---|
| 1 | 2 of 6 | 1 of 6 | 4 s |
| 2 (chosen) | 5 of 6 | 6 of 6 | 14 s |
| 3 | 6 of 6 | 6 of 6 | 27 s |

Times on 4 processor cores without a graphics card; the largest pictures took up to 75 s. Even so a number can be read wrongly, hence the words under
the answer.

## 7. Not built
- The selected text (`{selection}`), and commands of one's own (A7).
- A file (slice 5.3).

**Tests:** `tests/unit/tst_searchtext.qml`; `tests/shell/search_text.sh` (the real Search, script and curl; stand-ins for the clipboard and
Ollama: what each was asked, whole); `tests/shell/search_screen.sh` (the same for sections 5 and 6, with a stand-in for the capture);
`tests/shell/capture.d/text.py` (`--print`).
