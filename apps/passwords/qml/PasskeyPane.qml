import QtQuick
import Grassfield.Ui

// The passkeys' part of the window: the switch with what it does, then the passkey chosen in the list, or why there is none.
Flickable {
    id: root

    // Main.qml.
    required property var win
    readonly property var backend: root.win.backend.passkeys
    readonly property var entry: root.backend.entry
    readonly property bool chosen: root.backend.current !== ""

    contentHeight: column.height + 2 * Tokens.spacingLg
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}

    FocusInView {
        view: root
    }

    component Box: Rectangle {
        width: parent ? parent.width : 0
        radius: Tokens.radiusGroup
        color: Appearance.colors.groupFill
        border.width: Appearance.increaseContrast ? Tokens.controlBorderWidth : 0
        border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    component Words: Text {
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyBodyLineHeight
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
    }

    Column {
        id: column
        x: Tokens.spacingLg
        y: Tokens.spacingLg
        width: Math.min(root.width - 2 * x, Tokens.passwordsDetailMaxWidth)
        spacing: Tokens.spacingLg

        Box {
            height: about.y + about.height + Tokens.spacingMd

            Words {
                id: name
                x: Tokens.settingsRowInset
                y: Tokens.spacingMd
                width: use.x - x - Tokens.spacingMd
                text: qsTr("Use Grassfield for passkeys in the browsers")
                Accessible.ignored: true
            }
            Toggle {
                id: use
                objectName: "usePasskeys"
                x: parent.width - width - Tokens.settingsRowInset
                y: name.y + Math.round((Tokens.typographyBodyLineHeight - height) / 2)
                enabled: root.backend.known && !root.backend.busy
                checked: root.backend.on
                accessibleName: name.text
                Accessible.description: about.text
                onToggled: on => root.win.act(() => root.backend.turn(on))
            }
            Words {
                id: about
                objectName: "aboutPasskeys"
                x: name.x
                y: name.y + name.height + Tokens.spacingXs
                width: parent.width - 2 * x
                text: qsTr("Chromium, Firefox and the browsers made from them can then make and use passkeys that the Vault of this computer keeps, each time after your password or your fingerprint. Sanaga can’t yet. Passkeys aren’t synced to your other devices: keep another way to sign in to each site.")
                lineHeight: Tokens.typographyCaptionLineHeight
                color: Appearance.windowSecondary
                font.pixelSize: Tokens.typographyCaptionSize
                font.weight: Tokens.typographySmallWeight
            }
        }

        Item {
            objectName: "broken"
            visible: root.backend.known && root.backend.broken && !root.backend.busy
            width: parent.width
            height: Math.max(sign.height, brokenText.implicitHeight)

            Icon {
                id: sign
                name: "exclamationmark-triangle"
                size: Tokens.menuIconSize
                color: Appearance.colors.text
            }
            Words {
                id: brokenText
                x: sign.width + Tokens.spacingSm
                width: parent.width - x
                text: qsTr("Passkeys are on, but nothing answers the browsers. Turn them off, then on again.")
            }
        }

        Text {
            objectName: "passkeyTitle"
            visible: root.chosen
            width: parent.width
            text: root.entry.site ?? ""
            textFormat: Text.PlainText
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 3
            elide: Text.ElideRight
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyTitleLineHeight
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyTitleSize
            font.weight: Tokens.typographyTitleWeight
            Accessible.role: Accessible.Heading
            Accessible.name: text
        }
        Box {
            visible: root.chosen
            height: facts.height

            Column {
                id: facts
                width: parent.width

                Fact {
                    label: qsTr("Account")
                    value: root.entry.account !== "" ? (root.entry.account ?? "") : qsTr("An account without a name")
                    last: !added.visible
                }
                Fact {
                    id: added
                    objectName: "passkeyAdded"
                    visible: value !== ""
                    //: The date a passkey was made.
                    label: qsTr("Added")
                    value: root.entry.added ?? ""
                    last: true
                }
            }
        }
        Button {
            objectName: "removePasskey"
            visible: root.chosen
            enabled: !root.backend.busy
            push: true
            destructive: true
            text: qsTr("Remove…")
            onClicked: root.win.askDelete()
        }

        StateMessage {
            objectName: "passkeyState"
            readonly property bool locked: root.backend.state === "locked"
            readonly property bool failed: root.backend.state === "failed"
            readonly property bool none: root.backend.total === 0
            visible: !root.chosen
            width: parent.width
            height: implicitHeight
            busy: root.backend.state === "opening"
            glyph: locked ? "lock" : "key"
            text: busy ? qsTr("Reading the passkeys…") : locked ? qsTr("The Vault is locked") : failed ? qsTr("The passkeys could not be read") : none ? qsTr("No passkeys yet") : qsTr("Choose a passkey")
            detail: busy || failed ? "" : locked ? qsTr("Your passkeys are in it. It usually opens with your session.")
                : !none ? qsTr("The Vault keeps its key. This window never shows it.")
                : root.backend.on ? qsTr("Sites that offer them say so in the settings of your account, often next to the password.")
                : qsTr("Once this is on, sites that offer them say so in the settings of your account.")
            actionText: locked ? qsTr("Unlock…") : failed ? qsTr("Try Again") : ""
            onActionTriggered: root.win.act(() => locked ? root.win.backend.unlock() : root.backend.refresh())
        }
    }
}
