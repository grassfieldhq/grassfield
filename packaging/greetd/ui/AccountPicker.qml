pragma ComponentBehavior: Bound
pragma Translator: "AccountPicker" // docs/specs/i18n.md
import QtQuick
import QtQuick.Effects
import Grassfield.Ui
import "Login.js" as Logic

// The account picker of the login screen (owner decision Q-31, ADR-0071 A-14; docs/design-system.md section 12.16): shown
// instead of the account column when the machine has two or more person accounts. One tile per account, the lock face's
// pieces: the account's picture or initials (AccountPicture: the greeter user reads no picture, so the initials, from the
// full name or else the login name) over its name, in the lock face's white with its text shadow. The keyboard first: the
// arrows move between the tiles (KeyNavigation, in the reading order; a row that wraps keeps it), Return or Space chooses
// (the tile is a Grassfield.Ui Button: its activation keys), Tab leaves for the foot; a click chooses too. The tile with the
// keyboard shows the lock face's white ring (Button's FocusRing at lock.focusRingOpacity, keyboard only).
// Display and choice only: it hands the chosen index to its host (chosen), which hands it to Login.choose(); it never names
// greetd, reads no file and runs nothing.
FocusScope {
    id: root

    // [{user, name}]: Logic.accounts() of what the launcher listed.
    property var accounts: []
    // The tile the keyboard is on (and the picker starts on: the launcher's default account).
    property int currentIndex: 0
    // The widest the picker may be (the screen less its margins): the tiles wrap into a further row beyond it.
    property real maxWidth: Tokens.lockAccountTileWidth
    // The lock face's colours (the dark palette, given by the host).
    property color textColor: Tokens.colorDark.text
    property color fillColor: Tokens.colorDark.fill
    property color ringColor: Appearance.focusRingColor
    property color shadowColor: Tokens.colorDark.shadow
    // Where Tab goes from any tile (the foot's first capsule), and Backtab.
    property Item tabTarget: null
    property Item backtabTarget: null
    // The tile the keyboard is on, for the host's Tab order and focus; null without accounts.
    readonly property Item currentTile: tiles.count > 0 ? tiles.itemAt(Math.min(root.currentIndex, tiles.count - 1)) : null
    signal chosen(int index)

    readonly property int perRow: Math.max(1, Math.floor((root.maxWidth + Tokens.spacingLg) / (Tokens.lockAccountTileWidth + Tokens.spacingLg)))
    readonly property int columns: Math.min(root.accounts.length, root.perRow)

    // The keyboard to the current tile (from the host: the picker shown, a click on the screen, Escape back).
    function focusCurrent(): void {
        if (root.currentTile)
            root.currentTile.forceActiveFocus(Qt.TabFocusReason);
    }

    implicitWidth: root.columns * Tokens.lockAccountTileWidth + Math.max(0, root.columns - 1) * Tokens.spacingLg
    implicitHeight: flow.implicitHeight
    Accessible.role: Accessible.List
    Accessible.name: qsTr("Accounts")

    Flow {
        id: flow
        width: root.implicitWidth
        spacing: Tokens.spacingLg

        Repeater {
            id: tiles
            model: root.accounts

            // One account: its picture or initials over its name, chosen with Return, Space or a click.
            Button {
                id: tile
                required property var modelData
                required property int index
                readonly property string shownName: Logic.shownName(tile.modelData)

                width: Tokens.lockAccountTileWidth
                height: tileContent.implicitHeight + 2 * Tokens.spacingSm
                fillColor: "transparent"
                focusRingColor: root.ringColor
                Accessible.name: qsTr("Account: %1").arg(tile.shownName)
                KeyNavigation.left: tile.index > 0 ? tiles.itemAt(tile.index - 1) : null
                KeyNavigation.right: tile.index + 1 < tiles.count ? tiles.itemAt(tile.index + 1) : null
                KeyNavigation.up: tile.index >= root.perRow ? tiles.itemAt(tile.index - root.perRow) : null
                KeyNavigation.down: tile.index + root.perRow < tiles.count ? tiles.itemAt(tile.index + root.perRow) : null
                KeyNavigation.tab: root.tabTarget
                KeyNavigation.backtab: root.backtabTarget
                onActiveFocusChanged: {
                    if (tile.activeFocus)
                        root.currentIndex = tile.index;
                }
                onClicked: root.chosen(tile.index)

                contentItem: Column {
                    id: tileContent
                    spacing: Tokens.spacingSm

                    // The initials (or a picture, none here): from the full name, else the login name (Logic.shownName).
                    AccountPicture {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: tile.shownName
                        textColor: root.textColor
                        fillColor: Appearance.withAlpha(root.fillColor, Tokens.lockAvatarFillOpacity)
                        Accessible.ignored: true
                    }

                    Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        text: tile.shownName
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        color: root.textColor
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                        font.weight: Tokens.lockNameWeight
                        Accessible.ignored: true
                        // The lock face's soft shadow under the white text (decoration: the Mist carries the contrast).
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: root.shadowColor
                            shadowOpacity: Tokens.lockTextShadowOpacity
                            shadowBlur: Tokens.lockTextShadowBlur
                            shadowVerticalOffset: Tokens.lockTextShadowOffsetY
                        }
                    }
                }
            }
        }
    }
}
