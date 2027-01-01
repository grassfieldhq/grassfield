# D1c: the legal review packet for the direction change

Gate D1c of the cahier des charges (§ 11) is a legal review of the new direction before any public release
(docs/testing/d1-protocol.md, "D1c: legal review"). This file gathers what the reviewer needs. It draws no legal
conclusion: the review does.

**Closed on 2026-12-27.** The owner closed D1c without a lawyer's opinion, after a preparatory review made with an AI assistant (ADR-0109; cahier des
charges, Q-152 to Q-160). What follows is kept for the day a reviewer is consulted. What that review added is in "Points added on 2026-12-27".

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
5. **The forms that differ** (annex A of the cahier, and what lots 1 to 6 built): the mark "Horizon" (two hills over the
   horizon line, `branding/icons/symbolic/grassfield-logo-full.svg`; **open**, see the first point below); the
   capsule instead of three coloured dots; the fold instead of a genie; the Dock's Horizon line and Mist shelf, line
   indicators, veil and pulsing attention instead of magnification, bounce, puff, fanned stacks and a dot; Highland Mist
   (vegetal tint, fixed grain, dew rim, matt edge) instead of glass; Grassfield Sans, its own typeface, for every text; palette v2 (Vert Grassfield
   `#27723F`, Vert lumière `#52AE71`, Forêt, Terre) with vegetal grounds; Grassfield Glyphs, its own symbols; the Grassfield
   lexicon; Plateaus on tiers instead of a side strip; named desktops.
6. **What is never shipped** (CLAUDE.md "Never", `tests/ci/ui_names.py`, ADR-0003): no Apple asset, font, symbol, sound,
   wallpaper or artwork; no SF Pro or SF Symbols, nor a clone; no Apple product name in a visible string or a new
   identifier; no font alias carrying an Apple font name (R-4.6.2, `tests/shell/fontconfig_session.sh`).

## Points the review should look at
- **The mark "Horizon": open.** The owner takes it into this version and on the website (owner decision Q-141, 2026-12-26) before
  this review; that decision clears nothing. It replaces "Deux reliefs" of 2026-10-31, so nothing said about the former drawing
  holds for this one. To look at: a trademark search for this figure (two hills above a line, alone and beside the name), and
  who holds the rights on a drawing computed by a script that an AI assistant wrote, from a direction the owner chose
  (`branding/LICENSES.md`). The drawing: `branding/icons/symbolic/grassfield-logo-full.svg` and its 16-24 px version
  `grassfield-logo.svg`, written by `branding/brandkit-proposal/build-horizon.py`; the lockups with the name in Grassfield Sans are in
  `branding/brandkit-proposal/assets/`. It is shown in the menu bar, About, Software Update, the boot screen and the website.
- **The radii** follow macOS 27 by an owner decision (Q-11): the only values kept from a measurement on purpose.
- **The Overview's layout** is kept (Q-13); D1b reopens it if it fails.
- **Omarchy's own fontconfig** (`50-omarchy.conf`, package `omarchy-settings`) maps `-apple-system` and
  `BlinkMacSystemFont` to Liberation Sans; Grassfield's session no longer names them (ADR-0003 amendment of 2026-12-02).
- **Grassfield Sans and Grassfield Glyphs** (owner decisions Q-176, Q-177; ADR-0121, ADR-0122, 2026-12-30): a typeface and a set of symbols drawn for
  Grassfield by programs that an AI assistant wrote, from the owner's directions (`branding/type/`, `branding/glyphs/`). No outline comes from another font or set.
  To look at: who holds the rights on them, the name "Grassfield Sans" beside other fonts' names, the licences (OFL 1.1 and CC-BY-SA-4.0, confirmed by
  the owner on 2026-12-31), and a likeness that a type designer would see. No designer outside the project has reviewed them.
- **Screenshot's "pixelate" glyph** (`apps/screenshot/qml/icons/pixelate.svg`) is a checkerboard of five squares that
  can recall the ⌘ symbol at small sizes (flagged in lot 4; not traced from anything).
- **The Mist shelf form of the Dock**, closer to a shelf Dock: its D1b result comes here.
- **Custom layouts** (addendum, once lot 8 is built; ADR-0079, owner decision Q-74): the Layout Strip, the zones shown during a drag and the
  Layout Editor. The habit exists in Windows; the forms are Grassfield's (`docs/design-system.md` section 12.24). A likeness to
  Windows' own is the question to ask here.
- **Messages** (`apps/messages`, ADR-0103 lot C6, 2026-12-26): a phone's SMS in a window. The name is the ordinary word, which several systems give to such an app, one of Apple's
  included; the symbol (`message.svg`, two offset plates) is drawn here and is not a speech bubble. The owner keeps the name (Q-135); the review sees it.
- **Phone** (`apps/phone`, ADR-0112, 2026-12-30): a field, a keypad and Call. The name is the ordinary word for it, as Messages is, and one of Apple's apps has it too; the French is *Téléphone*.
- **Passwords** (`apps/passwords`, ADR-0114, 2026-12-30): a list of the passwords kept in the Vault and the one chosen beside it. The name is the ordinary word for them, and one of Apple's apps has it too; the French is *Mots de passe*. The icon (a key over a field with four dots) is drawn here. The files it reads are named by the browser that wrote them (Chrome, Firefox, Bitwarden) in its documents only.
  The keypad is Grassfield's own: capsule keys without letters under the digits, "+" and Delete at its foot, no round key and no green disc; the icon is a plate of keys over the horizon line, not a receiver.
- **Other makers' names in sentences** (Q-136, cahier R-4.8.6, 2026-12-26): Settings › Connect says "iPhone", "Android" and "KDE Connect" of a person's own devices and apps, and "SMS and iMessage" of what an iPhone gives; a notification's button says "Reply in WhatsApp Web" or "Reply in Messenger" and opens that maker's page (lot C7). Words
  only: no logo, no icon of theirs, never the name of a feature or an app of Grassfield.
- **Token sources**: the count of tokens whose source still cites a macOS measurement only goes down
  (`REFERENCE_CITING_MAX` in `tests/visual/test_token_provenance.py`); the remaining ones are listed by that test.
- **Claude with a subscription, from Search** (ADR-0094 D-8, owner decisions Q-77 to Q-79): may Grassfield's Search run the
  person's own, unmodified Claude Code (`claude -p`), signed in with their own subscription, and show the answer? Anthropic's
  terms (https://code.claude.com/docs/en/legal-and-compliance, read 2026-12-26) forbid third-party developers to "route
  requests through Free, Pro, Max, or Ultra plan credentials on behalf of their users", and say this does not stop a person
  from signing in "to the unmodified Claude Code binary with their own Claude subscription". The owner
  decided on 2026-12-26 (Q-140) that this row of Search, off by default, is merged without waiting for the answer; the question stays
  open, and a no takes the row out by a later change. An API key instead of a subscription is asked too.
- **The same question for OpenAI's Codex** signed in with a ChatGPT plan (`codex exec`). OpenAI's pages were read in extracts
  only: the reviewer needs their full text.
- **The names of other companies' products** in Settings ("Claude", "Codex", "Ollama"; no longer in Search nor in José's panel, Q-193):
  Anthropic does not allow "Claude Code" as a product or feature name; the feature is called Ask.

## Points added on 2026-12-27
- **The icon theme** (`grassfield-icons`, Q-154): MacTahoe's drawings resemble Apple's icons for the same kinds of app; Pebble has no licence file at
  its pin. Kept as published.
- **The names** (Q-156): no official register was searched. Seen on the web: "Grassfeld", a personal finance app of a company in Rotterdam;
  "Sanaga Technology", a software services company in Texas; `grassland`, a package of the npm registry that installs no command.
- **The password service for KIO** (Q-158): `bridges/prompter/src/KioServer.cpp` and `KioAuth.cpp` were written with KIO's `kpasswdserver.cpp`
  (GPL-2.0-only) as the reference (`THIRD_PARTY.md`, section 2). The question is whether they are a work derived from it.
- **Agent Usage** (Q-157): Grassfield starts Omarchy's updater, which reads the sign-ins of the AI tools on the computer and asks each service for the
  limits of its plan, some through addresses that the services do not document. Off by default. `PRIVACY.md` says it; the line under its
  switch does not.
- **The pictures of NASA** (Q-157): asked for with the shared demonstration key, which NASA describes as a way to try its services; many of these
  pictures belong to their authors and are shown with their credit.
- **Claude and Codex, the terms read again**: Anthropic's page also lets a product run the unmodified Claude Code when it accepts the
  Commercial Terms and each person signs in with their own credentials. No page of OpenAI was found on `codex exec` started by another
  program. A letter to each company asks for a written answer.

## Status
The release candidate is 1.0.0-rc24: rc10 (lots 0 to 7, PR #56, with the independent R12 security review), rc11
(Grassfield's own login screen on greetd for Omarchy 4.6, ADR-0071, PR #59, R12 reviewed), rc12 (window controls for
Chromium and Google Chrome on Omarchy 4.6, PR #61, and a Software Update that never spins without end, PR #62, R12
reviewed), rc13 (the UI audit remediation with the owner's decisions Q-20 to Q-42, PR #64, R12 reviewed), rc14 (the owner's rc13
fixes, PR #66, and the December finish campaign, PR #92, decisions Q-43 to Q-58, its lock changes R12 reviewed), rc15 (the usage
audit of 24 December, decisions Q-61 to Q-65 and Q-83, R12 reviewed; Sanaga and Notes no longer draw three coloured dots nor a look of their own; never
published), rc16 (the audit of 25 December, decisions Q-84 to Q-127; the Files, Terminal, Connect, Backups and layouts work; Search's Ask and the
two rows above; the mark "Horizon", decision Q-141, whose trademark search is still open), rc17 (a computer in Low Power Mode, decision Q-164: nothing drawn or sent differently), rc18 (repairs only: nothing drawn or sent differently), rc19 (repairs only: no new icon, picture or sending; both privacy texts name more fully what a paired device receives), rc20 (a page sent to the phone, decision Q-167, and a call placed with it, decision Q-168: both leave only when asked, to a paired device, and both privacy texts say so; one new drawing, a handset, made here), rc21 (what a closed lid does, decision Q-170, the app Phone, decision Q-171, and the charging power, decision Q-173: nothing new is sent or kept; one new icon, Phone's, made here; and what decision Q-174 brought, whose
sendings both privacy texts describe), rc22 (José, the system's AI, decisions Q-178 to Q-187, ADR-0123: a question goes to a model of this computer, or to the person's own account at a service once they turned it on, and a
service gets a text of theirs only after it was shown whole; the one-time codes of Passwords, decision Q-175, ADR-0125: nothing is sent; both privacy texts say so), rc23 (repairs only: nothing drawn or sent differently), and rc24 (the drop of the windows and of the capsule, joined windows, decisions Q-190 and Q-191, ADR-0126: Mist drawn by Grassfield, nothing sent). The release
candidates go to the beta channel unannounced (owner decision, 2026-12-08); this review still gates the public 1.0 and any
announcement. Their notes are the `1.0.0-rc10` to `1.0.0-rc24` sections of `CHANGELOG.md`;
`docs/release/1.0.0-rc24-notes.md` lists the steps. Owner decision Q-20 (2026-12-10) keeps the MacTahoe icon theme as the
default layer for third-party apps and carries its risk to this review: `grassfield-icons` composes it as ADR-0017's
amendment of 2026-10-23 describes (the Apple-logo files replaced, `packaging/arch/icons-apple-logos.txt`), and
`docs/legal/licenses-audit.md` lists its licence. Owner decision Q-55 (2026-12-12) adds the empty-state illustrations, small
Highlands scenes (`ui/Grassfield/Ui/Artwork.js`, the `GrassfieldArtwork` family): each drawing passes this review. Not started: it needs a reviewer and the D1b reports. Prepared on
2026-12-02 with lots 1 to 6 and brought up to date on 2026-12-13; the mark, on 2026-12-26.
