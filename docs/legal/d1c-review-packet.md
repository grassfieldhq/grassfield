# D1c: the legal review packet for the direction change

Gate D1c of the cahier des charges (§ 11) is a legal review of the new direction before any public release
(docs/testing/d1-protocol.md, "D1c: legal review"). This file gathers what the reviewer needs. It draws no legal
conclusion: the review does.

## What the reviewer receives
1. **The rules**: `docs/cahier-des-charges.md` (French, v2.0: § 1 identity, § 4 components, § 5 design language, § 11
   success criteria, § 13 owner decisions, annex A old rule → new rule), ADR-0068 (the direction change and what it
   supersedes), `docs/design-system.md` (every value and component; section 13, the words; section 14, what each lot
   changed and what is open).
2. **D1a** (automatic, colours and provenance): the run report in `docs/testing/runs/` (`<UTC stamp>-d1a.md`), made with
   `scripts/dev/d1a-scan` and `tests/visual/test_contrast_tokens.py`, `tests/visual/test_token_provenance.py` on the
   commit under review.
3. **D1b** (people, blind): the run reports of both Dock forms, `docs/testing/runs/<UTC stamp>-d1b.md`. The Mist shelf
   form is closer to the habit of a shelf Dock; the cahier asks that its result reach this review even though D1b is
   judged on the default form (the Horizon line).
4. **The habits kept on purpose** (cahier § 1, R-0.2, CLAUDE.md "The direction rule"): a global menu bar, a floating Dock
   centred at the bottom, window controls at the top left by default, Super as the command key with ⌘ symbols on a Mac
   keyboard, keyboard search, Space to preview, floating-first windows, an Overview whose layout is kept (owner decision
   Q-13), app icons on a rounded-square tile (Q-12), the radii of macOS 27 (Q-11, R-4.5.1).
5. **The forms that differ** (annex A of the cahier, and what lots 1 to 6 built): the capsule instead of three coloured
   dots; the horizon line of the active window; the fold instead of a genie; the Dock's Horizon line and Mist shelf, line
   indicators, veil and pulsing attention instead of magnification, bounce, puff, fanned stacks and a dot; Highland Mist
   (vegetal tint, fixed grain, dew rim, matt edge) instead of glass; Fraunces for headings; palette v2 (Vert Grassfield
   `#27723F`, Vert lumière `#52AE71`, Forêt, Terre) with vegetal grounds; symbols on a 24-unit grid; the Grassfield
   lexicon; Plateaus on tiers instead of a side strip; named desktops.
6. **What is never shipped** (CLAUDE.md "Never", `tests/ci/ui_names.py`, ADR-0003): no Apple asset, font, symbol, sound,
   wallpaper or artwork; no SF Pro or SF Symbols, nor a clone; no Apple product name in a visible string or a new
   identifier; no font alias carrying an Apple font name (R-4.6.2, `tests/shell/fontconfig_session.sh`).

## Points the review should look at
- **The radii** follow macOS 27 by an owner decision (Q-11): the only values kept from a measurement on purpose.
- **The Overview's layout** is kept (Q-13); D1b reopens it if it fails.
- **Omarchy's own fontconfig** (`50-omarchy.conf`, package `omarchy-settings`) maps `-apple-system` and
  `BlinkMacSystemFont` to Liberation Sans; Grassfield's session no longer names them (ADR-0003 amendment of 2026-12-02).
- **Screenshot's "pixelate" glyph** (`apps/screenshot/qml/icons/pixelate.svg`) is a checkerboard of five squares that
  can recall the ⌘ symbol at small sizes (flagged in lot 4; not traced from anything).
- **The Mist shelf form of the Dock**, closer to a shelf Dock: its D1b result comes here.
- **Token sources**: the count of tokens whose source still cites a macOS measurement only goes down
  (`REFERENCE_CITING_MAX` in `tests/visual/test_token_provenance.py`); the remaining ones are listed by that test.
- **Claude with a subscription, from Search** (ADR-0078 D-8, owner decisions Q-60 to Q-62): may Grassfield's Search run the
  person's own, unmodified Claude Code (`claude -p`), signed in with their own subscription, and show the answer? Anthropic's
  terms (https://code.claude.com/docs/en/legal-and-compliance, read 2026-12-26) forbid third-party developers to "route
  requests through Free, Pro, Max, or Ultra plan credentials on behalf of their users", and say this does not stop a person
  from signing in "to the unmodified Claude Code binary with their own Claude subscription". That row of Search does not ship
  before the answer. An API key instead of a subscription is asked too.
- **The same question for OpenAI's Codex** signed in with a ChatGPT plan (`codex exec`). OpenAI's pages were read in extracts
  only: the reviewer needs their full text.
- **The names of other companies' products** in Settings and on the row ("Claude", "Codex", "Ollama", "Sent to Anthropic"):
  Anthropic does not allow "Claude Code" as a product or feature name; the feature is called Ask.

## Status
The release candidate is 1.0.0-rc14: rc10 (lots 0 to 7, PR #56, with the independent R12 security review), rc11
(Grassfield's own login screen on greetd for Omarchy 4.6, ADR-0071, PR #59, R12 reviewed), rc12 (window controls for
Chromium and Google Chrome on Omarchy 4.6, PR #61, and a Software Update that never spins without end, PR #62, R12
reviewed), rc13 (the UI audit remediation with the owner's decisions Q-20 to Q-42, PR #64, R12 reviewed), and rc14 (the owner's rc13
fixes, PR #66, and the December finish campaign, PR #92, decisions Q-43 to Q-58, its lock changes R12 reviewed). The release
candidates go to the beta channel unannounced (owner decision, 2026-12-08); this review still gates the public 1.0 and any
announcement. Their notes are the `1.0.0-rc10` to `1.0.0-rc14` sections of `CHANGELOG.md`;
`docs/release/1.0.0-rc14-notes.md` lists the steps. Owner decision Q-20 (2026-12-10) keeps the MacTahoe icon theme as the
default layer for third-party apps and carries its risk to this review: `grassfield-icons` composes it as ADR-0017's
amendment of 2026-10-23 describes (the Apple-logo files replaced, `packaging/arch/icons-apple-logos.txt`), and
`docs/legal/licenses-audit.md` lists its licence. Owner decision Q-55 (2026-12-12) adds the empty-state illustrations, small
Highlands scenes (`ui/Grassfield/Ui/Artwork.js`, the `GrassfieldArtwork` family): each drawing passes this review. Not started: it needs a reviewer and the D1b reports. Prepared on
2026-12-02 with lots 1 to 6 and brought up to date on 2026-12-13.
