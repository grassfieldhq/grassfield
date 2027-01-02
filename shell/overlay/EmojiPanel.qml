pragma ComponentBehavior: Bound
import qs.platform
import qs.services
import QtQuick
import Grassfield.Ui
import "../services/EmojiLogic.js" as Logic

// Emoji & Characters (owner decision Q-25; ADR-0045 OC-3; docs/specs/clipboard.md ES-2, ES-5, ES-6): Grassfield's character
// popover, popup kind "emoji" of the Overlay, opened by services/Emoji at the pointer, in the Mist panel class. From the top: the
// search field (it keeps the focus, with its focus ring: typing searches), the grid of glyphs under their section titles
// (Recently Used, then the categories; a search shows its results as one untitled section) and the category bar (a glyph per
// section, the one in view checked; a click scrolls there). The arrows, Page Up and Page Down, Tab and Shift+Tab move the
// keyboard selection, Return inserts it, a click inserts the glyph under the pointer (Emoji.choose); Esc clears the search,
// then closes. Glyphs are drawn as plain text; each cell is named with its glyph and its first keyword. A Spinner while the
// list is read.
FocusScope {
    id: root

    property string query: ""
    // The keyboard selection: a glyph's index in the whole grid (EmojiLogic.rows), -1 for none.
    property int current: -1
    readonly property bool searching: root.query.trim() !== ""
    readonly property int columns: Tokens.emojiColumns
    // It appears at once where the pointer is and leaves by a fade where it stands over motion.normal on the exit curve
    // (PanelMotion; docs/design-system.md section 8): the Overlay keeps it drawn through the fade, with no input, and sets
    // `panelMotion.shown`. Under Reduce Motion the fade is within motion.reducedMax.
    readonly property PanelMotion panelMotion: PanelMotion {
        enter: "none"
        fades: true
    }
    // The sections of an empty search (the category bar's too), and the ones the grid shows now.
    readonly property var baseSections: Logic.sections(Emoji.list, Emoji.groups, Emoji.recents, Emoji.titles)
    readonly property var shownSections: root.searching ? [
            {
                id: "results",
                title: "",
                items: Logic.search(Emoji.list, Emoji.groups, root.query, Emoji.titles)
            }
        ] : root.baseSections
    // The category bar's buttons, [{section, id, title}]: one for each section, one for all the characters that are no emoji.
    readonly property var barSections: root.baseSections.map((s, i) => ({section: i, id: s.id, title: s.title})).filter((s, i, all) => i === 0 || !Logic.isCharacters(s.id) || !Logic.isCharacters(all[i - 1].id))
    readonly property var rowList: Logic.rows(root.shownSections, root.columns, !root.searching)
    readonly property var lengths: root.shownSections.map(s => s.items.length)
    readonly property int total: root.lengths.reduce((a, b) => a + b, 0)
    // The section whose rows are at the top of the grid (the category bar checks its button); the last one once the grid is
    // scrolled to its end; -1 while searching.
    readonly property int topSection: {
        if (root.searching || root.rowList.length === 0)
            return -1;
        if (grid.contentHeight > grid.height && grid.atYEnd)
            return root.rowList[root.rowList.length - 1].section;
        return Logic.sectionOfRow(root.rowList, grid.indexAt(grid.width / 2, grid.contentY + Tokens.spacingXs));
    }

    width: 2 * Tokens.emojiPadding + root.columns * Tokens.emojiCellSize
    height: Tokens.emojiHeight
    opacity: root.panelMotion.opacity
    Accessible.role: Accessible.Pane
    Accessible.name: qsTr("Emoji & Characters")

    // Esc in an empty field (the field clears a search first, SearchField).
    Keys.onEscapePressed: Popups.close()

    function setQuery(text: string): void {
        root.query = text;
        // A search selects its first result (Return inserts it); an empty search selects nothing until a key moves.
        root.current = root.searching && root.total > 0 ? 0 : -1;
        grid.positionViewAtBeginning();
    }

    function moveBy(key: string): void {
        const pageRows = Math.max(1, Math.floor(grid.height / Tokens.emojiCellSize));
        root.current = Logic.move(root.lengths, root.columns, root.current, key, pageRows);
        root.reveal(root.current);
    }

    // The row of glyph `index` in view, and its section's title with it when it is the section's first row.
    function reveal(index: int): void {
        const r = Logic.rowOf(root.rowList, index);
        if (r < 0)
            return;
        if (r > 0 && root.rowList[r - 1].kind === "header" && root.rowList[r - 1].start === root.rowList[r].start)
            grid.positionViewAtIndex(r - 1, ListView.Contain);
        grid.positionViewAtIndex(r, ListView.Contain);
    }

    function glyphAt(index: int): string {
        const r = Logic.rowOf(root.rowList, index);
        return r < 0 ? "" : root.rowList[r].items[index - root.rowList[r].start];
    }

    // The next skin tone, from none to the darkest and back (its button, Ctrl+T; ES-11).
    function nextTone(): void {
        Emoji.setTone((Emoji.tone + 1) % (Logic.TONES + 1));
        toneButton.Accessible.announce(toneButton.accessibleName);
    }

    function chooseCurrent(): void {
        const glyph = root.glyphAt(root.current);
        if (glyph !== "")
            Emoji.choose(glyph);
    }

    // A category of the bar: the grid shows its title at the top (a search is cleared first).
    function goTo(section: int): void {
        if (root.searching)
            field.text = "";
        Qt.callLater(() => {
            const r = Logic.sectionRow(root.rowList, section);
            if (r >= 0)
                grid.positionViewAtIndex(r, ListView.Beginning);
        });
    }

    // Swallows clicks on the popover itself (the Overlay closes on a click outside it).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    // The one popover (Grassfield.Ui's Popover, docs/design-system.md section 12.10; UI audit of 2026-12-12, K6): the panel Mist
    // at the menu's elevation and the floating corner, which the Overlay's blur takes (PopupKinds.blurCorner). No tail: it opens
    // at the pointer, with no item to point at.
    Popover {
        objectName: "emojiPopover"
        anchors.fill: parent
    }

    SearchField {
        id: field
        x: Tokens.emojiPadding
        y: Tokens.emojiPadding
        width: root.width - 2 * Tokens.emojiPadding - toneButton.width - Tokens.spacingSm
        // The popover's one text input holds the keyboard focus and shows the focus ring (R-8.3): the ring says where typing goes,
        // the selected cell says what Return inserts.
        focus: true
        enabled: Emoji.state !== "missing"
        Accessible.name: qsTr("Search")
        onTextChanged: root.setQuery(text)

        // The grid's keys go to the grid while the field keeps the typing; Esc is the field's (it clears, then lets the popover
        // close).
        Keys.onPressed: event => {
            const key = Logic.keyName(event.key, (event.modifiers & Qt.ShiftModifier) !== 0);
            if (key !== "") {
                root.moveBy(key);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.chooseCurrent();
                event.accepted = true;
            } else if (event.key === Qt.Key_T && event.modifiers === Qt.ControlModifier) {
                root.nextTone();
                event.accepted = true;
            }
        }
    }

    // The skin tone of the hands and people: a hand in the tone chosen, a click takes the next one (ES-11).
    ToolButton {
        id: toneButton
        objectName: "emojiTone"

        readonly property var names: [qsTr("no skin tone"), qsTr("light skin"), qsTr("medium-light skin"), qsTr("medium skin"), qsTr("medium-dark skin"), qsTr("dark skin")]

        anchors.right: parent.right
        anchors.rightMargin: Tokens.emojiPadding
        y: field.y + (field.height - height) / 2
        focusPolicy: Qt.NoFocus
        enabled: Emoji.state === "ready"
        accessibleName: qsTr("Skin tone: %1 (%2)", "the tone, then its shortcut").arg(toneButton.names[Emoji.tone]).arg(qsTr("Ctrl+T"))
        onClicked: root.nextTone()

        Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: Emoji.shown(String.fromCodePoint(0x270B))
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyTitleSize
            Accessible.ignored: true
        }
    }

    ListView {
        id: grid
        x: Tokens.emojiPadding
        y: field.y + field.height + Tokens.emojiSearchGap
        width: root.columns * Tokens.emojiCellSize
        height: root.height - y - Tokens.emojiBarHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.rowList
        Accessible.role: Accessible.List
        Accessible.name: qsTr("Emoji grid")

        ScrollBar.vertical: ScrollBar {}

        delegate: Item {
            id: row

            required property var modelData

            readonly property bool header: row.modelData.kind === "header"

            width: grid.width
            height: row.header ? Tokens.emojiHeaderHeight : Tokens.emojiCellSize

            // A section's title, in the form of every group's (docs/design-system.md section 12.21), on one line of the grid, aligned with the
            // selection squares.
            ElidedText {
                visible: row.header
                x: Tokens.emojiCellInset
                width: row.width - 2 * Tokens.emojiCellInset
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: row.header ? row.modelData.title : ""
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyHeadlineSize
                font.variableAxes: Appearance.axes(Tokens.typographyHeadlineSize)
                font.weight: Tokens.typographyTitleWeight
                Accessible.role: Accessible.Heading
                Accessible.name: text
            }

            Row {
                visible: !row.header

                Repeater {
                    model: row.header ? [] : row.modelData.items

                    delegate: Item {
                        id: cell

                        required property string modelData
                        required property int index

                        readonly property int flat: row.modelData.start + cell.index
                        readonly property bool selected: cell.flat === root.current

                        width: Tokens.emojiCellSize
                        height: Tokens.emojiCellSize
                        Accessible.role: Accessible.Button  // button-ok: a cell of the emoji grid
                        // The glyph and its name (a grinning face, "grinning"): more than the raw glyph (R-8.2). The field keeps the
                        // keyboard, so the chosen cell says it is the focused one and a screen reader reads it at each arrow (audit A8-02).
                        Accessible.name: Logic.cellName(cell.modelData, Emoji.keywords[cell.modelData])
                        Accessible.selected: cell.selected
                        Accessible.focused: cell.selected
                        Accessible.onPressAction: Emoji.choose(cell.modelData)

                        // The pointer's square, neutral: at once under the pointer, a fade out in motion.fast when it goes (owner
                        // decision Q-46).
                        Rectangle {
                            objectName: "emojiHover"
                            anchors.fill: parent
                            anchors.margins: Tokens.emojiCellInset
                            radius: Tokens.emojiCellRadius
                            color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)
                            opacity: cellMouse.containsMouse ? 1 : 0

                            Behavior on opacity {
                                id: cellHoverFade
                                NumberAnimation {
                                    duration: cellHoverFade.targetValue > 0 ? 0 : Appearance.duration(Tokens.motionFast)
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Appearance.curve
                                }
                            }
                        }

                        // The keyboard selection: the one selection ring (SelectionRing, docs/design-system.md section 12.13), on
                        // the square's own edge so it never covers a neighbour; it shows at once, as the keys move it (UI audit of
                        // 2026-12-12, K11: it was a full accent square).
                        Item {
                            anchors.fill: parent
                            anchors.margins: Tokens.emojiCellInset
                            visible: cell.selected

                            SelectionRing {
                                objectName: "emojiSelection"
                                inside: true
                                shapeRadius: Tokens.emojiCellRadius
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: Emoji.shown(cell.modelData)
                            // A glyph drawn as text (a symbol without colour) takes the text colour.
                            color: Appearance.colors.text
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.emojiGlyphSize
                            Accessible.ignored: true
                        }

                        MouseArea {
                            id: cellMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            onClicked: Emoji.choose(cell.modelData)
                        }
                    }
                }
            }
        }
    }

    // While the list is read (ES-3): the shared Spinner in the grid's place.
    Spinner {
        objectName: "emojiSpinner"
        x: grid.x + (grid.width - width) / 2
        y: grid.y + (grid.height - height) / 2
        visible: Emoji.state === "loading" || Emoji.state === "idle"
    }

    // What the grid says instead of glyphs: the list is missing (ES-3), or a search found nothing (ES-5).
    Text {
        x: grid.x
        y: grid.y
        width: grid.width
        height: grid.height
        visible: Emoji.state === "missing" || (Emoji.state === "ready" && root.searching && root.total === 0)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.WordWrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyBodyLineHeight
        textFormat: Text.PlainText
        text: Emoji.state === "missing" ? qsTr("Emoji list not available") : qsTr("No Results")
        color: Appearance.colors.textSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        font.variableAxes: Appearance.axes(Tokens.typographyBodySize)
    }

    // The category bar: the sections' glyphs along the bottom edge, spread over the width.
    Row {
        id: bar

        readonly property int count: root.barSections.length

        x: Tokens.emojiPadding
        y: root.height - Tokens.emojiBarHeight + (Tokens.emojiBarHeight - Tokens.emojiBarButtonSize) / 2
        spacing: bar.count > 1 ? (root.width - 2 * Tokens.emojiPadding - bar.count * Tokens.emojiBarButtonSize) / (bar.count - 1) : 0
        Accessible.role: Accessible.PageTabList
        Accessible.name: qsTr("Categories")

        Repeater {
            model: root.barSections

            delegate: ToolButton {
                id: barButton

                required property var modelData

                readonly property bool characters: Logic.isCharacters(modelData.id)

                iconName: barButton.characters ? "" : Logic.ICONS[modelData.id] || Logic.ICONS.all
                accessibleName: barButton.characters ? qsTr("Letters and Signs") : modelData.title
                checkable: true
                radio: true
                checked: root.topSection === modelData.section || barButton.characters && root.topSection > modelData.section
                // The regular icon button, its 28 box and 20 symbol (UI audit of 2026-12-12, K14: a 16 symbol in the 28 box).
                onClicked: root.goTo(modelData.section)

                // The characters have no symbol of their own: one of them stands for them.
                Text {
                    anchors.centerIn: parent
                    visible: barButton.characters
                    textFormat: Text.PlainText
                    text: Logic.CHARACTERS_GLYPH
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyTitleSize
                    Accessible.ignored: true
                }
            }
        }
    }
}
