pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Keyboard Shortcuts… > Change…: the keys of one action (ADR-0097). The keys to hold are ticked and the last one is typed alone: the
// session takes most shortcuts before an app sees them, so a shortcut in use typed here would do what it does instead of being read; and
// a person who types with one finger can choose any. The line under them says what the choice means: who has these keys now and loses
// them, or why they cannot be had. Turn Off leaves the action without a shortcut, Put Back gives it Grassfield's again.
Sheet {
    id: root

    property var shortcuts: []
    property var changes: []
    // What each key of the keyboard types, null when it is not known (OwnShortcuts).
    property var signs: null
    property var entry: null
    property string actionTitle: ""
    property var held: []
    // As the file writes it ("K", "code:14"); "" until one is typed.
    property string key: ""
    // The keys chosen, as the file writes them.
    readonly property string raw: root.key !== "" ? OwnShortcuts.join(root.held, root.key) : ""
    readonly property bool allowed: root.raw !== "" && OwnShortcuts.valid(root.raw)
    readonly property var holder: root.allowed && root.entry !== null ? OwnShortcuts.holder(root.shortcuts, root.changes, root.entry, root.raw, root.signs) : {kind: "", description: ""}
    readonly property var current: root.entry !== null ? OwnShortcuts.withChanges(root.shortcuts, root.changes, root.signs).find(e => e.raw === root.entry.raw && e.description === root.entry.description) ?? null : null
    readonly property Form form: root.bodyItem as Form

    // The keys chosen, as the file writes them; "" for none.
    signal chosen(string raw)

    // "Super", or its symbol on an Apple keyboard.
    function modifierName(name: string): string {
        return Appearance.shortcutStyle === "mac" ? MenuShortcut.MODIFIERS.find(m => m.names.indexOf(name.toLowerCase()) >= 0).symbol : qsTranslate("Bindings", Bindings.NAMES[name]);
    }

    function keysText(raw: string): string {
        return MenuShortcut.label(Bindings.translateKeys(OwnShortcuts.words(raw, root.signs), t => qsTranslate("Bindings", t)).split(" + ").join("+"), Appearance.shortcutStyle);
    }

    function actionName(description: string): string {
        return qsTranslate("Bindings", Bindings.uiName(description));
    }

    readonly property string note: {
        if (root.key === "")
            return "";
        if (!root.allowed)
            return qsTr("Hold Super, or Ctrl and Alt together: a key alone could not be typed any more, and Ctrl with a letter belongs to the apps.");
        if (root.holder.kind === "fixed")
            return qsTr("%1 is already “%2”, which keeps its keys. Choose others.").arg(root.keysText(root.raw)).arg(root.actionName(root.holder.description));
        if (root.holder.kind === "taken")
            return qsTr("%1 is already “%2”, which will have no shortcut.").arg(root.keysText(root.raw)).arg(root.actionName(root.holder.description));
        if (root.holder.kind === "app")
            return qsTr("%1 is a command of some apps: they will not receive it any more.").arg(root.keysText(root.raw));
        return qsTr("%1 is free.").arg(root.keysText(root.raw));
    }

    title: root.actionTitle
    message: qsTr("Tick the keys to hold, then type the last key alone.")
    confirmText: qsTr("Use This Shortcut")
    confirmEnabled: root.allowed && root.holder.kind !== "fixed" && root.raw !== (root.current?.now ?? "")
    extraButtons: ((root.current?.now ?? "") !== "" ? [{id: "off", text: qsTr("Turn Off")}] : []).concat(root.current?.changed === true ? [{id: "back", text: qsTr("Put Back")}] : [])

    function openFor(shortcuts: var, changes: var, signs: var, entry: var, title: string): void {
        root.shortcuts = shortcuts;
        root.changes = changes;
        root.signs = signs;
        root.entry = entry;
        root.actionTitle = title;
        const now = OwnShortcuts.split(root.current?.now ?? "");
        root.held = now !== null ? now.held : ["SUPER"];
        root.key = "";
        root.open();
        root.form.keyBox.forceActiveFocus();
    }

    // The host writes the choice and may leave an error (`errorText`); the sheet closes when there is none.
    function choose(raw: string): string {
        root.errorText = "";
        root.chosen(raw);
        return root.errorText;
    }

    confirmHandler: () => root.choose(root.raw)
    onExtra: id => {
        // Grassfield's own keys, or none for an action whose own key is a media key.
        if (root.choose(id === "off" || /^XF86/.test(root.entry.raw) ? "" : root.entry.raw) === "")
            root.close();
    }

    function hold(name: string, on: bool): void {
        root.held = OwnShortcuts.MODIFIERS.filter(m => m === name ? on : root.held.indexOf(m) >= 0);
    }

    bodyComponent: Component {
        Form {}
    }

    component Form: Column {
        property alias keyBox: keyBox

        spacing: Tokens.spacingMd

        Row {
            spacing: Tokens.spacingLg

            Repeater {
                model: OwnShortcuts.MODIFIERS

                CheckBox {
                    required property string modelData

                    objectName: "hold" + modelData
                    text: root.modifierName(modelData)
                    checked: root.held.indexOf(modelData) >= 0
                    onToggled: root.hold(modelData, checked)
                }
            }
        }

        // The last key: a field that takes one key press.
        Rectangle {
            id: keyBox
            objectName: "shortcutKey"
            width: parent.width
            height: Tokens.controlFieldHeight
            radius: Tokens.radiusControl
            color: Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity)
            border.width: PixelGrid.stroke(Tokens.controlBorderWidth, PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
            border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)
            activeFocusOnTab: true
            Accessible.role: Accessible.HotkeyField
            Accessible.name: qsTr("The last key")
            Accessible.description: root.key !== "" ? root.keysText(root.raw) : qsTr("Type a key")

            Keys.onPressed: event => {
                // Tab, Return and Escape stay the sheet's: the way out of the field, its default button, Cancel.
                if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab || event.key === Qt.Key_Escape || ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && root.key !== ""))
                    return;
                const key = OwnShortcuts.pressedKey(event.key, event.nativeScanCode);
                if (key !== "")
                    root.key = key;
                event.accepted = true;
            }

            Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: root.key !== "" ? root.keysText(root.raw) : qsTr("Type a key")
                color: root.key !== "" ? Appearance.colors.text : Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: root.key !== "" ? Font.DemiBold : Font.Normal
            }

            TapHandler {
                onTapped: keyBox.forceActiveFocus()
            }

            FocusRing {
                shapeRadius: parent.radius
                visible: keyBox.activeFocus
            }
        }

        Text {
            objectName: "shortcutNote"
            width: parent.width
            textFormat: Text.PlainText
            text: root.note
            wrapMode: Text.Wrap
            // Its place is kept: the buttons do not move at each key.
            height: Math.max(implicitHeight, 2 * Tokens.typographyBodyLineHeight)
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
    }
}
