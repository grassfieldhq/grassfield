pragma ComponentBehavior: Bound
import qs.platform
import qs.overlay.controlcenter
import qs.widgets
import qs.services
import QtQuick
import QtQuick.Window
import QtQuick.Templates as T
import Grassfield.Ui
import "../menubar/ClockFormat.js" as ClockFormat
import "../widgets/Weather.js" as Weather

// World Clock (docs/specs/menubar.md item 6, "World Clock"): the status item's popover under the menu bar (popup kind
// "worldclock"). Your own city first, then your cities in their order: each a row with its name, its time (the menu bar
// clock's 12 or 24 hours), its date and how far its day and its hours are from yours, its sunrise and sunset, its weather and
// a strip of its 24 hours with the daylight drawn and a mark for now. Every value is said in text; the strip only shows it
// (R-8.4). "+" searches the time zone table's cities (Grassfield.I18n's TimeZones) to add one; a row's "−" or Delete removes
// it. Up/Down move between rows, Esc closes the search, then the popover; Left/Right step to the neighbouring status menu.
FocusScope {
    id: root

    readonly property PanelMotion panelMotion: PanelMotion {
        enter: "none"
        fades: true
    }
    readonly property real pad: Tokens.quicksettingsPadding
    readonly property var clock: WorldClock
    readonly property var locale: Qt.locale(WorldClock.localeName)

    // The row the keyboard is on, and whether the keys moved it (its tint shows only then, or under the pointer).
    property int current: 0
    property bool keyNav: false
    property bool searching: false
    property int match: 0
    readonly property var matches: root.searching ? WorldClock.search(field.text) : []

    function timeOf(hour: int, minute: int): string {
        return Appearance.timeText(new Date(2000, 0, 1, hour, minute), root.locale);
    }
    // An instant (epoch ms) as the wall time of a zone `offsetSeconds` from UTC.
    function wallTime(ms: real, offsetSeconds: int): string {
        const d = new Date(ms + offsetSeconds * 1000);
        return root.timeOf(d.getUTCHours(), d.getUTCMinutes());
    }
    function dateOf(info: var): string {
        const monthFirst = ClockFormat.monthFirst(root.locale.dateFormat(Locale.ShortFormat));
        return root.locale.toString(new Date(info.year, info.month - 1, info.day), ClockFormat.orderDate(qsTr("ddd MMM d"), monthFirst));
    }
    function dayText(delta: int): string {
        if (delta > 0)
            return qsTr("Tomorrow");
        if (delta < 0)
            return qsTr("Yesterday");
        return "";
    }
    function distanceText(d: var, here: bool): string {
        if (here)
            return qsTr("Your time");
        if (d.minutes === 0)
            return qsTr("Same time");
        const sign = d.sign === "-" ? "\u2212" : "+";
        return d.rest === 0 ? qsTr("%1%2 h").arg(sign).arg(d.hours) : qsTr("%1%2 h %3").arg(sign).arg(d.hours).arg(String(d.rest).padStart(2, "0"));
    }
    function sunText(row: var): string {
        const dl = row.daylight;
        if (dl.kind === "polarDay")
            return qsTr("Sun up all day");
        if (dl.kind === "polarNight")
            return qsTr("Sun down all day");
        if (dl.kind !== "normal")
            return "";
        return qsTr("Sunrise %1 · Sunset %2").arg(root.wallTime(dl.rise, row.info.offsetSeconds)).arg(root.wallTime(dl.set, row.info.offsetSeconds));
    }
    function weatherText(row: var): string {
        if (row.weather === null)
            return "";
        const name = Weather.conditionName(row.weather.key, !row.lit);
        return name !== "" ? qsTr("%1, %2").arg(name).arg(Weather.tempText(row.weather.temp)) : Weather.tempText(row.weather.temp);
    }

    function startSearch(): void {
        if (WorldClock.full)
            return;
        root.searching = true;
        root.match = 0;
        field.text = "";
        field.forceActiveFocus();
    }
    function stopSearch(): void {
        root.searching = false;
        root.forceActiveFocus();
    }
    function choose(index: int): void {
        if (index < 0 || index >= root.matches.length)
            return;
        WorldClock.add(root.matches[index].id);
        root.stopSearch();
        root.current = WorldClock.rows.length;
    }
    function removeCurrent(): void {
        const row = WorldClock.rows[root.current];
        if (!row || row.here)
            return;
        WorldClock.remove(row.zone);
        root.current = Math.max(0, Math.min(root.current, WorldClock.rows.length - 2));
    }

    width: Tokens.worldClockPopoverWidth
    height: column.implicitHeight + 2 * root.pad
    opacity: root.panelMotion.opacity
    focus: true
    Accessible.role: Accessible.Window
    Accessible.name: qsTr("World Clock")

    Keys.onEscapePressed: {
        if (root.searching)
            root.stopSearch();
        else
            Popups.close();
    }
    Keys.onLeftPressed: Popups.stepMenu(-1)
    Keys.onRightPressed: Popups.stepMenu(1)
    Keys.onUpPressed: {
        root.keyNav = true;
        root.current = Math.max(0, root.current - 1);
        list.reveal(root.current);
    }
    Keys.onDownPressed: {
        root.keyNav = true;
        root.current = Math.min(WorldClock.rows.length - 1, root.current + 1);
        list.reveal(root.current);
    }
    Keys.onDeletePressed: root.removeCurrent()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Backspace) {
            root.removeCurrent();
            event.accepted = true;
        } else if (event.key === Qt.Key_Plus || (event.key === Qt.Key_N && (event.modifiers & Qt.ControlModifier))) {
            root.startSearch();
            event.accepted = true;
        }
    }

    // The clock runs, and the weather is read, only while a popover shows them.
    Component.onCompleted: WorldClock.users++
    Component.onDestruction: WorldClock.users--

    // Swallows clicks on the popover itself (the Overlay closes on a click outside it).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Popover {
        anchors.fill: parent
    }

    Column {
        id: column
        x: root.pad
        y: root.pad
        width: root.width - 2 * root.pad
        spacing: Tokens.spacingSm

        Item {
            width: parent.width
            height: Math.max(titleText.implicitHeight, addButton.height)

            Label {
                id: titleText
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - addButton.width - Tokens.spacingSm
                text: qsTr("World Clock")
                font.pixelSize: Tokens.typographyTitleSize
                font.weight: Tokens.typographyTitleWeight
            }

            ToolButton {
                id: addButton
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                compact: true
                iconName: "plus"
                accessibleName: WorldClock.full ? qsTr("Add City (the list is full)") : qsTr("Add City")
                enabled: !WorldClock.full
                checkable: false
                checked: root.searching
                onClicked: root.searching ? root.stopSearch() : root.startSearch()
            }
        }

        // The search: the time zone table's cities, best first; Up/Down choose, Return adds, Esc closes it.
        Column {
            width: parent.width
            spacing: Tokens.spacingXs
            visible: root.searching

            SearchField {
                id: field
                width: parent.width
                placeholderText: qsTr("City or country")
                Accessible.name: qsTr("Search for a city")
                onTextChanged: root.match = 0
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Down) {
                        root.match = Math.min(root.matches.length - 1, root.match + 1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Up) {
                        root.match = Math.max(0, root.match - 1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        root.choose(root.match);
                        event.accepted = true;
                    }
                }
            }

            Caption {
                width: parent.width
                visible: field.text.trim() !== "" && root.matches.length === 0
                text: qsTr("No city found")
            }

            Repeater {
                model: root.matches

                delegate: Item {
                    id: matchRow
                    required property var modelData
                    required property int index

                    width: parent.width
                    height: matchText.implicitHeight + 2 * Tokens.spacingXs
                    Accessible.role: Accessible.ListItem
                    Accessible.name: qsTr("%1, %2").arg(matchText.text).arg(matchCountry.text)
                    Accessible.selected: matchRow.index === root.match
                    Accessible.focused: matchRow.index === root.match

                    Rectangle {
                        anchors.fill: parent
                        radius: Tokens.radiusControl
                        color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
                        visible: matchRow.index === root.match
                    }

                    HoverInk {
                        radius: Tokens.radiusControl
                        hovered: matchArea.containsMouse
                        pressed: matchArea.pressed
                    }

                    Label {
                        id: matchText
                        x: Tokens.spacingSm
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - matchCountry.width - 3 * Tokens.spacingSm
                        elide: Text.ElideRight
                        text: matchRow.modelData.cityLocal !== "" ? matchRow.modelData.cityLocal : matchRow.modelData.city
                    }

                    Caption {
                        id: matchCountry
                        anchors.right: parent.right
                        anchors.rightMargin: Tokens.spacingSm
                        anchors.verticalCenter: parent.verticalCenter
                        text: matchRow.modelData.country
                    }

                    MouseArea {
                        id: matchArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.choose(matchRow.index)
                    }
                }
            }
        }

        // The rows scroll where the display is too short for them (13 at most: 1280 x 720 holds about eight).
        Flickable {
            id: list
            readonly property real room: (root.Window.window ? root.Window.window.height : Screen.height) - Tokens.menubarHeight - 2 * root.pad - 2 * Tokens.spacingLg - y
            width: parent.width
            height: Math.min(rowsColumn.implicitHeight, Math.max(Tokens.menuItemHeight, room))
            contentWidth: width
            contentHeight: rowsColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            clip: interactive
            T.ScrollBar.vertical: ScrollBar {}

            FocusInView {
                view: list
            }

            // The row the keys moved to is seen whole.
            function reveal(index: int): void {
                const row = rowsView.itemAt(index);
                if (!row)
                    return;
                if (row.y < contentY)
                    contentY = row.y;
                else if (row.y + row.height > contentY + height)
                    contentY = row.y + row.height - height;
            }

            Column {
                id: rowsColumn
                width: parent.width
                spacing: Tokens.spacingSm

                Repeater {
                    id: rowsView
                    model: WorldClock.rows

                    delegate: Item {
                        id: cityRow
                        required property var modelData
                        required property int index

                        readonly property var row: cityRow.modelData
                        readonly property string detail: [root.dateOf(cityRow.row.info), root.dayText(cityRow.row.dayDelta), root.distanceText(cityRow.row.distance, cityRow.row.here), root.sunText(cityRow.row)].filter(s => s !== "").join(" · ")

                        width: parent.width
                        height: cityColumn.implicitHeight + 2 * Tokens.spacingXs
                        Accessible.role: Accessible.ListItem
                        Accessible.name: [cityRow.row.city, root.timeOf(cityRow.row.info.hour, cityRow.row.info.minute), cityRow.detail, root.weatherText(cityRow.row)].filter(s => s !== "").join(", ")
                        Accessible.selected: cityRow.index === root.current
                        Accessible.focused: root.keyNav && !root.searching && cityRow.index === root.current

                        Rectangle {
                            anchors.fill: parent
                            radius: Tokens.radiusControl
                            color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
                            visible: root.keyNav && root.activeFocus && cityRow.index === root.current
                        }

                        HoverInk {
                            radius: Tokens.radiusControl
                            hovered: rowArea.containsMouse
                        }

                        MouseArea {
                            id: rowArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: root.current = cityRow.index
                        }

                        Column {
                            id: cityColumn
                            x: Tokens.spacingSm
                            y: Tokens.spacingXs
                            width: parent.width - 2 * Tokens.spacingSm
                            spacing: Tokens.spacingXs

                            Item {
                                width: parent.width
                                height: Math.max(cityName.implicitHeight, timeText.implicitHeight)

                                Row {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - timeText.width - weatherRow.width - 2 * Tokens.spacingSm
                                    spacing: Tokens.spacingXs

                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: cityRow.row.here
                                        name: "location-fill"
                                        size: Tokens.typographyBodySize
                                    }

                                    Label {
                                        id: cityName
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - (cityRow.row.here ? Tokens.typographyBodySize + Tokens.spacingXs : 0)
                                        elide: Text.ElideRight
                                        text: cityRow.row.city
                                        font.weight: Tokens.typographyTitleWeight
                                    }
                                }

                                Row {
                                    id: weatherRow
                                    anchors.right: timeText.left
                                    anchors.rightMargin: Tokens.spacingSm
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: Tokens.spacingXs
                                    visible: cityRow.row.weather !== null

                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: cityRow.row.weather !== null ? cityRow.row.weather.symbol : "cloud"
                                        size: Tokens.typographyBodySize
                                    }

                                    Caption {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: cityRow.row.weather !== null ? Weather.tempText(cityRow.row.weather.temp) : ""
                                        font.features: {
                                            "tnum": 1
                                        }
                                    }
                                }

                                Label {
                                    id: timeText
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.timeOf(cityRow.row.info.hour, cityRow.row.info.minute)
                                    font.pixelSize: Tokens.typographyTitleSize
                                    font.features: {
                                        "tnum": 1
                                    }
                                }
                            }

                            Item {
                                width: parent.width
                                height: Math.max(detailText.implicitHeight, removeButton.visible ? removeButton.height : 0)

                                Caption {
                                    id: detailText
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - (removeButton.visible ? removeButton.width + Tokens.spacingSm : 0)
                                    wrapMode: Text.Wrap
                                    text: cityRow.detail
                                    font.features: {
                                        "tnum": 1
                                    }
                                }

                                ToolButton {
                                    id: removeButton
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !cityRow.row.here
                                    compact: true
                                    iconName: "minus"
                                    accessibleName: qsTranslate("WorldClockPopover", "Remove %1").arg(cityRow.row.city)
                                    onClicked: WorldClock.remove(cityRow.row.zone)
                                }
                            }

                            // The city's 24 hours, midnight to midnight: the daylight in the text colour, now as a disc.
                            Item {
                                id: strip
                                width: parent.width
                                height: Tokens.worldClockMarkerSize

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    height: Tokens.worldClockDaylightHeight
                                    radius: height / 2
                                    color: Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity)

                                    Repeater {
                                        model: cityRow.row.daylight.spans

                                        delegate: Rectangle {
                                            id: span
                                            required property var modelData
                                            x: span.modelData.from * strip.width
                                            width: (span.modelData.to - span.modelData.from) * strip.width
                                            height: Tokens.worldClockDaylightHeight
                                            radius: height / 2
                                            color: Appearance.colors.textSecondary
                                        }
                                    }
                                }

                                Rectangle {
                                    x: cityRow.row.fraction * strip.width - width / 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Tokens.worldClockMarkerSize
                                    height: width
                                    radius: width / 2
                                    color: Appearance.colors.selection
                                }
                            }
                        }
                    }
                }
            }
        }

        Caption {
            width: parent.width
            visible: WorldClock.zones.length === 0 && !root.searching
            wrapMode: Text.Wrap
            text: qsTr("Add a city with + to see its time here.")
        }

        // Where the weather comes from: asked for the cities shown, while this is open (ADR-0045 OC-14).
        Caption {
            width: parent.width
            visible: WorldClock.rows.some(r => r.weather !== null)
            text: qsTr("Weather: wttr.in")
        }
    }
}
