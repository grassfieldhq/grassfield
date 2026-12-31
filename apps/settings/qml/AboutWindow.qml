pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Grassfield.Ui
import "General.js" as General

// About Grassfield (cahier des charges § 4.8 lexicon and R-5.3.2; ADR-0040 ID-19 as amended by the UI audit of 2026-12-09): a
// small window of fixed size that `grassfield-settings --about` opens (the shell's Grassfield menu starts it; one Settings per
// user, src/settingsinstance.h, so one About window and one Settings window, in the same process). Grassfield first: a band of
// the Grassfield artwork in the appearance's light (the brand's picture), the mark in the brand green (the default accent's
// green, whatever accent is chosen; IQ-B1 B) beside "Grassfield" (the large heading role) and the version under
// them; then the computer's facts in two columns (Computer: hostname1's model name; processor, memory and graphics:
// AboutFacts, the lines of Settings > General > About); Details in Settings, which brings the one Settings window to General >
// About (it was "More Info…", the form of another system's About window: UI audit of 2026-12-09, 5.10);
// "Built for Omarchy · based on Arch Linux" (master-prompt §14). Nothing waits on the GUI thread (hostname1 and lspci answer
// asynchronously); the window maps once both have answered, at the latest after settings.aboutWindowRevealTimeout with what
// it has, a late line then filling in (P-2, P-6), and says so once in the log (P-8).
Window {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(root, Screen.devicePixelRatio)
    // Set by the launcher (src/main.cpp).
    required property var backend
    // The running Settings (src/settingsinstance.h): Details in Settings asks it for the Settings window at General > About.
    required property var instance
    // ADR-0015: the titlebar-only style of Show Card; the compositor plugin draws no titlebar on it, and the shell finds this
    // window by its role to bring it forward (shell/services/SettingsApp.qml openAbout).
    property string gfChromeRole: "info"
    // hostname1's answer (General.parseHost), null until it came or when it failed; `hostDone` once it came.
    property var host: null
    property bool hostDone: false
    // hostname1 and lspci have both answered.
    readonly property bool answered: root.hostDone && root.facts.graphicsDone
    // They answered, or the wait ran out: the window maps.
    property bool ready: false

    readonly property AboutFacts facts: AboutFacts {
        backend: root.backend
    }
    readonly property color brandGreen: Appearance.dark ? Tokens.colorDark.accent : Tokens.colorLight.accent
    readonly property int fixedHeight: Math.ceil(toolbar.height + content.implicitHeight + Tokens.spacingLg)

    function reveal(how: string): void {
        if (root.ready)
            return;
        root.ready = true;
        console.info("grassfield-settings: About This Computer shown (" + how + ")");
    }

    title: qsTr("About Grassfield")
    width: Tokens.settingsAboutWindowWidth
    height: root.fixedHeight
    minimumWidth: Tokens.settingsAboutWindowWidth
    maximumWidth: Tokens.settingsAboutWindowWidth
    minimumHeight: root.fixedHeight
    maximumHeight: root.fixedHeight
    visible: root.ready
    color: Appearance.colors.windowBackground

    Component.onCompleted: root.backend.busQuery("host.state", "about.host")

    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag !== "about.host")
                return;
            root.host = ok ? General.parseHost(output) : null;
            root.hostDone = true;
        }
    }

    onAnsweredChanged: {
        if (root.answered)
            root.reveal((root.host ? "hostname1" : "no hostname1") + " and " + (root.facts.graphics !== "" ? "lspci" : "no lspci") + " answered");
    }

    Timer {
        interval: Tokens.settingsAboutWindowRevealTimeout
        running: !root.ready
        onTriggered: root.reveal("the wait ran out: " + (root.hostDone ? "" : "hostname1 ") + (root.facts.graphicsDone ? "" : "lspci ") + "still to answer")
    }

    ConfigStore {
        id: cfg
        backend: root.backend
    }

    SettingsAppearance {
        backend: root.backend
        config: cfg
    }

    Shortcut {
        sequences: ["Ctrl+W", "Esc"]
        enabled: root.active
        onActivated: root.close()
    }

    // A label and its value, the label right-aligned in the left column. With `full` (the processor, its name alone,
    // shortened: integrator nested pass of 85c2c10, its name and thread count wrapped to three lines in French) the value stays
    // on one line, cut in the middle, and `full` shows in a tooltip (factTip) while the pointer rests on it, when the value was
    // shortened (`shortened`) or cut.
    component FactRow: Item {
        id: fact

        property string label: ""
        property string value: ""
        property string full: ""
        property bool shortened: false
        readonly property bool tip: fact.full !== "" && valueHover.hovered && (fact.shortened || valueText.truncated)
        readonly property real valueX: valueText.x

        width: content.width
        height: Math.max(labelText.implicitHeight, valueText.implicitHeight)
        visible: fact.value !== ""
        Accessible.role: Accessible.StaticText
        Accessible.name: qsTr("%1: %2").arg(fact.label).arg(fact.value)

        ElidedText {
            id: labelText
            width: Math.round(fact.width * Tokens.settingsAboutWindowLabelColumn)
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideLeft
            textFormat: Text.PlainText
            text: fact.label
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            Accessible.ignored: true
        }

        Text {
            id: valueText
            x: labelText.width + Tokens.spacingSm
            width: fact.width - x
            wrapMode: fact.full !== "" ? Text.NoWrap : Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            elide: fact.full !== "" ? Text.ElideMiddle : Text.ElideNone
            textFormat: Text.PlainText
            text: fact.value
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            Accessible.ignored: true

            HoverHandler {
                id: valueHover
                enabled: fact.full !== ""
            }
        }
    }

    // No title on the bar: the window's heading says it; a window of fixed size: no zoom, no minimize, a double-click does
    // nothing.
    UnifiedToolbar {
        id: toolbar
        width: parent.width
        window: root
        style: "titlebar"
        title: root.title
        showTitle: false
        canMinimize: false
        doubleClickAction: "none"
    }

    Binding {
        target: toolbar.controls
        property: "canZoom"
        value: false
    }

    Column {
        id: content

        anchors.top: toolbar.bottom
        x: Tokens.spacingLg
        width: parent.width - 2 * Tokens.spacingLg
        topPadding: Tokens.settingsAboutWindowPictureTop
        spacing: Tokens.spacingXs

        // The brand's picture: the Grassfield artwork in the appearance's light, a band across the window with the artwork's
        // corners.
        Item {
            id: artBand
            objectName: "aboutArtwork"
            width: parent.width
            height: Tokens.settingsAboutWindowArtHeight
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                // The mask's edge is smoothed, not cut at a threshold (audit 2, A2b-16: steps in the corners at 1.5).
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
                maskSource: artMask
            }
            Accessible.ignored: true

            GrassfieldArtwork {
                anchors.fill: parent
                variant: WallpaperConfig.artworkVariantFor("grassfield", "automatic", Appearance.dark, "")
            }
        }

        Rectangle {
            id: artMask
            visible: false
            layer.enabled: true
            width: artBand.width
            height: artBand.height
            radius: Tokens.radiusArtwork
        }

        Item {
            width: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
            height: Tokens.spacingMd
        }

        // The mark and the name: Grassfield's lockup, the name in the large heading role (R-5.3.2, the brand), centred.
        Row {
            id: lockup
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Tokens.spacingSm

            GrassfieldMark {
                id: mark
                anchors.verticalCenter: parent.verticalCenter
                size: Tokens.settingsAboutWindowMarkSize
                // The optical drawing at every Text Size: the size follows Text Size (30 to 39) across mark.fullFrom.
                version: "optical"
                color: root.brandGreen
            }

            Heading {
                id: brandName
                objectName: "aboutHeading"
                role: "large"
                width: Math.min(implicitWidth, content.width - mark.width - lockup.spacing)
                text: qsTr("Grassfield")
            }
        }

        ElidedText {
            objectName: "aboutVersion"
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: qsTr("Version %1").arg(root.backend.appVersion)
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCalloutSize
        }

        Item {
            width: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
            height: Tokens.spacingLg
        }

        FactRow {
            label: qsTr("Computer")
            value: General.modelName(root.host)
        }
        FactRow {
            id: processorRow
            label: qsTr("Processor")
            value: root.facts.processorShort
            full: root.facts.processorName
            shortened: root.facts.processorShort !== root.facts.processorName
        }
        FactRow {
            label: qsTr("Memory")
            value: root.facts.memory
        }
        FactRow {
            label: qsTr("Graphics card")
            value: root.facts.graphics
        }

        Item {
            width: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
            height: Tokens.spacingMd
        }

        Button {
            anchors.horizontalCenter: parent.horizontalCenter
            push: true
            text: qsTr("Details in Settings")
            onClicked: root.instance.openSettings("about")
        }

        Item {
            width: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
            height: Tokens.spacingMd
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            textFormat: Text.PlainText
            text: qsTr("Built for Omarchy · based on %1").arg(root.facts.baseSystem)
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }

        // The dedication (Q-191): the same words as on José's own page, a sentence a line.
        Text {
            objectName: "aboutDedication"
            width: parent.width
            topPadding: Tokens.spacingXs
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            textFormat: Text.PlainText
            text: qsTr("José bears the name of a mother.\nHer face is drawn in her memory.")
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }
    }

    // The processor's full name (FactRow `full`) under its one-line value after the shared delay, kept inside the window;
    // declared last so that it shows over the rows below.
    Tooltip {
        id: factTip
        objectName: "factTip"
        readonly property point place: processorRow.tip ? processorRow.mapToItem(root.contentItem, processorRow.valueX, processorRow.height) : Qt.point(0, 0)
        text: processorRow.full
        shown: processorRow.tip
        x: Math.round(Math.max(Tokens.spacingXs, Math.min(root.width - width - Tokens.spacingXs, place.x)))
        y: Math.round(place.y + Tokens.spacingXs)
        z: 10
    }
}
