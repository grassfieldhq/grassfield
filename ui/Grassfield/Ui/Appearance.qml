pragma Singleton
import QtQuick
import "ClockHours.js" as ClockHours

// Appearance state shared by every Grassfield surface. The shell (or an app) feeds
// the user-facing settings in; surfaces only read the derived values below.
QtObject {
    id: appearance

    // User settings (set by the host).
    property bool dark: true
    // The appearance the interface has settled on: it follows `dark` motion.fast after a change. While the two differ
    // (`switching`), the controls' colour behaviours stand down, so a change of appearance is one frame for every control, as it
    // is for the window behind them (UI audit of 2026-12-12, M1: 14 behaviours faded the controls from their old colours for
    // 120 to 220 ms after the window had changed). Declared before every colour so it is told first.
    property bool settledDark: true
    readonly property bool switching: dark !== settledDark
    onDarkChanged: settleTimer.restart()
    readonly property Timer settleTimer: Timer {
        interval: Tokens.motionFast
        onTriggered: appearance.settledDark = appearance.dark
    }
    // Set by the first icon effect whose shader fails to load: no other icon creates an effect item then (the plain icon is
    // drawn, and Qt logs the failure once, not once per icon).
    property bool iconShaderBroken: false
    property real transparency: Tokens.materialDefaultTransparency
    property bool reduceTransparency: false
    property bool reduceMotion: false
    // Increase Contrast (Settings > Accessibility > Display): stronger borders and separators (the tokens that carry an
    // `increaseContrast` value), secondary text in the primary colour.
    property bool increaseContrast: false
    // Text size multiplier (1 to 1.3, Settings > Accessibility > Display): the tokens marked `textScale` follow it.
    property real textScale: 1
    // How a time of day is written: "24", "12", else "auto", the region's (Settings > Date & Time, menubar.clockHours). Everything that
    // writes a time asks timeText or dateTimeText, so that the menu bar, the widgets, Settings and the sheets agree.
    property string clockHours: "auto"

    // A time ("09:50", "9:50 AM"), and a date with its time, in the locale's short forms (`locale`: the session's by default).
    function timeText(when: date, locale: var): string {
        const l = locale ?? Qt.locale();
        return l.toString(when, ClockHours.pattern(l.timeFormat(Locale.ShortFormat), appearance.clockHours));
    }
    function dateTimeText(when: date, locale: var): string {
        const l = locale ?? Qt.locale();
        return l.toString(when, ClockHours.pattern(l.dateTimeFormat(Locale.ShortFormat), appearance.clockHours));
    }
    // Density (Settings > Appearance; cahier R-5.4): comfort | compact | dense. The tokens marked `density` (spacing, row and
    // bar heights, icon sizes) follow densityScale; a hit target never goes under Tokens.densityMinHit. Text follows
    // textScale, never density.
    property string density: "comfort"
    // The side of a window its controls (the capsule) sit on: "left" (the default) or "right" (windows.controlsSide; cahier des
    // charges R-4.1.5). The compositor plugin's titlebar follows the same setting.
    property string controlsSide: "left"
    readonly property real densityScale: density === "dense" ? Tokens.densityDense : density === "compact" ? Tokens.densityCompact : Tokens.densityComfort
    // An opaque app window (Settings, Files): the window's own background and a lighter secondary text replace the
    // material's tint and the A2-darkened secondary text (those are for text over a blurred wallpaper). The shell never sets it.
    property bool windowSurface: false
    // Icon appearance (ADR-0014): default | dark | clear | tinted, and the tint setting ("accent" or "#rrggbb").
    property string iconMode: "default"
    property string iconTintSetting: "accent"
    // Folder colour (`icons.folderColor`): "theme" (the icon theme's own), "accent" or "#rrggbb".
    property string folderColorSetting: "theme"
    // Accent colour (`accent.color`): "multicolor" (the Grassfield green) | blue | purple | pink | red | orange | yellow | green | graphite.
    property string accentSetting: "multicolor"
    // Text highlight colour (`accent.highlight`): "automatic" (the accent) or an accent name (Accent.highlight).
    property string highlightSetting: "automatic"
    // How menus label keyboard shortcuts: "pc" (the text, "Ctrl+Shift+N") or "mac" (keycap symbols). Set by the host from
    // `keyboard.shortcutStyle` and the device (MenuShortcut.style).
    property string shortcutStyle: "pc"

    // A sample app icon (an SVG shipped with this module) for the icon appearance previews: it goes through the same
    // TintedIcon pipeline as every icon.
    readonly property url iconSampleSource: Qt.resolvedUrl("samples/icon-sample.svg")

    // Derived values.
    // Tint of the Tinted icon mode: the chosen colour, the accent by default.
    // A swatch picked before gate D1a moved it reads as its new value (IconModes.currentSwatch).
    readonly property color iconTint: IconModes.tintColor(IconModes.currentSwatch(iconTintSetting, Tokens), colors.accent)
    // Colour of folder icons for the global setting (the accent for "accent"); only meaningful when it recolours.
    readonly property color folderTint: FolderStyle.colorOf(IconModes.currentSwatch(folderColorSetting, Tokens), colors.accent)
    // Reduce Transparency, and the Opaque level of the Mist (mistLevel, docs/design-system.md section 4.2: Opaque = Reduce
    // Transparency), are equivalent to transparency 0 (opaque tinted surfaces, no blur, no grain).
    readonly property real effectiveTransparency: reduceTransparency || mistLevel === "opaque" ? 0 : clamp01(transparency)
    // Hairline alpha: the light appearance uses a lighter line (F1 gap 18).
    readonly property real separatorOpacity: dark ? Tokens.materialSeparatorOpacity : Tokens.materialSeparatorOpacityLight
    // Control fill alpha (push button, field, segmented track, unchecked box): the light appearance draws a light grey, not a
    // dark well (ADR-0024).
    readonly property real fillOpacity: dark ? Tokens.materialFillOpacity : Tokens.materialFillOpacityLight
    readonly property var colors: devGlyphMode !== "" ? glyphColors(baseColors) : baseColors
    // The palette of the appearance with the chosen accent applied (accent and accentText), live.
    readonly property var baseColors: dark ? accentedDark : accentedLight
    // Both carry `selection` and `selectionText`: the fill and the text of a selected row, a default button or a checked box,
    // white on the accent in both appearances (Accent.selectionPair).
    readonly property var accentedDark: Accent.withSelection(Accent.contrastBoost(Accent.apply(Tokens.colorDark, accentSetting, true, Tokens), increaseContrast), Accent.selectionPair(accentSetting, true, accentedLightBase, Tokens))
    readonly property var accentedLight: Accent.withSelection(Accent.contrastBoost(accentedLightBase, increaseContrast), Accent.selectionPair(accentSetting, false, accentedLightBase, Tokens))
    readonly property var accentedLightBase: Accent.apply(Tokens.colorLight, accentSetting, false, Tokens)
    // The keyboard focus ring: the accent, or the text colour where the accent does not hold 3:1 against the material (Accent.focusRing).
    readonly property color focusRingColor: Accent.focusRing(baseColors.accent, windowSurface ? baseColors.windowBackground : baseColors.materialTint, baseColors.text, Tokens.controlFocusRingMinContrast)
    // Control fills (audit 2026-10-25, priority 6). Dark appearance: the translucent fill of the material, as before. Light
    // appearance: chips white, secondary push buttons about 6 % grey, wells (the Apps field, Force Quit list, Overview add
    // button) white and translucent, none with a dark stroke.
    readonly property color chipFill: dark ? withAlpha(colors.fill, Tokens.materialFillOpacity) : withAlpha(colors.chipFill, Tokens.materialChipFillOpacityLight)
    readonly property color buttonFill: withAlpha(colors.fill, fillOpacity)
    readonly property color lightWellFill: withAlpha(colors.chipFill, Tokens.materialWellFillOpacityLight)

    // The fill that app windows draw as their own background (Settings, Files: `windowSurface`); the shell's materials, and the
    // menus, sheets, tooltips and combo popups that Grassfield.Ui draws in an app, keep `colors.materialTint` (ADR-0024 lot 1).
    readonly property color windowFill: windowSurface ? colors.windowBackground : colors.materialTint

    // A window that is not key (ADR-0039 step 17): its selection turns neutral (the hover ink at
    // inactiveSelectionOpacity over its background, the label in the text colour), its toolbar title and glyphs dim (the text
    // colour at inactiveTextOpacity). Read with looksKey(item.Window.window, item.Window.active).
    readonly property real inactiveSelectionOpacity: dark ? Tokens.windowInactiveSelectionOpacityDark : Tokens.windowInactiveSelectionOpacityLight
    readonly property real inactiveTextOpacity: dark ? Tokens.windowInactiveTextOpacityDark : Tokens.windowInactiveTextOpacityLight
    // A selected row, cell or icon of a CONTENT view (list, columns, icons, gallery, processes) that is not focused, or whose
    // window is not key: one neutral fill in every app (UI audit 2026-11-05 U16). The
    // label keeps the text colour. A sidebar keeps inactiveSelectionOpacity.
    readonly property color unemphasizedSelection: withAlpha(colors.hover, dark ? Tokens.windowUnemphasizedSelectionOpacityDark : Tokens.windowUnemphasizedSelectionOpacityLight)
    // The window that keeps its key look while a shell menu or the Control Center holds the keyboard (the integrator's
    // decision on #88, ADR-0039 step 17): the compositor then withdraws the window's activation, but only another window
    // taking the focus makes it inactive. Set by the app from the shell's key-window file (apps/keywindow.h); null otherwise.
    property var heldKeyWindow: null

    // Whether a window draws as key: `active` (its Window.active), or it is the window held above.
    function looksKey(window: var, active: bool): bool {
        return active || (!!window && window === heldKeyWindow);
    }

    // The colour of a glyph by default: inside a ToolButton, its `glyphColor` (the button dims the glyph in its colour), anywhere
    // else the text colour. `item` is the glyph.
    function glyphTint(item: var): color {
        for (let p = item.parent; p; p = p.parent) {
            if (p.glyphColor !== undefined)
                return p.glyphColor;
        }
        return colors.text;
    }

    // Secondary text drawn directly on the opaque window surface or on its group fill (Settings): the lighter app-only grey.
    // Text on a field, tab or chip fill keeps `colors.textSecondary`, which holds 4.5:1 on those fills (A2); outside an
    // app window this is textSecondary, and Increase Contrast makes it the primary text colour.
    readonly property color windowSecondary: increaseContrast ? colors.text : (windowSurface ? colors.windowTextSecondary : colors.textSecondary)

    // The dark palette for surfaces that are always dark (Apps), hooked like `colors`.
    readonly property var darkColors: devGlyphMode !== "" ? glyphColors(accentedDark) : accentedDark
    // The light palette for surfaces that are always light (the menu bar's dark foreground over a light wallpaper), hooked like `colors`.
    readonly property var lightColors: devGlyphMode !== "" ? glyphColors(accentedLight) : accentedLight
    // Highlight colour (text selection, Automatic): it follows the accent.
    readonly property var highlightPair: Accent.highlight(highlightSetting, dark, colors, Tokens)
    readonly property color highlight: highlightPair.highlight
    readonly property color highlightText: highlightPair.highlightText

    // Dev-only hook for tests/visual (contrast glyph mask; set by the shell's `visual glyphs <mode>` IPC, which is
    // refused outside GRASSFIELD_DEV; always "" in production). Every text and icon colour (text, textSecondary,
    // accentText) is replaced by a marker colour: "hidden" (fully transparent), "white" or "black" (opaque, one
    // unit off pure). withAlpha() leaves a marker colour alone, so label opacity tokens cannot undo it.
    // Material, outlines and shadows around text are unchanged.
    property string devGlyphMode: ""

    readonly property var glyphMarkers: ({hidden: "#00010203", white: "#fffffe", black: "#000001"})

    function glyphColors(base: var): var {
        const c = Object.assign({}, base);
        const m = glyphMarkers[devGlyphMode];
        c.text = m;
        c.textSecondary = m;
        c.accentText = m;
        c.selectionText = m;
        c.fieldText = m;
        c.barText = m;
        c.destructiveText = m;
        return c;
    }

    function isGlyphMarker(color: color): bool {
        const r = Math.round(color.r * 255);
        const g = Math.round(color.g * 255);
        const b = Math.round(color.b * 255);
        return (r === 1 && g === 2 && b === 3) || (r === 255 && g === 255 && b === 254) || (r === 0 && g === 0 && b === 1);
    }

    // First installed family of the token list (Qt has no per-font fallback list in QML).
    readonly property string fontFamily: Qt.fontFamilies().indexOf(Tokens.typographyFamily) !== -1 ? Tokens.typographyFamily : Tokens.typographyFallbackFamily
    // Inter Display from typography.displayFrom (20) px (ADR-0003 O1, T-1: where the reference's typeface switches to its
    // display cut); the text family below, and when the display cut is not installed.
    readonly property string displayFamily: Qt.fontFamilies().indexOf(Tokens.typographyDisplayFamily) !== -1 ? Tokens.typographyDisplayFamily : fontFamily

    // The size a symbol that accompanies text is drawn at (Icon.followsText; docs/design-system.md section 10): its optical size
    // times Text Size, up to the largest optical size (control.textSymbolMax); a larger symbol is a picture and keeps its size.
    // Layouts that reserve room for such a symbol measure it with this, so the room grows with the symbol.
    function symbolSize(size: real): real {
        return size <= Tokens.controlTextSymbolMax ? size * appearance.textScale : size;
    }

    function fontFamilyFor(pixelSize: real): string {
        return pixelSize >= Tokens.typographyDisplayFrom ? displayFamily : fontFamily;
    }
    readonly property var curve: Tokens.motionCurveStandard
    // One curve per role (ADR-0039 step 20): `curve` moves, `curveEnter` arrives, `curveExit` leaves (the compositor's windows
    // and layers on the same curves, looknfeel.lua), `curvePanel` carries a panel or a sheet over motion.panel (R-7.7, owner
    // decision Q-23: a slight overshoot, then it settles).
    readonly property var curveEnter: Tokens.motionCurveEnter
    readonly property var curveExit: Tokens.motionCurveExit
    readonly property var curvePanel: Tokens.motionCurvePanel

    // Size-dependent tracking of Inter's "dynamic metrics" (the reference's optical tracking): em = a + b * e^(c * px),
    // returned in pixels for Text.font.letterSpacing. Larger text is set tighter, small text slightly looser.
    function tracking(pixelSize: real): real {
        return (Tokens.typographyTrackingA + Tokens.typographyTrackingB * Math.exp(Tokens.typographyTrackingC * pixelSize)) * pixelSize;
    }

    // Tracking for the family fontFamilyFor picks: Inter Display carries its own display spacing (none added).
    function trackingFor(pixelSize: real): real {
        return pixelSize >= Tokens.typographyDisplayFrom && displayFamily === Tokens.typographyDisplayFamily ? 0 : tracking(pixelSize);
    }

    function clamp01(v: real): real {
        return Math.max(0, Math.min(1, v));
    }

    // The transparency slider's curve, which moves every Mist class's density (mistDensity): 1 at transparency 0, tintAlphaMin
    // at transparency 1, linear in between, except that the A2 clamp keeps it at or above tintAlphaClamp up to transparency
    // tintClampUntil (the default 0.25 is above it, so the default is unclamped). Past tintClampUntil it falls linearly from the
    // clamp value to tintAlphaMin.
    function tintAlpha(t: real): real {
        const x = clamp01(t);
        const linear = 1 - x * (1 - Tokens.materialTintAlphaMin);
        const until = Tokens.materialTintClampUntil;
        if (x <= until)
            return Math.max(linear, Tokens.materialTintAlphaClamp);
        return Tokens.materialTintAlphaClamp + (Tokens.materialTintAlphaMin - Tokens.materialTintAlphaClamp) * (x - until) / (1 - until);
    }

    // Highland Mist (cahier des charges § 5.2, R-4.4.1, R-5.2.1; docs/design-system.md section 4; ADR-0068): the only translucent
    // material; every surface of the shell and of Grassfield.Ui is Mist since lot 4 (Material.mistClass). The level of
    // Settings > Appearance > Material (material.level, cahier des charges Q-8): "opaque" (effectiveTransparency 0, as Reduce
    // Transparency), "mist" (the default) or "light" (Light Mist, the class densities x mist.levelLightScale).
    property string mistLevel: "mist"
    // The effects (Settings > Appearance > Effects, material.profile; cahier des charges section 5.2, Performance): full | balanced |
    // reduced. How many passes the compositor blurs with; none in reduced, where a surface keeps its tint and its grain.
    property string effects: "balanced"
    // The tint alpha of each class at the Mist level, [light, dark] (design system section 4.3), and whether the class carries
    // text over its backdrop (`legible`): its tint is then never under the legibility floor (mistFloor). The Dock's shelf and
    // veil carry none; the lock screen draws its Mist itself (shell/security/lock/LockView.qml, ADR-0068 lot 6: the dark tint at
    // this density between its text bands, raised to lock.mistBandAlpha under them).
    readonly property var mistClasses: ({
            bar: {alpha: [Tokens.mistClassBarLight, Tokens.mistClassBarDark], legible: true},
            dock: {alpha: [Tokens.mistClassDockLight, Tokens.mistClassDockDark], legible: false},
            sidebar: {alpha: [Tokens.mistClassSidebarLight, Tokens.mistClassSidebarDark], legible: true},
            panel: {alpha: [Tokens.mistClassPanelLight, Tokens.mistClassPanelDark], legible: true},
            menu: {alpha: [Tokens.mistClassMenuLight, Tokens.mistClassMenuDark], legible: true},
            notification: {alpha: [Tokens.mistClassNotificationLight, Tokens.mistClassNotificationDark], legible: true},
            overlay: {alpha: [Tokens.mistClassOverlayLight, Tokens.mistClassOverlayDark], legible: true},
            lock: {alpha: [Tokens.mistClassLockLight, Tokens.mistClassLockDark], legible: false}
        })

    // What lies behind the surfaces, as the shell measured it (design system section 4.3: the adaptive tint from the wallpaper
    // luminance keeps working on the class values): {output name: {lumMin, lumMax, grid}} for an output that shows the bare
    // desktop (no window on its active workspace) over a wallpaper of known luminance; `grid` (optional, GlassTint.gridRange)
    // narrows the range to what lies under one surface. On any other output the backdrop is unknown: the worst case.
    property var backdrops: ({})

    // Highland Mist follows the time of day (owner decision Q-52, ADR-0075; docs/design-system.md sections 4 and 7; MistPhase.js).
    // The host sets the phase the wallpaper shows (`dayPhase`: "dawn", "day", "evening", "night", or "" unknown) and the outputs
    // whose wallpaper has phases (`mistPhased`: {output name: true}, the Grassfield artwork in its "Time of day" variant). A Mist
    // surface on such an output takes the phase's tint and shadow colour (mistTintOn, shadowOn) while the Mist is not opaque and
    // Increase Contrast is off; anywhere else, and in the apps (whose Mist is opaque), the day's. `colors.materialTint` and
    // `colors.shadow` never change: the scrims, fills and checks that read them keep the day's values.
    property string dayPhase: ""
    property var mistPhased: ({})
    // The glide (MistPhase.plan): from the colours on screen when the phase changed toward the new phase's, in steps of one unit
    // of 255 over wallpaper.phaseFadeMs (Reduce Motion: within motion.reducedMax). The first phase known is a cut.
    property string mistLastPhase: ""
    property var mistFrom: MistPhase.colours("day", Tokens)
    property var mistTarget: MistPhase.colours("day", Tokens)
    property int mistStep: 0
    property int mistSteps: 0
    // The phase colours on screen now: {light, dark, shadow}.
    readonly property var mistPhaseNow: MistPhase.mixColours(mistFrom, mistTarget, MistPhase.share(mistStep, mistSteps))
    onDayPhaseChanged: {
        const how = MistPhase.transition(mistLastPhase, dayPhase);
        mistLastPhase = MistPhase.valid(dayPhase) ? dayPhase : "";
        if (how === "none")
            return;
        mistGlideTimer.stop();
        const from = mistPhaseNow;
        const to = MistPhase.colours(dayPhase, Tokens);
        const glide = MistPhase.plan(from, to, how === "phase" ? duration(Tokens.wallpaperPhaseFadeMs) : 0);
        mistFrom = from;
        mistTarget = to;
        mistSteps = glide.steps;
        mistStep = 0;
        if (glide.steps > 0) {
            mistGlideTimer.interval = glide.interval;
            mistGlideTimer.start();
        }
    }
    readonly property Timer mistGlideTimer: Timer {
        repeat: true
        onTriggered: {
            appearance.mistStep += 1;
            if (appearance.mistStep >= appearance.mistSteps)
                stop();
        }
    }

    // Whether a Mist surface on `screenName` takes the phase's colours (MistPhase.open).
    function mistPhaseShown(screenName: string): bool {
        return MistPhase.open(mistPhased[screenName] ?? false, effectiveTransparency, increaseContrast);
    }

    // The Mist tint of a surface on `screenName` in the dark (`darkTone` true) or light tint: the phase's while mistPhaseShown,
    // else the palette's own (mist.tintDark, mist.tintLight).
    function mistTintOn(screenName: string, darkTone: bool): color {
        if (mistPhaseShown(screenName))
            return darkTone ? mistPhaseNow.dark : mistPhaseNow.light;
        return darkTone ? darkColors.materialTint : lightColors.materialTint;
    }

    // The colour of the elevation shadows (docs/design-system.md section 7) of a surface on `screenName`: the phase's while
    // mistPhaseShown, else the appearance's shadow colour.
    function shadowOn(screenName: string): color {
        return mistPhaseShown(screenName) ? mistPhaseNow.shadow : colors.shadow;
    }

    // The backdrop under `rect` (output px; optional) on an output: {lumMin, lumMax}, or null when the shell does not know it.
    function backdropUnder(screenName: string, rect: var): var {
        const known = backdrops[screenName] ?? null;
        if (!known)
            return null;
        const under = known.grid ? GlassTint.gridRange(known.grid, rect, Tokens.mistBackdropPad) : null;
        return under ?? known;
    }

    // The density of `mistClass` at the level, moved by the transparency slider (the default transparency gives the class value;
    // more transparency, a lighter tint). `darkTint`: the class value of the dark tint (the appearance's, or the tone of a host
    // that adapts it: the menu bar's band). A class the table does not know, an empty name included, is the panel class
    // (Material.mistClass's default).
    function mistDensity(mistClass: string, t: real, darkTint: bool): real {
        const entry = mistClasses[mistClass] ?? mistClasses.panel;
        const scale = mistLevel === "light" ? Tokens.mistLevelLightScale : Tokens.mistLevelMistScale;
        return entry.alpha[darkTint ? 1 : 0] * scale * tintAlpha(t) / tintAlpha(Tokens.materialDefaultTransparency);
    }

    // The legibility floor over `backdrop` ({lumMin, lumMax}; null: the worst case, black to white): the smallest tint alpha that
    // keeps the appearance's text and secondary text at 4.5:1 there (plus mist.contrastMargin over a measured backdrop), bare and
    // under the fill of a row or a tile (GlassTint.legibleFloor). A2 on every level (cahier des charges § 5.2 "Contraste").
    // `tint`: the tint drawn (mistTintOn); omitted, the appearance's own.
    function mistFloor(backdrop: var, tint: var): real {
        return GlassTint.legibleFloor(backdrop, tint ?? colors.materialTint, [colors.text, colors.textSecondary], colors.fill, Tokens.materialFillOpacity, Tokens.mistContrastMargin);
    }

    // The tint alpha of `mistClass` at transparency `t` over `backdrop` (null: unknown), before Increase Contrast: Opaque
    // (mist.levelOpaque) at 0; else the class density, never under the floor for a class with text, never over Opaque.
    // `tint`: the tint drawn (mistTintOn); omitted, the appearance's own.
    function mistTint(mistClass: string, t: real, backdrop: var, tint: var): real {
        if (t <= 0)
            return Tokens.mistLevelOpaque;
        const entry = mistClasses[mistClass] ?? mistClasses.panel;
        // The light tint over a dark picture keeps its own colour (mist.nightLift): it read as a dull grey there.
        const lift = !dark && backdrop && backdrop.lumMax < Tokens.mistNightLuma ? Tokens.mistNightLift : 0;
        const a = mistDensity(mistClass, t, dark) + lift;
        return Math.min(Tokens.mistLevelOpaque, entry.legible ? Math.max(a, mistFloor(backdrop, tint)) : a);
    }

    // What a Mist surface draws for a tint alpha `a` at transparency `t`: Opaque at 0 (Reduce Transparency), else `a` raised by
    // mist.contrastBoost with Increase Contrast, the raise never over Opaque. A host that gives its own alpha
    // (Material.tintAlphaOverride: the menu bar's band) gets this; its alpha itself is never lowered (a band that needs more than
    // Opaque to keep its text legible keeps it: A2 first).
    function mistRaised(a: real, t: real): real {
        if (t <= 0)
            return Tokens.mistLevelOpaque;
        return increaseContrast ? Math.max(a, Math.min(Tokens.mistLevelOpaque, a + Tokens.mistContrastBoost)) : a;
    }

    // The tint alpha a Mist surface of `mistClass` draws at transparency `t` over the backdrop under `rect` (output px) on an
    // output (Material.tintAlpha): mistTint raised by Increase Contrast.
    function mistAlpha(mistClass: string, t: real, screenName: string, rect: var): real {
        return mistRaised(mistTint(mistClass, t, backdropUnder(screenName, rect), mistTintOn(screenName, dark)), t);
    }

    // The tint alpha of a small piece of Mist with no blur under it (a close capsule over a card's corner) whose own alpha is `a`:
    // Opaque when the Mist is (Reduce Transparency, or the slider at opaque), raised by Increase Contrast.
    function fixedMistAlpha(a: real): real {
        return mistRaised(a, effectiveTransparency);
    }

    // The effective relative luminance of a nearly clear surface of `alpha` over the backdrop under `rect` (output px) on an output: its tint over the middle of the luminance
    // range the shell measured there (backdropUnder), or -1 when the output's backdrop is unknown (a window below, a video): the caller then follows the system appearance (IconModes.surfaceLuma).
    function surfaceLuma(screenName: string, rect: var, alpha: real): real {
        const under = backdropUnder(screenName, rect);
        return under ? surfaceLumaOver(under, alpha) : -1;
    }

    // The same over a luminance range the caller already has ({lumMin, lumMax}, e.g. Backdrop.wallpaperUnder for a surface that always lies on the wallpaper); -1 for null.
    function surfaceLumaOver(range: var, alpha: real): real {
        const tintLuma = GlassTint.luminance(GlassTint.channels(colors.materialTint));
        // An opaque shelf (Reduce Transparency) is its own tint whatever lies behind it.
        if (alpha >= 1)
            return tintLuma;
        if (!range || typeof range.lumMin !== "number" || typeof range.lumMax !== "number")
            return -1;
        return IconModes.surfaceLuma((range.lumMin + range.lumMax) / 2, tintLuma, alpha);
    }

    // The menu bar's band over a strip whose luminance range the host measured (cahier des charges § 6.1: the band adapts to the
    // wallpaper, in the Mist bar class). `darkTone` is the host's choice of tone (the bar's own: the text tone with the better worst
    // case over the strip, BarTone): the dark Mist with light text, or the light Mist with dark text; the alpha is the bar class
    // density of that tint, raised to what keeps that text legible over the range in every state of the bar (rest, the open
    // title's capsule, dimmed; GlassTint.bandAlpha). The bar carries primary text and glyphs only, so only the primary text is
    // judged. Returns {dark, alpha, colors}, alpha before Increase Contrast (Material raises it), above Opaque (up to 1) only where
    // nothing under it keeps the text legible (the tone the bar does not choose over that strip); Reduce Transparency (t <= 0) and
    // an unknown range keep the appearance's own colours and the bar class's own tint.
    // `screenName` (optional): the band's output, whose phase tint (mistTintOn) the band draws and is judged on; `tint` in the
    // result is that colour.
    function mistBand(t: real, backdrop: var, darkTone: bool, screenName: var): var {
        const output = screenName ?? "";
        if (t <= 0 || !backdrop)
            return {dark: dark, alpha: mistTint("bar", t, backdrop, mistTintOn(output, dark)), colors: colors, tint: mistTintOn(output, dark)};
        const palette = darkTone ? darkColors : lightColors;
        const tint = mistTintOn(output, darkTone);
        const least = Math.min(Tokens.mistLevelOpaque, mistDensity("bar", t, darkTone));
        const alpha = GlassTint.bandAlpha(least, backdrop, tint, palette.text, palette.hover, Tokens.materialHoverOpacity * Tokens.materialHoverActiveFactor, Tokens.menubarInactiveOpacity, 4.5, 3, Tokens.mistContrastMargin);
        return {dark: darkTone, alpha: alpha, colors: palette, tint: tint};
    }

    // The foreground of the menu bar, {text, hover}: over the band the band's own palette (its tone), or the appearance's when
    // the band has no strip to adapt to; without a band the bar sits on the wallpaper and follows the wallpaper's tone.
    function barForeground(showBackground: bool, band: var, darkTone: bool): var {
        if (!showBackground) {
            const p = darkTone ? lightColors : darkColors;
            return {text: p.barText, hover: p.hover};
        }
        const c = band ? band.colors : colors;
        return {text: c.text, hover: c.hover};
    }

    // The menu bar's band for the strip under it, or null when there is none to judge it on: no range (the artwork, a colour, a
    // bar that overlaps windows or a full-screen window) or Reduce Transparency (the appearance's own Opaque Mist).
    function barBand(range: var, darkTone: bool, screenName: var): var {
        if (!range || effectiveTransparency <= 0)
            return null;
        return mistBand(effectiveTransparency, range, darkTone, screenName);
    }

    // Compositor blur follows the transparency (GF-125, docs/specs/ui.md "Material blur"): Hyprland carries one blur size and
    // pass count for every surface (ext-background-effect and layer rules take no per-surface strength), so the shell asks
    // for the value of the current transparency. Linear from blurSizeMin (0+) to blurSizeMax (1), 18 at the default 0.25.
    function blurSize(t: real): int {
        // Light Mist blurs less, by the recipe's own two blurs (mist.blurLight to mist.blurMist).
        const level = mistLevel === "light" ? Tokens.mistBlurLight / Tokens.mistBlurMist : 1;
        return Math.round((Tokens.materialBlurSizeMin + (Tokens.materialBlurSizeMax - Tokens.materialBlurSizeMin) * clamp01(t)) * level);
    }

    // 0: no blur at all.
    function blurPasses(t: real): int {
        if (effects === "reduced")
            return 0;
        return effects !== "full" || clamp01(t) < Tokens.materialBlurPassesFrom ? Tokens.mistBlurPassesBalanced : Tokens.mistBlurPassesFull;
    }

    // What the compositor is asked for now (Reduce Transparency: opaque surfaces request no blur; the minimum is kept).
    readonly property int compositorBlurSize: blurSize(effectiveTransparency)
    readonly property int compositorBlurPasses: blurPasses(effectiveTransparency)

    // Animation duration: Reduce Motion caps every animation at reducedMax (crossfade).
    // Whether a Mist surface drawn at `fade` (0 gone, 1 whole: its opacity, or the share of its fade) has its blur (owner
    // decision Q-47; UI audit of 2026-12-12, C3): from material.blurThreshold of the way, in and out. The compositor cannot vary
    // a blur's strength, so the blur switches in mid-fade, where the tint already carries the surface, never at the first frame
    // of a fade in (a frosted rectangle under nothing) or the first of a fade out (a sharp backdrop under a still whole tint).
    function blurShown(fade: real): bool {
        return fade >= Tokens.materialBlurThreshold;
    }

    function duration(ms: real): real {
        return reduceMotion ? Math.min(ms, Tokens.motionReducedMax) : ms;
    }

    // Accent controls in a window that is not key (UI audit 2026-11-05 U17): inside an app window (windowSurface) an on
    // switch, a checked box or radio button, the default button, a slider's fill and a prominent selected segment draw the accent
    // only while their window looks key; otherwise they turn neutral (inactiveFill, or their plain look). The shell's Mist
    // surfaces keep the accent. Read with accentShown(item.Window.window, item.Window.active).
    function accentShown(window: var, active: bool): bool {
        return !windowSurface || looksKey(window, active);
    }
    readonly property real inactiveFillOpacity: dark ? Tokens.controlInactiveFillOpacityDark : Tokens.controlInactiveFillOpacity
    readonly property color inactiveFill: withAlpha(colors.fill, inactiveFillOpacity)

    // One disabled look (UI audit 2026-11-05 U18): a disabled control dims itself (material.disabledOpacity) unless a disabled
    // container around it is drawn dimmed already (an opacity below 1: Settings' blocked pane), so nothing dims twice. Only the
    // disabled ancestors are read, up to the first enabled one.
    function dimsDisabled(item: var): bool {
        if (!item || item.enabled)
            return false;
        for (let p = item.parent; p && !p.enabled; p = p.parent) {
            if (p.opacity < 1)
                return false;
        }
        return true;
    }

    function withAlpha(color: color, alpha: real): color {
        if (devGlyphMode !== "" && isGlyphMarker(color))
            return color;
        return Qt.alpha(color, alpha);
    }
}
