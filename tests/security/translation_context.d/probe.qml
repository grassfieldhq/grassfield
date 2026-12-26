import QtQuick
import Quickshell
import Grassfield.I18n
import Grassfield.Ui
import qs.security.secret as Secret

// Probe of tests/security/translation_context.sh: prints sentences written by a binding, by a function called from this config,
// and by functions called from a Button of Grassfield.Ui. One "context: " line each.
ShellRoot {
    id: root

    readonly property string language: Translator.language

    SecretSheet {
        id: realSheet
    }

    Secret.SecretSheetModel {
        id: model
    }

    Button {
        id: button
        text: "x"
        onClicked: {
            console.log("context: button=" + realSheet.sentence());
            model.request = {id: "p1", serial: 1, kind: "password", passwordNew: true, strength: true, waited: false, arrivedAt: new Date(), choice: null,
                requester: {role: "keyring", name: "", desktopId: "", icon: "", path: "", identified: true, onBehalf: true},
                texts: {title: "", message: "", description: "", warning: "", continueLabel: "", cancelLabel: ""}};
            model.submit("abc", "abd");
            console.log("context: model=" + model.error);
        }
    }

    Component.onCompleted: {
        console.log("context: bound=" + realSheet.bound);
        console.log("context: direct=" + realSheet.sentence());
        button.activate();
        Qt.exit(0);
    }
}
