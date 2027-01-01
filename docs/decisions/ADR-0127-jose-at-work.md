# ADR-0127: José at work

Status: Accepted (asked by the owner, Q-194: "launch the whole of it", after an audit of what José can do and of how she looks, and a mockup of twenty scenes) · Date: 2027-01-01 ·
Decider: owner (the whole of it, before the public 1.0); the lead, by delegation, for the way · Amends: ADR-0123 (D-2, D-6, D-9, D-11), ADR-0094 (section 3: what is run without being shown first), ADR-0126 (6: the sizes, one more pose) ·
Related: ADR-0111 (calls), ADR-0113 (agenda), ADR-0116 (the day), ADR-0045 OC-14 (the weather), ADR-0034 (paste)

Security review: R12, before the merge. What it has to read: what is written on the disk (D-5), what leaves this computer (D-3), what is typed in another application (D-7), what is sent to somebody (D-8).

## Context

On 2027-01-01 José was asked a hundred everyday sentences, fifty in each language. Twenty-three were done or answered rightly. Most of the others ask for things the system does already (a timer, a reminder, a task, the day, the weather, a sum, where a setting
is), and a model was asked to do them, badly, or there was no model and nothing could be typed at all. Beside that, her panel looked like a form: a row of buttons under each answer, a stack of boxes, nothing of the system's own forms.

## Decision

**D-1. She knows by rule what a rule can know, first.** `shell/jose/Known.js` reads a sentence in English and in French; `Known.qml` does it or answers it with the services the shell has. No model, nothing sent, at once, and it works on a computer that has no model.
A sentence that is not read whole goes on to the model as before. **What a rule understood is done at once, and one button takes it back** (Undo, Undo All); what a model understood is still shown first and run by the person (Q-81 stands: it is about models). The line
between the two is who understood: a rule is the same every time and is tested sentence by sentence; a model is not.
Never by rule either: deleting, the network, the power, closing a window, sending. She says so in one sentence and gives the button that is the person's to press.

**D-2. One form for every answer.** A heading of a few words that answers, then the details, then at most one drawing of the system's (a timer, the day, the weather, rows, a message; and what a model wrote as a list of amounts, a table or minutes to wait, read by rule, every word of it kept), then a quiet foot. The same component draws it in the panel, in Search, beside the
Dock and next to a selection. The horizon line over the field says her state: a sweep while she thinks, dots while something comes from the internet, hills while she listens.

**D-3. The weather, when it is asked for.** One request to the service of the Weather widget (wttr.in), when the person asks for the weather and only then; the answer is marked "Over the internet". Before this, the weather was read only where its widget was placed.

**D-4. The day and what was missed** are drawn from the agenda, the tasks and The Feed by rule. Nothing of them goes to a model. The day is a landscape: a hill for each event, as high as it is long, and the sun where the hour is. The calendars are only read: a
button offers a reminder for the first open task of the day where the longest free stretch begins. A notification that was missed shows its words only if its app's previews are on, and opens what it is about.

**D-5. She keeps what she is told to keep, and nothing else.** "Remember that…" writes one line in `$stateDir/jose-kept.json` (0600, 200 at most). "What do you know about me?" shows them all, each with Forget. She never notes anything by herself. They go to a model of
this computer with a question, never to a service. No secret is asked for, and the page of Settings says that the file is not encrypted.

**D-6. She shows where a setting is** instead of describing the way: Settings opens on the row, which is marked, and she says "Here" beside it until it is changed.

**D-7. She comes to the text.** In Grassfield's own applications a selection shows a small capsule (Explain, Translate; in a field that can be written in, Correct, Softer). Pressing one is the request: the selection goes to the shell, and the answer shows beside the text.
A correction shows each word it changes, each can be put back, and Replace writes it. In the other applications her key does the same beside the pointer. Nothing is read before a button or the key is pressed. A service gets nothing this way without the text having been
shown first (Q-183); the affairs stay on this computer (Q-184).

**D-8. She prepares a message; the person sends it.** "Write to Ana that I am on my way" shows the draft, which can be changed, with the name and the number. Only the button Send sends it, never Return, a voice or a model. This is the one thing here that leaves for
somebody else.

**D-9. From anywhere.** Her key held brings her up beside the Dock: she listens where the person is, without the panel. What a rule understood is done when the key is let go; the rest waits for Return. A file dropped on her symbol or in her panel is given to her, as Ask José… does.
When what was asked shows itself (windows placed, an app opened), the panel folds and leaves a note with Undo. An answer that takes long is announced by a note under her symbol, not while Calm is on.

**D-10. Her headscarf has six colours**, chosen in Settings › José or by asking her. Pink, the one of the portrait the owner approved, is the default. It is a picture's colour, like those of the app icons: no control takes it, and the symbol stays in one colour.

## Chosen by delegation

| Question | Choice | Why |
|---|---|---|
| A sentence with an appointment | A reminder, and she says that the calendars are only read | The agenda is read from files of the accounts (ADR-0113); a reminder does what is needed today |
| "And" in a sentence | Cut only where each part is a request by itself | "Bread and butter" is one thing to buy |
| The words of her answers | Written here, a few words, without "I" | Q-191: a face, not a character |
| The size of the panel | 448 wide, 308 tall at rest | It covers less, and the lines stay under 65 letters |
| Three ideas on the welcome | Made by rule from what is there (a next event, something missed, a text just copied), never from what was asked before | Nothing is recorded to guess |
| Her symbol's menu, an app icon, a wake word | No | Q-181, ADR-0123 |
| A sound of hers, a greeting in another language | Left to the owner | They ask for an ear and a word that only the owner has |

## Rejected

- **Everything through the model, with a better prompt**: slower, different each time, and nothing without a model.
- **Running at once what a model understood**: Q-81. One wrong in twenty is one too many for something nobody read.
- **Guessing what to remember**: a memory nobody asked for is a file about somebody.
- **A capsule on the selection of every application**: it would need to read each selection as it is made.
