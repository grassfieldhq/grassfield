pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// José shows where a setting is (ADR-0127 D-6, docs/specs/jose.md section 12): under the row she was asked for, a line runs along its foot and she says "Here" in a small plate by its control. The
// person changes it themselves; then she is gone. SettingsPage places it over its rows. The row stays within reach of the pointer. The plate does not let a press through: it hides what is under it, which is
// another setting. A press on it puts her away.
Item {
    id: root

    // The row, null for none, and the colour of her headscarf.
    property SettingsRow row: null
    property string scarf: ""
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property bool shown: root.row !== null && root.row.visible
    readonly property alias plateHeight: plate.height

    // What to do with the control, as its kind says it.
    property string kind: ""
    readonly property string text: root.kind === "slider" ? qsTr("Here. Drag it.", "José shows a setting: a slider") : root.kind === "toggle" ? qsTr("Here. One click.", "José shows a setting: a switch") : qsTr("It is here.", "José shows a setting")

    // The controls of the row, and what each says when the person uses it.
    property var heard: []
    onRowChanged: {
        root.leave();
        if (root.row === null)
            return;
        root.kind = "";
        const heard = [];
        root.listen(root.row, heard);
        root.heard = heard;
        root.follow();
    }

    function listen(item: Item, heard: var): void {
        const kind = item instanceof Toggle ? "toggle" : item instanceof Slider ? "slider" : "";
        if (root.kind === "" && item.visible)
            root.kind = kind;
        for (const name of ["toggled", "moved", "picked", "chosen", "clicked"]) {
            const said = item[name];
            if (typeof said?.connect === "function") {
                said.connect(root.used);
                heard.push(said);
            }
        }
        for (const child of item.children)
            root.listen(child, heard);
    }

    function leave(): void {
        for (const said of root.heard) {
            try {
                said.disconnect(root.used);
            } catch (e) {}
        }
        root.heard = [];
    }

    function used(): void {
        Qt.callLater(() => root.row = null);
    }

    // The row moves when the page above it grows (SettingsPage says when), and changes with the window.
    function follow(): void {
        if (root.row === null || root.parent === null)
            return;
        const at = root.row.mapToItem(root.parent, 0, 0);
        root.x = at.x;
        root.y = at.y;
        root.width = root.row.width;
        root.height = root.row.height;
    }

    Connections {
        target: root.row

        function onWidthChanged(): void {
            root.follow();
        }
        function onHeightChanged(): void {
            root.follow();
        }
        function onVisibleChanged(): void {
            root.follow();
        }
    }

    visible: root.shown
    Accessible.role: Accessible.StaticText
    Accessible.name: root.shown ? qsTr("José: %1", "what she says").arg(root.text) : ""

    // The horizon line, from the leading edge (Reduce Motion: there at once).
    Rectangle {
        objectName: "hereLine"
        x: Tokens.settingsRowInset
        y: root.height - height
        width: root.shown ? root.width - 2 * Tokens.settingsRowInset : 0
        height: Tokens.horizonPagerThickness
        radius: height / 2
        color: Appearance.colors.accentLine

        Behavior on width {
            enabled: root.shown && !Appearance.reduceMotion
            NumberAnimation {
                duration: Appearance.duration(Tokens.motionSlow)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
    }

    Item {
        id: plate
        objectName: "herePlate"
        anchors.right: parent.right
        anchors.rightMargin: Tokens.spacingSm
        y: root.height + Tokens.spacingXs
        width: words.x + words.implicitWidth + Tokens.spacingLg
        height: face.height + 2 * Tokens.spacingXs

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.row = null
        }

        // What is under it is a page of controls: none shows through her words.
        Rectangle {
            anchors.fill: parent
            radius: glass.radius
            color: Appearance.windowFill
        }

        Material {
            id: glass
            anchors.fill: parent
            mistClass: "menu"
            radius: Tokens.radiusMenu
            highlightEnabled: false
        }

        JosePortrait {
            id: face
            x: Tokens.spacingXs
            y: Tokens.spacingXs
            size: Tokens.josePortraitMinSize
            scarf: root.scarf
        }

        Text {
            id: words
            textFormat: Text.PlainText
            x: face.x + face.width + Tokens.spacingSm
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.variableAxes: Appearance.axes(Tokens.typographyBodySize)
            font.weight: Tokens.typographyTitleWeight
        }
    }
}
