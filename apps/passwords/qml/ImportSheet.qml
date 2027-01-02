pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// What an import will do, line by line, before anything is written: the site, the user name, and what happens to them. Never a password, nor a key.
Sheet {
    id: root

    required property var backend
    property int added: 0
    property int changed: 0
    property int skipped: 0
    // The one-time codes, of these passwords or of others.
    property int codes: 0
    readonly property int count: root.added + root.changed

    title: root.count === 1 ? qsTr("Import 1 Password?") : root.count > 1 ? qsTr("Import %n Passwords?", "", root.count) : root.codes === 1 ? qsTr("Import 1 One-Time Code?") : root.codes > 1 ? qsTr("Import %n One-Time Codes?", "", root.codes)
        : qsTr("Nothing to Import")
    message: [root.added > 0 ? qsTr("%n added.", "", root.added) : "", root.changed > 0 ? qsTr("%n changed: the file’s password takes the place of the Vault’s.", "", root.changed) : "",
        root.codes === 0 ? "" : root.codes === 1 ? qsTr("1 one-time code added.") : qsTr("%n one-time codes added.", "", root.codes),
        root.skipped > 0 ? qsTr("%n left out.", "", root.skipped) : "",
        root.backend.passwordsLeft === 1 ? qsTr("1 password of the file is not kept.") : root.backend.passwordsLeft > 1 ? qsTr("%n passwords of the file are not kept.", "", root.backend.passwordsLeft) : "", root.backend.planNote].filter(text => text !== "").join(" ")
    panelWidth: Tokens.passwordsPlanWidth
    confirmText: root.count + root.codes > 0 ? qsTr("Import") : qsTr("Continue")
    confirmEnabled: !root.backend.working
    onAccepted: root.backend.applyPlan()
    onCanceled: root.backend.dropPlan()

    function openFor(added: int, changed: int, skipped: int, codes: int): void {
        root.codes = codes;
        root.added = added;
        root.changed = changed;
        root.skipped = skipped;
        root.open();
    }

    // The password and the one-time code of a line: two things, that may be one.
    function both(row: var): string {
        const code = row.code === "added" ? qsTr("code added") : row.code === "there" ? qsTr("a code is there already and stays: not compared") : row.code === "other" ? qsTr("code cannot be kept") : "";
        return row.what === "none" ? code.charAt(0).toLocaleUpperCase() + code.slice(1) : code === "" ? root.said(row.what) : root.said(row.what) + ", " + code;
    }

    function said(what: string): string {
        switch (what) {
        case "added":
            return qsTr("Added");
        case "changed":
            return qsTr("Password changed");
        case "same":
            return qsTr("Already there");
        case "left":
            return qsTr("Password left out");
        case "twice":
            return qsTr("Twice in the file");
        case "otherLine":
            return qsTr("Left out: another line has this account");
        case "otherKey":
            return qsTr("Left out: another key has this name");
        case "user":
            return qsTr("User name cannot be kept");
        case "many":
            return qsTr("Too many addresses");
        case "password":
            return qsTr("No password to keep");
        case "changes":
            return qsTr("This Vault would change it");
        case "code":
            return qsTr("Code cannot be kept");
        }
        return qsTr("Not a website");
    }

    component Lines: Rectangle {
        height: Tokens.passwordsPlanHeight
        radius: Tokens.radiusControl
        color: Appearance.colors.groupFill
        border.width: Appearance.increaseContrast ? Tokens.controlBorderWidth : 0
        border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)

        // Round the box: the list cuts what goes out of it, its own ring too.
        FocusRing {
            objectName: "planRing"
            visible: keys.active
        }

        ListView {
            id: list
            objectName: "planRows"
            anchors.fill: parent
            anchors.margins: Tokens.spacingSm
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.backend.plan
            activeFocusOnTab: true
            currentIndex: 0
            Accessible.role: Accessible.List
            Accessible.name: qsTr("What the import does")
            ScrollBar.vertical: ScrollBar {}

            KeyFocus {
                id: keys
            }
            delegate: Item {
                id: line
                required property var row
                width: ListView.view.width - Tokens.spacingSm
                height: Tokens.passwordsFactHeight
                Accessible.role: Accessible.ListItem
                Accessible.name: qsTr("%1, %2, %3", "a site, a user name, and what happens to them").arg(line.row.site).arg(line.row.user).arg(what.text)

                ElidedText {
                    id: siteText
                    width: parent.width - what.width - Tokens.spacingSm
                    y: Math.round((parent.height - height - userText.height) / 2)
                    text: line.row.site
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                    Accessible.ignored: true
                }
                ElidedText {
                    id: userText
                    anchors.top: siteText.bottom
                    width: siteText.width
                    text: line.row.user
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    font.weight: Tokens.typographySmallWeight
                    Accessible.ignored: true
                }
                Text {
                    id: what
                    objectName: "what"
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    // (a long one takes two lines: the site keeps its half)
                    width: Math.min(implicitWidth, Math.round(parent.width / 2))
                    text: root.both(line.row)
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignRight
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Tokens.typographyCaptionLineHeight
                    color: line.row.what === "added" || line.row.what === "changed" || line.row.code === "added" ? Appearance.colors.text : Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    font.weight: Tokens.typographySmallWeight
                    Accessible.ignored: true
                }
            }
        }
    }

    bodyComponent: Component {
        Lines {}
    }
}
