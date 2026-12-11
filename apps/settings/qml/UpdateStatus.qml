pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Updates' status (owner decision Q-40; docs/specs/updates.md U44; UI audit 2026-12-09, section 10.5): where the updates stand,
// as the first row of the pane's status group, in the voice of the shared state form (docs/design-system.md section 12.20):
//   - the indicator: the shared ProgressRing while a run goes on (its arc the run's percentage, the turning arc while nothing is
//     counted), the shared Spinner while a check runs, else a symbol of the shared set in the secondary colour;
//   - one sentence in sentence case (Inter 13/600: a status, never Fraunces), its detail line and, while a run goes on, the step
//     it is at in plain words (callout, secondary colour);
//   - the run's line under them: the shared ProgressBar, the same percentage as the ring (one value, two forms);
//   - one primary action, at most one other (Cancel, Set Up…, Allow…), and after a failure Show Details, which reveals the
//     programs' own text (selectable, plain text). That text is never the sentence: the pane words each kind of failure.
// Information is never carried by colour alone: the sentence says what the symbol shows.
Item {
    id: root

    property string text: ""
    property string detail: ""
    property string step: ""
    // A symbol of the shared set (Icon), "" for none; replaced by the ring while `progress`, by the spinner while `busy`.
    property string glyph: ""
    property bool busy: false
    // A run goes on: the ring and the line, at `percent` (0-100), turning while it is -1.
    property bool progress: false
    property int percent: -1
    // The one primary action ("" for none), and how it reads.
    property string actionText: ""
    property bool actionDestructive: false
    property bool actionEnabled: true
    // The other action ("" for none).
    property string secondaryText: ""
    property bool secondaryEnabled: true
    property bool secondaryDestructive: false
    // There is text of the programs' own to show (a failure): Show Details appears; `detailsText` is what it reveals, read by
    // the host when the details open (detailsShown), never before.
    property bool hasDetails: false
    property string detailsText: ""
    property bool detailsShown: false
    // A failure: announced as an alert to assistive technologies.
    property bool alert: false

    signal actionTriggered
    signal secondaryTriggered

    // A new failure closes the details of the last one.
    onHasDetailsChanged: root.detailsShown = false
    onTextChanged: root.detailsShown = false

    readonly property real textX: indicator.width + Tokens.spacingMd

    width: parent ? parent.width : implicitWidth
    implicitWidth: Tokens.settingsContentMaxWidth
    implicitHeight: column.implicitHeight + 2 * Tokens.spacingLg
    Accessible.role: root.alert ? Accessible.AlertMessage : (root.progress ? Accessible.ProgressBar : Accessible.StaticText)
    Accessible.name: root.detail !== "" ? root.text + " " + root.detail : root.text
    Accessible.description: root.step

    Column {
        id: column
        x: Tokens.settingsRowInset
        y: Tokens.spacingLg
        width: Math.max(0, root.width - 2 * Tokens.settingsRowInset)
        spacing: Tokens.spacingMd

        Item {
            width: parent.width
            height: Math.max(indicator.height, texts.implicitHeight)

            Item {
                id: indicator
                width: Tokens.controlProgressRingSize
                height: Tokens.controlProgressRingSize

                ProgressRing {
                    objectName: "updateRing"
                    anchors.fill: parent
                    visible: root.progress
                    indeterminate: root.percent < 0
                    value: Math.max(0, Math.min(100, root.percent)) / 100
                    Accessible.ignored: true
                }

                Spinner {
                    anchors.centerIn: parent
                    visible: !root.progress && root.busy
                    running: visible
                    color: Appearance.windowSecondary
                    Accessible.ignored: true
                }

                Icon {
                    anchors.centerIn: parent
                    visible: !root.progress && !root.busy && root.glyph !== ""
                    size: Tokens.stateMessageGlyphSize
                    name: root.glyph
                    color: Appearance.windowSecondary
                }
            }

            Column {
                id: texts
                x: root.textX
                width: Math.max(0, parent.width - root.textX)
                spacing: Tokens.softwareUpdateProgressStepGap

                Text {
                    objectName: "updateSentence"
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    text: root.text
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyHeadlineSize
                    font.weight: Tokens.typographyTitleWeight
                    Accessible.ignored: true
                }

                Text {
                    objectName: "updateDetail"
                    visible: root.detail !== ""
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    text: root.detail
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCalloutSize
                    Accessible.ignored: true
                }

                Text {
                    objectName: "updateStep"
                    visible: root.step !== ""
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    text: root.step
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCalloutSize
                    Accessible.ignored: true
                }
            }
        }

        ProgressBar {
            objectName: "updateLine"
            visible: root.progress
            x: root.textX
            width: Math.max(0, parent.width - root.textX)
            from: 0
            to: 100
            value: Math.max(0, root.percent)
            indeterminate: root.percent < 0
            accessibleName: root.text
        }

        // The actions wrap under one another when the row is narrow (French, 1366 x 768, a larger text size).
        // Shown from the host's values, never from the buttons' own visibility (a hidden Flow hides them in turn).
        Flow {
            visible: root.actionText !== "" || root.secondaryText !== "" || root.hasDetails
            x: root.textX
            width: Math.max(0, parent.width - root.textX)
            spacing: Tokens.spacingSm

            Button {
                id: primary
                objectName: "updateAction"
                visible: root.actionText !== ""
                primary: !root.actionDestructive
                destructive: root.actionDestructive
                push: true
                enabled: root.actionEnabled
                text: root.actionText
                onClicked: root.actionTriggered()
            }

            Button {
                id: secondary
                objectName: "updateSecondary"
                visible: root.secondaryText !== ""
                destructive: root.secondaryDestructive
                push: true
                enabled: root.secondaryEnabled
                text: root.secondaryText
                onClicked: root.secondaryTriggered()
            }

            Button {
                id: disclose
                objectName: "updateDisclose"
                visible: root.hasDetails
                push: true
                text: root.detailsShown ? qsTr("Hide Details") : qsTr("Show Details")
                Accessible.description: qsTr("What the update programs wrote, as they wrote it")
                onClicked: root.detailsShown = !root.detailsShown
            }
        }

        // The programs' own text, selectable so it can be copied into a report; read-only, plain text, never a link.
        TextEdit {
            objectName: "updateDetails"
            visible: root.detailsShown && root.hasDetails
            x: root.textX
            width: Math.max(0, parent.width - root.textX)
            readOnly: true
            selectByMouse: true
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            text: root.detailsText !== "" ? root.detailsText : qsTr("The update programs left no text to show.")
            color: Appearance.windowSecondary
            selectionColor: Appearance.highlight
            selectedTextColor: Appearance.highlightText
            font.family: Tokens.typographyMonoFamily
            font.pixelSize: Tokens.typographyCaptionSize
            activeFocusOnTab: true
            Accessible.role: Accessible.EditableText
            Accessible.readOnly: true
            Accessible.name: qsTr("Details")
        }
    }
}
