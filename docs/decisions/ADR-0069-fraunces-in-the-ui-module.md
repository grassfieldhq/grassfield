# ADR-0069: Fraunces ships inside the Grassfield.Ui module

Status: Accepted (lot 1 of ADR-0068, 2026-12-02) · Date: 2026-12-02 · Decider: owner (the request of 2026-12-02 to finish the
direction change, which leaves the packaging choice of ADR-0068 "Not verified, open questions" to the integrator) · Number: 0069
(the next free number: `docs/decisions/` ends at ADR-0068)

## Context
The cahier des charges makes Fraunces the heading face (R-5.3.2, decision Q-2, Q-9) and asks lot 1 to integrate and package it
(R-5.3.3, § 12 lot 1). The lot 1 checks are recorded in ADR-0068 ("Not verified, open questions"): Fraunces is not in the Omarchy
stable repositories nor in Arch's; it is SIL OFL 1.1 **without** a Reserved Font Name; the variable file has the axes opsz 9–144,
wght 100–900, SOFT and WONK; its French coverage is complete except U+202F (narrow no-break space, which falls back to the
text face); it has no `tnum` feature, so the clock needs fixed-width digits from its component (R-5.3.4). Two ways were open:
vendor the file in this repository, or download a pinned file in the PKGBUILD.

Only Grassfield's own QML draws Fraunces: headings of Settings, the Store, About Grassfield, Quoi de neuf, the first run and the
lock clock (R-5.3.2). No GTK, web or third-party surface needs it, and the cahier forbids it everywhere else.

## Decision
1. **The file ships inside the Grassfield.Ui module**: `ui/Grassfield/Ui/fonts/Fraunces-VF.ttf`, the google/fonts file
   `ofl/fraunces/Fraunces[SOFT,WONK,opsz,wght].ttf` at commit d6d38578, unmodified (renamed only: the brackets and commas of the
   upstream name are awkward in a URL), sha256 `177ff6c0f14e5550a3c624247cd1189611d4eb65d000b14944c63d967958abbb`, with its
   licence beside it (`fonts/OFL.txt`). The package already copies the whole module (`/usr/lib/qt6/qml/Grassfield/Ui/`), so it
   installs with no new packaging step, no new dependency and no system-wide font. `THIRD_PARTY.md` § 4 records it.
2. **One loader**: the `HeadingFont` singleton loads the file with a `FontLoader` in every process that imports the module (the
   shell, the security host and each app), and gives the axes from the tokens (`typography.headingWeight`, `headingSoft`,
   `headingWonk`, the optical size following the size within `headingOpticalMin`..`headingOpticalMax`). Qt 6.12's QML `font`
   has `variableAxes`.
3. **One user**: the `Heading` component (roles large 44, page 34, small 26, from the tokens, Text Size applied, density never).
   The surfaces move to it with their lots (Settings and the Store in lot 4, the Apps panel in lot 5, Quoi de neuf and the lock
   clock in lot 6). The clock's fixed-width digits are the clock component's job (lot 6), since the font has no `tnum`.
4. **Fontconfig is not touched**: Fraunces is not offered to other toolkits; nothing aliases to it.

## Consequences
- 360 KB more in the repository and in the package; no download at build time, so offline builds and the rc-toolkit gate keep
  working.
- A newer Fraunces is a deliberate change: replace the file, update the hash here and in `THIRD_PARTY.md`.
- The OFL allows bundling with software and renaming the file (no Reserved Font Name); the licence travels with the file.
- Tests: `tests/unit/tst_heading.qml` (the font loads from the module, roles, axes, Text Size, accessibility).

## Alternatives
- **A pinned download in the PKGBUILD**: keeps the repository smaller, but makes builds depend on the network and on a URL that
  can move, and dev sessions and tests would need their own copy anyway.
- **A system-wide install under `/usr/share/fonts`**: exposes the face to every toolkit, which the cahier does not ask for and
  which invites its use in running text.
