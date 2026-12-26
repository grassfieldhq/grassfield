// The fields of password_input.sh, one after the other: each takes the focus, then gets its text one letter at a time, as from the
// keyboard. The I18n module is the native part every process of Grassfield loads; the script takes the line away for its control run.
import QtQuick
import QtQuick.Window
import Grassfield.I18n
import Grassfield.Ui

Window {
    id: window

    width: 300
    height: 300
    visible: true

    readonly property var steps: [
        {name: "ordinary", field: ordinary, input: ordinary, text: "bonjour"},
        {name: "password", field: password, input: inner(password), text: "mot2passe"},
        {name: "shown", field: shown, input: inner(shown), text: "vu2pres"},
        {name: "settings", field: settings, input: settings, text: "cle4wifi"},
        // A field that closes for a moment and opens again: the password is being checked, or another control has the keyboard.
        {name: "checked", field: password, input: inner(password), text: "a", before: () => password.busy = true, after: () => password.busy = false},
        {name: "back", field: password, input: inner(password), text: "b", before: () => button.forceActiveFocus(), after: () => {}},
        {name: "again", field: ordinary, input: ordinary, text: "soir"}
    ]
    property int step: -1
    property int letter: 0
    // The next field was closed by its `before`, one tick ago.
    property bool closed: false

    function inner(field: Item): TextInput {
        return field.children.find(c => c.objectName === "passwordText") as TextInput;
    }

    Column {
        TextInput {
            id: ordinary
            width: 200
            height: 40
        }
        // The lock, the sheets, the Wi-Fi list, the login screen.
        PasswordField {
            id: password
            width: 200
        }
        // Show Password.
        PasswordField {
            id: shown
            width: 200
            reveal: true
        }
        Item {
            id: button
            width: 200
            height: 1
        }
        // The fields of Settings' and Files' sheets.
        TextField {
            id: settings
            width: 200
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
        }
    }

    Timer {
        interval: 60
        repeat: true
        running: window.active
        onTriggered: {
            const now = window.steps[window.step];
            if (now && window.letter < now.text.length) {
                now.input.insert(now.input.cursorPosition, now.text[window.letter++]);
                return;
            }
            window.letter = 0;
            window.step++;
            const next = window.steps[window.step];
            if (next && next.before && !window.closed) {
                console.info("STEP closing");
                next.field.forceActiveFocus();
                next.before();
                window.closed = true;
                window.step--;
                window.letter = window.steps[window.step].text.length;
                return;
            }
            console.info("STEP " + (next ? next.name : "end"));
            if (window.closed)
                next.after();
            window.closed = false;
            if (!next)
                Qt.quit();
            else
                next.field.forceActiveFocus();
        }
    }
}
