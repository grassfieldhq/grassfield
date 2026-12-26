pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Users.js" as Users

// Settings > Users (owner decision Q-59, ADR-0077), after Fingerprint & Key: the people who can log in to this computer, each a
// row (the picture or the initials, the name, the account's kind) that opens the account's sheet (AccountSheet.qml: the
// picture, the full name, the administrator right, the password, Remove Account…), and Add Account…. Everything goes through
// AccountsService (the Backend's accounts.state and account.* actions), which asks for an administrator's password through
// polkit; Settings writes no system file. The list follows AccountsService's signals (Backend.followBus("accounts")): an account
// added, removed or changed elsewhere shows here at once. Read in a dev session too (a canned list in the visual tests); never
// changed there.
SettingsPage {
    id: root

    required property var backend
    required property var system

    // Main.qml opens the sheets: an account's, and Add Account….
    signal accountRequested(real uid)
    signal addRequested()

    title: qsTr("Users")
    headingDetail: qsTr("The people who can log in to this computer. An administrator can also install apps, change system settings and manage these accounts.")

    // accounts.state, parsed (Users.parseState): null until it answered or when it failed (stateError says why).
    property var accountsState: null
    property string stateError: ""
    // Counts the answers, so a picture changed in place is read again (Users.pictureUrl).
    property int generation: 0
    readonly property bool busy: (root.backend.pendingActions ?? {})["accounts.act"] !== undefined
    // One's own password changed (ADR-0077 section 1b) and what became of the Vault when it did not follow (review of the Users
    // pane, LOW-3): "own" (it has a password of its own) or "failed" (it still opens with the old one); "" otherwise.
    property string vaultNote: ""
    // What was just done (an account made, a password changed), said once its sheet closed; until the next change.
    property string done: ""
    readonly property bool working: root.busy
    onWorkingChanged: if (root.working)
        root.done = ""

    function refresh(): void {
        root.system.queryBus("accounts.state", "accounts.state");
    }

    // "Administrator, you", "Standard, logged in"…
    function kindText(account: var): string {
        const kind = account.admin ? qsTr("Administrator") : qsTr("Standard");
        if (account.self)
            return qsTr("%1, you", "account kind, the account in use").arg(kind);
        if (account.signedIn)
            return qsTr("%1, logged in", "account kind, someone else logged in").arg(kind);
        return kind;
    }

    Component.onCompleted: {
        root.backend.followBus("accounts");
        root.refresh();
    }

    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "accounts.state") {
                const parsed = ok ? Users.parseState(output) : null;
                if (ok && parsed === null)
                    root.stateError = "-";
                else if (ok)
                    root.stateError = "";
                if (parsed !== null || !ok) {
                    root.accountsState = parsed;
                    root.generation++;
                }
            } else if (tag === "accounts.act") {
                if (ok)
                    root.vaultNote = output === "own" || output === "failed" ? output : "";
                root.refresh();
            }
        }

        function onFailed(tag: string, reason: string): void {
            if (tag === "accounts.state")
                root.stateError = reason !== "" ? reason : "-";
        }

        function onBusChanged(what: string): void {
            if (what === "accounts")
                root.refresh();
        }
    }

    SettingsGroup {
        footnote: root.stateError !== "" ? (root.stateError === "-" ? qsTr("The accounts cannot be read.") : qsTr("The accounts cannot be read: %1.").arg(root.stateError))
            : qsTr("Changes to other accounts and to the administrator right ask for an administrator’s password.")
        busy: root.accountsState === null && root.stateError === ""

        Repeater {
            model: root.accountsState !== null ? root.accountsState.accounts : []

            SettingsRow {
                id: accountRow
                required property var modelData
                title: Users.shownName(accountRow.modelData)
                subtitle: root.kindText(accountRow.modelData)
                accessibleDetail: accountRow.subtitle
                navigation: true
                leadingWidth: Tokens.settingsRowPictureSize
                leading: UserPicture {
                    name: accountRow.title
                    source: Users.pictureUrl(accountRow.modelData, root.generation)
                }
                onClicked: root.accountRequested(accountRow.modelData.uid)
            }
        }

        SettingsRow {
            visible: root.accountsState !== null

            Button {
                push: true
                enabled: !root.busy
                text: qsTr("Add Account…")
                onClicked: root.addRequested()
            }
        }
    }

    ErrorNote {
        system: root.system
        tag: "accounts.act"
        what: qsTr("The account could not be changed")
    }

    StateMessage {
        objectName: "accountsDone"
        visible: root.done !== "" && root.vaultNote === ""
        x: Tokens.spacingMd
        width: parent ? parent.width - 2 * Tokens.spacingMd : implicitWidth
        leading: true
        text: root.done
    }

    StateMessage {
        visible: root.vaultNote !== ""
        x: Tokens.spacingMd
        width: parent ? parent.width - 2 * Tokens.spacingMd : implicitWidth
        leading: true
        text: root.vaultNote === "own" ? qsTr("Your password was changed. The Vault has a password of its own and still opens with it.")
            : qsTr("Your password was changed, but the Vault could not be changed: it still opens with your old password.")
    }

    SettingsGroup {
        caption: qsTr("Internet accounts")

        HelperAppRow {
            place: "internet-accounts"
            backend: root.backend
            system: root.system
            app: "mail"
            appName: "Thunderbird"
            title: qsTr("Mail and calendars")
            installedText: qsTr("Grassfield does not connect to your Google, Microsoft or Nextcloud account itself. Add it in Thunderbird for its mail and its calendars.")
            missingText: qsTr("Grassfield does not connect to your Google, Microsoft or Nextcloud account itself. Thunderbird, a free app, has their mail and their calendars.")
        }
    }

    DevNote {
        system: root.system
    }

    // The polkit sheet answered, or the person comes back from elsewhere: read again (the signals may not have come).
    ActiveAgain {
        onReturned: root.refresh()
    }
}
