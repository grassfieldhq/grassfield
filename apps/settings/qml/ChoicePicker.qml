pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// A row of pictures to choose from, each with its name under it (Appearance: the Light / Dark / Auto thumbnails,
// the icon styles). The chosen one has an accent ring around its picture and its name in bold and the text colour; the
// others have their name in the secondary colour. One focus stop like a segmented control: Left/Right (and Up/Down) move
// the choice; the keyboard focus is a ring in the focus colour outside the selection ring, never drawn for a click. The component's
// box is the pictures with room for their rings; the names are centred under them and may reach past it. In a room too narrow for one
// row (maxWidth) the names wrap, and where a word alone would not fit the pictures take several rows (R-8.5).
// model: [{id, text}]; value: the chosen id; picked(id) on a user change. picture: a Component drawn in each cell, whose
// item gets `choice` (the id).
FocusScope {
    id: root

    property var model: []
    property string value: ""
    property string accessibleName: ""
    property real pictureWidth: 0
    property real pictureHeight: 0
    property real pictureRadius: 0
    // From one picture's left edge to the next one's.
    property real pitch: 0
    // The name's baseline below the picture; it stays under both rings, the choice's and the keyboard's, whatever the text size.
    property real captionBaseline: 0
    readonly property real usedBaseline: Math.max(root.captionBaseline, Math.ceil(root.ringPad + PixelGrid.ringRoom(Tokens.controlFocusOutline, Tokens.controlFocusGap, root.pixelRatio) + PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio) + captionMetrics.capitalHeight))
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    property Component picture: null

    signal picked(string id)

    readonly property real ringPad: Tokens.settingsChoiceRingWidth + Tokens.settingsAccentRingGap
    readonly property int currentIndex: {
        for (let i = 0; i < root.model.length; i++) {
            if (root.model[i].id === root.value)
                return i;
        }
        return -1;
    }

    // The widest name (in the chosen weight, the widest one) and the pitch really used: the given one, or more when a longer
    // language would make two names touch; then the names keep a gap and the row grows to the left (it hangs on the right).
    property real widestCaption: 0
    // The room the names may span, the first name's left edge to the last one's right edge (0: no limit): the pitch is capped
    // to fit and a name wider than its share wraps to a second line, centred under its picture. `naturalWidth` is the width it would have without the limit, for a caller that puts
    // the picker on its own line when it does not fit beside a title.
    property real maxWidth: 0
    readonly property real naturalPitch: Math.max(root.pitch, root.widestCaption + Tokens.settingsChoiceCaptionGap)
    // The narrowest a picture's share may be: the picture in its rings, and the longest word of the names (it cannot wrap).
    readonly property real leastPitch: Math.max(root.pictureWidth + 2 * root.ringPad,
        root.model.reduce((widest, m) => Math.max(widest, ...String(m.text).split(/\s+/).map(w => Math.ceil(captionMetrics.advanceWidth(w)))), 0) + Tokens.settingsChoiceCaptionGap)
    // One row where it fits; else as few rows as hold the choices, as even as they can be (five are three and two).
    readonly property int perRow: root.maxWidth > 0 ? Math.max(1, Math.min(root.model.length, Math.floor((root.maxWidth + Tokens.settingsChoiceCaptionGap) / root.leastPitch))) : root.model.length
    readonly property int rows: root.perRow > 0 ? Math.ceil(root.model.length / root.perRow) : 0
    readonly property int columns: root.rows > 0 ? Math.ceil(root.model.length / root.rows) : 0
    readonly property real cap: root.maxWidth > 0 && root.columns > 0 ? Math.max(root.leastPitch, (root.maxWidth + Tokens.settingsChoiceCaptionGap) / root.columns) : Infinity
    readonly property real usedPitch: Math.min(root.naturalPitch, root.cap)
    readonly property real captionWidth: Math.max(root.pictureWidth, root.usedPitch - Tokens.settingsChoiceCaptionGap)
    // What the names add to the height when some wrap (the tallest name's height beyond one line).
    property real captionExtra: 0
    readonly property real naturalWidth: root.model.length > 0 ? (root.model.length - 1) * root.naturalPitch + root.pictureWidth + 2 * root.ringPad : 0

    function measureCaptions(): void {
        let widest = 0;
        for (let i = 0; i < measure.count; i++) {
            const item = measure.itemAt(i);
            if (item)
                widest = Math.max(widest, item.implicitWidth);
        }
        root.widestCaption = widest;
    }

    // Each name reports the height it takes and one line's height; the extra is the tallest beyond one line.
    property var nameHeights: ({})

    function noteHeight(index: int, height: real, line: real): void {
        const next = Object.assign({}, root.nameHeights);
        next[index] = Math.max(0, height - line);
        root.nameHeights = next;
        root.captionExtra = Math.max(0, ...Object.values(next));
    }

    // Invisible copies of the names in the bold weight, to know how wide they get.
    Repeater {
        id: measure
        model: root.model
        onItemAdded: root.measureCaptions()
        onItemRemoved: root.measureCaptions()

        delegate: Text {
            required property var modelData
            visible: false
            textFormat: Text.PlainText
            text: modelData.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.settingsCaptionDetailSize
            font.weight: Tokens.typographyTitleWeight
            onImplicitWidthChanged: root.measureCaptions()
        }
    }

    // From one row of pictures to the next.
    readonly property real rowPitch: root.pictureHeight + root.usedBaseline + root.captionExtra + Tokens.spacingLg

    implicitWidth: root.columns > 0 ? (root.columns - 1) * root.usedPitch + root.pictureWidth + 2 * root.ringPad : 0
    implicitHeight: root.ringPad + Math.max(0, root.rows - 1) * root.rowPitch + root.pictureHeight + root.usedBaseline + root.captionExtra + Tokens.spacingXs
    activeFocusOnTab: true
    // The set is a group; each picture is its radio button, and the chosen one has the keyboard's focus for assistive technology.
    Accessible.role: Accessible.Grouping
    Accessible.name: root.accessibleName
    Accessible.description: root.currentIndex >= 0 ? root.model[root.currentIndex].text : ""
    Accessible.focusable: true

    // The names' font in the chosen weight, the widest.
    FontMetrics {
        id: captionMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.settingsCaptionDetailSize
        font.weight: Tokens.typographyTitleWeight
    }

    KeyFocus {
        id: keyFocus
    }

    function step(direction: int): void {
        if (root.model.length === 0)
            return;
        const next = Math.max(0, Math.min(root.model.length - 1, (root.currentIndex < 0 ? 0 : root.currentIndex) + direction));
        if (next !== root.currentIndex)
            root.picked(root.model[next].id);
    }

    // Left and Right move by one; Up and Down by a row where there are several, else by one too.
    Keys.onPressed: event => {
        const line = root.rows > 1 ? root.columns : 1;
        if (event.key === Qt.Key_Left)
            root.step(-1);
        else if (event.key === Qt.Key_Right)
            root.step(1);
        else if (event.key === Qt.Key_Up)
            root.step(-line);
        else if (event.key === Qt.Key_Down)
            root.step(line);
        else
            return;
        event.accepted = true;
    }

    Repeater {
        model: root.model

        delegate: Item {
            id: cell

            required property var modelData
            required property int index
            readonly property bool selected: cell.index === root.currentIndex
            readonly property real captionHeight: caption.height
            onCaptionHeightChanged: root.noteHeight(cell.index, cell.captionHeight, lineMetrics.height)
            Component.onCompleted: root.noteHeight(cell.index, cell.captionHeight, lineMetrics.height)

            FontMetrics {
                id: lineMetrics
                font: caption.font
            }

            x: root.ringPad + (root.columns > 0 ? cell.index % root.columns : 0) * root.usedPitch
            y: root.ringPad + (root.columns > 0 ? Math.floor(cell.index / root.columns) : 0) * root.rowPitch
            width: root.pictureWidth
            height: root.pictureHeight + root.usedBaseline
            Accessible.role: Accessible.RadioButton
            Accessible.name: cell.modelData.text
            Accessible.checkable: true
            Accessible.checked: cell.selected
            Accessible.focusable: true
            Accessible.focused: cell.selected && root.activeFocus
            Accessible.onPressAction: root.picked(cell.modelData.id)

            // The selection ring (the shared one, a little outside the picture, on the window's paper) and, outside it, the
            // keyboard's focus ring, set off from it.
            Item {
                width: root.pictureWidth
                height: root.pictureHeight

                SelectionRing {
                    visible: cell.selected
                    shapeRadius: root.pictureRadius
                    surface: Appearance.windowFill

                    FocusRing {
                        visible: keyFocus.active
                        shapeRadius: parent.radius
                    }
                }
            }

            Loader {
                width: root.pictureWidth
                height: root.pictureHeight
                sourceComponent: root.picture
                // The picture is whatever component the page gives; it declares `choice` (qmllint cannot see that).
                // qmllint disable missing-property
                onLoaded: item.choice = Qt.binding(() => cell.modelData.id)
                // qmllint enable missing-property
            }

            Text {
                id: caption
                textFormat: Text.PlainText
                width: root.captionWidth
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyCalloutLineHeight
                x: Math.round((root.pictureWidth - width) / 2)
                y: root.pictureHeight + root.usedBaseline - baselineOffset
                text: cell.modelData.text
                color: cell.selected ? Appearance.colors.text : Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.settingsCaptionDetailSize
                font.weight: cell.selected ? Tokens.typographyTitleWeight : Tokens.typographyMenuWeight
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.ArrowCursor
                onClicked: {
                    root.forceActiveFocus();
                    root.picked(cell.modelData.id);
                }
            }
        }
    }
}
