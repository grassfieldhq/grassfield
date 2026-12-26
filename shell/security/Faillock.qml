import QtQuick
import Quickshell.Io
import "LockMachine.js" as Machine

// pam_faillock's own count of the refused passwords of one account (the audit of 2026-12-24, A1-03): after ten in a row Omarchy's
// PAM stack refuses the right password too, for two minutes, and says so to nobody. The lock and the authorization sheet read it after
// a refusal, only to choose their sentence ("Too many attempts…"): nothing here is asked before a password is checked, keeps one
// from being checked, or changes the count. Read-only: the account's own tally (/run/faillock/<account>, which only that account and
// root can read) and the module's two numbers in the PAM service's file. Anything that cannot be read says "not locked out", and the
// usual sentence shows.
QtObject {
    id: root

    // The login name whose tally is read, and the PAM service whose pam_faillock line says how many and how long.
    property string user: ""
    required property string service

    // The whole wait in seconds when the account is locked out now, 0 when it is not or when it is not known. To be called right after a
    // refusal: the tally then holds no expired count (pam_faillock clears it as it checks), so no clock is needed.
    function waitSeconds(): int {
        if (!Machine.plainLogin(root.user))
            return 0;
        tally.reload();
        tally.waitForJob();
        return Machine.lockedOutSeconds(tally.data(), Machine.faillockRule(rules.text()));
    }

    readonly property FileView tally: FileView {
        path: Machine.plainLogin(root.user) ? "/run/faillock/" + root.user : ""
        blockLoading: true
        printErrors: false
    }

    readonly property FileView rules: FileView {
        path: "/etc/pam.d/" + root.service
        blockLoading: true
        printErrors: false
    }
}
