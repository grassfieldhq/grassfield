pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Grassfield.Ui

// Wallpaper thumbnails (Settings > Wallpaper, ADR-0016): fixed tiles in one row that runs off the pane's right edge or,
// `expanded` (Show All), wrapped in as many columns as fit. Each tile's name is under it, with a tooltip of the whole name when
// it is cut; an "add" tile holds its symbol and its name. The chosen tile shows its picture inset in the accent selection ring
// (colors.accentLine, 3:1 or more on the window paper: gate A2), the selection of every chosen picture in Settings. A tile
// under the pointer stands on a hover plate that fades in and out (motion.fast). One focus stop (the ChoicePicker pattern):
// arrows, Home and End move, Return or Space applies; the focus ring stands outside the selection ring; moving past the row's
// last whole tile asks for Show All (expandRequested).
// model: [{label, fullName, kind, color, thumb, thumbed, failed, selected, icon}] with kind "art" (the Grassfield artwork),
// "color", "image" or "video" (thumb is a file path, "" while it is prepared; `thumbed` when it comes as a thumbnail: the shared
// Spinner until it is made; `failed` when it could not be made: the "can't read" glyph, and the tile's name says so; a video
// tile has a play badge), "folder" or "add" (icon: its symbol). The tiles are radio buttons for assistive technology (an add tile is a
// button), named after the picture (fullName when the label is a short form). Names are untrusted: plain text.
Item {
    id: root

    property var model: []
    property string accessibleName: ""
    property int currentIndex: -1
    // Show All: every tile, wrapped; otherwise one row: the tiles that fit and the one the pane's edge cuts.
    property bool expanded: false

    signal activated(int index)
    // The keyboard moved past the row's last whole tile.
    signal expandRequested

    readonly property real pitch: Tokens.settingsWallpaperTileWidth + Tokens.settingsWallpaperTileGap
    // Whole tiles in a row of this width.
    readonly property int columns: Math.max(1, Math.floor((root.width + Tokens.settingsWallpaperTileGap) / root.pitch))
    readonly property bool overflows: root.model.length > root.columns
    // How many tiles are drawn (and need their thumbnails).
    readonly property int shown: root.expanded ? root.model.length : Math.min(root.model.length, root.columns + 1)
    readonly property int rows: root.shown === 0 ? 0 : (root.expanded ? Math.ceil(root.shown / root.columns) : 1)
    // Names under the tiles: any tile that is not an add tile has one.
    readonly property bool named: root.model.some(m => m.kind !== "add")
    // A tile and its name: the grid ends on the last name's baseline (on the tiles' bottom without names). Wrapped rows are
    // wallpaperTilesTop apart, as a section's tiles are from its title (no Show All capture was measured).
    readonly property real rowHeight: Tokens.settingsWallpaperTileHeight + (root.named ? Tokens.settingsWallpaperLabelBaseline : 0)

    implicitHeight: root.rows === 0 ? 0 : root.rows * root.rowHeight + (root.rows - 1) * Tokens.settingsWallpaperTilesTop
    height: implicitHeight
    activeFocusOnTab: root.model.length > 0
    Accessible.role: Accessible.Grouping
    Accessible.name: root.accessibleName
    Accessible.focusable: true

    onActiveFocusChanged: {
        if (activeFocus && currentIndex < 0) {
            let first = 0;
            for (let i = 0; i < model.length; i++) {
                if (model[i].selected) {
                    first = i;
                    break;
                }
            }
            currentIndex = model.length > 0 ? first : -1;
            if (!expanded && currentIndex > columns - 1)
                root.expandRequested();
        }
    }

    Keys.onPressed: event => {
        const n = root.model.length;
        if (n === 0)
            return;
        let i = Math.max(0, root.currentIndex);
        switch (event.key) {
        case Qt.Key_Right:
            i = Math.min(n - 1, i + 1);
            break;
        case Qt.Key_Left:
            i = Math.max(0, i - 1);
            break;
        case Qt.Key_Down:
            if (!root.expanded)
                return;
            i = Math.min(n - 1, i + root.columns);
            break;
        case Qt.Key_Up:
            if (!root.expanded)
                return;
            i = Math.max(0, i - root.columns);
            break;
        case Qt.Key_Home:
            i = 0;
            break;
        case Qt.Key_End:
            i = n - 1;
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            root.activated(i);
            event.accepted = true;
            return;
        default:
            return;
        }
        // A tile past the row's whole tiles: Show All first, so that it is seen.
        if (!root.expanded && i > root.columns - 1)
            root.expandRequested();
        root.currentIndex = i;
        event.accepted = true;
    }

    KeyFocus {
        id: keyFocus
    }

    // The rounded shape every picture is cut to (one mask, stretched to the picture's size).
    Rectangle {
        id: mask
        visible: false
        layer.enabled: true
        width: Tokens.settingsWallpaperTileWidth
        height: Tokens.settingsWallpaperTileHeight
        radius: Tokens.settingsWallpaperTileRadius
    }

    Repeater {
        model: root.model.slice(0, root.shown)

        delegate: Item {
            id: tile

            required property var modelData
            required property int index

            readonly property bool adds: tile.modelData.kind === "add"
            readonly property bool chosen: tile.modelData.selected === true
            // The ring is the keyboard's: a click on a tile draws none (docs/design-system.md section 11).
            readonly property bool focused: keyFocus.active && root.currentIndex === tile.index
            readonly property bool pictured: (tile.modelData.kind === "image" || tile.modelData.kind === "video") && tile.modelData.thumb !== ""
            // The thumbnail is being made, or could not be made (the picture cannot be read).
            readonly property bool failed: !tile.pictured && tile.modelData.failed === true
            readonly property bool loading: !tile.pictured && !tile.failed && tile.modelData.thumbed === true
            readonly property string name: tile.modelData.fullName || tile.modelData.label
            readonly property bool hovered: tileMouse.containsMouse

            x: (root.expanded ? tile.index % root.columns : tile.index) * root.pitch
            y: (root.expanded ? Math.floor(tile.index / root.columns) : 0) * (root.rowHeight + Tokens.settingsWallpaperTilesTop)
            // The tile under the pointer draws over its neighbours (its tooltip may reach over them).
            z: tile.hovered ? 1 : 0
            width: Tokens.settingsWallpaperTileWidth
            height: root.rowHeight

            Accessible.role: tile.adds ? Accessible.Button : Accessible.RadioButton  // button-ok: the grid's Add tile, a tile of the grid
            Accessible.name: tile.failed ? qsTr("%1, can’t be read").arg(tile.name) : tile.name
            Accessible.checkable: !tile.adds
            Accessible.checked: tile.chosen
            Accessible.focusable: true
            Accessible.focused: root.activeFocus && root.currentIndex === tile.index
            Accessible.onPressAction: root.activated(tile.index)

            // The hover plate behind the picture and its name (the card role), fading in and out (docs/design-system.md section 8).
            Rectangle {
                objectName: "wallpaperHoverPlate"
                x: -Tokens.settingsWallpaperHoverPad
                y: -Tokens.settingsWallpaperHoverPad
                width: Tokens.settingsWallpaperTileWidth + 2 * Tokens.settingsWallpaperHoverPad
                height: (tile.adds ? Tokens.settingsWallpaperTileHeight : root.rowHeight + Tokens.settingsWallpaperHoverPad) + 2 * Tokens.settingsWallpaperHoverPad
                radius: Tokens.settingsWallpaperHoverRadius
                color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)
                opacity: tile.hovered ? 1 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Appearance.duration(Tokens.motionFast)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.curve
                    }
                }
            }

            // An add tile: the group fill, its symbol and its name inside.
            Rectangle {
                visible: tile.adds
                width: parent.width
                height: Tokens.settingsWallpaperTileHeight
                radius: Tokens.settingsWallpaperTileRadius
                color: Appearance.colors.groupFill

                Icon {
                    followsText: false
                    x: Math.round((parent.width - width) / 2)
                    y: Tokens.settingsWallpaperAddIconTop
                    name: tile.modelData.icon || "plus"
                    size: Tokens.settingsWallpaperAddIconSize
                    color: Appearance.windowSecondary
                }

                ElidedText {
                    id: addName
                    // The tile's own tooltip (below) shows the whole name.
                    tipEnabled: false
                    x: Tokens.spacingXs
                    y: Tokens.settingsWallpaperAddLabelBaseline - baselineOffset
                    width: parent.width - 2 * x
                    textFormat: Text.PlainText
                    text: tile.modelData.label
                    horizontalAlignment: Text.AlignHCenter
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                }
            }

            // The picture, cut to the tile's rounded shape; the chosen one sits inset in its ring.
            Item {
                id: picture
                visible: !tile.adds
                readonly property real inset: tile.chosen ? Tokens.settingsWallpaperChosenInset : 0
                x: inset
                y: inset
                width: Tokens.settingsWallpaperTileWidth - 2 * inset
                height: Tokens.settingsWallpaperTileHeight - 2 * inset
                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: mask
                }

                Rectangle {
                    anchors.fill: parent
                    color: tile.modelData.kind === "color" ? tile.modelData.color : Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity)
                }

                GrassfieldArtwork {
                    anchors.fill: parent
                    visible: tile.modelData.kind === "art"
                    artwork: tile.modelData.artwork ?? "grassfield"
                    variant: tile.modelData.variant ?? "evening.dark"
                }

                Image {
                    anchors.fill: parent
                    visible: tile.pictured
                    source: tile.pictured ? "file://" + tile.modelData.thumb : ""
                    asynchronous: true
                    cache: false
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(Tokens.settingsWallpaperThumbWidth, Tokens.settingsWallpaperThumbWidth)
                }

                // A folder, or a picture without a thumbnail to show (an online source not chosen): its symbol on the fill.
                Icon {
                    followsText: false
                    anchors.centerIn: parent
                    visible: tile.modelData.kind === "folder" || ((tile.modelData.kind === "image" || tile.modelData.kind === "video") && !tile.pictured && !tile.loading && !tile.failed)
                    name: tile.modelData.kind === "folder" ? "folder" : tile.modelData.kind === "video" ? "media-play" : "wallpaper"
                    size: Tokens.settingsListIconSize
                    color: Appearance.colors.textSecondary
                }

                // Its thumbnail is being made: the shared Spinner.
                Spinner {
                    objectName: "wallpaperTileLoading"
                    anchors.centerIn: parent
                    visible: tile.loading
                }

                // Its thumbnail could not be made (the picture cannot be read, or the helper gave up after
                // wallpaper.thumbTimeoutMs): the warning glyph, never mistaken for a tile still loading; the name says it too.
                Icon {
                    followsText: false
                    objectName: "wallpaperTileFailed"
                    anchors.centerIn: parent
                    visible: tile.failed
                    name: "exclamationmark-triangle"
                    size: Tokens.settingsListIconSize
                    color: Appearance.colors.textSecondary
                }

                // A video tile with its frame: a play badge in the corner (frosted chip, so that it reads over any frame).
                Rectangle {
                    visible: tile.modelData.kind === "video" && tile.pictured
                    x: Tokens.spacingXs
                    y: parent.height - height - Tokens.spacingXs
                    width: Tokens.settingsListIconSize + Tokens.spacingXs
                    height: width
                    radius: width / 2
                    color: Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity)

                    Icon {
                        followsText: false
                        anchors.centerIn: parent
                        name: "media-play"
                        size: Tokens.settingsListIconSize - Tokens.spacingXs
                        color: Appearance.colors.text
                    }
                }
            }

            // Chosen: the shared selection ring from just outside the tile, drawn inward over the tile's edge (the chosen picture
            // sits inset, so the ring never covers it), in the horizon line's colour (3:1 or more on the window paper in every
            // accent and appearance; the 15 % text ring it replaces was about 1.3:1, UI audit 2026-12-09, 10.4).
            SelectionRing {
                objectName: "wallpaperSelectionRing"
                visible: tile.chosen
                inside: true
                surface: Appearance.windowFill
                anchors.fill: undefined
                x: -Tokens.settingsWallpaperRingOutset
                y: x
                width: Tokens.settingsWallpaperTileWidth - 2 * x
                height: Tokens.settingsWallpaperTileHeight - 2 * x
                shapeRadius: Tokens.settingsWallpaperTileRadius - x
            }

            // Keyboard focus: the focus ring outside the selection ring, set off from it by the ring's own gap (FocusRing,
            // control.focusGap), so both show on the chosen tile.
            Item {
                id: focusBox
                readonly property real outset: Tokens.settingsWallpaperRingOutset
                x: -focusBox.outset
                y: -focusBox.outset
                width: Tokens.settingsWallpaperTileWidth + 2 * focusBox.outset
                height: Tokens.settingsWallpaperTileHeight + 2 * focusBox.outset

                FocusRing {
                    visible: tile.focused
                    shapeRadius: Tokens.settingsWallpaperTileRadius + focusBox.outset
                }
            }

            ElidedText {
                id: tileName
                // The tile's own tooltip (below) shows the whole name.
                tipEnabled: false
                visible: !tile.adds
                y: Tokens.settingsWallpaperTileHeight + Tokens.settingsWallpaperLabelBaseline - baselineOffset
                width: parent.width
                textFormat: Text.PlainText
                text: tile.modelData.label
                elide: Text.ElideMiddle
                horizontalAlignment: Text.AlignHCenter
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }

            // The whole name of a tile whose name is cut (or whose label is a short form), under the name after the shared delay,
            // kept inside the grid's width.
            Tooltip {
                readonly property real wanted: (tile.width - width) / 2
                text: tile.name
                shown: tile.hovered && (tile.adds ? addName.truncated : (tileName.truncated || tile.name !== tile.modelData.label))
                x: Math.max(-tile.x, Math.min(root.width - tile.x - width, wanted))
                y: (tile.adds ? Tokens.settingsWallpaperTileHeight : Tokens.settingsWallpaperTileHeight + Tokens.settingsWallpaperLabelBaseline) + Tokens.spacingXs
            }

            MouseArea {
                id: tileMouse
                width: parent.width
                height: Tokens.settingsWallpaperTileHeight + (tile.adds ? 0 : Tokens.settingsWallpaperLabelBaseline)
                hoverEnabled: true
                onClicked: {
                    root.forceActiveFocus();
                    root.currentIndex = tile.index;
                    root.activated(tile.index);
                }
            }
        }
    }
}
