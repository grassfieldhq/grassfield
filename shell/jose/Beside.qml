pragma ComponentBehavior: Bound
import qs.platform
import qs.services
import QtQuick
import Grassfield.Ui
import "Changes.js" as Changes

// José beside a selected text (ADR-0127 D-7; docs/specs/jose.md section 13, docs/design-system.md section 12.30): her capsule, where the one of the application was or at the pointer, and her answer under it.
// It draws Jose.qml and decides nothing: the same exchange goes on in her panel. Closing it stops an answer that is being written: there is nowhere else it was asked for.
FocusScope {
    id: root

    // Kept while it leaves the screen.
    property var near: Jose.near
    property var exchange: null
    readonly property bool asked: root.near !== null && root.near.asked !== ""
    readonly property bool waiting: root.asked && root.exchange?.state === "waiting"
    readonly property bool fixed: root.asked && root.exchange?.changes !== null && root.exchange?.changes !== undefined
    readonly property int changes: root.fixed ? Changes.count(root.exchange.changes.parts) : 0
    // A correction is not read as it is written: its words would change places.
    readonly property bool says: root.asked && root.exchange !== null && root.exchange.text !== "" && !(root.waiting && root.exchange.fixes)
    readonly property var buttons: root.asked && !root.waiting ? (root.exchange?.actions ?? []).filter(a => !["stop", "quiet", "copy"].includes(a.id)) : []
    readonly property bool copies: root.asked && (root.exchange?.actions ?? []).some(a => a.id === "copy") && !(root.fixed && root.changes === 0)
    // That she can be wrong stands beside the buttons, in the one line there is; anything else has its own.
    readonly property bool wrong: root.message === Jose.words.wrong
    readonly property string message: !root.asked || root.exchange === null || root.waiting ? ""
        : root.fixed && root.changes === 0 ? qsTr("There is nothing to correct.")
        : root.fixed ? (root.changes === 1 ? qsTr("One change. Press it to put yours back.") : qsTr("%n changes. Press one to put yours back.", "", root.changes))
        : root.exchange.message
    readonly property real pad: offers.inset
    readonly property real foot: footer.visible ? footer.implicitHeight + Tokens.spacingSm : 0

    Component.onCompleted: {
        root.follow();
        root.focusFirst();
    }

    function follow(): void {
        if (Jose.near === null)
            return;
        root.near = Jose.near;
        root.exchange = Jose.near.asked !== "" ? Jose.last : null;
    }

    Connections {
        target: Jose

        function onNearChanged(): void {
            root.follow();
        }
        function onLastChanged(): void {
            root.follow();
        }
        function onAnswered(): void {
            offers.portrait.nod();
            root.say();
        }
    }

    // Opened by her key, the keys are on her first button; by an app's capsule, whose button was pressed with the pointer, on none of them.
    function focusFirst(): void {
        root.forceActiveFocus();
        if (root.near !== null && root.near.asked === "")
            offers.buttons.itemAt(0)?.forceActiveFocus(Qt.TabFocusReason);
    }

    // The answer, for an assistive technology: once.
    function say(): void {
        const said = [root.fixed ? root.message : "", root.exchange?.text ?? ""].filter(t => t !== "").join(" ");
        if (said !== "")
            root.Accessible.announce(said);
    }

    // The buttons of the capsule, by the arrows.
    function step(by: int): void {
        const all = root.near?.actions.length ?? 0;
        if (all === 0)
            return;
        let at = -1;
        for (let i = 0; i < all; i++)
            if (offers.buttons.itemAt(i)?.activeFocus)
                at = i;
        offers.buttons.itemAt(at < 0 ? 0 : (at + by + all) % all)?.forceActiveFocus(Qt.TabFocusReason);
    }

    Keys.onEscapePressed: Popups.close()
    Keys.onLeftPressed: root.step(-1)
    Keys.onRightPressed: root.step(1)
    Keys.onReturnPressed: root.enter()
    Keys.onEnterPressed: root.enter()
    function enter(): void {
        if (root.buttons.length > 0)
            Jose.run(root.buttons[0].id);
    }

    // A letter is the start of a question about the text: it goes on in her panel, which has a field.
    Keys.onPressed: event => {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier) || !/^[^\x00-\x2f:-@\[-`{-\xa0]$/.test(event.text))
            return;
        event.accepted = true;
        if (!root.waiting)
            Jose.toPanel(event.text);
    }

    width: root.asked ? Math.max(Tokens.joseBesideWidth, offers.implicitWidth + more.width) : offers.implicitWidth + more.width
    height: answer.y + (root.says ? answer.height + Tokens.spacingSm : about.visible ? Tokens.spacingXs : 0) + root.foot
    Accessible.role: Accessible.Window
    Accessible.name: qsTr("José", "the name of the system's AI")

    Popover {
        anchors.fill: parent
    }

    JoseCapsule {
        id: offers
        objectName: "besideCapsule"
        scarf: Settings.joseScarf
        actions: root.near?.actions ?? []
        current: root.near?.asked ?? ""
        doing: root.waiting ? "waiting" : ""
        onPressed: id => Jose.askNear(id, false)
    }

    ToolButton {
        id: more
        objectName: "besideMore"
        anchors.right: parent.right
        anchors.rightMargin: root.pad
        y: (offers.height - height) / 2
        iconName: "chevron-right"
        accessibleName: root.asked ? qsTr("Go On in José’s Panel") : qsTr("Ask Something Else")
        onClicked: Jose.toPanel("")
    }

    Line {
        id: line
        objectName: "besideLine"
        y: offers.height
        x: root.pad
        width: root.width - 2 * x
        visible: root.asked
        waiting: root.waiting
        away: root.exchange !== null && root.exchange.to !== ""
        accessibleName: root.exchange?.message ?? ""
    }

    // Which text it is about: its first words. A correction shows the text itself.
    Words {
        id: about
        objectName: "besideAbout"
        x: Tokens.spacingMd
        y: offers.height + (root.asked && !root.waiting || root.says || about.visible ? Tokens.spacingSm : 0)
        width: root.width - 2 * x
        visible: root.asked && root.exchange !== null && !root.exchange.fixes && text !== ""
        small: true
        quiet: true
        wrapMode: Text.NoWrap
        maximumLineCount: 1
        elide: Text.ElideRight
        text: root.near?.given?.start ?? ""
        Accessible.name: qsTr("About: %1", "the first words of the text an answer is about").arg(text)
    }

    Flickable {
        id: answer
        objectName: "besideAnswer"
        x: Tokens.spacingMd
        y: about.y + (about.visible ? about.height + Tokens.spacingXs : 0)
        width: root.width - 2 * x
        height: Math.min(Tokens.joseBesideHeight, said.height)
        visible: root.says
        contentWidth: width
        contentHeight: said.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        FocusInView {
            view: answer
        }

        Item {
            id: said
            width: answer.width
            height: root.fixed ? corrected.implicitHeight : plain.implicitHeight

            Answer {
                id: plain
                width: parent.width
                visible: !root.fixed
                exchange: root.says && !root.fixed ? root.exchange : null
            }

            Changed {
                id: corrected
                objectName: "besideChanged"
                width: parent.width
                visible: root.fixed
                parts: root.fixed ? root.exchange.changes.parts : []
                back: root.fixed ? root.exchange.changes.back : []
                onPressed: change => Jose.putBack(change)
            }
        }
    }

    ScrollBar {
        x: root.width - width
        y: answer.y
        height: answer.height
        visible: answer.interactive
        orientation: Qt.Vertical
        flickable: answer
    }

    Column {
        id: footer
        x: Tokens.spacingMd
        y: root.height - root.foot
        width: root.width - 2 * x
        spacing: Tokens.spacingSm
        visible: root.message !== "" || root.buttons.length > 0 || root.copies

        Words {
            objectName: "besideMessage"
            width: parent.width
            visible: text !== "" && !root.wrong
            small: true
            quiet: true
            text: root.message
            Accessible.role: root.exchange !== null && root.exchange.state === "failed" ? Accessible.AlertMessage : Accessible.StaticText
        }

        Row {
            // A symbol alone lines up with the text by its drawing, not by its box.
            x: root.buttons.length === 0 ? -Tokens.spacingXs : 0
            visible: root.buttons.length > 0 || root.copies
            spacing: Tokens.spacingSm

            Repeater {
                model: root.buttons

                Button {
                    required property var modelData
                    required property int index

                    objectName: "besideButton" + index
                    push: true
                    anchors.verticalCenter: parent?.verticalCenter
                    text: modelData.text
                    primary: index === 0
                    enabled: Clipboard.pasteReady || !["paste", "replace"].includes(modelData.id)
                    onClicked: Jose.run(modelData.id)
                }
            }

            ToolButton {
                objectName: "besideCopy"
                visible: root.copies
                compact: true
                anchors.verticalCenter: parent?.verticalCenter
                iconName: Jose.copied && Jose.copiedBy === "copy" ? "checkmark" : "copy"
                accessibleName: Jose.copied && Jose.copiedBy === "copy" ? qsTranslate("Beside", "Copied") : Jose.words.copy
                onClicked: Jose.run("copy")
            }

            ToolButton {
                objectName: "besideAloud"
                visible: Jose.canRead && root.copies && !root.fixed
                compact: true
                anchors.verticalCenter: parent?.verticalCenter
                checked: Jose.speaking
                iconName: Jose.speaking ? "record-stop" : "speaker"
                accessibleName: Jose.speaking ? Jose.words.quiet : qsTr("Read Aloud", "a button: the answer is said by the voice of this computer")
                onClicked: Jose.speaking ? Jose.quiet() : Jose.readLast()
            }

            Words {
                objectName: "besideWrong"
                anchors.verticalCenter: parent?.verticalCenter
                visible: root.wrong
                small: true
                quiet: true
                text: root.wrong ? root.message : ""
            }
        }
    }

    // Swallows clicks on it (the Overlay closes on a click outside it).
    MouseArea {
        anchors.fill: parent
        z: -1
        acceptedButtons: Qt.AllButtons
    }
}
