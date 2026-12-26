pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The name of a card's item, extension included, to be changed there (InfoCard; docs/specs/files.md "The card's name"). As in the views,
// a name is given on purpose only: Return, or the keyboard going to another control of the card. Esc, a window that is left or closed,
// and an item that is no longer shown give up what was typed. A name that is refused stays in the field, with the reason under it.
Item {
    id: root

    required property var app
    property real labelWidth: 0
    readonly property real labelImplicitWidth: label.implicitWidth
    property string name: ""
    property url url
    property bool isDir: false
    // Why it can't be changed ("" when it can): the field then only reads.
    property string reason: ""

    // A new extension is asked about: `ask` puts the question and answers true when it is kept.
    property var ask: (change, answer) => answer(true)

    readonly property bool changed: field.text !== root.name
    property string refusal: ""

    // Under its label when the column left beside it is too narrow, as the comment.
    readonly property bool below: root.width - root.labelWidth - Tokens.spacingSm < Tokens.filesCardCommentMinWidth

    function restore(): void {
        root.refusal = "";
        field.text = root.name;
    }

    // A name is being asked about or given: the keyboard leaving the field does not give it twice.
    property bool giving: false

    function give(name: string): void {
        root.app.rename(root.url, name, null, sentence => {
            // The card may show another item by then.
            if (!root)
                return;
            root.giving = false;
            root.refusal = sentence;
        });
    }

    function finish(): void {
        if (root.reason !== "" || !root.changed || root.giving)
            return;
        root.giving = true;
        root.refusal = "";
        const typed = field.text;
        const change = !root.isDir && root.app.warnsExtension ? root.app.extensionChange(root.url, typed) : {};
        if (change.from === undefined) {
            root.give(typed);
            return;
        }
        root.ask(change, keep => {
            if (keep)
                field.text = change.kept;
            root.give(field.text);
        });
    }

    onNameChanged: root.restore()
    Component.onCompleted: root.restore()

    height: field.y + field.height + (why.visible ? why.implicitHeight + Tokens.spacingXs : 0)

    ElidedText {
        id: label
        textFormat: Text.PlainText
        width: root.below ? root.width : root.labelWidth
        y: root.below ? 0 : Math.round((field.height - height) / 2)
        horizontalAlignment: root.below ? Text.AlignLeft : Text.AlignRight
        text: qsTr("Name:")
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        font.weight: Tokens.typographySmallWeight
    }

    TextField {
        id: field
        objectName: "cardName"
        x: root.below ? 0 : root.labelWidth + Tokens.spacingSm
        y: root.below ? label.implicitHeight + Tokens.spacingSm : 0
        width: root.width - x
        clip: true
        readOnly: root.reason !== "" || !field.visible || !field.enabled
        font.pixelSize: Tokens.typographyCaptionSize
        accessibleName: qsTr("Name")
        Accessible.description: why.text

        // The name without its extension, ready to be replaced.
        onActiveFocusChanged: {
            if (field.activeFocus && !root.changed)
                field.select(0, root.app.baseNameLength(field.text, root.isDir));
            else if (!field.activeFocus)
                leaving.restart();
        }
        Keys.onReturnPressed: root.finish()
        Keys.onEnterPressed: root.finish()
        // Before the card's own Esc, which closes it: only while there is something to put back.
        Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape && (root.changed || root.refusal !== "")
        Keys.onEscapePressed: event => {
            event.accepted = root.changed || root.refusal !== "";
            if (event.accepted)
                root.restore();
        }
    }

    // The field clips a long name, and its own ring with it: this one is outside.
    Item {
        anchors.fill: field

        FocusRing {
            objectName: "cardNameRing"
            visible: field.activeFocus
        }
    }

    // Decided a turn later: whether the keyboard went to another control or the window lost it.
    Timer {
        id: leaving
        interval: 0
        onTriggered: {
            if (!field.activeFocus && field.Window.active && field.Window.activeFocusItem !== field)
                root.finish();
        }
    }

    Text {
        id: why
        objectName: "cardNameReason"
        visible: text !== ""
        textFormat: Text.PlainText
        anchors.top: field.bottom
        anchors.topMargin: Tokens.spacingXs
        x: field.x
        width: field.width
        text: root.refusal !== "" ? root.refusal : root.reason
        wrapMode: Text.Wrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyCaptionLineHeight
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        Accessible.role: Accessible.StaticText
        Accessible.name: text
    }
}
