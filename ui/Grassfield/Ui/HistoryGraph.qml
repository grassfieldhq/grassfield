import QtQuick
import QtQuick.Shapes

// A history graph (the System Stats status item and its popover, docs/specs/menubar.md item 6, "System Stats"): `values` from
// the oldest to the newest, each over `maximum`, drawn as one line in `color` (stats.graphStroke) with the area under it at
// `fillOpacity` of that colour. The newest sample sits at the right edge and `capacity` samples span the width, so a graph
// that just started fills in from the right. It carries no figure: its caller says the value in text (R-8.4, no information
// by colour or shape alone), and it is decorative for the screen reader.
Item {
    id: root

    property var values: []
    property real maximum: 1
    property int capacity: Tokens.statsHistorySamples
    property color color: Appearance.colors.text
    property real fillOpacity: Tokens.statsBarGraphFillOpacity

    readonly property real inset: Tokens.statsGraphStroke / 2
    readonly property var points: {
        const v = root.values || [];
        const n = Math.min(v.length, Math.max(2, root.capacity));
        const out = [];
        if (n < 2 || !(root.maximum > 0) || root.width <= 0 || root.height <= 0)
            return out;
        const step = root.width / (Math.max(2, root.capacity) - 1);
        const span = root.height - 2 * root.inset;
        for (let i = 0; i < n; i++) {
            const value = Number(v[v.length - n + i]);
            const share = isFinite(value) ? Math.max(0, Math.min(1, value / root.maximum)) : 0;
            out.push(Qt.point(root.width - (n - 1 - i) * step, root.inset + span * (1 - share)));
        }
        return out;
    }

    Accessible.ignored: true

    Shape {
        anchors.fill: parent
        visible: root.points.length >= 2
        preferredRendererType: Shape.CurveRenderer

        // The area under the line, down to the graph's floor.
        ShapePath {
            strokeWidth: -1
            fillColor: Appearance.withAlpha(root.color, root.fillOpacity)
            PathPolyline {
                path: root.points.length >= 2 ? root.points.concat([Qt.point(root.points[root.points.length - 1].x, root.height), Qt.point(root.points[0].x, root.height)]) : []
            }
        }

        ShapePath {
            strokeWidth: Tokens.statsGraphStroke
            strokeColor: root.color
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathPolyline {
                path: root.points
            }
        }
    }
}
