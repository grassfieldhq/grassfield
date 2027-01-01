# ADR-0127: José at work

Status: Accepted (asked by the owner, Q-194: "launch the whole of it", after an audit of what José can do and of how she looks, and a mockup of twenty scenes) · Date: 2027-01-01 ·
Decider: owner (the whole of it, before the public 1.0); the lead, by delegation, for the way · Amends: ADR-0123 (D-2, D-6, D-9, D-11), ADR-0094 (section 3: what is run without being shown first), ADR-0128 (6: the sizes, one more pose) ·
Related: ADR-0111 (calls), ADR-0113 (agenda), ADR-0116 (the day), ADR-0045 OC-14 (the weather), ADR-0034 (paste)

Security review: R12, made on 2027-01-01 by agents other than the author, **not by a person**; what it found is at the end. It read what is written on the disk (D-5), what leaves this computer (D-3), what is typed in another application (D-7), what is sent to somebody (D-8).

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
| The words of her answers | Written here, a few words, without "I" | Q-195: a face, not a character |
| The size of the panel | 448 wide, 308 tall at rest | It covers less, and the lines stay under 65 letters |
| Three ideas on the welcome | Made by rule from what is there (a next event, something missed, a text just copied), never from what was asked before | Nothing is recorded to guess |
| Her symbol's menu, an app icon, a wake word | No | Q-181, ADR-0123 |
| A sound of hers, a greeting in another language | Left to the owner | They ask for an ear and a word that only the owner has |

## Rejected

- **Everything through the model, with a better prompt**: slower, different each time, and nothing without a model.
- **Running at once what a model understood**: Q-81. One wrong in twenty is one too many for something nobody read.
- **Guessing what to remember**: a memory nobody asked for is a file about somebody.
- **A capsule on the selection of every application**: it would need to read each selection as it is made.

## Security review (R12, 2027-01-01)

Four agents that wrote none of this read it on the same day, one part each, and had to show what they said by running it: the message (D-8); what leaves the computer and what is kept (D-3, D-5); what a rule does at once and what is drawn of a text from outside (D-1, D-2); how she is reached (D-7, D-9).
No person has read it. They found 38 defects: none critical, 5 high, 12 medium, 21 low. All were worked on the same day, each with a test where one can be written; the second reading below says what still held only in part.

The five high ones, and what is the rule since:
1. **A message could leave without the button being meant**: Space pressed it when a dictated sentence came while the button had the keyboard. A button that reaches somebody (Send of a message, Call, Send to a service) never keeps the keyboard after a click, and none answers while the dictation tool listens or writes (`Outward.qml`).
2. **"Handed to your phone" was said when the phone had said nothing.** The service tells an iPhone's yes, an Android phone that has said nothing yet, and a silence apart, and the card says each.
3. **The name of a file opened a site**: "open report.pdf". Only an address with a scheme or a known ending is a site.
4. **A sentence of 85 characters could stop the whole shell for a second, one of 137 for half a minute.** Each part of a sentence is read once, and a test holds the time.
5. **Beside the Dock she kept the keyboard of the whole session without an end.** She goes at a press elsewhere, at Escape, and after `jose.riseIdleMs`; and the keyboard goes back to the window only once the dictation tool has ended, so that its last Return reaches nobody.

Of the others, those that made a decision above more precise:
- D-1: a refusal, a question or a cancelling sets no timer; "stop the timer" names it, asks which one when there are several, and is taken back with Undo; a memo keeps its whole text, and nothing of it is done; Undo says what it did not take back.
- D-2: an amount is compared or added up only when it is one without a doubt.
- D-3: only a sentence about the weather asks for it, with a place written as a name, never "at the office" or "at Sophie's". "Over the internet" stands beside the Dock and in Search too. The place is on no command line (`PlaceFetch.qml`).
- D-5: more forms of a secret are recognised, and what is not is said (`docs/specs/jose.md` section 12). What is forgotten goes with no later question, and the spare file goes with it.
- D-7: a text that turned out to be over an application that holds passwords is let go; only a better text replaces the one that is selected; the first words of the text stand under the capsule. Return presses Replace once the correction stands there, and so writes on the clipboard: the lead keeps it, as the one place where Return does, since a better text was asked for by a press and is on the screen.
- D-8: a message that did not leave is told by a note when its card is not in view. People of the same name are never left out without a word.

**The fixes were read again the same day** by a fifth agent that had written neither: 29 of the 38 held whole, 9 in part, and none failed. It found 11 more defects, 1 high, 2 medium and 8 low, three of them brought in by the fixes:
- High, and older than the fixes: **a long table with a cell missing froze the whole shell** (two seconds for 800 lines, and four times as long for twice as many). The lines are read once now, and an answer draws 60 rows at the most.
- Medium: a sentence that a rule reads and that José has no answer to ("what time is it in" a place she does not know) went to the chosen service without "Over the internet" beside it; and after Escape the keyboard had no end when the dictation tool's file said for ever that it writes. Both have a test.
- Low: a press on another display did not send her away from beside the Dock; some secrets were kept ("my code is 4521", a card written with slashes) and some harmless lines refused; "at the psychiatrist's office" went out as a place of the weather; "remind me to call Ana at 5 and stop the timer" lost its hour; a timer taken back in the same breath was started; "forget my sister?" forgot; the button of an application's capsule took away what waited in her panel; a wait was offered short of its hours.

The symbol's drawings and the program that writes them were read in the same pass: nothing was found.
**The fixes of those eleven were read once more**, by the same fifth agent: 6 held, 1 held for what had been reported, 4 held in part. One had brought in a medium defect (an answer of thousands of very short lines took seconds and gigabytes to read), and six low ones were left or new: a town with "d'" in its name, a French reminder that says "n'oublie pas",
"never mind" at the end of a longer sentence, harmless codes refused (a flight, a booking), a possessive in small letters, and a text that went without a word when nobody can answer. They were repaired the same day with their tests.

**Those last repairs were read by another agent than their author**, still on 2027-01-01 and after the merge, with what sends (the message, the call, the text for a service), the keyboard beside the Dock, the voice, and what is kept. 23,000 sentences made of the words of the rules, 300 characters long, were read by
`Known.js` in 37 ms at the most, and 168,000 by `Kept.js` in 8 ms. Two low defects were found and repaired, each with a test: an answer, or a selected text, with tens of thousands of spaces or empty lines in a row held up the shell for up to a second and a half (`Jose.js`, `Changes.js`); and "my code's 4521" was kept.

Known, and left so: a secret that does not say that it is one is kept ("my login is bob moon42", a number of social security, an IBAN); a line about a pine or about the key of a shop's Wi-Fi may be refused; "is it cold in rehab" and the like are told from a town by a list of words.

**Not checked by anybody**: a real Hyprland session (which window gets a key as she comes and goes), a real phone, a real dictation tool, the answers of a real model, what the program of a chosen service sends when it is asked how it is, a screen reader.
