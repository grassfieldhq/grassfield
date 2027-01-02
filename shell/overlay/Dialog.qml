import QtQuick
import QtQuick.Window
import Grassfield.Ui

// The shell's dialogs, in one of two shapes (docs/design-system.md 12.10, ADR-0039 step 10):
// - alert (default: a confirmation, a notice): Grassfield.Ui's AlertFrame, the one form of every alert (panel.alertWidth,
//   radius.alert, the panel Mist with an alert's elevation, an icon in a 64 frame at the top left, the bold title and the
//   message left-aligned under it), its buttons in AlertButtons (capsules of one width filling the row, stacked with the default
//   on top when they do not fit). UI audit of 2026-12-12, K7: this file drew its own frame and its own copy of the buttons.
//   The Overlay owns the entrance (it grows the holder from motion.alertFrom), so the frame's own is off.
// - sheet (sheet: true; Force Quit, Share, an app's About): radius.sheet (the window's corner), title, message and custom
//   content, then a full-width hairline above a 64-pt footer whose 24-pt sheet buttons (rounded rectangles, Button.sheet) sit
//   20 from the right and bottom edges. The shell's sheet form; an app's sheet is Grassfield.Ui's Sheet (section 12.10).
// Esc emits rejected(). Hosts focus the preferred button themselves.
FocusScope {
    id: root

    property string title: ""
    property string message: ""
    property int panelWidth: Tokens.panelAlertWidth
    // Sheet shape (see above).
    property bool sheet: false
    // Alert icon: a glyph name of the Ui icon set; none, no icon.
    property string icon: ""
    // The alert is about an application: its own icon fills the frame instead of a glyph (its image, and its name for the tile of an
    // application without one).
    property bool appSubject: false
    property url appIcon: ""
    property string subjectName: ""
    property alias content: contentColumn.data
    // The buttons, in order (the default last): placed in the alert's AlertButtons or the sheet's footer.
    property list<Item> buttons

    signal rejected

    readonly property real cornerRadius: sheet ? Tokens.radiusSheet : alertFrame.cornerRadius
    readonly property real pad: sheet ? Tokens.panelSheetPadding : alertFrame.pad
    // An alert's icon and text sit panel.alertTextInset from its edges, its buttons spacing.lg; a sheet has one padding.
    readonly property real textInset: sheet ? pad : alertFrame.textInset
    readonly property Item surface: sheet ? sheetMaterial : alertFrame.surface

    width: panelWidth
    height: sheet ? pad + column.implicitHeight + pad + Tokens.panelSheetFooterHeight : alertFrame.height
    Accessible.role: Accessible.Dialog
    Accessible.name: root.title
    Accessible.description: root.message

    Keys.onEscapePressed: root.rejected()

    // The frame's own column, which holds the text in the alert shape.
    property Item alertColumn: null

    function placeContent(): void {
        if (root.alertColumn === null)
            root.alertColumn = column.parent;
        if (root.sheet) {
            column.parent = root;
            column.x = root.textInset;
            column.y = root.pad;
        } else if (column.parent !== root.alertColumn) {
            column.parent = root.alertColumn;
        }
    }

    function placeButtons(): void {
        const holder = root.sheet ? sheetRow : alertButtons;
        for (let i = 0; i < root.buttons.length; i++) {
            if (root.buttons[i].parent !== holder)
                root.buttons[i].parent = holder;
        }
        Qt.callLater(sheetRow.equalize);
    }

    onButtonsChanged: root.placeButtons()
    onSheetChanged: {
        root.placeContent();
        root.placeButtons();
    }
    Component.onCompleted: {
        root.placeContent();
        root.placeButtons();
    }

    // The alert: the one alert form.
    AlertFrame {
        id: alertFrame
        visible: !root.sheet
        // A focus scope of its own: without the dialog's focus, the button the host focuses in it never has the keyboard.
        focus: !root.sheet
        width: root.width
        entrance: false

        // The icon, the title, the message and the content: in the alert's frame (its column), or on the sheet (placeContent).
        Column {
            id: column
            width: root.width - 2 * root.textInset
            spacing: Tokens.spacingMd

            Item {
                visible: (root.appSubject || root.icon !== "") && !root.sheet
                width: Tokens.panelAlertIconFrame
                height: visible ? Tokens.panelAlertIconFrame : 0

                TintedIcon {
                    visible: root.appSubject
                    // An app's tile keeps a margin inside its picture: the tile, not the picture, starts where the text does.
                    x: -size * Tokens.iconModeSysPlateInset
                    size: Tokens.panelAlertIconFrame
                    source: root.appIcon
                    fallback: root.appSubject ? "app" : ""
                    fallbackLabel: root.subjectName
                }

                AlertSymbol {
                    visible: !root.appSubject
                    name: root.icon
                    color: Appearance.colors.accentGlass
                }
            }

            Text {
                textFormat: Text.PlainText
                width: parent.width
                text: root.title
                visible: text !== ""
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographyTitleWeight
                // A word longer than the line (a file name, a path in a command) breaks: nothing of a question is cut.
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
            }

            Text {
                textFormat: Text.PlainText
                width: parent.width
                text: root.message
                visible: text !== ""
                color: root.sheet ? Appearance.colors.textSecondary : Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographySmallWeight
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
            }

            Column {
                id: contentColumn
                width: parent.width
                spacing: Tokens.spacingSm
            }
        }

        footer: AlertButtons {
            id: alertButtons
            width: alertFrame.width - 2 * alertFrame.pad
        }
    }

    // The sheet: the panel class with the alert's shadow (docs/design-system.md sections 4.3, 7 and 12.10).
    Material {
        id: sheetMaterial
        visible: root.sheet
        mistClass: "panel"
        elevation: "alert"
        anchors.fill: parent
        radius: Tokens.radiusSheet
    }

    // Sheet footer: the hairline spans the whole sheet.
    Rectangle {
        visible: root.sheet
        x: 0
        y: root.height - Tokens.panelSheetFooterHeight
        width: root.width
        // One device pixel at every scale (UI audit 2026-11-05 U37).
        height: PixelGrid.hairline(PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    // Sheet buttons: 24-pt sheet buttons of one width (a pair is equal width), right-aligned in the footer.
    Item {
        id: sheetRow

        readonly property real spacing: Tokens.controlAlertButtonGap

        visible: root.sheet
        x: root.width - root.pad - width
        y: root.height - Tokens.panelSheetFooterHeight + (Tokens.panelSheetFooterHeight - height) / 2
        width: implicitWidth
        height: implicitHeight

        function equalize(): void {
            if (!root.sheet)
                return;
            const kids = sheetRow.children;
            const shown = [];
            let widest = 0;
            for (let i = 0; i < kids.length; i++) {
                if (!("capsule" in kids[i]))
                    continue;
                kids[i]["capsule"] = false;
                kids[i]["push"] = false;
                kids[i]["sheet"] = true;
                if (!kids[i].visible)
                    continue;
                widest = Math.max(widest, kids[i].implicitWidth);
                shown.push(kids[i]);
            }
            let x = 0;
            let tallest = 0;
            for (let i = 0; i < shown.length; i++) {
                shown[i].width = widest;
                shown[i].x = x;
                shown[i].y = 0;
                x += widest + sheetRow.spacing;
                tallest = Math.max(tallest, shown[i].height);
            }
            sheetRow.implicitWidth = shown.length > 0 ? x - sheetRow.spacing : 0;
            sheetRow.implicitHeight = tallest;
        }

        onChildrenChanged: Qt.callLater(equalize)
        // A button that comes while the sheet is open (Open, once there is a list) takes its place in the row.
        onVisibleChildrenChanged: Qt.callLater(equalize)
    }
}
