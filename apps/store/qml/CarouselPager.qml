pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// A carousel's pages as lines (the hero, the story cards; the UI audit of 2026-12-09, 5.12: round arrows over a card and the
// next card peeking in the margin were another store's form). Grassfield's line indicator, as under the Dock's icons: one
// short line per page, the shown page's longer and in the accent (it is told by its length too, never by colour alone). A
// click or a tap on a line shows its page; the keys stay with the carousel (Left, Right). Hidden with a single page.
Item {
    id: root

    property int count: 0
    property int current: 0
    // What a page is, for assistive technologies ("Featured", "Stories").
    property string label: ""

    signal picked(int index)

    implicitWidth: row.implicitWidth
    implicitHeight: Tokens.densityMinHit
    visible: root.count > 1
    Accessible.role: Accessible.PageTabList
    Accessible.name: root.label

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Tokens.spacingXs

        Repeater {
            model: root.count

            // Each line in a target of density.minHit (R-5.4.3).
            Item {
                id: page
                required property int index
                readonly property bool shown: page.index === root.current
                width: line.width
                height: Tokens.densityMinHit
                Accessible.role: Accessible.PageTab
                Accessible.name: qsTr("%1 %2 of %3").arg(root.label).arg(page.index + 1).arg(root.count)
                Accessible.selected: page.shown
                Accessible.onPressAction: root.picked(page.index)

                Rectangle {
                    id: line
                    anchors.centerIn: parent
                    width: page.shown ? Tokens.storePagerShown : Tokens.storePagerLine
                    height: Tokens.storePagerThickness
                    radius: height / 2
                    // The other pages in the window's secondary text colour (4.7:1, more than A2's 3:1 for a glyph).
                    color: page.shown ? Appearance.colors.accent : Appearance.windowSecondary

                    Behavior on width {
                        NumberAnimation {
                            duration: Appearance.duration(Tokens.motionFast)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }
                }

                TapHandler {
                    onTapped: root.picked(page.index)
                }
            }
        }
    }
}
