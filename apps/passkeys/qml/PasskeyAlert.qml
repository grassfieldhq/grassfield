pragma ComponentBehavior: Bound
import QtQuick
import "../../files/qml"

// The question of grassfield-passkeys (docs/specs/passkeys.md; ADR-0117): which site, which account, what for. It is the permission alert of the
// portal (apps/files/qml/AccessAlert.qml), with its rules: no answer before the person can have read it, no key meant for another
// window, Esc and the window closed say no, no default button.
// The site stands alone on its line, as the browser named it: plain text, in the ASCII form of the domain, whole.
AccessAlert {
    id: root

    // {kind, site, accounts: [the line of each account]}, from src/consent.cpp.
    required property var question
    // answer(place of the account), -1 for no.
    required property var asker
    // The settings, as every window reads them (AppearanceSettings): appearance, accent, Increase Contrast, Reduce Motion, Text Size. Without
    // them the window was dark on a light desktop (VQ-049).
    required property var look
    readonly property FilesAppearance theme: FilesAppearance {
        app: root.look
    }
    // Dev plumbing (GRASSFIELD_PASSKEYS_TEST_ANSWER, dev sessions only): "accept" or "cancel", once it has drawn.
    property string testAnswer: ""

    readonly property var accounts: root.question.accounts.map(a => a !== "" ? a : qsTr("An account without a name"))
    readonly property var words: ({
            "create": {
                title: qsTr("Create a Passkey for This Site?"),
                body: qsTr("Account: %1. This computer keeps the passkey in its Vault. You then prove that it’s you."),
                grant: qsTr("Create")
            },
            "replace": {
                title: qsTr("Replace Your Passkey for This Site?"),
                body: qsTr("Account: %1. This computer already keeps a passkey for this account: the new one takes its place. You then prove that it’s you."),
                grant: qsTr("Replace")
            },
            "signin": {
                title: qsTr("Sign In with Your Passkey?"),
                body: root.accounts.length > 1 ? qsTr("Choose the account. You then prove that it’s you.") : qsTr("Account: %1. You then prove that it’s you."),
                grant: qsTr("Sign In")
            },
            "exists": {
                title: qsTr("You Already Have a Passkey for This Site"),
                body: qsTr("Account: %1. This computer keeps it. No new passkey is created."),
                grant: qsTr("OK")
            },
            "choose": {
                title: qsTr("Use a Passkey of This Computer?"),
                body: qsTr("Your browser found several security keys and asks which one to use. Nothing is signed yet."),
                grant: qsTr("Use This Computer")
            }
        })[root.question.kind]

    requestId: 0
    request: ({
            appIcon: "",
            glyph: "key",
            title: root.words.title,
            subtitle: root.question.site,
            // The names come last: a name that holds "%1" stays as it is.
            body: root.words.body.replace("%1", () => root.accounts[0] ?? ""),
            denyLabel: qsTr("Cancel"),
            grantLabel: root.words.grant,
            single: root.question.kind === "exists",
            noDefault: root.question.kind !== "exists",
            modal: false,
            parented: false,
            choices: root.question.kind === "signin" && root.accounts.length > 1 ? [
                {
                    id: "account",
                    label: qsTr("Account"),
                    initial: "0",
                    options: root.accounts.map((a, i) => ({
                                id: String(i),
                                label: a
                            }))
                }
            ] : []
        })
    host: QtObject {
        function answer(id: int, grant: bool, choices: var): void {
            const picked = choices.find(c => c.id === "account");
            root.asker.answer(grant ? Number(picked ? picked.value : 0) : -1);
        }
    }
    manager: QtObject {
        readonly property string testAnswer: root.testAnswer
    }

    Component.onCompleted: {
        root.show();
        root.raise();
    }
}
