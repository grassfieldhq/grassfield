.pragma library

// Icon appearance modes (ADR-0014 phase 1, docs/specs/ui.md "Icon appearance modes"). Pure functions, no I/O, so tests
// can check mode -> effect without a scene. The numbers of each mode are the `iconMode` token group; IconEffect.qml
// hands them to the shader (shaders/icon.frag), which does the per-pixel work.

const MODES = ["default", "dark", "clear", "tinted"];

// "accent" (follow the accent colour) or a six-digit hex colour.
const TINT_PATTERN = /^#[0-9a-fA-F]{6}$/;

function normalizeMode(mode) {
    return MODES.indexOf(mode) >= 0 ? mode : "default";
}

function validTint(setting) {
    return setting === "accent" || (typeof setting === "string" && TINT_PATTERN.test(setting));
}

// A stored palette colour after gate D1a moved its swatch (ADR-0068 lot 1, docs/design-system.md § 14): a value equal to one
// of `tokens.iconModeRetiredTintColors` (the swatches before) reads as the swatch at the same index of
// `tokens.iconModeTintColors`, one equal to one of `tokens.filesRetiredTagColors` (a folder's own colour, picked among the
// colour tags) as the tag at the same place; any other value is returned as it is. Nothing is written back.
function currentSwatch(setting, tokens) {
    if (typeof setting !== "string" || !TINT_PATTERN.test(setting) || !tokens)
        return setting;
    const lower = setting.toLowerCase();
    const pairs = [[tokens.iconModeRetiredTintColors || [], tokens.iconModeTintColors || []],
                   [tokens.filesRetiredTagColors || [], [tokens.filesTagRed, tokens.filesTagOrange, tokens.filesTagYellow, tokens.filesTagGreen,
                                                         tokens.filesTagBlue, tokens.filesTagPurple, tokens.filesTagGray]]];
    for (const [retired, current] of pairs) {
        for (let i = 0; i < retired.length && i < current.length; i++) {
            if (retired[i].toLowerCase() === lower && current[i])
                return current[i];
        }
    }
    return setting;
}

// The tint colour for a settings value: the hex colour, else (for "accent" or anything invalid) `accent`.
function tintColor(setting, accent) {
    return typeof setting === "string" && TINT_PATTERN.test(setting) ? setting : accent;
}

// The effect of a mode: `enabled` false means the icon is drawn as is (no effect item exists, so no extra render
// pass); `index` is the shader's mode (1 dark, 2 clear, 3 tinted, 0 none); `tint` only matters to "tinted".
function effect(mode, tint) {
    const normalized = normalizeMode(mode);
    return {enabled: normalized !== "default", index: MODES.indexOf(normalized), tint: tint, mode: normalized};
}

// Tone of a tile icon (own-tile rule, R7-REQ-13, A2 rule E; the arithmetic is shaders/icon.frag, TILE TONE; IconEffect applies it only to icons on a solid window
// material). A tile keeps the luminance of its pixels, so its edge stands off the material only as far as its own tones do. The tone moves the pixels away from the
// material, on one side of a pivot, so no pixel moves towards it:
//   +1  the dark appearance: the pixels above `iconModeTileLiftPivot` (0.38, the brightest material of the dark appearance: the material tint at `material.tintAlphaMin`
//       over a white wallpaper; `iconModeTileLiftPivotDark` 0.55 for Dark, whose rule I floor takes only a lift of its lightest tones) are lifted by an ease-out whose exponent `iconModeTileLiftExponent<Mode>` is chosen per mode;
//   -1  the light appearance while the material is solid (transparency up to `material.tintClampUntil`): the pixels below `iconModeTileDarkenPivot` (0.59, about the
//       darkest solid light material) are darkened by the power `iconModeTileDarkenExponent`;
//   +1  the light appearance once the wallpaper shows through (transparency above `material.tintClampUntil`): the material may be anything from a dark grey to white, so
//       only the brightest tones move: the pixels above `iconModeTileLightLiftPivot` (0.8) are lifted by `iconModeTileLightLiftExponent`; a pixel moves away from every
//       material darker than the pivot, and over a white wallpaper (0.9) only the tones between 0.8 and 0.9, already within 1.2:1 of it, can lose;
//    0  over the bare wallpaper (desktop icons: any luminance).
function tileToneSide(dark, wallpaper, transparency, t) {
    if (wallpaper)
        return 0;
    if (dark)
        return 1;
    return transparency <= t.materialTintClampUntil ? -1 : 1;
}

// Whether an icon is drawn with the "over the bare wallpaper" look (shaders/icon.frag, `wall`): for Clear that is the dark smoked plate with light ink, which holds its own
// luminance on any backdrop (a white wallpaper included); the other modes only force the dark styling. It is the case (1) of the desktop icons (`wallpaper`), (2) of Clear once
// the wallpaper shows through the material (transparency from `iconModeWallpaperLikeTransparency`), except over an accent fill, and (3) of Clear in the DARK appearance on
// a surface that is not a solid window material (the Dock, Launchpad, Search ...: an almost clear glass whose own tint cannot hold a light plate against a white wallpaper;
// the macOS model: Clear icons in the dark appearance are dark smoked glass with light glyphs). A glass plate that is white at 0.22 is for the solid dark window material.
function overWallpaperLook(modeIndex, wallpaper, transparency, dark, solidMaterial, accentFill, t, surface) {
    if (wallpaper)
        return true;
    if (modeIndex !== 2 || accentFill >= 0.5)
        return false;
    if (transparency >= t.iconModeWallpaperLikeTransparency || (dark && !solidMaterial))
        return true;
    // (4) a glass surface of known mid-to-light tone in the light look: its own tone is where the light look's faint plate vanishes (R7-REQ-13, grey wallpaper under the Dock).
    // It starts at the BOTTOM of the dark/light hysteresis band (threshold - hysteresis), so that a light-look icon anywhere in the band (surfaceIsDark keeps the light look up
    // to there) is smoked, as a dark-look one already is (`dark && !solidMaterial` above): the two decisions agree over the whole band.
    return !solidMaterial && surface >= t.iconModeSurfaceToneThreshold - t.iconModeSurfaceToneHysteresis && surface < t.iconModeClearSmokeSurfaceMax;
}

// The surface luminance the icons are drawn for, with a hysteresis band around `iconModeClearSmokeSurfaceMax` (also the edge of `glassToneSide`, `iconModeGlassToneLightMin`: the
// two tokens are one edge, tst_iconmodes): inside the band (edge +- `iconModeSurfaceToneHysteresis`) the side of the edge the previous value `previous` was on is kept, so a surface
// that drifts across it (a shelf that widens over a wallpaper that is lighter at one end) does not flip the plate and the tone. Outside the band, and without a previous value,
// the luminance itself. -1 (unknown) stays unknown.
function heldSurface(previous, luma, t) {
    if (!(luma >= 0))
        return luma;
    const edge = t.iconModeClearSmokeSurfaceMax, h = t.iconModeSurfaceToneHysteresis;
    if (luma <= edge - h || luma >= edge + h || !(previous >= 0))
        return luma;
    return previous < edge ? Math.min(luma, edge - t.iconModeSurfaceEdgeStep) : Math.max(luma, edge);
}

// The opacity of the smoked Clear plate on a glass surface of known luminance `surface` (-1 or undefined: unknown, the base): raised from `base` until the plate (luma `plateLuma`)
// over the surface keeps `t.iconModeClearPlateMinRatio` against it (WCAG ratio of relative luminances); 1 at most; the base over black and white, which it already separates.
function smokeAlpha(surface, base, plateLuma, t) {
    if (!(surface >= 0) || !(surface > plateLuma))
        return base;
    const effective = (surface + 0.05) / t.iconModeClearPlateMinRatio - 0.05;
    // Out of reach (a surface so dark that even an opaque plate cannot keep the ratio): the base, the ink carries the contrast there.
    if (effective <= plateLuma)
        return base;
    return Math.min(1, Math.max(base, (surface - effective) / (surface - plateLuma)));
}

// The weight (0..1) of the deep plate on a dark glass of luminance `surface` (-1 or undefined: 0): 0 up to `iconModeDeepPlateFrom`, a ramp to 1 at `iconModeDeepPlateFull`, 1 up to
// `iconModeDeepPlateFullTo`, a ramp down to 0 at `iconModeDeepPlateTo`. The plates of Dark, Tinted (dark look) and the smoked Clear move towards black by this weight (IconEffect).
function deepPlate(surface, t) {
    if (!(surface >= 0))
        return 0;
    const clamp01 = v => Math.max(0, Math.min(1, v));
    const up = clamp01((surface - t.iconModeDeepPlateFrom) / (t.iconModeDeepPlateFull - t.iconModeDeepPlateFrom));
    const down = clamp01((t.iconModeDeepPlateTo - surface) / (t.iconModeDeepPlateTo - t.iconModeDeepPlateFullTo));
    return Math.min(up, down);
}

// The tile tone side on a glass surface (not a solid material): -1 (darken, the light-surface tone) from `iconModeGlassToneLightMin`, in the light look; 0 elsewhere.
function glassToneSide(surface, dark, t) {
    return !dark && surface >= t.iconModeGlassToneLightMin ? -1 : 0;
}

// The tone of the surface an icon stands on (R7-REQ-13, the macOS model: an icon follows the glass it sits on, not the system appearance). The Dock's glass is almost
// clear (tint opacity `dock.tintAlpha*`, 0.05), so over a black wallpaper it is dark in the LIGHT appearance and over a white one it is light in the DARK appearance (GPU run of
// 2026-11-10: 77 test_a2_dock cells of Clear in the light appearance over black, inside 1.12 against 3.20). The effective relative luminance of such a surface is its tint over the
// backdrop under it: `alpha` of `tintLuma` over `backdropLuma` (the middle of the luminance range the shell measured under the surface, -1 when it knows none).
function surfaceLuma(backdropLuma, tintLuma, alpha) {
    return backdropLuma < 0 ? -1 : alpha * tintLuma + (1 - alpha) * backdropLuma;
}

// Whether that surface is dark, for the icons on it: below `iconModeSurfaceToneThreshold` (0.10: between the dark look's proven surface, black, and the light look's, mid-grey at 0.21) it
// is, above it is not, and within `iconModeSurfaceToneHysteresis` of it the previous answer stays (`previous`), so a wallpaper that drifts around the threshold does not flip the look back and
// forth: one threshold on a stable value, with a band. An unknown surface (`luma` < 0) follows the system appearance.
function surfaceIsDark(previous, luma, appearanceDark, t) {
    if (!(luma >= 0))
        return appearanceDark;
    if (luma < t.iconModeSurfaceToneThreshold - t.iconModeSurfaceToneHysteresis)
        return true;
    if (luma > t.iconModeSurfaceToneThreshold + t.iconModeSurfaceToneHysteresis)
        return false;
    return previous;
}

// One warning per process (an icon shader that cannot load fails for every icon).
let warned = false;
function warnOnce(message) {
    if (warned)
        return;
    warned = true;
    console.warn("grassfield-ui: " + message);
}
