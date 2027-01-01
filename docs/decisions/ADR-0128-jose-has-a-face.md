# ADR-0128: José has a face

Status: Accepted (asked by the owner, Q-195; what is behind her and how she moves, Q-192) · Date: 2026-12-31 · Decider: owner (the face, the drawing, the two grounds, that she moves, "she", the pane, the dedication); the lead, by delegation, for the way ·
Amends: ADR-0123 (D-1: the name in the bar) · Related: ADR-0122 (Grassfield Glyphs), ADR-0040 (the brand's drawings)

Security review: R12, made on 2027-01-01 with that of ADR-0127, by agents other than the author, not by a person (`branding/glyphs/`, `branding/icons/symbolic/`: the symbol `jose` and the drawings for 16 px alone; the lock and the password prompts draw the symbols of that folder, not this one).

Numbers: written as ADR-0126 and Q-191, which the drop had taken on another branch the same day. The commits before 2027-01-01 that say ADR-0126 or Q-191 of José mean this one.

## Context

The system's AI had a name and nothing to see: a word in the menu bar, the name of a model at the head of the panel, two groups in Settings > Search, a light bulb elsewhere (Q-179, Q-181, "neither face nor character").
The owner wants José to have a strong identity in the whole system: a face, that of an African woman with a headscarf, in homage to a mother who bore that name.

## Decision

1. **Two drawings of one person.** A **portrait** in colours, seen from the front, for the places large enough to show it; a **symbol** in one colour, `jose`, her silhouette (the headscarf with its knot on the side, the hoops, the
   shoulders), for the menu bar, the lists and the sidebar. The symbol is a solid, where the other symbols are lines: a face drawn in lines at 16 px is a stranger's, and its features turn into a caricature.
2. **Where.** The menu bar shows the symbol in the place of the word; the words "Answer ready" come beside it, and the horizon line stays under it. The head of the panel shows the portrait, the name José and, under it, the model that answers.
   Search, Help, Menu Bar settings and the actions that ask her wear the symbol in the place of the light bulb. Her page in Help shows the portrait and has a button that opens her panel.
   **Two grounds, by the place** (Q-192, chosen by the owner among four). Small, among controls, she stands on **ndop**, the indigo cloth of the Grassfields, on the tile of the app icons: the head of the panel. Where she has a page to herself, **nothing is
   behind her**: her pane in Settings and her page in Help. The size decides (`jose.portraitLargeSize`), so the two never meet at the same size.
3. **A pane of her own in Settings**, after Search, with the portrait at its head: the model, what she may look through, the services, the voice, the bar. The keys of `grassfield.json` keep their names: nobody's settings move.
4. **"She"**, in the interface, the documents and the code.
5. **A dedication**, two short sentences, at the end of her pane and in About Grassfield: "José bears the name of a mother. Her face is drawn in her memory."
6. **She moves when something happens** (Q-192), and at no other time. She looks up and smiles when she comes into view, leans her head while she listens, looks to one side and to the other while an answer is awaited, nods when it is there. Then she is
   still: no breath, no blink at rest, no timer, no frame drawn (P1). Under Reduce Motion she does not move at all. A gesture is never the only sign of anything: the word and the horizon line say the same, before it.
7. **What does not change.** A face is not a character. José never speaks in the first person and has no mood: she does not look sorry for an error nor pleased with herself, and a refusal or a failure moves nothing. That a text
   leaves the computer stays written (Q-193: the model is named in Settings alone). She lives in the menu bar, not in the Dock (Q-181). Nothing new is read, kept or sent.

## Chosen by delegation

| Question | Choice | Why |
|---|---|---|
| Who draws the portrait's files | `branding/jose/build.py`, which computes the outlines and writes the layers; `--check` compares them | Qt's SVG reader has no clip-path. A layer edited by hand would drift from the others |
| How she moves | Pictures in layers, with one frame, that `JosePortrait` turns and slides; the poses are a list in `JoseGestures.js` | No video, no animation library, no new dependency. A layer that turns is not drawn again: the graphics card has it |
| The signs of the ndop | Drawn for Grassfield: lozenges, a sun, a flower, parted by stitches. Copied from no piece of cloth | Some of the signs of the real cloths belong to a chiefdom or a family. The word is the cloth's own name, used in the documents and in no visible string |
| The colours of the portrait | In the drawing, not in the tokens | They are a picture's, like those of the app icons and of the wallpaper; no control takes them |
| Light and dark | The cloth is the same in both. Without a ground, her hair is a lighter brown in the dark appearance | The pink of the scarf and the hoops stand out on the indigo; black hair melts into a dark window |
| Which place gets which ground | The cloth where she is small, nothing where she is large | At 44 px without a tile she looks smaller than the controls beside her, and her hair is lost. At 104 px the cloth is a second picture beside the heading |
| The smallest portrait | 32 px (`jose.portraitMinSize`), the symbol under it | The eyes and the mouth close up |
| 16 px | A drawing of its own (`branding/glyphs/drawings/small.txt`): the knot in one piece, the earrings solid | At 1x the hoop's hole and the fold are less than a pixel |
| A screen reader | The portrait beside the name is ignored; the bar's item says "José" and the state | The name is there already, and nobody needs it twice |
| The portrait in the assistant's answers, as an avatar beside each | No | One face at the head of the panel is an identity; one beside each answer is a chat application |
| The voice that reads an answer | A woman's, asked of speech-dispatcher (`-t female1`) in the language of the answer | "She" with a man's voice is somebody else; a synthesiser that has none keeps its own |

## Rejected

- **An app icon in the Dock**: Q-181 stands, and José is a part of the system.
- **A voice chosen to resemble a person**: the voice is one of this computer's, a woman's, and nothing suggests that it is somebody.
- **Two hills behind her**, sage in the light and green in the dark: the first version, which the owner did not like. A plain colour, pink or the brand's: seen beside the cloth, it said nothing.
- **Motion at rest** (a breath, a blink now and then): it draws for nobody, all day long (P1), and it is somebody waiting.
- **A face that shows an emotion** (sorry, doubtful, proud): an emotion that is not there.
- **A mouth that moves while an answer is read aloud**: the voice is the computer's, and the mouth would say it is hers.
