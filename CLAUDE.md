# Grassfield — working rules

For everyone who builds Grassfield: maintainers, contributors and agents. Read it before the first change; it is short on
purpose. Copy it as `AGENTS.md` for tools that read that name.

Grassfield is a desktop session for Omarchy 4: Hyprland 0.56.x/0.57.x with a Lua config, one Quickshell 0.3.x shell, Qt 6
Quick apps, an optional compositor plugin. Version 1.0.0-rc24 (the direction change, lots 0 to 7, the UI audit remediation, the December finish campaign, the two usage audits of December, lots 8 to 12: ADR-0079, lot 13, Ask, Say and Act: ADR-0094, and lot 14, José: ADR-0123). The public 1.0 is an image, Grassfield OS, built on Omarchy (Q-201, lot 15: ADR-0133); it waits for that image and for gate D1b.

## 1. What decides

In this order:
1. **`docs/cahier-des-charges.md`** (French, v2.0): the product rules, numbered R-x.y. It wins over everything below.
2. **ADR-0068**: the direction change and what it supersedes.
3. **`docs/design-system.md`**: every visual value and component, and **`ui/tokens/tokens.json`**: the values themselves.
4. `docs/specs/<module>.md` and the other ADRs: behaviour, security, architecture.
5. The mockups (canvas "Grassfield — interfaces complètes", the film): illustrations. When a mockup and a token disagree,
   the token wins.

If two of these disagree, do not pick silently: fix the lower one in the same pull request and say why, or ask.

## 2. The direction rule

**Familiar in habits, distinct in form.** Keep the macOS habits (global menu bar, floating Dock centred at the bottom,
controls at the top left, Super as ⌘, keyboard search, Space to preview, floating-first windows). Make every form
Grassfield's own.

- The old rule "closest to macOS 27" is **abolished**. Never justify a value, a layout or a behaviour by "as macOS does",
  in code, comments, token sources or pull requests.
- When a decision is yours to take: *the closest to the cahier des charges; where it is silent, the most Grassfield option
  that keeps the macOS habit.* Write the choice and its rule in the pull request.
- Test every design choice with one question: *familiar in the habit, different in the form?* If not, do not ship it.

## 3. Never

- An Apple asset, font, symbol, sound, wallpaper, icon or artwork, traced or copied; SF Pro, SF Symbols or a clone. One exception, by
  owner decision (Q-154, ADR-0109): the third-party icon theme `grassfield-icons` ships as its authors made it (ADR-0017). It is no
  precedent for anything drawn here.
- An Apple product name for something of Grassfield's, in a visible string or in a new identifier (`tests/ci/ui_names.py`).
  Someone else's device or service keeps its real name in a sentence about it (iPhone, WhatsApp; R-4.8.6). Use the words of
  `docs/design-system.md` section 13 (Regard, Afficher la fiche, Le Fil, Silence, Plateaux…).
- Traffic lights (three coloured dots), a Genie minimize, Dock magnification (not even as an option), a launch bounce, an
  attention hop, a "poof", fanned stacks, a running dot.
- Refraction, lensing or specular rims. The only translucent material is Highland Mist.
- The heading roles (page titles, the clock) in running text, menus, controls or the menu bar; another typeface than Grassfield Sans (Inter
  only for a character it does not have).
- A font file or a symbol's SVG edited by hand: they are written by `branding/type/build.sh` and `branding/glyphs/build.py`.
- A literal colour, size, radius, duration, opacity or font in QML or C++ (`just check-literals`). A token without a
  followable `source`, or a source that cites a macOS measurement.
- Information carried by colour alone.
- A change to `shell/security/`, the prompter, the update helper, polkit rules, the install script, the image's installer, signing, or the typeface
  and the symbols (`ui/Grassfield/Ui/fonts/`, `branding/type/`, `branding/glyphs/`, `branding/icons/symbolic/`: the lock and the
  password prompts draw them) without flagging it for the dedicated security review (R12).
- Running the shell or the plugin against your real session while developing. Use the nested session (`just nested-up`).

## 4. Always

- **Tokens.** Every value comes from `ui/tokens/tokens.json` through `Grassfield.Ui`. A new token names its source: the
  cahier rule and `docs/design-system.md`, or an ADR (`[ref: docs/cahier-des-charges.md; docs/design-system.md; ADR-0068]`).
  Regenerate with `python3 ui/tools/gen-tokens.py`.
- **Colour gates.** A new colour passes D1a (CIE76 ΔE ≥ 9 from the reference list, ≥ 20 for identity colours) and A2
  (4.5:1 text, 3:1 glyphs, on every Mist level). Use the nudge method of `docs/design-system.md` section 2.4.
- **Highland Mist** for every translucent surface, by class (`mist.class*`), with its three levels and Increase Contrast.
- **The horizon line**: the Dock's line indicators. No window wears a line along its top (owner decision Q-44).
- **Motion** from `motion.*` with its Reduce Motion form (a fade of at most 100 ms) written in the same change.
- **Keyboard and screen reader**: visible focus ring (3 px outside, keyboard only), every control named.
- **Strings**: `qsTr()` / `tr()`, English source, French complete (`just i18n-update`). Check layouts with French (+30 %)
  and at 1366 × 768.
- **Specs move with the code.** A behaviour change updates `docs/specs/<module>.md` in the same pull request.
- **Privacy moves with the code.** What sends or keeps something new updates `PRIVACY.md` and `PRIVACY.fr.md` in the same pull request
  (`docs/specs/privacy.md`).

## 5. How work is done

- **One pull request per lot or per focused change.** Lots 0 to 15 are in the cahier, section 12. Do not mix lots.
- **No new feature before the public 1.0** (owner decision Q-163), lot 14 (José) excepted (Q-180, Q-194: José at work, ADR-0127; `docs/release/jose-plan.md`) and lot 15 (the image: Q-201, `docs/release/image-plan.md`): fix, measure, test, document or remove. The order of work and what
  proves each step are in `docs/release/1.0-plan.md`; an idea is noted there for after the 1.0.
- **Before code**, for anything that crosses modules, adds a dependency, a service, a language or a top-level directory:
  an ADR in `docs/decisions/` (next free number after the last file there).
- **Run before opening the pull request**: `just check-quick` (or `just check` when `compositor/` changed), `just test`,
  and for any visible change `just shot NAME` in light and dark, at 1x and 1.25.
- **The pull request cites the rules it applies** ("R-4.1.3, R-5.2") and lists the checks and scenarios you ran. Visible
  changes attach their captures.
- **Commits**: Conventional Commits, English, no trailing period (`feat(dock): …`). Code, comments, specs, ADRs and commit
  messages are in English; the cahier des charges stays in French.
- **Verify, do not recall.** Check a Hyprland option, a Quickshell API or a Qt behaviour against the installed version
  (`/usr/lib/qt6/qml/Quickshell/**/*.qmltypes`, `/usr/include/hyprland`). Say "not verified" when you could not run
  something; never report a check you did not run.
- **Tests**: a new test file goes in `tests/inventory.json`. Tests that pin a value retired by the direction change are
  updated in the lot that retires it (list in `docs/design-system.md` section 14), never deleted to make a build pass.
- **Run mode**: a process is a development process only when `GRASSFIELD_DEV=1` and `GRASSFIELD_SESSION` is not `1`
  (ADR-0019). Talk to the nested compositor only through `scripts/nestctl`.

## 6. Gates

| Gate | Threshold | Tool |
|---|---|---|
| D1a | every chromatic token ΔE ≥ 9; identity ≥ 20; no source citing macOS | `test_contrast_tokens.py`, provenance test (lot 1) |
| D1b | 7 of 8 people say "not a Mac" in 3 s; 6 of 8 recognise Grassfield in 5 s | protocol in `docs/testing/`, first run at the end of lot 3 |
| D1c | legal review on the new direction | closed by the owner on 2026-12-27 without a lawyer (Q-155, ADR-0109) |
| A2 | 4.5:1 text, 3:1 glyphs and rings | `just check-contrast` |
| P1, P2, P3 | idle CPU, memory, frames on time ≥ 95 % | `just gate-*` (`docs/testing/gates.md`) |
| P5 | from the shell's launch to usable: 4 s on mains, 6 s on battery in Low Power Mode (Q-166, ADR-0006) | `just gate-startup` |
| A click | 95 % of the openings of Apps and of Search within 300 ms, on mains and on battery (Q-166) | `just gate-ten-minutes` |
| C1, Q1, Q3 | soak, zero lint warnings, coverage ≥ 70 % | `docs/testing/gates.md` |
| Image | installed on Intel, AMD and NVIDIA computers, one beside Windows, no data lost; three people who never installed Linux succeed alone (Q-201) | `docs/release/image-plan.md` § 5 |
| R12 | security review | `shell/security/` and the other flagged paths |

The public 1.0 ships only with lots 0 to 15 merged and D1a, D1b, D1c and every existing gate passing. A slice of lot 13 or 14
that misses its threshold or its security review is left out instead of holding the release (Q-82, ADR-0094). Three parts of José are on
below their threshold by owner decision (Q-187); their security review was made by agents other
than the author, not by a person (2026-12-31).

## 7. Definition of done

A change is done when: it applies the cahier's rules it cites; every value is a token with a source; light, dark,
Increase Contrast, Reduce Motion, Reduce Transparency, French and 1366 × 768 were looked at; `just check` and `just test`
pass; the spec is updated; the captures are attached; it meets the finish standard of `docs/design-system.md` section 16
(or its gap is written there); and nothing in it would make someone say "that's a Mac".

## 8. Replacement for `CONTRIBUTING.md` › "Design rules" (lot 0)

> **Design rules.** They come from the cahier des charges (`docs/cahier-des-charges.md`), ADR-0068 and the design system
> (`docs/design-system.md`), and are partly enforced by `just check`.
> - **Familiar in habits, distinct in form.** Keep the macOS habits; make every form Grassfield's own. "As macOS does" is not
>   a reason. When a screen has no precedent here, follow the cahier and the design system.
> - **Tokens only**, each with a source that cites a Grassfield decision. `just check-literals` fails on a literal.
> - **Highland Mist** is the only translucent material. Blur is real (the compositor's effect or layer rules).
> - **No Apple assets, no Apple names for what is Grassfield's** (`tests/ci/ui_names.py`, ADR-0003, cahier R-4.8.6).
> - **Every visible string is translatable**; English is the source, French the first translation.
> - **Accessibility and motion**: Reduce Motion, Increase Contrast and Reduce Transparency honoured; contrast roles tested
>   (`just check-contrast`); colour gates D1a and A2.
> - **No new service, dependency, language or directory** without a need in the current work and, if it crosses modules,
>   an ADR.
