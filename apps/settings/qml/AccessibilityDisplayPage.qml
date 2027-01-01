pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Accessibility > Display (Display, Colour Filters, Text, then Pointer): Increase contrast and Reduce transparency, the filters, Text size, and
// the pointer's size and colours with Reset Colour. All live in the shell. Reduce transparency is the same key as in
// Appearance (one setting, two places, as the Quick Settings Appearance section shows it too). The colours are stored
// (pointer.outlineColor, pointer.fillColor); the shell regenerates the cursor theme for them and reports how that went in
// pointer-theme.json (docs/specs/settings.md, Pointer). A pair under cursor.minContrast (3:1, A2 for glyphs) is warned about in
// the group's footnote and kept (ADR-0014 amendment 2026-12-10): the person's choice is never refused or corrected.
// Find the pointer by shaking it, and Show clicks (ADR-0079 section 5): Show clicks is for every click, the capture toolbar's Options has
// the same for a recording alone.
SettingsPage {
    id: root

    required property var store
    // The compositor extension says where the clicks are (gfc/1 "pointer-clicks"): Show clicks is offered only with it.
    property bool canShowClicks: false
    // It says when the pointer is shaken ("pointer-shake"): the shake is offered only with it (the key and Search work without).
    property bool canFindPointer: false
    readonly property string outlineColor: root.store.value("pointer.outlineColor").toLowerCase()
    readonly property string fillColor: root.store.value("pointer.fillColor").toLowerCase()
    readonly property bool customColors: !PointerColors.isDefault(root.outlineColor, root.fillColor)
    readonly property bool lowContrast: PointerColors.lowContrast(root.outlineColor, root.fillColor, Tokens.cursorMinContrast)
    readonly property var presets: [
        {color: Tokens.settingsColorSquareWhite, name: qsTr("White")},
        {color: Tokens.settingsColorSquareBlack, name: qsTr("Black")},
        {color: Tokens.iconModeTintColors[0], name: qsTr("Blue")},
        {color: Tokens.iconModeTintColors[1], name: qsTr("Purple")},
        {color: Tokens.iconModeTintColors[2], name: qsTr("Pink")},
        {color: Tokens.iconModeTintColors[3], name: qsTr("Red")},
        {color: Tokens.iconModeTintColors[4], name: qsTr("Orange")},
        {color: Tokens.iconModeTintColors[5], name: qsTr("Yellow")},
        {color: Tokens.iconModeTintColors[6], name: qsTr("Green")}
    ]

    // The keys, as the person has them (Keyboard > Keyboard Shortcuts…); "" once switched off.
    ShortcutKeys {
        id: shortcutKeys
        backend: root.store.backend
    }
    readonly property string keys: shortcutKeys.keys("Turn the colour filter on or off", "SUPER + ALT + 9", qsTr("Super+Alt+9"))

    PointerThemeStatus {
        id: themeStatus
        backend: root.store.backend
        configPath: root.store.path
        outline: root.outlineColor
        fill: root.fillColor
    }

    title: qsTr("Display")

    // Why the colours could not be applied, in the user's language; the tool's own message (English, technical) follows
    // on a line of its own.
    function failureText(): string {
        const code = themeStatus.code;
        let sentence = qsTr("The pointer colours could not be applied. The pointer is unchanged.");
        if (code === "builder")
            sentence = qsTr("The pointer colours could not be applied: the cursor builder is not installed. The pointer is unchanged.");
        else if (code === "folder")
            sentence = qsTr("The pointer colours could not be applied: there is no folder for the custom pointer theme. The pointer is unchanged.");
        else if (/^tool:[A-Za-z0-9_-]+$/.test(code))
            sentence = qsTr("The pointer colours could not be applied: %1 is not installed. The pointer is unchanged.").arg(code.substring(5));
        return themeStatus.reason !== "" ? sentence + "\n" + qsTr("Details: %1").arg(themeStatus.reason) : sentence;
    }

    SettingsGroup {
        caption: qsTr("Display")
        footnote: qsTr("Increase contrast draws borders and separators stronger and secondary text in the primary colour.")

        SettingsRow {
            place: "contrast"
            title: qsTr("Increase contrast")
            subtitle: qsTr("Stronger borders and separators, full-strength text.")
            Toggle {
                accessibleName: qsTr("Increase contrast")
                checked: root.store.value("accessibility.increaseContrast")
                onToggled: c => root.store.set("accessibility.increaseContrast", c)
            }
        }

        SettingsRow {
            title: qsTr("Reduce transparency")
            subtitle: qsTr("Opaque surfaces instead of translucent ones.")
            Toggle {
                accessibleName: qsTr("Reduce transparency")
                checked: root.store.value("accessibility.reduceTransparency")
                onToggled: c => root.store.set("accessibility.reduceTransparency", c)
            }
        }
    }

    // The filters (ADR-0095; shell/platform/ColorFilter.js has the arithmetic and its sources). A row of colours stays under the
    // choice, drawn through the filter as everything is: one compares there instead of leaving the page.
    SettingsGroup {
        caption: qsTr("Colour Filters")
        footnote: (root.keys !== "" ? qsTr("%1 turns the filter off and on from anywhere.").arg(root.keys) + " " : "")
            + qsTr("Black, white and greys never change. Screenshots and shared screens keep the true colours.")

        SettingsRow {
            place: "color-filters"
            title: qsTr("Colour filter")
            subtitle: qsTr("Changes the colours of the whole screen, so that those you confuse look different.")
            Toggle {
                accessibleName: qsTr("Colour filter")
                checked: root.store.value("accessibility.colorFilter")
                onToggled: c => root.store.set("accessibility.colorFilter", c)
            }
        }

        SettingsRow {
            title: qsTr("Filter")
            ComboBox {
                inline: true
                accessibleName: qsTr("Filter")
                enabled: root.store.value("accessibility.colorFilter")
                model: [{id: "green-red", text: qsTr("Green and red (deuteranopia)")}, {id: "red-green", text: qsTr("Red and green (protanopia)")},
                    {id: "blue-yellow", text: qsTr("Blue and yellow (tritanopia)")}, {id: "greyscale", text: qsTr("Greyscale")}]
                value: root.store.value("accessibility.colorFilterKind")
                onPicked: id => root.store.set("accessibility.colorFilterKind", id)
            }
        }

        SettingsRow {
            title: qsTr("Strength")
            wide: true
            LabelledSlider {
                width: parent.width
                title: qsTr("Strength of the filter")
                enabled: root.store.value("accessibility.colorFilter")
                labels: [{text: qsTr("Light"), at: 0}, {text: qsTr("Full"), at: 1}]
                slider.from: 10
                slider.to: 100
                slider.stepSize: 10 / 90
                slider.value: Math.round(root.store.value("accessibility.colorFilterStrength") * 100)
                onMoved: v => {
                    const tens = Math.round(v / 10);
                    root.store.setSoon("accessibility.colorFilterStrength", tens / 10);
                    slider.local = tens * 10;
                }
                slider.onReleased: root.store.flush()
            }
        }

        SettingsRow {
            title: qsTr("Colours to compare")
            Row {
                spacing: Tokens.spacingSm
                Accessible.ignored: true
                Repeater {
                    model: Tokens.iconModeTintColors
                    delegate: Rectangle {
                        required property color modelData
                        width: Tokens.settingsColorDotSize
                        height: width
                        radius: width / 2
                        color: modelData
                    }
                }
            }
        }
    }

    SettingsGroup {
        caption: qsTr("Text")
        footnote: qsTr("Text size makes text larger everywhere: the menu bar, menus, Settings and apps.")

        // A pop-up, as the zoom level's: at the larger sizes four segments cut their own names (audit 2, A2b-12), and the person who
        // needs large text could no longer read where they are.
        SettingsRow {
            place: "text-size"
            title: qsTr("Text size")
            ComboBox {
                inline: true
                accessibleName: qsTr("Text size")
                model: [{id: "1", text: qsTr("100%")}, {id: "1.1", text: qsTr("110%")}, {id: "1.2", text: qsTr("120%")}, {id: "1.3", text: qsTr("130%")}]
                value: String(root.store.value("accessibility.textSize"))
                onPicked: id => root.store.set("accessibility.textSize", Number(id))
            }
        }
    }

    // The warning for a pair that is hard to see, first in the footnote: words, never the colour alone.
    function contrastText(): string {
        return qsTr("The fill and the outline are close in brightness (%1:1, under %2:1): the pointer may be hard to see. Your colours are kept.")
            .arg(PointerColors.ratioFloor(root.outlineColor, root.fillColor).toLocaleString(Qt.locale(), "f", 1))
            .arg(Number(Tokens.cursorMinContrast).toLocaleString(Qt.locale(), "f", 0));
    }

    function statusText(): string {
        return themeStatus.result === "failed" ? root.failureText()
            : themeStatus.result === "building" && root.customColors ? qsTr("Applying the new pointer colours…")
            : qsTr("The pointer changes as you drag, and apps that use the system pointer follow it. Without the Grassfield window extension the pointer changes the next time it changes shape. Apps that draw their own pointer keep the previous size and colours until you quit and reopen them.");
    }

    SettingsGroup {
        caption: qsTr("Pointer")
        footnote: root.lowContrast ? root.contrastText() + "\n" + root.statusText() : root.statusText()

        // A slider row (SettingsRow.wide) with Normal and Large under its ends.
        SettingsRow {
            place: "pointer"
            title: qsTr("Pointer size")
            wide: true
            LabelledSlider {
                width: parent.width
                title: qsTr("Pointer size")
                labels: [{text: qsTr("Normal"), at: 0}, {text: qsTr("Large"), at: 1}]
                slider.from: PointerSize.MIN
                slider.to: PointerSize.MAX
                slider.stepSize: PointerSize.STEP / (PointerSize.MAX - PointerSize.MIN)
                slider.value: root.store.value("pointer.size")
                // The knob shows the snapped size at once; the store is written a few times a second while it is dragged.
                onMoved: v => {
                    const snapped = PointerSize.snap(v);
                    root.store.setSoon("pointer.size", snapped);
                    slider.local = snapped;
                }
                slider.onReleased: root.store.flush()
            }
        }

        SettingsRow {
            title: qsTr("Pointer outline colour")
            ColorWell {
                anchors.verticalCenter: parent.verticalCenter
                accessibleName: qsTr("Pointer outline colour")
                color: root.outlineColor
                presets: root.presets
                onEdited: c => root.store.set("pointer.outlineColor", c)
            }
        }

        SettingsRow {
            title: qsTr("Pointer fill colour")
            ColorWell {
                anchors.verticalCenter: parent.verticalCenter
                accessibleName: qsTr("Pointer fill colour")
                color: root.fillColor
                presets: root.presets
                onEdited: c => root.store.set("pointer.fillColor", c)
            }
        }

        SettingsRow {
            title: ""
            // One preview of the pointer in the chosen colours (the pointer is one thing: one preview beside Reset Colour).
            PointerPreview {
                anchors.verticalCenter: parent.verticalCenter
                outlineColor: root.outlineColor
                fillColor: root.fillColor
                lowContrast: root.lowContrast
            }
            Button {
                text: qsTr("Reset Colour")
                enabled: root.customColors
                onClicked: {
                    root.store.set("pointer.outlineColor", PointerColors.DEFAULT_OUTLINE);
                    root.store.set("pointer.fillColor", PointerColors.DEFAULT_FILL);
                }
            }
        }

        SettingsRow {
            visible: root.canFindPointer
            title: qsTr("Shake to find the pointer")
            subtitle: qsTr("A ring closes on the pointer when you shake it.")
            Toggle {
                accessibleName: qsTr("Shake to find the pointer")
                checked: root.store.value("accessibility.findPointer")
                onToggled: c => root.store.set("accessibility.findPointer", c)
            }
        }

        SettingsRow {
            visible: root.canShowClicks
            title: qsTr("Show clicks")
            subtitle: qsTr("A ring opens where you press a button, on the screen and in what you share or record.")
            Toggle {
                accessibleName: qsTr("Show clicks")
                checked: root.store.value("accessibility.showClicks")
                onToggled: c => root.store.set("accessibility.showClicks", c)
            }
        }
    }
}
