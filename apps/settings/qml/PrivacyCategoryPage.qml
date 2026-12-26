pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Privacy.js" as Privacy

// One category of Privacy & Security (Main.qml opens it from PrivacyPage; ADR-0030): the applications the portal permission
// store holds for it, by name. Location, the camera, screenshots, the wallpaper and the background: each application with a switch
// (allowed or not; the store keeps what the portal reads, Privacy.allow). Remote desktop and screen sharing: the applications that may use a screen
// they were given before without asking; a click selects one, − (or Delete) forgets its saved selections (Privacy.forget), and
// the portal asks again next time. Every change goes through SystemService, so never in a dev session.
SettingsPage {
    id: root

    required property var backend
    required property var system
    // A key of Privacy.SWITCHES or Privacy.SAVED.
    property string key: "location"

    readonly property bool saved: Privacy.SAVED.indexOf(root.key) >= 0
    readonly property var apps: grants.list(root.key)
    // The selected app's id, null for none ("" is an app: one the portal could not name, listed as Other Apps).
    property var selectedApp: null
    readonly property var selected: root.apps.find(a => a.app === root.selectedApp) ?? null

    // What a category's switch or list means, under the list, in plain words (docs/design-system.md section 13: no protocol's name).
    // Only what the portal enforces: a switch answers the requests made to it, and an app that reaches the device or the service
    // another way is not limited by it (its row says so).
    readonly property string explanation: ({
            location: qsTr("Apps that ask where this computer is are listed here. An app that is off is refused without a question. A new app asks you the first time."),
            background: qsTr("Apps that ask to stay open in the background are listed here. An app that is off is refused without a question. A new app is allowed the first time it asks."),
            camera: qsTr("Apps that ask to use the camera are listed here. An app that is off is refused without a question. A new app asks you the first time. An app that can open the camera without asking is not limited by its switch."),
            screenshot: qsTr("Apps that ask to take pictures of the screen at any time are listed here. An app that is on can capture the whole screen without telling you. An app that is off is refused without a question. A new app asks you the first time."),
            wallpaper: qsTr("Apps that ask to change the wallpaper at any time are listed here. An app that is off is refused without a question. A new app asks you the first time."),
            remoteDesktop: qsTr("These apps can start a remote session again with the screens and devices you chose for them, without asking. Remove an app to be asked next time; if it is in a session now, end the session first."),
            screencast: qsTr("These apps can share the screen or window you chose for them again, without asking. Remove an app to be asked next time; if it is sharing now, stop sharing first.")
        })[root.key] ?? ""

    // What the footnote says: the store's reason, the last change's, the portal that is not there, or what the list means.
    readonly property string footnote: grants.error !== "" ? qsTr("The permissions cannot be read: %1.").arg(grants.error)
        : root.system.errors[Privacy.actTag(root.key)] !== undefined ? qsTr("The change could not be made: %1.").arg(root.system.errors[Privacy.actTag(root.key)])
        : Privacy.portalMissing(grants.state, root.key) ? qsTr("No app can ask for this on this computer: what is listed here changes nothing.")
        : root.explanation

    // The line of an app that has another way than asking.
    readonly property string directText: ({camera: qsTr("Can use the camera without asking"), screenshot: qsTr("Can capture the screen without asking"),
            wallpaper: qsTr("Can change the wallpaper without asking")})[root.key] ?? ""

    function forgetSelected(): void {
        if (root.selected !== null)
            grants.forget(root.key, root.selected);
    }

    PrivacyState {
        id: grants
        backend: root.backend
        system: root.system
    }

    SettingsGroup {
        visible: !root.saved
        footnote: root.footnote

        Repeater {
            model: root.saved ? [] : root.apps

            LoginItemRow {
                required property var modelData
                // No switch where it would change nothing: an app of the host for a grant the portal does not read for it, or a
                // category whose portal this system does not have (the footnote says so).
                readonly property bool unlimited: modelData.host && Privacy.HOST_READ.indexOf(root.key) < 0
                readonly property string appId: modelData.name !== modelData.app ? modelData.app : ""
                // The host's apps: not limited at all, or (Privacy.HOST_READ) limited only on the portal's way; likewise a Flatpak
                // given every device (its metadata), which can open the camera without the portal.
                readonly property string accessNote: modelData.host ? (unlimited ? qsTr("Not limited by this setting") : root.directText)
                    : root.key === "camera" && modelData.devices === true ? root.directText : ""
                appIcon: modelData.icon
                title: modelData.name
                // An id that differs from the name says which app it is (a Flatpak id).
                subtitle: [appId, accessNote].filter(t => t !== "").join(" · ")
                showToggle: !unlimited && !Privacy.portalMissing(grants.state, root.key)
                checked: modelData.allowed
                toggleEnabled: !grants.busy
                onSwitched: c => grants.setAllowed(root.key, modelData.app, c)
            }
        }

        EmptyListRow {
            visible: grants.loaded && root.apps.length === 0
            text: qsTr("No apps have asked")
        }
    }

    SettingsGroup {
        visible: root.saved
        footnote: root.footnote

        // The list is one focus stop: Up and Down move the selection, typing selects by name, Delete forgets it.
        FocusScope {
            id: list
            width: parent.width
            height: rows.height
            activeFocusOnTab: true
            Accessible.role: Accessible.List
            Accessible.name: root.title

            // Type to select (TypeAhead): the first letters of an app's name select it.
            property var typeState: null

            Keys.onPressed: event => {
                const i = root.apps.findIndex(a => a.app === root.selectedApp);
                const chord = (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) !== 0;
                const typed = TypeAhead.key(typeState, event.text, chord, root.apps.map(a => a.name), i, Date.now(), Tokens.controlTypeAheadResetMs);
                typeState = typed;
                if (typed.taken) {
                    if (typed.index >= 0)
                        root.selectedApp = root.apps[typed.index].app;
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                    if (root.apps.length > 0)
                        root.selectedApp = root.apps[Math.max(0, Math.min(root.apps.length - 1, i < 0 ? 0 : i + (event.key === Qt.Key_Down ? 1 : -1)))].app;
                    event.accepted = true;
                } else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
                    root.forgetSelected();
                    event.accepted = true;
                }
            }

            Column {
                id: rows
                width: parent.width

                Repeater {
                    model: root.saved ? root.apps : []

                    LoginItemRow {
                        required property var modelData
                        appIcon: modelData.icon
                        title: modelData.name
                        readonly property string count: modelData.tokens.length === 1 ? qsTr("1 saved choice") : qsTr("%n saved choices", "", modelData.tokens.length)
                        // An id that differs from the name says which app it is (a desktop entry can borrow a name).
                        subtitle: modelData.app !== "" && modelData.name !== modelData.app ? modelData.app + " · " + count : count
                        showToggle: false
                        selected: modelData.app === root.selectedApp
                        onClicked: {
                            root.selectedApp = modelData.app;
                            list.forceActiveFocus();
                        }
                    }
                }

                EmptyListRow {
                    visible: grants.loaded && root.apps.length === 0
                    text: qsTr("No saved choices")
                }
            }

            // After a key only (ADR-0039 step 7).
            KeyFocus {
                id: listFocus
                target: list
            }

            FocusRing {
                shapeRadius: Tokens.radiusGroup
                visible: listFocus.active
            }
        }

        ListFooter {
            canAdd: false
            canRemove: root.selected !== null && !grants.busy
            addName: qsTr("Add an app")
            removeName: qsTr("Remove the selected app")
            onRemoveClicked: root.forgetSelected()
        }
    }

    DevNote {
        system: root.system
    }
}
