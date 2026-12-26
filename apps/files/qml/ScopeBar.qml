pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The scope bar of a search location (ADR-0027): "Search:", the home folder and the folder the
// search started from as pills (the chosen one filled), Save (a push button) and + (a compact icon button) at the trailing edge. Below it, the filter rows the +
// adds (Kind, dates, Name, Contents, Size, Tags), each with its pop-ups, its value and its - and + buttons. Measured on
// Finder-Search (tokens files.scope*); the rows have no reference capture (tokens marked estimate).
Item {
    id: root
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073; the screen's
    // ratio is 2 on a 1.25 output, UI audit of 2026-12-12, C2).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    required property var app
    // The BrowserTab shown (null: no bar).
    required property var tab

    // Save (the window opens its Save sheet).
    signal saveRequested

    readonly property var query: root.tab !== null && root.tab.fileSearch ? root.tab.searchQuery : ({valid: false})
    readonly property var rows: root.query.valid ? root.query.criteria : []
    readonly property url scopeFolder: root.tab !== null ? root.tab.searchScopeFolder : ""
    // Results are below and the search still runs (the disk completes what the index gave first); an empty view says so itself.
    readonly property bool searching: root.visible && root.tab !== null && !!root.tab.folder && root.tab.folder.loading === true && root.tab.folder.count > 0
    property bool searchingShown: false
    onSearchingChanged: if (!root.searching)
        root.searchingShown = false
    readonly property bool inFolder: root.query.valid && String(root.query.folder) !== ""

    visible: root.query.valid
    implicitHeight: visible ? Tokens.filesScopeBarHeight + root.rows.length * Tokens.filesCriteriaRowHeight + root.hairline : 0
    Accessible.role: Accessible.ToolBar
    Accessible.name: qsTr("Search scope")

    function folderLabel(folder: url): string {
        const segments = root.app.pathSegments(folder);
        return segments.length > 0 ? DisplayName.text(segments[segments.length - 1].label) : "";
    }

    // A scope pill: bold text, the chosen one on a light fill (Finder-Search).
    component ScopePill: Rectangle {
        id: pill

        property string label: ""
        property bool selected: false
        // The widest the pill may be (the folder's: the room left of Save and +); a longer label is elided in the middle.
        property real maximumWidth: Infinity
        signal activated

        width: Math.min(pill.maximumWidth, Math.ceil(pillText.implicitWidth + 2 * Tokens.filesScopePillPadding))
        height: Tokens.filesScopePillHeight
        radius: Tokens.filesScopePillRadius
        color: pill.selected ? Appearance.withAlpha(Appearance.colors.text, Tokens.filesScopePillOpacity) : "transparent"
        activeFocusOnTab: true
        Accessible.role: Accessible.RadioButton
        Accessible.name: pill.label
        Accessible.checkable: true
        Accessible.checked: pill.selected
        Accessible.onPressAction: pill.activated()
        Keys.onPressed: event => {
            if (ActivationKeys.activation(event.key)) {
                pill.activated();
                event.accepted = true;
            }
        }

        // Under the pointer: the hover ink at material.hoverOpacity, at once, fading out in motion.fast (owner decision Q-46; UI
        // audit of 2026-12-12, K2: the scope bar had no hover).
        Rectangle {
            objectName: "scopeHover"
            anchors.fill: parent
            radius: parent.radius
            color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)
            opacity: pillArea.containsMouse ? 1 : 0

            Behavior on opacity {
                id: pillHoverFade
                NumberAnimation {
                    duration: pillHoverFade.targetValue > 0 ? 0 : Appearance.duration(Tokens.motionFast)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curve
                }
            }
        }

        ElidedText {
            id: pillText
            textFormat: Text.PlainText
            anchors.centerIn: parent
            width: Math.min(implicitWidth, Math.max(0, pill.width - 2 * Tokens.filesScopePillPadding))
            elide: Text.ElideMiddle
            text: pill.label
            color: pill.selected ? Appearance.colors.text : Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyTitleWeight
        }

        FocusRing {
            visible: pill.activeFocus
            shapeRadius: pill.radius
        }

        // The click target is density.minHit tall round the 20 px pill (R-5.4.3; UI audit of 2026-12-12, K4).
        MouseArea {
            id: pillArea
            anchors.fill: parent
            anchors.topMargin: -(Tokens.densityMinHit - pill.height) / 2
            anchors.bottomMargin: -(Tokens.densityMinHit - pill.height) / 2
            hoverEnabled: true
            onClicked: pill.activated()
        }
    }

    Item {
        id: bar
        width: parent.width
        height: Tokens.filesScopeBarHeight

        Row {
            id: scopeRow
            x: Tokens.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.filesScopePillGap

            Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Search:")
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographyTitleWeight
            }

            ScopePill {
                anchors.verticalCenter: parent.verticalCenter
                label: qsTr("Home")
                selected: !root.inFolder
                onActivated: root.tab.setSearchScope("")
            }

            // Never under Save and + (UI audit 2026-11-05 U13): bounded to the room left of them, the name elided in the middle.
            ScopePill {
                id: folderPill
                anchors.verticalCenter: parent.verticalCenter
                maximumWidth: Math.max(0, trailingButtons.x - Tokens.filesScopePillGap - scopeRow.x - folderPill.x)
                visible: String(root.scopeFolder) !== ""
                label: qsTr("“%1”").arg(root.folderLabel(root.scopeFolder))
                selected: root.inFolder
                onActivated: root.tab.setSearchScope(root.scopeFolder)
            }
        }

        Row {
            id: trailingButtons
            anchors.right: parent.right
            anchors.rightMargin: Tokens.filesScopeTrailingInset
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.filesScopeButtonGap

            // The wait takes the horizon line (Q-53), at the bar's foot, and a word.
            Text {
                objectName: "searchingText"
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                visible: root.searchingShown
                rightPadding: Tokens.spacingSm
                text: qsTr("Searching…")
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }

            // Save, the shared push button, and +, the compact icon button (UI audit of 2026-12-12, K3 and K14: they were filled
            // rectangles of the bar's own, 20 px tall, their ring on any focus).
            Button {
                id: saveButton
                anchors.verticalCenter: parent.verticalCenter
                push: true
                text: qsTr("Save")
                onClicked: root.saveRequested()
            }

            ToolButton {
                anchors.verticalCenter: parent.verticalCenter
                compact: true
                iconName: "plus"
                accessibleName: qsTr("Add a search rule")
                onClicked: root.tab.addCriterion(root.rows.length - 1)
            }
        }
    }

    Column {
        anchors.top: bar.bottom
        width: parent.width

        Repeater {
            model: root.rows

            delegate: CriteriaRow {
                required property var modelData
                required property int index
                width: root.width
                row: modelData
                rowIndex: index
            }
        }
    }

    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: root.hairline
        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    Timer {
        interval: Tokens.filesLoadingDelay
        running: root.searching && !root.searchingShown
        onTriggered: root.searchingShown = true
    }

    HorizonProgress {
        objectName: "searchProgress"
        anchors.bottom: parent.bottom
        width: parent.width
        visible: root.searchingShown
        indeterminate: true
        accessibleName: qsTr("Searching…")
    }

    // One filter row: attribute, operator, value (a field, a number and its unit, a date, a kind) and the - and + buttons.
    component CriteriaRow: Item {
        id: criteria

        property var row: ({})
        property int rowIndex: 0
        readonly property var operators: root.app.searchOperators(criteria.row.attribute || "")
        readonly property string valueKind: {
            for (let i = 0; i < criteria.operators.length; i++) {
                if (criteria.operators[i].key === criteria.row.op)
                    return criteria.operators[i].value;
            }
            return "none";
        }
        readonly property bool withUnit: criteria.valueKind === "number"

        height: Tokens.filesCriteriaRowHeight
        Accessible.role: Accessible.Grouping
        Accessible.name: qsTr("Search rule %1").arg(criteria.rowIndex + 1)

        function changed(changes: var): void {
            const next = {attribute: criteria.row.attribute, op: criteria.row.op, value: criteria.row.value, unit: criteria.row.unit};
            for (const key in changes)
                next[key] = changes[key];
            root.tab.setCriterion(criteria.rowIndex, next);
        }

        function asChoices(list: var, key: string, label: string): var {
            return list.map(item => ({id: item[key], text: item[label]}));
        }

        Rectangle {
            width: parent.width
            height: root.hairline
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        Row {
            x: Tokens.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.spacingSm

            ComboBox {
                anchors.verticalCenter: parent.verticalCenter
                model: criteria.asChoices(root.app.searchAttributes(), "key", "label")
                value: criteria.row.attribute
                accessibleName: qsTr("Attribute")
                // Another attribute starts from its own defaults (its first operator, its default value and unit).
                onPicked: id => {
                    if (id !== criteria.row.attribute)
                        root.tab.setCriterion(criteria.rowIndex, root.app.searchCriterion(id));
                }
            }

            ComboBox {
                anchors.verticalCenter: parent.verticalCenter
                model: criteria.asChoices(criteria.operators, "key", "label")
                value: criteria.row.op
                accessibleName: qsTr("Condition")
                onPicked: id => criteria.changed({op: id})
            }

            ComboBox {
                anchors.verticalCenter: parent.verticalCenter
                visible: criteria.valueKind === "kind"
                model: visible ? criteria.asChoices(root.app.searchKinds(), "key", "label") : []
                value: criteria.row.value
                accessibleName: qsTr("Kind")
                onPicked: id => criteria.changed({value: id})
            }

            TextField {
                id: valueField
                anchors.verticalCenter: parent.verticalCenter
                visible: criteria.valueKind === "text" || criteria.valueKind === "number" || criteria.valueKind === "date" || criteria.valueKind === "tag"
                width: Tokens.filesCriteriaValueWidth
                accessibleName: qsTr("Value")
                text: criteria.valueKind === "date" ? root.app.searchDateText(criteria.row.value || "") : (criteria.row.value || "")
                placeholderText: criteria.valueKind === "date" ? root.app.searchDateText(root.app.searchToday()) : criteria.valueKind === "tag" ? qsTr("Tag name") : ""
                inputMethodHints: criteria.valueKind === "number" ? Qt.ImhFormattedNumbersOnly : Qt.ImhNone
                // A row changes once the value is finished (Return, Tab, a click elsewhere): each change is a new search.
                onEditingFinished: {
                    const value = criteria.valueKind === "date" ? root.app.searchDateValue(valueField.text) : valueField.text.trim();
                    if (value !== (criteria.row.value || ""))
                        criteria.changed({value: value});
                }
            }

            ComboBox {
                anchors.verticalCenter: parent.verticalCenter
                visible: criteria.withUnit
                model: visible ? criteria.asChoices(root.app.searchUnits(criteria.row.attribute), "key", "label") : []
                value: criteria.row.unit
                accessibleName: qsTr("Unit")
                onPicked: id => criteria.changed({unit: id})
            }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: Tokens.filesScopeTrailingInset
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.filesScopeButtonGap

            ToolButton {
                anchors.verticalCenter: parent.verticalCenter
                compact: true
                iconName: "minus"
                accessibleName: qsTr("Remove this search rule")
                onClicked: root.tab.removeCriterion(criteria.rowIndex)
            }

            ToolButton {
                anchors.verticalCenter: parent.verticalCenter
                compact: true
                iconName: "plus"
                accessibleName: qsTr("Add a search rule")
                onClicked: root.tab.addCriterion(criteria.rowIndex)
            }
        }
    }
}
