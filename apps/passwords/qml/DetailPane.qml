pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "CodeText.js" as CodeText

// The password chosen: its site, its user name, the password and the one-time code (hidden until the person confirmed that it is them), when it was changed, and
// what is to be said of it. A secret is a plain text that cannot be selected: it leaves by its Copy button only, marked and for a minute. A code that stands alone
// has the same pane, without a password.
Flickable {
    id: root

    // Main.qml.
    required property var win
    readonly property var backend: root.win.backend
    readonly property var entry: root.backend.entry
    readonly property bool login: root.entry.kind === "login"
    // A one-time code whose password is not here.
    readonly property bool lone: root.entry.kind === "code"
    readonly property bool shown: root.backend.shown !== ""
    readonly property var codes: root.backend.codes

    contentHeight: column.height + 2 * Tokens.spacingLg
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}

    FocusInView {
        view: root
    }

    Column {
        id: column
        x: Tokens.spacingLg
        y: Tokens.spacingLg
        width: Math.min(root.width - 2 * x, Tokens.passwordsDetailMaxWidth)
        spacing: Tokens.spacingLg

        Text {
            objectName: "detailTitle"
            width: parent.width
            text: root.entry.title ?? ""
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

        Column {
            objectName: "warnings"
            visible: root.entry.easy === true || root.entry.uses > 1
            width: parent.width
            spacing: Tokens.spacingXs

            Repeater {
                model: [root.entry.uses > 1 ? qsTr("Used for %n sites: whoever learns it on one can open the others.", "", root.entry.uses) : "",
                    root.entry.easy === true ? qsTr("Easy to guess: change it on the site, then here.") : ""].filter(text => text !== "")

                Item {
                    id: warning
                    required property string modelData
                    width: column.width
                    height: Math.max(sign.height, words.implicitHeight)

                    Icon {
                        id: sign
                        name: "exclamationmark-triangle"
                        size: Tokens.menuIconSize
                        color: Appearance.colors.text
                    }
                    Text {
                        id: words
                        x: sign.width + Tokens.spacingSm
                        width: parent.width - x
                        text: warning.modelData
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyBodyLineHeight
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                    }
                }
            }
        }

        Rectangle {
            width: parent.width
            height: facts.height
            radius: Tokens.radiusGroup
            color: Appearance.colors.groupFill
            border.width: Appearance.increaseContrast ? Tokens.controlBorderWidth : 0
            border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)

            Column {
                id: facts
                width: parent.width

                Fact {
                    label: root.login || root.lone ? qsTr("Site") : qsTr("Network place")
                    value: root.entry.site ? root.entry.site : root.entry.title ?? ""

                    Button {
                        objectName: "openSite"
                        visible: root.login
                        push: true
                        text: qsTr("Open")
                        Accessible.name: qsTr("Open the site")
                        onClicked: root.win.act(() => root.backend.openSite())
                    }
                }
                Fact {
                    label: root.lone ? qsTr("Account") : qsTr("User name")
                    value: root.entry.user !== "" ? (root.entry.user ?? "") : qsTr("None")

                    Button {
                        objectName: "copyUser"
                        visible: root.entry.user !== ""
                        push: true
                        text: qsTr("Copy")
                        Accessible.name: root.lone ? qsTr("Copy the account") : qsTr("Copy the user name")
                        onClicked: root.win.act(() => root.backend.copyUser())
                    }
                }
                Fact {
                    objectName: "password"
                    visible: !root.lone
                    label: qsTr("Password")
                    // As many dots for every password: the length is not to be read before the confirmation.
                    value: root.shown ? root.backend.shown : "●●●●●●●●"
                    spoken: root.shown ? root.backend.shown : qsTr("hidden")
                    last: !code.visible && changed.value === "" && !profile.visible

                    Button {
                        objectName: "show"
                        push: true
                        enabled: !root.backend.waiting
                        text: root.shown ? qsTr("Hide") : qsTr("Show")
                        Accessible.name: root.shown ? qsTr("Hide the password") : qsTr("Show the password")
                        onClicked: root.win.act(() => root.shown ? root.backend.conceal() : root.backend.reveal())
                    }
                    Button {
                        objectName: "copyPassword"
                        push: true
                        enabled: !root.backend.waiting
                        text: qsTr("Copy")
                        Accessible.name: qsTr("Copy the password")
                        onClicked: root.win.act(() => root.backend.copyPassword())
                    }
                }
                Fact {
                    id: code
                    objectName: "code"
                    readonly property bool there: root.entry.code === true
                    readonly property bool shown: root.codes.shown !== ""
                    visible: root.login || root.lone
                    //: A code of six digits that a site asks for after the password, and that changes every 30 seconds.
                    label: qsTr("One-time code")
                    // (as many dots for every code)
                    value: !there ? qsTr("None") : shown ? CodeText.grouped(root.codes.shown) : "●●● ●●●"
                    spoken: !there ? value : shown ? CodeText.spelled(root.codes.shown) : qsTr("hidden")
                    figures: true
                    last: changed.value === "" && !profile.visible

                    beside: TimeLeft {
                        objectName: "timeLeft"
                        visible: code.shown
                        remaining: root.codes.left
                        period: root.codes.period
                    }
                    Button {
                        objectName: "addCode"
                        visible: !code.there
                        push: true
                        text: qsTr("Add…")
                        Accessible.name: qsTr("Add a one-time code")
                        onClicked: root.win.composeCode(false)
                    }
                    Button {
                        objectName: "showCode"
                        visible: code.there
                        push: true
                        enabled: !root.backend.waiting
                        text: code.shown ? qsTr("Hide") : qsTr("Show")
                        Accessible.name: code.shown ? qsTr("Hide the one-time code") : qsTr("Show the one-time code")
                        onClicked: root.win.act(() => code.shown ? root.codes.conceal() : root.codes.reveal())
                    }
                    Button {
                        objectName: "copyCode"
                        visible: code.there
                        push: true
                        enabled: !root.backend.waiting
                        text: qsTr("Copy")
                        Accessible.name: qsTr("Copy the one-time code")
                        onClicked: root.win.act(() => root.codes.copy())
                    }
                    ToolButton {
                        id: codeMore
                        objectName: "codeMore"
                        anchors.verticalCenter: parent.verticalCenter
                        visible: code.there
                        capsule: true
                        compact: true
                        menuButton: true
                        enabled: !root.backend.waiting
                        iconName: "ellipsis-circle"
                        tint: Appearance.windowSecondary
                        accessibleName: qsTr("More for the one-time code")
                        onClicked: root.win.showCodeMenu(codeMore)
                    }
                }
                Fact {
                    id: changed
                    visible: value !== ""
                    label: root.lone
                        //: The date a one-time code was added.
                        ? qsTr("Added")
                        //: The date a password was last changed.
                        : qsTr("Changed")
                    value: root.entry.changed ?? ""
                    last: !profile.visible
                }
                Fact {
                    id: profile
                    visible: value !== ""
                    //: The browser's profile that a password belongs to.
                    label: qsTr("Profile")
                    value: root.entry.profile ?? ""
                    last: true
                }
            }
        }

        Row {
            spacing: Tokens.spacingSm

            Button {
                objectName: "edit"
                visible: root.login
                enabled: !root.backend.waiting
                push: true
                text: qsTr("Edit…")
                onClicked: root.win.act(() => root.backend.edit())
            }
            Button {
                objectName: "delete"
                push: true
                destructive: true
                text: qsTr("Delete…")
                onClicked: root.win.askDelete()
            }
        }
    }
}
