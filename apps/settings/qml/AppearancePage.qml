pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "TerminalThemes.js" as TerminalThemes

// Settings > Appearance: Light / Dark / Auto thumbnails; the Mist (Material: Opaque, Mist or Light Mist, cahier des charges Q-8,
// docs/design-system.md section 4.2; Transparency: a preview over the Grassfield artwork and a slider from tinted to clear, with the figure Quick Settings gives);
// Theme: the accent colours and the text highlight colour; the icon style (and its tint colour when Tinted) and the folder
// colour. Then Effects (material.profile: the blur, how live the window previews and moving wallpapers are) and Density, and
// Terminal and Developer Apps (ADR-0045 OC-11: Omarchy's theme follows the appearance; the shell applies it,
// services/TerminalTheme.qml). Reduce Transparency and Reduce Motion are in Accessibility > Display.
SettingsPage {
    id: root

    required property var store
    // The machine door (SystemService) and its Backend, for the read-only `omarchy-theme-list`; without them (a test of the
    // page alone) the Terminal and Developer Apps group stays hidden.
    property var system: null
    property var backend: null
    // Omarchy's theme names (TerminalThemes.parse); empty while unread, and when Omarchy's command is missing (the group is
    // hidden then, ADR-0045 OC-0.3).
    property var terminalThemes: ({light: [], dark: [], current: ""})
    readonly property bool themeFollows: root.store.value("terminal.matchAppearance") === true
    // The theme in use while the switch is off: the one just chosen here, else Omarchy's (it may change in its own session too).
    property string pickedTheme: ""
    readonly property string ownTheme: root.pickedTheme !== "" ? root.pickedTheme : root.terminalThemes.current
    function askThemes(): void {
        if (root.system !== null)
            root.system.query(["/usr/lib/grassfield/grassfield-terminal-theme", "list"], "appearance.themes");
    }
    // Turned off, the shell puts the theme from before back: read again once it had the time.
    onThemeFollowsChanged: {
        root.pickedTheme = "";
        themesAgain.restart();
    }
    Timer {
        id: themesAgain
        interval: Tokens.settingsSystemRefreshMs
        onTriggered: root.askThemes()
    }

    title: qsTr("Appearance")

    Component.onCompleted: {
        if (root.system !== null)
            root.askThemes();
    }

    Connections {
        target: root.backend
        enabled: root.backend !== null

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "appearance.themes")
                root.terminalThemes = TerminalThemes.parse(ok ? output : "", n => SettingsContract.validate("terminal.lightTheme", n) === "");
        }
    }

    readonly property var colorNames: ({
            // The default (stored as "multicolor"): the brand green, named after the product (ADR-0040 step 1c, IQ-B3 A).
            multicolor: qsTr("Grassfield"),
            blue: qsTr("Blue"),
            purple: qsTr("Purple"),
            pink: qsTr("Pink"),
            red: qsTr("Red"),
            orange: qsTr("Orange"),
            yellow: qsTr("Yellow"),
            green: qsTr("Green"),
            graphite: qsTr("Graphite")
        })
    // The palette of the icon tint and folder colours (Tokens.iconModeTintColors), in the same order as these names.
    readonly property var paletteNames: [qsTr("Blue"), qsTr("Purple"), qsTr("Pink"), qsTr("Red"), qsTr("Orange"), qsTr("Yellow"), qsTr("Green"), qsTr("Graphite")]
    readonly property string iconMode: root.store.value("icons.mode")

    // An accent's colour in the current appearance (Grassfield: the brand green).
    function accentOf(name: string): color {
        const r = Accent.resolve(name, Appearance.dark, Tokens);
        return r ? r.accent : (Appearance.dark ? Tokens.colorDark.accent : Tokens.colorLight.accent);
    }

    // The colour of an accent's swatch disc: the vivid color.swatch value (no text sits on a disc; ADR-0024 amendment 2026-11-03);
    // Grassfield is the brand green.
    function swatchOf(name: string): color {
        return Tokens.colorSwatch[name] || root.accentOf(name);
    }

    // The palette entry a stored "#rrggbb" is (its token spelling), or the setting itself. A swatch picked before gate D1a
    // moved it is its new swatch (IconModes.currentSwatch).
    function paletteId(setting: string): string {
        const current = IconModes.currentSwatch(setting, Tokens);
        const hit = Tokens.iconModeTintColors.find(c => c.toLowerCase() === String(current).toLowerCase());
        return hit ?? setting;
    }

    function paletteModel(): var {
        return Tokens.iconModeTintColors.map((c, i) => ({id: c, text: root.paletteNames[i], color: c}));
    }

    // A picture choice as a row's control (the appearances, the accent colours, the icon styles): its selection rings reach past
    // the pictures by `ringPad` on every side, so the row places the pictures, not the rings, at its edges; a name wider than its
    // picture (the icon styles' captions) is kept inside instead.
    component RingedChoice: Item {
        id: ringed
        default property var picker
        // How far a centred caption reaches past its picture on each side.
        readonly property real overhang: ringed.picker && ringed.picker.captionWidth !== undefined ? Math.max(0, (ringed.picker.captionWidth - ringed.picker.pictureWidth) / 2) : 0
        children: [ringed.picker]
        implicitWidth: ringed.picker ? ringed.picker.implicitWidth - 2 * ringed.picker.ringPad + 2 * ringed.overhang : 0
        implicitHeight: ringed.picker ? ringed.picker.implicitHeight - 2 * ringed.picker.ringPad : 0
        Binding {
            target: ringed.picker
            property: "x"
            value: ringed.overhang - ringed.picker.ringPad
        }
        Binding {
            target: ringed.picker
            property: "y"
            value: -ringed.picker.ringPad
        }
    }

    SettingsGroup {
        SettingsRow {
            id: appearanceRow
            title: qsTr("Appearance")

            RingedChoice {
                ChoicePicker {
                    // The room under the title once the row stacks (fluid layout, R-8.5).
                    maxWidth: appearanceRow.width - appearanceRow.labelX - Tokens.settingsRowInset
                    accessibleName: qsTr("Appearance")
                    model: [{id: "light", text: qsTr("Light")}, {id: "dark", text: qsTr("Dark")}, {id: "auto", text: qsTr("Auto")}]
                    value: root.store.value("appearance")
                    pictureWidth: Tokens.settingsAppearanceThumbWidth
                    pictureHeight: Tokens.settingsAppearanceThumbHeight
                    pictureRadius: Tokens.settingsAppearanceThumbRadius
                    pitch: Tokens.settingsAppearanceThumbPitch
                    captionBaseline: Tokens.settingsAppearanceCaptionBaseline
                    picture: Component {
                        AppearanceThumbnail {}
                    }
                    onPicked: id => root.store.set("appearance", id)
                }
            }
        }

        // The Mist's level (cahier des charges Q-8, docs/design-system.md section 4.2; UI audit of 2026-12-09, 5.10): Opaque (as
        // Reduce Transparency: no blur, no grain), Mist (the default) or Light Mist; every Mist surface of the shell follows it.
        SettingsRow {
            title: qsTr("Material")
            // The shell chose Opaque and reduced motion once, at the first login without a graphics card (material.lowered).
            subtitle: root.store.value("material.lowered") ? qsTr("This computer draws without a graphics card. Opaque and reduced motion keep it smooth.") : ""

            SegmentedControl {
                accessibleName: qsTr("Material")
                model: [{id: "opaque", text: qsTr("Opaque")}, {id: "mist", text: qsTr("Mist")}, {id: "light", text: qsTr("Light Mist")}]
                value: root.store.value("material.level")
                onPicked: id => root.store.set("material.level", id)
            }
        }

        SettingsRow {
            title: qsTr("Transparency")
            valueText: qsTr("%1%").arg(Math.round(root.store.value("material.transparency") * 100))

            // Opaque has no transparency to set: the slider rests, dimmed, until a Mist level is chosen again.
            GlassPreview {
                enabled: root.store.value("material.level") !== "opaque"
                transparency: root.store.value("material.transparency")
                onMoved: t => root.store.setSoon("material.transparency", t)
                onReleased: root.store.flush()
            }
        }
    }

    SettingsGroup {
        caption: qsTr("Theme")

        SettingsRow {
            id: colourRow
            title: qsTr("Colour")

            RingedChoice {
                AccentPicker {
                    maxWidth: colourRow.width - colourRow.labelX - Tokens.settingsRowInset
                    accessibleName: qsTr("Accent colour")
                    model: Accent.NAMES.map(n => ({color: root.swatchOf(n), name: root.colorNames[n]}))
                    currentIndex: Accent.NAMES.indexOf(Accent.normalize(root.store.value("accent.color")))
                    onChosen: index => root.store.set("accent.color", Accent.NAMES[index])
                }
            }
        }

        SettingsRow {
            title: qsTr("Text highlight colour")

            ColorPopup {
                accessibleName: qsTr("Text highlight colour")
                model: [{id: "automatic", text: qsTr("Automatic"), color: Appearance.colors.accent}].concat(Accent.NAMES.slice(1).map(n => ({id: n, text: root.colorNames[n], color: root.swatchOf(n)})))
                value: Accent.normalizeHighlight(root.store.value("accent.highlight"))
                onPicked: id => root.store.set("accent.highlight", id)
            }
        }
    }

    SettingsGroup {
        // A choice row never overlaps its title: when the choices do not fit beside it they go under it (SettingsRow's fluid
        // layout), and the names wrap under their pictures when even that is tight (maxWidth: the room under the title).
        SettingsRow {
            id: iconRow
            title: qsTr("Icon style")

            RingedChoice {
                ChoicePicker {
                    id: iconPicker
                    maxWidth: iconRow.width - iconRow.labelX - Tokens.settingsRowInset
                    accessibleName: qsTr("Icon style")
                    model: [{id: "default", text: qsTr("Default")}, {id: "dark", text: qsTr("Dark")}, {id: "clear", text: qsTr("Clear")}, {id: "tinted", text: qsTr("Tinted")}]
                    value: root.iconMode
                    pictureWidth: Tokens.settingsIconStyleSize
                    pictureHeight: Tokens.settingsIconStyleSize
                    pictureRadius: Tokens.settingsIconStyleSize * Tokens.iconModePreviewRadius / Tokens.iconModePreviewSize
                    pitch: Tokens.settingsIconStylePitch
                    captionBaseline: Tokens.settingsIconStyleCaptionBaseline
                    // A real icon through the real pipeline (the same TintedIcon as every app and file icon), in each mode.
                    picture: Component {
                        TintedIcon {
                            property string choice: "default"
                            size: Tokens.settingsIconStyleSize
                            source: Appearance.iconSampleSource
                            mode: choice
                            tint: Appearance.iconTint
                            solidMaterial: true
                        }
                    }
                    onPicked: id => root.store.set("icons.mode", id)
                }
            }
        }

        SettingsRow {
            visible: root.iconMode === "tinted"
            title: qsTr("Tint colour")

            ColorPopup {
                accessibleName: qsTr("Tint colour")
                model: [{id: "accent", text: qsTr("Automatic"), color: Appearance.colors.accent}].concat(root.paletteModel())
                value: root.paletteId(root.store.value("icons.tint"))
                onPicked: id => root.store.set("icons.tint", id)
            }
        }

        SettingsRow {
            title: qsTr("Folder colour")

            ColorPopup {
                accessibleName: qsTr("Folder colour")
                model: [{id: "accent", text: qsTr("Automatic"), color: Appearance.colors.accent}, {id: "theme", text: qsTr("Icon theme"), color: Tokens.iconModeSampleTop}].concat(root.paletteModel())
                value: root.paletteId(root.store.value("icons.folderColor"))
                onPicked: id => root.store.set("icons.folderColor", id)
            }
        }
    }

    SettingsGroup {
        // material.profile, the cahier's three profiles (section 5.2, Performance): the passes of the Mist's blur, none in Reduced, and how live
        // the window previews (Overview, Dock) and moving wallpapers are (UI audit of 2026-12-24, A11-25: it set the previews alone).
        SettingsRow {
            title: qsTr("Effects")
            subtitle: qsTr("Full keeps window previews and moving wallpapers live and blurs the most. Balanced refreshes them less often. Reduced shows still images and does not blur.")

            ComboBox {
                inline: true
                accessibleName: qsTr("Effects")
                model: [{id: "full", text: qsTr("Full")}, {id: "balanced", text: qsTr("Balanced")}, {id: "reduced", text: qsTr("Reduced")}]
                value: root.store.value("material.profile")
                onPicked: id => root.store.set("material.profile", id)
            }
        }

        // Density (cahier R-5.4, R-8.1): spacing, rows, bars and icons; text keeps its size (Text Size is in Accessibility).
        SettingsRow {
            title: qsTr("Density")
            subtitle: qsTr("Compact and Dense fit more on the screen. Text keeps its size.")

            ComboBox {
                inline: true
                accessibleName: qsTr("Density")
                model: [{id: "comfort", text: qsTr("Comfort")}, {id: "compact", text: qsTr("Compact")}, {id: "dense", text: qsTr("Dense")}]
                value: root.store.value("density")
                onPicked: id => root.store.set("density", id)
            }
        }
    }

    // ADR-0045 OC-11: the rows, switch and pop-ups of every other Settings group (OC-0.7: nothing of Omarchy's own UI). The theme
    // pop-ups follow the switch (dimmed while it is off, as every row a switch governs). Omarchy's theme is the
    // Omarchy session's too: the footnote says so.
    SettingsGroup {
        visible: root.terminalThemes.light.length + root.terminalThemes.dark.length > 0
        caption: qsTr("Terminal and Developer Apps")
        footnote: qsTr("The Omarchy session uses the same theme and its wallpaper.")

        SettingsRow {
            title: qsTr("Match Appearance")

            Toggle {
                accessibleName: qsTr("Match Appearance")
                checked: root.store.value("terminal.matchAppearance") === true
                onToggled: c => root.store.set("terminal.matchAppearance", c)
            }
        }

        SettingsRow {
            visible: root.themeFollows
            title: qsTr("Light Theme")

            ComboBox {
                inline: true
                accessibleName: qsTr("Light Theme")
                model: TerminalThemes.choices(root.terminalThemes.light, root.store.value("terminal.lightTheme"))
                value: root.store.value("terminal.lightTheme")
                onPicked: id => root.store.set("terminal.lightTheme", id)
            }
        }

        SettingsRow {
            visible: root.themeFollows
            title: qsTr("Dark Theme")

            ComboBox {
                inline: true
                accessibleName: qsTr("Dark Theme")
                model: TerminalThemes.choices(root.terminalThemes.dark, root.store.value("terminal.darkTheme"))
                value: root.store.value("terminal.darkTheme")
                onPicked: id => root.store.set("terminal.darkTheme", id)
            }
        }

        // The switch off: the one theme, the one that was there before the switch or the one chosen here.
        SettingsRow {
            visible: !root.themeFollows
            title: qsTr("Theme")

            ComboBox {
                inline: true
                accessibleName: qsTr("Theme")
                model: TerminalThemes.choices(root.terminalThemes.light.concat(root.terminalThemes.dark), root.ownTheme)
                value: root.ownTheme
                onPicked: id => {
                    root.pickedTheme = id;
                    root.store.set("terminal.theme", id);
                }
            }
        }
    }
}
