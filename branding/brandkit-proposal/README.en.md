# Grassfield — proposed brand kit

English translation of [README.md](README.md), the owner's French text, which remains the reference.

**Status: identity under validation.** Since 13 December 2026 the symbol is "Horizon", which the owner chose after three rounds of sketches (`branding/concepts/grassfield-horizon-v7/`); it replaces "Deux reliefs" of 31 October, whose directions are kept as provenance. It is a vector drawing made of filled shapes, computed by `branding/brandkit-proposal/build-horizon.py`. It is part of the system logo resources; the other elements remain proposals. Visual and legal validation remain to be done before a public launch or a filing.

Open [the brand board](brandboard.html) in a browser. The concept images the mark was chosen from are not part of the public repository. The SVGs and their transparent PNG exports are in [assets](assets/).

## Idea

Two hills of the highlands of the Grassfields of West Cameroon, early in the morning: a near hill and a farther, taller one, bell-shaped, parted by a thread of mist and standing above the horizon line. That line is the interface's own: the Dock's indicators and the active window's line. The two hills carry the cahier's "Deux reliefs" principle, a near plane and a far plane. No sun and no cloud: a sun above mountains is the universal "image" icon, and two round domes read as a cloud; the hills' flared feet avoid it. The official name of the current offer is **Grassfield Desktop**; **Grassfield OS** names the ISO and its upcoming installer. The signature "Grassfield" works on its own when the context is clear. Avoid giving the symbol a specific traditional cultural meaning that has not been verified.

## Logo

- `symbol-black`, `symbol-white`, `symbol-green`: the symbol alone, respectively for light backgrounds, dark backgrounds and brand uses on light backgrounds.
- `lockup-horizontal-black/white`: the main signature with the name, for the website, documents and communications.
- `lockup-stacked-black/white`: the centred signature, for vertical compositions.
- Each variant is provided as an editable SVG and as a transparent PNG exported 1,024 px wide. The SVG signatures use Fraunces SemiBold text: install Fraunces or convert the text to outlines before sending to a printer. The PNG keeps the local rendering.

**Proposed clear space:** keep free space around the symbol of at least 20 % of its height. For a signature, apply the same margin around the whole. Do not distort, slant or frame the symbol, and do not add a shadow, an outline or a gradient to it. On a photo, place the logo in a calm area with enough contrast; otherwise use a plain surface.

**Sizes:** for communication, start at a symbol width of 32 px and a horizontal signature width of 200 px. These are provisional guides: below 32 px the mist between the full symbol's two hills becomes too thin; the interface then uses the optical version below. Check on screen and in print. Do not scale the PNG down instead of starting from the SVG.

**Optical version (16–24 px):** the interface uses two files on the 24-unit grid, each one filled path in which the mist is a real cut. `branding/icons/symbolic/grassfield-logo-full.svg` is the full symbol, for 32 px and more: the website, the brand kit, the boot screen. `branding/icons/symbolic/grassfield-logo.svg` is its optical version for 16–24 px (the menu bar, the About window, Settings, Search): the same hills, with a wider mist (about 1.3 px at 16 px and 2 px at 24 px; the full symbol's is 1.1 px at 32 px) and a horizon line of 2 whole pixels at 16 px (3 at 24 px). The full symbol puts its own on whole pixels at 32 and 64 px. This optical version follows the symbol's status: its legal clearance remains the owner's. On screen, the interface draws the mark with a component (`GrassfieldMark`): the hills come from `ui/Grassfield/Ui/mark/grassfield-mark-hills{,-optical}.svg` (the same geometry, without the line) and the horizon line is drawn on whole device pixels at every size and display scale; the proportions are those of the optical version below 32 px and of the full symbol from 32 px.

## Colours

| Role | Colour | Use |
|---|---|---|
| Ink | `#0C1A15` | Text, symbol on light backgrounds |
| White | `#FFFFFF` | Light background, symbol on dark backgrounds |
| Grassfield green | `#27723F` | Main accent, logo on light backgrounds; the product's existing light accent |
| Light green | `#52AE71` | Accent on dark backgrounds; the product's existing dark accent |
| Light surface | `#F4F7F2` | Proposed communication background |
| Forest | `#173C2B` | Proposed communication background |

Computed contrasts: ink/white **17.88:1**, Grassfield green/white **5.89:1**, light green/ink **6.52:1**. These are the tokens' brand colours (`color.brand.*`). Check every other combination and the real states of the interface; do not convey information by colour alone. The colours proposed for communication do not change the application's tokens.

## Typography

**Inter**: headings in SemiBold, text in Regular or Medium. Fallback font: the system sans-serif; the project uses Liberation Sans if Inter is not installed. Keep a simple hierarchy: heading 48/52, subheading 24/30, body 16/24 px as a web starting point. The provided signature uses Fraunces SemiBold, the system's heading face (ADR-0069), distributed under the SIL OFL 1.1 with the interface module (`ui/Grassfield/Ui/fonts/Fraunces-VF.ttf`); its SVG display depends on the installed font.

## Tone and applications

A clear, calm and welcoming voice: short sentences, concrete benefits, accessible vocabulary in French as in English. Name the product "Grassfield Desktop" in first presentations. For materials: sober surfaces, plenty of space and a measured emphasis on green; mountain photographs can serve as context without hurting legibility. The board shows application ideas, not captures of the real interface.

## Ownership and validation

The existing Grassfield logo is reserved to the owner according to `branding/LICENSES.md`. This kit proposes a new AI-assisted identity; its final status and its usage rights must be settled by the owner. A prior-art search for the name and the symbol, in the relevant territories and classes, and a review of the overall identity are still needed before launch. No availability search result is provided here.
