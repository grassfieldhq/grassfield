## What and why

<!-- One change per pull request: one lot of the cahier des charges (§ 12) or one focused change. Do not mix lots.
     Link the issue (Fixes #...) and the spec or ADR it follows. -->

## Rules applied

<!-- The cahier des charges' rules this change applies (docs/cahier-des-charges.md), for example "R-4.1.3, R-5.2".
     A design decision the cahier leaves open: the choice and its rule ("the closest to the cahier; where it is silent,
     the most Grassfield option that keeps the macOS habit"). "As macOS does" is not a reason. -->

- Lot:
- Rules:

## Checks run

<!-- Paste the result lines, or say what you could not run and why ("not verified"). Never report a check you did not run. -->

- [ ] `just check-quick` (or `just check` if `compositor/` changed)
- [ ] `just test`
- [ ] Nested or visual tests that this change touches (name them):
- [ ] New test files are listed in `tests/inventory.json`
- [ ] Visible strings use `qsTr()` / `tr()`; `just i18n-update` run and the French complete if strings changed
- [ ] The spec of the module (`docs/specs/<module>.md`) moves with a behaviour change
- [ ] Commits follow Conventional Commits

## Captures (user-interface changes)

<!-- `just shot NAME`, before and after, at scale 1.25 and at scale 1, in light and in dark: four pairs (cahier R-0.3).
     Say "no UI change" if none. -->

| | Light | Dark |
|---|---|---|
| Scale 1.25 | | |
| Scale 1 | | |

Also looked at: [ ] Increase Contrast · [ ] Reduce Motion · [ ] Reduce Transparency · [ ] French (+30 %) · [ ] 1366 × 768

## Design rules (CLAUDE.md, docs/design-system.md)

- [ ] Familiar in the habit, different in the form (R-0.4); nothing here would make someone say "that's a Mac"
- [ ] Tokens only: no literal radius, size, opacity, duration or colour in QML or C++; every new or changed token names a
      Grassfield source, never a macOS measurement (R-5.1.2)
- [ ] A new colour passes D1a (ΔE ≥ 9, identity ≥ 20) and A2 (4.5:1 text, 3:1 glyphs, on every Mist level)
- [ ] Highland Mist is the only translucent material; no refraction, lensing or specular rim
- [ ] Every motion has its Reduce Motion form (a fade of at most 100 ms) in this pull request
- [ ] No information by colour alone; visible keyboard focus; every control named
- [ ] No Apple asset and no Apple name in a visible string or a new identifier
- [ ] No new service, dependency or directory (or an ADR is included and a maintainer agreed)

## Security modules

- [ ] This pull request touches `shell/security/`, the prompter, the update helper, polkit policy or rules, the install script or
      package signing. **If checked, say so in the title: it needs the extra review described in CONTRIBUTING.md (R12).**
