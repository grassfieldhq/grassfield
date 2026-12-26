pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Connect > Pair…, and the answer to a device that asks (R-6.14.3; docs/specs/connect.md): both devices show the same code, and the
// person compares the two. Asked from here, the other device accepts and the sheet waits; asked by the other device, Pair
// accepts here, and Return does not (a device nobody expected must not be paired by habit). Closing the sheet says no to a question
// and calls off one asked from here. The page acts on the choice (`pair`, `answer`).
Sheet {
    id: root

    // The pane: its reading of the device, live.
    property ConnectPage page: null
    property string deviceId: ""
    // Kept for the sentences after the device left.
    property string name: ""

    readonly property var device: root.page ? root.page.deviceOf(root.deviceId) : null
    readonly property string error: root.page && root.page.system ? (root.page.system.errors["connect.act"] ?? "") : ""
    // "asked" (from here), "asking" (the other device), "paired", "refused", "timeout", "gone", "failed", "over" (nothing asked any more).
    readonly property string stage: root.device === null ? "gone" : root.device.pairing !== "none" ? root.device.pairing : root.page.pairingSent ? "asked" : root.error !== "" ? "failed"
        : root.device.failure !== "" ? root.device.failure : "over"
    readonly property bool failed: root.stage === "refused" || root.stage === "timeout" || root.stage === "gone" || root.stage === "failed"
    readonly property string code: root.device && !root.failed ? root.device.code : ""

    title: root.stage === "asking" ? qsTr("“%1” wants to pair with this computer").arg(root.name) : root.stage === "refused" ? qsTr("“%1” did not accept").arg(root.name)
        : root.stage === "timeout" ? qsTr("“%1” did not answer in time").arg(root.name) : root.stage === "gone" ? qsTr("“%1” is no longer in reach").arg(root.name)
        : root.stage === "failed" ? qsTr("Pairing did not start") : qsTr("Pair with “%1”").arg(root.name)
    message: root.stage === "asking" ? qsTr("Pair only if both devices show this code. You choose afterwards what the device may do.")
        : root.failed ? qsTr("Open KDE Connect on the device, then try again.") : qsTr("If both devices show this code, accept on “%1”.").arg(root.name)
    confirmText: root.stage === "asking" ? qsTr("Pair") : root.failed ? qsTr("Done") : qsTr("Cancel")
    showCancel: root.stage === "asking"
    cancelText: qsTr("Don’t Pair")
    returnCancels: root.stage === "asking"
    extraButtons: root.failed && root.stage !== "gone" ? [{id: "again", text: qsTr("Try Again")}] : []

    function openFor(id: string): void {
        root.deviceId = id;
        const d = root.device;
        root.name = d ? d.name : "";
        root.ask();
        root.open();
    }

    // Asks the device, unless a question is under way already.
    function ask(): void {
        if (root.device === null || root.device.pairing !== "none")
            return;
        root.page.pair(root.deviceId);
    }

    onStageChanged: {
        // Paired, or the device took its question back: nothing is left to say here.
        if (root.shown && (root.stage === "paired" || root.stage === "over"))
            root.close();
    }

    onAccepted: {
        if (root.stage === "asking" || root.stage === "asked")
            root.page.answer(root.deviceId, root.stage === "asking");
    }
    onCanceled: {
        if (root.stage === "asking" || root.stage === "asked")
            root.page.answer(root.deviceId, false);
    }
    onExtra: id => {
        if (id === "again")
            root.ask();
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        Item {
            visible: !root.failed
            implicitHeight: visible ? Math.max(codeText.implicitHeight, waiting.implicitHeight) : 0

            Text {
                id: codeText
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.code !== ""
                textFormat: Text.PlainText
                text: root.code
                color: Appearance.colors.text
                font.family: Tokens.typographyMonoFamily
                font.pixelSize: Tokens.typographyHeadingSmall
                font.weight: Tokens.typographyTitleWeight
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyHeadingSmallLineHeight
                Accessible.role: Accessible.StaticText
                // Letter by letter: it is compared, not read as a word.
                Accessible.name: qsTr("Code: %1").arg(root.code.split("").join(" "))
            }

            Spinner {
                id: waiting
                anchors.centerIn: parent
                visible: root.code === ""
            }
        }
    }
}
