// Grassfield.Ui's controls, in the states a picture can hold, on one page: `tests/visual/components.sh` draws it in light, dark and Increase
// Contrast at 1, 1.25, 1.5, 1.75 and 2 (the audit of January 2027, part 3). Arguments after `--`: light, hc (Increase Contrast), rm (Reduce
// Motion), ts (Text Size 1.3), out=FILE (keeps the picture, then ends).
import QtQuick
import QtQuick.Window
import Grassfield.Ui

Window {
    id: w
    width: 1340
    height: 740
    visible: true
    title: "gallery"
    color: Appearance.colors.windowBackground
    component Cap: Text {
        font.family: Appearance.fontFamily
        font.pixelSize: 11
        color: Appearance.windowSecondary
    }
    component Cell: Column {
        property alias t: cap.text
        spacing: 4
        Cap {
            id: cap
        }
    }
    Component.onCompleted: {
        w.requestActivate();
        const a = Qt.application.arguments;
        Appearance.dark = !a.includes("light");
        Appearance.increaseContrast = a.includes("hc");
        Appearance.reduceMotion = a.includes("rm");
        if (a.includes("ts"))
            Appearance.textScale = 1.3;
        const out = a.find(x => x.startsWith("out="));
        if (out)
            keep.file = out.slice(4);
    }
    // After the fades, and the symbols and pictures that load on their own.
    Timer {
        id: keep
        property string file: ""
        interval: 1500
        running: file !== ""
        onTriggered: page.grabToImage(result => {
            Qt.exit(result.saveToFile(keep.file) ? 0 : 1);
        })
    }
    Rectangle {
        id: page
        anchors.fill: parent
        color: w.color
        Flow {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 18
            Cell {
                t: "Button rest / primary / destructive / off"
                Row {
                    spacing: 8
                    Button {
                        text: "Cancel"
                    }
                    Button {
                        text: "Save"
                        primary: true
                    }
                    Button {
                        text: "Delete"
                        destructive: true
                    }
                    Button {
                        text: "Off"
                        enabled: false
                    }
                    Button {
                        text: "Off"
                        primary: true
                        enabled: false
                    }
                    Button {
                        text: "Del"
                        destructive: true
                        enabled: false
                    }
                }
            }
            Cell {
                t: "capsule / push / sheet"
                Row {
                    spacing: 8
                    Button {
                        text: "Capsule"
                        capsule: true
                    }
                    Button {
                        text: "Capsule"
                        capsule: true
                        primary: true
                    }
                    Button {
                        text: "Push"
                        push: true
                    }
                    Button {
                        text: "Push"
                        push: true
                        primary: true
                    }
                    Button {
                        text: "Sheet"
                        sheet: true
                    }
                    Button {
                        text: "Sheet"
                        sheet: true
                        primary: true
                    }
                }
            }
            Cell {
                t: "focus"
                Row {
                    spacing: 14
                    Button {
                        id: fb
                        text: "Focus"
                        Component.onCompleted: forceActiveFocus(Qt.TabFocusReason)
                    }
                }
            }
            Cell {
                t: "ToolButton plain / checked / off / capsule group"
                Row {
                    spacing: 8
                    ToolButton {
                        iconName: "search"
                        accessibleName: "s"
                    }
                    ToolButton {
                        iconName: "search"
                        accessibleName: "s"
                        checkable: true
                        checked: true
                    }
                    ToolButton {
                        iconName: "search"
                        accessibleName: "s"
                        enabled: false
                    }
                    ToolbarGroup {
                        ToolButton {
                            capsule: true
                            iconName: "view-grid"
                            accessibleName: "a"
                            checkable: true
                            checked: true
                        }
                        ToolButton {
                            capsule: true
                            iconName: "view-list"
                            accessibleName: "a"
                        }
                        ToolButton {
                            capsule: true
                            iconName: "search"
                            accessibleName: "a"
                            enabled: false
                        }
                    }
                    ToolbarGroup {
                        ToolButton {
                            capsule: true
                            iconName: "plus"
                            accessibleName: "a"
                        }
                    }
                    ToolbarGroup {
                        ToolButton {
                            capsule: true
                            text: "Text"
                            accessibleName: "a"
                        }
                        ToolButton {
                            capsule: true
                            text: "Options"
                            menuButton: true
                            accessibleName: "a"
                        }
                    }
                }
            }
            Cell {
                t: "CheckBox"
                Column {
                    spacing: 6
                    CheckBox {
                        text: "Off"
                    }
                    CheckBox {
                        text: "On"
                        checked: true
                    }
                    CheckBox {
                        text: "Partly"
                        tristate: true
                        checkState: Qt.PartiallyChecked
                    }
                    CheckBox {
                        text: "Disabled"
                        enabled: false
                    }
                    CheckBox {
                        text: "On, disabled"
                        checked: true
                        enabled: false
                    }
                }
            }
            Cell {
                t: "RadioButton"
                Column {
                    spacing: 6
                    RadioButton {
                        text: "One"
                        checked: true
                    }
                    RadioButton {
                        text: "Two"
                    }
                    RadioButton {
                        text: "Disabled"
                        enabled: false
                        autoExclusive: false
                    }
                    RadioButton {
                        text: "On, disabled"
                        checked: true
                        enabled: false
                        autoExclusive: false
                    }
                }
            }
            Cell {
                t: "Switch / Toggle"
                Column {
                    spacing: 6
                    Row {
                        spacing: 8
                        Switch {
                            accessibleName: "a"
                        }
                        Switch {
                            accessibleName: "a"
                            checked: true
                        }
                    }
                    Row {
                        spacing: 8
                        Switch {
                            accessibleName: "a"
                            enabled: false
                        }
                        Switch {
                            accessibleName: "a"
                            checked: true
                            enabled: false
                        }
                    }
                    Row {
                        spacing: 8
                        Toggle {
                            accessibleName: "a"
                        }
                        Toggle {
                            accessibleName: "a"
                            checked: true
                        }
                        Toggle {
                            accessibleName: "a"
                            large: true
                            checked: true
                        }
                    }
                }
            }
            Cell {
                t: "Slider"
                Column {
                    spacing: 8
                    Slider {
                        width: 200
                        value: 0.4
                        accessibleName: "a"
                    }
                    Slider {
                        width: 200
                        value: 0.4
                        enabled: false
                        accessibleName: "a"
                    }
                    Slider {
                        width: 200
                        from: 0
                        to: 5
                        stepSize: 1
                        ticks: 6
                        value: 2
                        accessibleName: "a"
                    }
                    Slider {
                        width: 200
                        value: 0.6
                        knobless: true
                        accessibleName: "a"
                    }
                }
            }
            Cell {
                t: "SpinBox / ComboBox"
                Column {
                    spacing: 6
                    SpinBox {
                        value: 12
                        accessibleName: "a"
                    }
                    SpinBox {
                        value: 12
                        enabled: false
                        accessibleName: "a"
                    }
                    ComboBox {
                        model: [
                            {
                                id: "a",
                                text: "Automatic"
                            },
                            {
                                id: "b",
                                text: "Never"
                            }
                        ]
                        value: "a"
                        accessibleName: "a"
                    }
                    ComboBox {
                        model: [
                            {
                                id: "a",
                                text: "Automatic"
                            }
                        ]
                        value: "a"
                        enabled: false
                        accessibleName: "a"
                    }
                    ComboBox {
                        inline: true
                        model: [
                            {
                                id: "a",
                                text: "Inline"
                            }
                        ]
                        value: "a"
                        accessibleName: "a"
                    }
                }
            }
            Cell {
                t: "Fields"
                Column {
                    spacing: 8
                    TextField {
                        width: 190
                        text: "Text"
                        accessibleName: "a"
                    }
                    TextField {
                        width: 190
                        placeholderText: "Placeholder"
                        accessibleName: "a"
                    }
                    TextField {
                        width: 190
                        text: "Disabled"
                        enabled: false
                        accessibleName: "a"
                    }
                    SearchField {
                        width: 190
                        placeholderText: "Search"
                    }
                    SearchField {
                        width: 190
                        text: "query"
                    }
                    PasswordField {
                        width: 190
                        placeholder: "Password"
                    }
                }
            }
            Cell {
                t: "SearchField toolbar / TextArea"
                Column {
                    spacing: 8
                    SearchField {
                        width: 190
                        toolbar: true
                        placeholderText: "Search"
                    }
                    TextArea {
                        width: 190
                        text: "Several lines of text in an area that wraps."
                    }
                }
            }
            Cell {
                t: "Segmented"
                Column {
                    spacing: 8
                    SegmentedControl {
                        model: [
                            {
                                id: "a",
                                text: "Day"
                            },
                            {
                                id: "b",
                                text: "Week"
                            },
                            {
                                id: "c",
                                text: "Month"
                            }
                        ]
                        value: "b"
                        accessibleName: "a"
                    }
                    SegmentedControl {
                        prominent: true
                        model: [
                            {
                                id: "a",
                                text: "Day"
                            },
                            {
                                id: "b",
                                text: "Week"
                            }
                        ]
                        value: "a"
                        accessibleName: "a"
                    }
                    SegmentedControl {
                        enabled: false
                        model: [
                            {
                                id: "a",
                                text: "Day"
                            },
                            {
                                id: "b",
                                text: "Week"
                            }
                        ]
                        value: "a"
                        accessibleName: "a"
                    }
                }
            }
            Cell {
                t: "Progress"
                Column {
                    spacing: 10
                    ProgressBar {
                        width: 180
                        value: 0.5
                        accessibleName: "a"
                    }
                    ProgressBar {
                        width: 180
                        indeterminate: true
                        accessibleName: "a"
                    }
                    HorizonProgress {
                        width: 180
                        value: 0.3
                        accessibleName: "a"
                    }
                    Spinner {
                        width: 20
                        height: 20
                        running: true
                    }
                    HorizonPager {
                        count: 4
                        current: 1
                        label: "p"
                    }
                }
            }
            Cell {
                t: "Header / Sidebar rows"
                Column {
                    spacing: 2
                    width: 200
                    SectionHeader {
                        width: 200
                        text: "Section"
                        detail: "3 items"
                    }
                    SidebarRow {
                        id: selectedRow
                        width: 200
                        height: 32
                        selected: true
                        Row {
                            x: 10
                            spacing: 8
                            anchors.verticalCenter: parent.verticalCenter
                            Icon {
                                name: "folder"
                                size: 20
                                color: selectedRow.symbolColor
                            }
                            Text {
                                text: "Selected"
                                font.family: Appearance.fontFamily
                                font.pixelSize: 13
                                color: selectedRow.textColor
                            }
                        }
                    }
                    SidebarRow {
                        width: 200
                        height: 32
                        hovered: true
                    }
                }
            }
            Cell {
                t: "Swatches"
                Row {
                    spacing: 8
                    Swatch {
                        color: "#2F7D4A"
                        chosen: true
                    }
                    Swatch {
                        color: "#C85402"
                    }
                    Swatch {
                        color: "#3A5A80"
                        hovered: true
                    }
                    Swatch {
                        color: "#803A70"
                        dimmed: true
                    }
                }
            }
            Cell {
                t: "StateMessage"
                StateMessage {
                    width: 260
                    text: "No results"
                    detail: "Try another word."
                    glyph: "search"
                    actionText: "Clear"
                }
            }
            Cell {
                t: "StateMessage scene"
                StateMessage {
                    width: 260
                    text: "Nothing here"
                    scene: "folder"
                }
            }
            Cell {
                t: "Popover"
                Popover {
                    width: 180
                    height: 70
                }
            }
            Cell {
                t: "Tooltip"
                Item {
                    width: 120
                    height: 40
                    Tooltip {
                        text: "A tooltip"
                        shown: true
                        delay: 0
                    }
                }
            }
            Cell {
                t: "Capsules"
                Row {
                    spacing: 8
                    SaidCapsule {
                        text: "Said"
                    }
                    WindowControls {}
                    CloseGlyph {
                        width: 20
                        height: 20
                    }
                }
            }
            Cell {
                t: "Heading / Link"
                Column {
                    Heading {
                        text: "Page title"
                    }
                    LinkText {
                        text: "A link"
                        target: "https://grassfield.test"
                    }
                }
            }
            Cell {
                t: "Rings"
                Row {
                    spacing: 12
                    ProgressRing {
                        width: 24
                        height: 24
                        value: 0.4
                    }
                    Item {
                        width: 40
                        height: 30
                        SelectionRing {
                            anchors.fill: parent
                            visible: true
                        }
                    }
                    Item {
                        width: 40
                        height: 30
                        DropRing {
                            anchors.fill: parent
                        }
                    }
                }
            }
        }
    }
}
