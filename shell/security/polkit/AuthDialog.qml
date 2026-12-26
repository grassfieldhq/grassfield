pragma ComponentBehavior: Bound
pragma Translator: "AuthDialog" // docs/specs/i18n.md
import QtQuick
import Grassfield.Ui
import qs.security

// Authorization sheet for one polkit request, in the one form of every alert (Grassfield.Ui's AlertFrame: docs/design-system.md
// section 12.10; the UI audit of 2026-12-09, section 10.5). What tells it from any other alert is its content, the security
// process's marks: the Grassfield lock in the alert's symbol frame and the fixed title "Authentication required", which no
// secret sheet ever shows (ADR-0035 9-18), over the dimmed screen of its window (AuthAgent). From the top: the lock (and the
// action's own icon at the row's end, when polkit names one), the title, the request in plain words, the sentence that says what
// to do, the identity, the password field, the feedback line, Details (the action ID and the program polkit will run), Cancel
// and Allow (the default). Every string that comes from the requester or polkit is rendered as plain text (no rich text, no
// remote images), flattened to one line by the model and capped in rendered lines here (past the cap the request scrolls: none of it is
// cut), so the sheet has a bounded height and its buttons always stay visible. Esc cancels.
FocusScope {
    id: root

    required property AuthDialogModel model
    // Image URL of the action's icon (AuthAgent resolves model.iconName in the icon theme), or "".
    property url appIconSource: ""
    // Set by AuthAgent for a request that arrived while the session was locked (AuthDialogModel.heldNotice), else "".
    property string heldNotice: ""
    // False while AuthAgent keeps the keys on its sink: the field, the identity rows and Details take no focus and no key,
    // whatever focuses them and whether or not the window has the keyboard yet (check of c1ca44f, M2). Cancel stays clickable.
    property bool inputEnabled: true

    readonly property real cornerRadius: frame.cornerRadius
    readonly property Item surface: frame.surface
    // The frame as drawn during its entrance (it grows from motion.alertFrom while it fades in): the host's blur region follows
    // its scale and comes from half its fade (owner decision Q-47; UI audit of 2026-12-12, C3 and O6).
    readonly property real frameScale: frame.scale
    readonly property real frameOpacity: frame.opacity
    // Rendered line caps of untrusted text (elided past them; the request scrolls past messageLines or storeLines) and visible
    // identity rows.
    readonly property int messageLines: 4
    readonly property int storeLines: 8
    readonly property int detailLines: 2
    readonly property int identityRows: 4

    width: frame.width
    height: frame.height
    Accessible.role: Accessible.Dialog
    Accessible.name: qsTr("Authentication required")
    Accessible.description: root.model.message

    Keys.onEscapePressed: root.model.cancel()

    // Not while the input is disabled: forcing the focus onto a disabled field would still move this scope's focus to it.
    function focusField(): void {
        if (root.inputEnabled)
            field.forceActiveFocus();
    }

    Component.onCompleted: focusField()

    Connections {
        target: root.model

        function onClearRequested(): void {
            field.clear();
        }

        function onFailed(): void {
            shakeAnimation.restart();
            root.focusField();
        }

        // PAM stopped awaiting the device because its password prompt came: the field takes the focus again (not when the
        // request ended). Through focusField, so never while the input is disabled (AuthAgent's key sink); and the focus an
        // item gets in the agent's window reaches the keyboard only when that window holds it, which it does only while the
        // sheet is shown and not held, or held and clicked past its guard (AuthAgent `takesKeys`; lock_surfaces.sh pins both).
        function onAwaitingDeviceChanged(): void {
            if (!root.model.awaitingDevice && root.model.responseRequired)
                root.focusField();
        }
    }

    AlertFrame {
        id: frame

        // The symbol row: the Grassfield lock in the alert's symbol frame, the authorization sheet's own mark (never on a secret
        // sheet), and the action's icon on its own at the row's end when the action's polkit definition names a theme icon that
        // exists (no badge on it). It is not the icon of the program that asked (polkit does not give it here).
        Item {
            objectName: "polkitIcon"
            width: parent.width
            height: Tokens.panelAlertIconFrame

            Item {
                width: Tokens.panelAlertIconFrame
                height: Tokens.panelAlertIconFrame

                Icon {
                    objectName: "polkitLock"
                    anchors.centerIn: parent
                    name: "lock"
                    size: Tokens.panelAlertIconGlyph
                    // The text colour: the security modules read no accent glass (gate A2's rule).
                    color: Appearance.colors.text
                }
            }

            Image {
                id: appIcon
                objectName: "polkitAppIcon"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.polkitIconSize
                height: Tokens.polkitIconSize
                source: root.appIconSource
                sourceSize: Qt.size(Tokens.polkitIconSize * 2, Tokens.polkitIconSize * 2)
                fillMode: Image.PreserveAspectFit
                // Off the GUI thread (review of 100692f): a file swapped after its check can stall only the loader.
                asynchronous: true
                visible: status === Image.Ready
                Accessible.ignored: true
            }
        }

        // The sheet's own title, fixed: Grassfield's words, never the requester's.
        Text {
            objectName: "polkitTitle"
            width: parent.width
            textFormat: Text.PlainText
            text: qsTr("Authentication required")
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyTitleWeight
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            Accessible.role: Accessible.Heading
            Accessible.name: text
        }

        // The request, never cut: past messageLines (storeLines for Grassfield Store's, which names every package it will install or
        // remove: SD2; the helper takes up to 64 names) it scrolls, by the wheel, a drag, its scroll bar, and the arrow keys,
        // Page Up/Down, Home and End once Tab reaches it. Assistive technologies read it whole. The model caps its characters.
        Item {
            width: parent.width
            height: messageView.height

            Flickable {
                id: messageView
                objectName: "polkitMessageView"

                readonly property real lineStep: message.lineCount > 0 ? message.implicitHeight / message.lineCount : 0
                readonly property int shownLines: root.model.storeRequest ? root.storeLines : root.messageLines
                readonly property bool scrolls: contentHeight > height

                function scrollTo(y: real): void {
                    contentY = Math.max(0, Math.min(y, contentHeight - height));
                }

                width: parent.width
                height: message.lineCount > shownLines ? shownLines * lineStep : message.implicitHeight
                contentWidth: width
                contentHeight: message.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: scrolls
                activeFocusOnTab: scrolls
                // No focus while AuthAgent keeps the keys on its sink (as the identity rows).
                enabled: root.inputEnabled

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Down)
                        scrollTo(contentY + lineStep);
                    else if (event.key === Qt.Key_Up)
                        scrollTo(contentY - lineStep);
                    else if (event.key === Qt.Key_PageDown)
                        scrollTo(contentY + height);
                    else if (event.key === Qt.Key_PageUp)
                        scrollTo(contentY - height);
                    else if (event.key === Qt.Key_Home)
                        scrollTo(0);
                    else if (event.key === Qt.Key_End)
                        scrollTo(contentHeight);
                    else
                        return;
                    event.accepted = true;
                }

                ElidedText {
                    id: message
                    objectName: "polkitMessage"
                    // The caller's text stays inside its frame (ADR-0035): no tooltip, which would draw it above the sheet, outside the frame.
                    tipEnabled: false
                    width: messageView.width
                    textFormat: Text.PlainText
                    text: root.model.message !== "" ? root.model.message : qsTr("An application wants to make changes.")
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                    font.weight: Tokens.typographySmallWeight
                    wrapMode: Text.Wrap
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Tokens.typographyBodyLineHeight
                    // Every line (fewer lines than characters).
                    maximumLineCount: Math.max(1, text.length)
                    elide: Text.ElideRight
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                    // A new request starts at its first line.
                    onTextChanged: messageView.contentY = 0
                }
            }

            ScrollBar {
                flickable: messageView
                anchors.right: parent.right
                height: messageView.height
            }

            FocusRing {
                shapeRadius: Tokens.radiusControl
                visible: messageView.activeFocus
            }
        }

        // Who will make the change, in plain words, when the model reads the program from the request (Grassfield Store's
        // helper, SD2): its path is under Details.
        Text {
            objectName: "polkitProgramSentence"
            width: parent.width
            textFormat: Text.PlainText
            text: root.model.programSentence
            visible: text !== ""
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographySmallWeight
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        Text {
            objectName: "polkitHeldNotice"
            width: parent.width
            textFormat: Text.PlainText
            text: root.heldNotice
            visible: root.heldNotice !== ""
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            font.weight: Tokens.typographyTitleWeight
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        Text {
            width: parent.width
            textFormat: Text.PlainText
            // While PAM awaits a device, its own instruction is the feedback line under the field (never replaced here, so
            // pam_faillock's notice stays readable too).
            text: root.model.awaitingDevice ? qsTr("Follow the instruction below, or wait for the password field.") : root.model.passwordSentence
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
        }

        // Identity: a label for one, a choice for several (e.g. several admin users).
        ElidedText {
            width: parent.width
            textFormat: Text.PlainText
            text: qsTr("User: %1").arg(root.model.identityName)
            visible: root.model.identities.length <= 1 && root.model.identityName !== "" && !root.model.asksOther
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            elide: Text.ElideMiddle
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        // Identity names come from polkit/passwd: plain-text rows, not rich-text buttons. At most identityRows are visible;
        // more scroll. The rows sit inside the list by the focus ring's width, so the ring of a focused row (outside it, as on
        // every control) is never cut by the list's edges.
        Flickable {
            id: identityList
            enabled: root.inputEnabled
            width: parent.width
            height: Math.min(identityColumn.implicitHeight, root.identityRows * Tokens.menuItemHeight + 2 * identityColumn.padding)
            visible: root.model.identities.length > 1
            clip: true
            contentHeight: identityColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            Column {
                id: identityColumn
                width: identityList.width
                // Room for the focus ring outside a row (FocusRing's outset: the gap, then the ring), so the list never cuts it.
                padding: Tokens.controlFocusOutline + Tokens.controlFocusGap

                Repeater {
                    model: root.model.identities.length > 1 ? root.model.identities : []

                    Item {
                        id: identityRow

                        required property var modelData
                        readonly property bool selected: modelData === root.model.selectedIdentity

                        width: identityColumn.width - 2 * identityColumn.padding
                        height: Tokens.menuItemHeight
                        activeFocusOnTab: true
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: qsTr("Authenticate as %1").arg(identityName.text)
                        Accessible.checkable: true
                        Accessible.checked: selected
                        Accessible.onPressAction: root.model.selectIdentity(modelData)
                        Keys.onSpacePressed: root.model.selectIdentity(modelData)
                        // Keep the focused row, and its ring, inside the visible rows.
                        onActiveFocusChanged: {
                            if (activeFocus)
                                identityList.contentY = Math.max(0, Math.min(y - identityColumn.padding, identityList.contentHeight - identityList.height));
                        }

                        // The selected row's plate, on the row role's corner (docs/design-system.md section 6.1).
                        Rectangle {
                            objectName: "polkitIdentityPlate"
                            anchors.fill: parent
                            radius: Tokens.radiusHighlight
                            color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
                            visible: identityRow.selected
                        }

                        // The keyboard focus ring outside the row, chosen or not (a row takes the focus from Tab only: a click
                        // selects it without focusing it).
                        FocusRing {
                            objectName: "polkitIdentityRing"
                            shapeRadius: Tokens.radiusHighlight
                            visible: identityRow.activeFocus
                        }

                        Icon {
                            id: check
                            x: Tokens.spacingSm
                            anchors.verticalCenter: parent.verticalCenter
                            name: "checkmark"
                            size: Tokens.menuIconSize
                            color: Appearance.colors.text
                            visible: identityRow.selected
                        }

                        ElidedText {
                            id: identityName
                            anchors {
                                left: check.right
                                leftMargin: Tokens.spacingSm
                                right: parent.right
                                rightMargin: Tokens.spacingSm
                                verticalCenter: parent.verticalCenter
                            }
                            textFormat: Text.PlainText
                            text: root.model.identityLabel(identityRow.modelData)
                            color: Appearance.colors.text
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                            elide: Text.ElideMiddle
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.model.selectIdentity(identityRow.modelData)
                        }
                    }
                }
            }
        }

        Item {
            id: fieldHolder
            width: parent.width
            height: Tokens.panelAlertFieldHeight

            PasswordField {
                id: field
                // Not while PAM awaits a device and asks nothing (AuthDialogModel.awaitingDevice: a fingerprint, a security
                // key): a password typed then would go nowhere. It takes the focus back once PAM asks (onAwaitingDeviceChanged).
                enabled: root.inputEnabled && !root.model.awaitingDevice
                x: 0
                width: parent.width
                height: parent.height
                placeholder: root.model.fieldName
                accessibleName: placeholder
                reveal: root.model.responseVisible
                busy: root.model.submitted
                onSubmitted: password => root.model.submit(password)
            }

            // The wrong-password cue of the lock face (Grassfield.Ui's ShakeCue, docs/design-system.md section 8): the field shakes,
            // or under Reduce Motion its box dims and comes back within motion.reducedMax. Display only: nothing waits for it
            // (onFailed restores the focus at once).
            ShakeCue {
                id: shakeAnimation
                target: field
                fadeTarget: fieldHolder
            }
        }

        ElidedText {
            width: parent.width
            textFormat: Text.PlainText
            text: root.model.feedback
            visible: text !== ""
            color: root.model.feedbackIsError ? Appearance.colors.danger : Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            maximumLineCount: root.detailLines
            elide: Text.ElideRight
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }

        // The identifiers polkit gives (the action ID, and the program it will run when the model reads it), under Details:
        // plain text, closed until asked for, reached with Tab. Not while AuthAgent keeps the keys on its sink.
        AlertDetails {
            id: details
            objectName: "polkitDetails"
            enabled: root.inputEnabled
            width: parent.width
            maximumLines: root.detailLines
            lines: [{key: "action", label: qsTr("Action"), value: root.model.actionId}, {key: "program", label: qsTr("Program"), value: root.model.program}]
        }

        footer: AlertButtons {
            width: parent.width

            Button {
                text: qsTr("Cancel")
                onClicked: root.model.cancel()
            }

            Button {
                text: qsTr("Allow")
                primary: true
                enabled: root.model.canSubmit
                onClicked: field.submit()
            }
        }
    }
}
