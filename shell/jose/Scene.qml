pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import QtQuick.Shapes
import Grassfield.Ui
import "Jose.js" as Logic
import "Ridge.js" as Ridge
import "../services/TasksLogic.js" as Days

// A day as a landscape (ADR-0127 D-4; docs/design-system.md section 12.30): a hill for each event, as wide and as high as it is long, the sun where the hour is. The pointer or the arrows move the sun over the day, and the hour it
// shows is said, with "free" between two hills. What it says is in the rows under it too: it is a picture of them.
Item {
    id: root

    // Its events that have hours, with `start` and `end` in ms.
    property string day: ""
    property var events: []
    property real corner: Tokens.radiusGroup
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    // Midnight (Days.dateOf gives the middle of the day).
    readonly property double dawn: new Date(Days.dateOf(root.day).setHours(0, 0, 0, 0)).getTime()
    readonly property var hills: root.events.map(e => ({title: Agenda.titleOf(e), from: e.start, start: Math.max(0, (e.start - root.dawn) / 3600000), end: Math.min(24, (e.end - root.dawn) / 3600000)})).filter(e => e.end >= 0 && e.start < 24)
    readonly property var span: Ridge.span(root.hills, Tokens.joseSceneFrom, Tokens.joseSceneTo)
    readonly property var colours: ArtworkLogic.scenePalette(Tokens, Appearance.dark, Appearance.increaseContrast)
    readonly property real ground: root.height - hours.height
    readonly property real room: root.ground * 0.52

    // The hour of the sun: now, the middle of another day, or where the person puts it.
    readonly property real rest: root.day === Tasks.today ? Math.max(root.span.from, Math.min(root.span.to, (Date.now() - root.dawn) / 3600000)) : (root.span.from + root.span.to) / 2
    property real chosen: -1
    readonly property real hour: root.chosen >= 0 ? root.chosen : root.rest
    readonly property var under: root.hills.find(e => root.hour >= e.start && root.hour < e.end) ?? null
    readonly property string hourText: {
        const minutes = Math.round(root.hour * 12) * 5;
        const text = Appearance.timeText(new Date(2001, 0, 1, Math.floor(minutes / 60), minutes % 60));
        return root.under !== null ? Logic.fill(qsTr("%1, %2", "an hour; what is planned then"), [text, root.under.title]) : qsTr("%1, free", "an hour when nothing is planned").arg(text);
    }

    property real shown: root.span.from
    Binding on shown {
        value: root.hour
    }
    Behavior on shown {
        enabled: !Appearance.reduceMotion
        NumberAnimation {
            duration: root.chosen >= 0 ? Tokens.motionFast : Tokens.motionPanel
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Tokens.motionCurveEnter
        }
    }

    function across(hour: real): real {
        return (hour - root.span.from) / Math.max(1, root.span.to - root.span.from) * root.width;
    }
    function move(by: real): void {
        root.chosen = Math.max(root.span.from, Math.min(root.span.to, Math.round((root.hour + by) * 4) / 4));
    }

    implicitHeight: Tokens.joseSceneHeight
    activeFocusOnTab: true
    Keys.onLeftPressed: root.move(-0.25)
    Keys.onRightPressed: root.move(0.25)
    Accessible.role: Accessible.Slider
    Accessible.name: qsTr("The hour of the day")
    Accessible.description: root.hourText
    Accessible.focusable: true
    Accessible.onIncreaseAction: root.move(0.25)
    Accessible.onDecreaseAction: root.move(-0.25)

    Item {
        id: picture
        anchors.fill: parent
        // The sun at the ends of the day is half out of it; no hill reaches the rounded corners of the sky.
        clip: true

        Rectangle {
            topLeftRadius: root.corner
            topRightRadius: root.corner
            width: parent.width
            height: root.ground
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: root.colours.sky[0]
                }
                GradientStop {
                    position: 1
                    color: root.colours.sky[1]
                }
            }
        }

        Rectangle {
            id: sun
            width: Tokens.spacingXxl
            height: width
            radius: width / 2
            color: root.colours.sun
            x: root.across(root.shown) - width / 2
            y: root.ground - height / 2 - (0.24 + 0.52 * Ridge.sun(root.shown, root.span)) * root.ground
        }

        Shape {
            width: parent.width
            height: root.ground
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.colours.hills[0]
                PathSvg {
                    path: Ridge.ground(root.hills, root.span, root.width, root.ground, true, root.room)
                }
            }
            ShapePath {
                strokeColor: "transparent"
                fillColor: root.colours.hills[2]
                PathSvg {
                    path: Ridge.ground(root.hills, root.span, root.width, root.ground, false, root.room)
                }
            }
        }

        // The names over their hills, those that have the room.
        Repeater {
            model: root.hills

            Column {
                id: label
                required property var modelData
                required property int index
                readonly property real middle: (label.modelData.start + label.modelData.end) / 2
                readonly property real reach: Math.min(root.width, ...root.hills.filter((e, i) => i !== label.index).map(e => Math.abs(root.across((e.start + e.end) / 2) - root.across(label.middle)))) - Tokens.spacingSm

                width: Math.min(label.reach, Tokens.joseIdeasWidth / 2)
                visible: label.width >= 1.5 * Tokens.joseTileSize
                x: Math.max(Tokens.spacingSm, Math.min(root.width - width - Tokens.spacingSm, root.across(label.middle) - width / 2))
                y: Ridge.top(root.hills, label.middle, root.ground, root.room) - height - Tokens.spacingXs

                Words {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    small: true
                    wrapMode: Text.NoWrap
                    font.weight: Tokens.typographyTitleWeight
                    text: Appearance.timeText(new Date(label.modelData.from))
                }
                Words {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    small: true
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    text: label.modelData.title
                }
            }
        }
    }

    // The hours under the ground; while the sun is moved, the one it shows.
    Item {
        id: hours
        y: root.height - height
        width: root.width
        height: PixelGrid.snapUp(Tokens.typographyCalloutLineHeight + 2 * Tokens.spacingXs, root.pixelRatio)

        Repeater {
            model: root.chosen >= 0 ? 0 : 5

            Words {
                required property int index
                readonly property real at: root.span.from + index * (root.span.to - root.span.from) / 4
                y: (hours.height - height) / 2
                x: Math.max(Tokens.spacingMd, Math.min(root.width - width - Tokens.spacingMd, root.across(at) - width / 2))
                small: true
                quiet: true
                wrapMode: Text.NoWrap
                text: Appearance.timeText(new Date(2001, 0, 1, Math.floor(at), Math.round(at % 1 * 60)))
                Accessible.ignored: true
            }
        }

        Words {
            visible: root.chosen >= 0
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(Tokens.spacingMd, Math.min(root.width - width - Tokens.spacingMd, root.across(root.hour) - width / 2))
            small: true
            wrapMode: Text.NoWrap
            font.weight: Tokens.typographyTitleWeight
            text: root.hourText
            Accessible.ignored: true
        }
    }

    FocusRing {
        visible: root.activeFocus
        shapeRadius: root.corner
    }

    HoverHandler {
        onPointChanged: if (hovered)
            root.chosen = Math.max(root.span.from, Math.min(root.span.to, root.span.from + point.position.x / root.width * (root.span.to - root.span.from)))
        onHoveredChanged: if (!hovered)
            root.chosen = -1
    }
}
