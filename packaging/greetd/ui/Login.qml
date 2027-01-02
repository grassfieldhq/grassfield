pragma Translator: "Login" // docs/specs/i18n.md
import QtQuick
import Quickshell.Services.Greetd
import "Login.js" as Logic

// The conversation with greetd (ADR-0071): the account, the password handed to greetd once, the one fixed session command.
// It holds no field and draws nothing; GreeterScreen.qml hands it the typed password through begin().
//
// The account (owner decision Q-31, ADR-0071 A-14): with one person's account it is the launcher's (GRASSFIELD_GREETER_USER),
// as before; with two or more the screen shows the account picker and `user` is "" until choose() takes one of `accounts`, the
// launcher's list validated by Logic.accounts(). Nothing else sets it, so greetd is only ever asked for an account the launcher
// listed or named.
//
// The password's life: begin() keeps the copy in `held`, greetd asks (the first secret prompt), the copy is answered and
// emptied in the same step. Any other end (a failure, an error, a cancel, a second secret prompt, a visible prompt) empties
// it, cancels the session and says why. It is never logged, never written, never compared.
QtObject {
    id: root

    // The account greetd authenticates (the launcher validated it, or choose() took it from `accounts`); "" while the picker shows.
    property string user: ""
    // The name drawn for `user`: its full name, else its login name.
    property string shownName: ""
    // The person accounts (Logic.accounts(): [{user, name}]); the picker shows when there are two or more.
    property var accounts: []
    readonly property bool canChoose: root.accounts.length > 1
    // The greeter's window waits for greetd: busy while the password is checked and the session starts.
    property bool busy: false
    // The line under the field: what PAM said, or why the attempt ended. "" when there is nothing to say.
    property string message: ""
    // The text typed in the field is gone whenever this changes (the screens empty their field on it).
    property int clearCount: 0
    // No greetd socket (GREETD_SOCK unset): there is nothing to log in with.
    readonly property bool available: Greetd.available
    // The typed password, held between begin() and the first secret prompt. "" otherwise.
    property string held: ""
    // The last error line PAM printed during this attempt (a locked account says so before it fails).
    property string lastError: ""
    // The login service's or PAM's own words behind the sentence of `message` (UI audit 2026-12-09, 10.5: never the raw text as
    // the message; GreeterScreen's Show Details reveals it). "" when there is nothing more to say. Never the password: greetd and
    // PAM do not echo what was typed.
    property string details: ""
    // greetd accepted the password: the screens fade to their ground (`leave`), then the session is asked for. An error now is the
    // session's, not the password's.
    property bool launching: false
    // The length of that fade, which the host draws (GreeterScreen); greetd's Quickshell service ends this process with the launch.
    property int leaveMs: 0
    readonly property Timer leave: Timer {
        interval: root.leaveMs
        onTriggered: if (root.launching)
            root.launchSession()
    }
    // PAM refused the password: the screens play the field's wrong-password cue.
    signal failed

    // The words, translated (the strings the Connections below show).
    readonly property string wrongPassword: qsTr("Incorrect password. Try again.")
    readonly property string signingIn: qsTr("Signing in…")
    readonly property string unavailable: qsTr("The login service is not available.")
    readonly property string needsMore: qsTr("This account asks for more than a password. This screen cannot answer that.")
    readonly property string needsName: qsTr("The login service asked for something other than the password. This screen cannot answer that.")
    readonly property string noAccount: qsTr("This screen doesn’t know which account to open. Restart the computer.")
    // A failure in the StateMessage voice (what happened, what to do), the service's own words behind Show Details.
    readonly property string refused: qsTr("Signing in was refused for this account. Try again later, or ask the computer’s administrator.")
    readonly property string serviceFailed: qsTr("The login service stopped this attempt. Try again; if it happens again, restart the computer.")
    readonly property string sessionFailed: qsTr("Your session could not start. Try again; if it happens again, restart the computer.")

    // The session greetd starts once PAM has accepted: this exact command, never anything given by the user or the environment.
    function launchSession(): void {
        Greetd.launch(["/usr/lib/grassfield/greetd/login-session"], [], true);
    }

    // The screens' one way in: the password the field handed over once (and emptied). Without an account (the launcher exported
    // none) nothing is asked of greetd: the password is dropped, the field emptied, and the screen says why.
    function begin(secret: string): void {
        if (root.busy || !Greetd.available || secret.length === 0)
            return;
        if (root.user === "") {
            root.end(root.noAccount);
            return;
        }
        root.held = secret;
        root.lastError = "";
        root.message = "";
        root.details = "";
        root.busy = true;
        Greetd.createSession(root.user);
    }

    // The attempt is over without a session: nothing of the password stays, the session is cancelled, the field is emptied.
    // `over`: greetd has ended the attempt itself (a refused password), so there is nothing left to cancel.
    function end(text: string, over: bool): void {
        root.held = "";
        root.lastError = "";
        root.details = "";
        root.launching = false;
        root.leave.stop();
        if (over !== true && Greetd.state !== GreetdState.Inactive)
            Greetd.cancelSession();
        root.busy = false;
        root.message = text;
        root.clearCount++;
    }

    // Escape: cancel whatever runs and empty the field.
    function cancel(): void {
        root.end(Greetd.available ? "" : root.unavailable);
    }

    // The picker's choice: one of `accounts`, by its index, never a name from anywhere else. Not while greetd works.
    function choose(index: int): void {
        if (root.busy || !root.canChoose || index < 0 || index >= root.accounts.length)
            return;
        root.user = root.accounts[index].user;
        root.shownName = Logic.shownName(root.accounts[index]);
        root.message = Greetd.available ? "" : root.unavailable;
        root.details = "";
    }

    // Back to the picker (Escape, Change User): the attempt ends as on Escape, then no account is chosen.
    function unchoose(): void {
        if (!root.canChoose)
            return;
        root.cancel();
        root.user = "";
        root.shownName = "";
    }

    Component.onCompleted: {
        if (!Greetd.available)
            root.message = root.unavailable;
    }

    readonly property Connections greetd: Connections {
        target: Greetd

        function onAuthMessage(message: string, error: bool, responseRequired: bool, echoResponse: bool): void {
            const action = Logic.promptAction(responseRequired, echoResponse, root.held !== "");
            if (action === "show") {
                // PAM's information lines (a fingerprint prompt) are shown as PAM wrote them; its error lines are kept for the
                // failure that follows, which says it in a sentence of its own with them behind Show Details.
                if (error)
                    root.lastError = message;
                else
                    root.message = Logic.clean(message);
            } else if (action === "answer") {
                Greetd.respond(root.held);
                root.held = "";
            } else {
                root.end(action === "refuse-secret" ? root.needsMore : root.needsName);
            }
        }

        function onReadyToLaunch(): void {
            root.held = "";
            root.launching = true;
            root.leave.restart();
        }

        // A wrong password says so; any other refusal (a locked or expired account) says it was refused, PAM's words behind
        // Show Details.
        function onAuthFailure(message: string): void {
            const reason = Logic.failureReason(message, root.lastError);
            root.end(reason === "" ? root.wrongPassword : root.refused, true);
            root.details = reason;
            root.failed();
        }

        // greetd's own error: a sentence for the step it stopped (the password's or the session's), its text behind Show Details.
        // No attempt under way: it answers a cancel of one that was over already (greetd's worker is gone: "unable to send
        // message: Connection refused"), and there is nothing to say. It used to take the place of "Incorrect password", and
        // told people to restart the computer.
        function onError(error: string): void {
            if (!root.busy)
                return;
            const sentence = root.launching ? root.sessionFailed : root.serviceFailed;
            root.end(sentence);
            root.details = Logic.clean(error);
        }
    }
}
