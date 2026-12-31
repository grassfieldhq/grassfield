# ADR-0126: José has a face

Status: Accepted (asked by the owner, Q-191) · Date: 2026-12-31 · Decider: owner (the face, the drawing, "she", the pane, the dedication); the lead, by delegation, for the way ·
Amends: ADR-0123 (D-1: the name in the bar) · Related: ADR-0122 (Grassfield Glyphs), ADR-0040 (the brand's drawings)

Security review: R12, before the merge (`branding/glyphs/`, `branding/icons/symbolic/`: the symbol `jose` and the drawings for 16 px alone; the lock and the password prompts draw the symbols of that folder, not this one).

## Context

The system's AI had a name and nothing to see: a word in the menu bar, the name of a model at the head of the panel, two groups in Settings > Search, a light bulb elsewhere (Q-179, Q-181, "neither face nor character").
The owner wants José to have a strong identity in the whole system: a face, that of an African woman with a headscarf, in homage to a mother who bore that name.

## Decision

1. **Two drawings of one person.** A **portrait** in colours, seen from the front, for the places large enough to show it; a **symbol** in one colour, `jose`, her silhouette (the headscarf with its knot on the side, the hoops, the
   shoulders), for the menu bar, the lists and the sidebar. The symbol is a solid, where the other symbols are lines: a face drawn in lines at 16 px is a stranger's, and its features turn into a caricature.
2. **Where.** The menu bar shows the symbol in the place of the word; the words "Answer ready" come beside it, and the horizon line stays under it. The head of the panel shows the portrait, the name José and, under it, the model that answers.
   Search, Help, Menu Bar settings and the actions that ask her wear the symbol in the place of the light bulb. Her page in Help shows the portrait and has a button that opens her panel.
3. **A pane of her own in Settings**, after Search, with the portrait at its head: the model, what she may look through, the services, the voice, the bar. The keys of `grassfield.json` keep their names: nobody's settings move.
4. **"She"**, in the interface, the documents and the code.
5. **A dedication**, two short sentences, at the end of her pane and in About Grassfield: "José bears the name of a mother. Her face is drawn in her memory."
6. **What does not change.** A face is not a character. José never speaks in the first person, has no mood and no expression, and the portrait never moves: it says who, and a word with the horizon line says what she is doing. The model that
   answers and where a text goes stay written. She lives in the menu bar, not in the Dock (Q-181). Nothing new is read, kept or sent.

## Chosen by delegation

| Question | Choice | Why |
|---|---|---|
| Who draws the portrait's files | `branding/jose/build.py`, which computes the outlines and writes the two SVG files; `--check` compares them | Qt's SVG reader has no clip-path. A file edited by hand would drift from the other one |
| The colours of the portrait | In the drawing, not in the tokens | They are a picture's, like those of the app icons and of the wallpaper; no control takes them |
| Light and dark | Sage behind her in the light appearance, the green of the brand in the dark one | The pink of the scarf and the hoops stand out on both |
| The smallest portrait | 32 px (`jose.portraitMinSize`), the symbol under it | The eyes and the mouth close up |
| 16 px | A drawing of its own (`branding/glyphs/drawings/small.txt`): the knot in one piece, the earrings solid | At 1x the hoop's hole and the fold are less than a pixel |
| A screen reader | The portrait beside the name is ignored; the bar's item says "José" and the state | The name is there already, and nobody needs it twice |
| The portrait in the assistant's answers, as an avatar beside each | No | One face at the head of the panel is an identity; one beside each answer is a chat application |
| The voice that reads an answer | A woman's, asked of speech-dispatcher (`-t female1`) in the language of the answer | "She" with a man's voice is somebody else; a synthesiser that has none keeps its own |

## Rejected

- **An app icon in the Dock**: Q-181 stands, and José is a part of the system.
- **A voice chosen to resemble a person**: the voice is one of this computer's, a woman's, and nothing suggests that it is somebody.
- **A face that changes with the state** (listening, thinking): motion at rest, and an emotion that is not there.
