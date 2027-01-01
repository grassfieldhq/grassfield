import QtQuick

// What the Help sheet says (HelpPanel.qml; docs/specs/menubar.md, Help): one page per thing a person does every day, in a few plain
// sentences. `keys` are the actions of the session's own bindings, by their description in config/hypr/grassfield/bindings.lua: the sheet
// shows the keys they have now, so a page never names a key that does something else (tests/unit/tst_help.qml holds the list to the
// file). `action`: a button of the page, run by HelpPanel. `words`: what a person may type in Search to find the page.
QtObject {
    readonly property var pages: [
        {
            id: "start",
            icon: "book",
            title: qsTr("First steps"),
            text: [
                qsTr("The bar at the top holds the menus of the app in front. At its right end are the network, the sound, the battery and the clock."),
                qsTr("The Dock, at the bottom, holds your apps and your folders. Right-click an icon to keep it there."),
                qsTr("The Super key, next to Alt, gives the commands: hold it and press C to copy, V to paste, S to save.")
            ],
            keys: ["Quit the application", "Keyboard shortcuts"],
            words: qsTr("help, guide, start, menu bar, Dock, Super key")
        },
        {
            id: "find",
            icon: "search",
            title: qsTr("Find and open"),
            text: [
                qsTr("Open Search and type a few letters: it finds apps, files and settings, and it calculates. Return opens the first answer."),
                qsTr("The Apps icon of the Dock shows every app of this computer.")
            ],
            keys: ["Search", "Apps", "Switch application"],
            words: qsTr("search, find, open, app, file")
        },
        {
            id: "jose",
            icon: "jose",
            title: qsTr("José"),
            text: [
                qsTr("José answers questions and does what you ask. Click her face in the bar, or press her key. Settings says who answers for her: this computer, or a service on the internet."),
                qsTr("Select a text first, and she gets it with your question. Hold her key to speak."),
                qsTr("She shows what she is about to do, and does nothing before you say so.")
            ],
            keys: ["José"],
            action: "jose",
            words: qsTr("José, AI, assistant, ask, model, Claude, Codex, voice")
        },
        {
            id: "windows",
            icon: "window",
            title: qsTr("Windows"),
            text: [
                qsTr("At the top left of a window, three buttons close it, put it away in the Dock and make it fill the screen."),
                qsTr("Rest the pointer on the third one to give the window half of the screen or a quarter. Or drag the window to an edge of the screen."),
                qsTr("A window put away waits at the right of the Dock: click it to bring it back.")
            ],
            keys: ["Close window", "Minimize window", "Tile the window to the left half", "Tile the window to the right half", "Full screen"],
            words: qsTr("window, half, split, close, minimize, full screen")
        },
        {
            id: "overview",
            icon: "overview",
            title: qsTr("Overview and desktops"),
            text: [
                qsTr("The Overview shows all your open windows at once. Click one to go to it. On a trackpad, slide three fingers up."),
                qsTr("At its top are your desktops. Add one for each thing you do, give it a name, and drag windows onto it."),
                qsTr("Slide three fingers left or right to go from one desktop to the next.")
            ],
            keys: ["Overview", "Previous Space", "Next Space", "Show Desktop"],
            words: qsTr("overview, desktop, workspace, gesture, three fingers")
        },
        {
            id: "plateaus",
            icon: "apps",
            title: qsTr("Plateaus"),
            text: [
                qsTr("With Plateaus, the window you work in stays in the middle, and the others wait in small at the side. Click one to change."),
                qsTr("Turn Plateaus on or off in Quick Settings, at the right end of the bar.")
            ],
            keys: ["Focus the plateaus", "Move the window to a plateau of its own"],
            words: qsTr("plateaus, stages, group windows")
        },
        {
            id: "feed",
            icon: "bell",
            title: qsTr("The Feed and Calm"),
            text: [
                qsTr("Notifications show at the top right, then stay in the Feed. Click the clock to open it."),
                qsTr("Calm holds them back while you work or show your screen. Turn it on in Quick Settings; the Feed keeps everything.")
            ],
            keys: ["Notification Center"],
            words: qsTr("notifications, feed, calm, do not disturb")
        },
        {
            id: "quick",
            icon: "control-center",
            title: qsTr("Quick Settings"),
            text: [
                qsTr("The sliders at the right end of the bar open Quick Settings: Wi-Fi, Bluetooth, sound, brightness, dark appearance."),
                qsTr("Everything else is in Settings, in the menu at the left end of the bar.")
            ],
            keys: ["Focus the status menus", "Lock screen"],
            action: "settings",
            words: qsTr("Wi-Fi, Bluetooth, sound, volume, brightness, dark mode, settings")
        },
        {
            id: "files",
            icon: "folder",
            title: qsTr("Files and Glance"),
            text: [
                qsTr("Select a file, in Files or on the desktop, and press Space: Glance shows it without opening an app."),
                qsTr("Return renames the file. Ctrl+Z takes back the last change."),
                qsTr("Right-click a file to open it with another app, compress it, or see its card.")
            ],
            keys: [],
            words: qsTr("files, glance, preview, rename, trash, undo")
        },
        {
            id: "capture",
            icon: "capture-screen",
            title: qsTr("Capture the screen"),
            text: [
                qsTr("Capture takes a picture or a video of the screen, of a window, or of a part you draw."),
                qsTr("The picture shows for a moment in a corner: click it to write on it, or leave it, and it is saved.")
            ],
            keys: ["Screenshot and recording options"],
            words: qsTr("screenshot, capture the screen, picture of the screen, record a video")
        },
        {
            id: "clipboard",
            icon: "clipboard",
            title: qsTr("Copy, paste, characters"),
            text: [
                qsTr("What you copy stays in the clipboard history: open it to paste something older."),
                qsTr("Emoji & Characters puts a smiley, an arrow or a sign in the text you are typing.")
            ],
            keys: ["Clipboard history", "Emoji & Characters"],
            words: qsTr("copy, paste, clipboard, history, emoji, special characters")
        },
        {
            id: "problem",
            icon: "exclamationmark-triangle",
            title: qsTr("Report a problem"),
            text: [
                qsTr("If an app no longer answers, stop it with Stop an App, in the menu at the left end of the bar."),
                qsTr("For a fault of Grassfield: in Settings, open About and choose Create Diagnostic Report. It writes a file in your Downloads. Your name and your documents are not in it; read it before you send it."),
                qsTr("Then say on the project’s page what you did, what you saw and what you expected, and add the file.")
            ],
            keys: ["Force Quit Applications"],
            action: "problem",
            words: qsTr("problem, bug, report, crash, support, stop an app")
        },
        {
            id: "omarchy",
            icon: "transfer",
            title: qsTr("Go back to Omarchy"),
            text: [
                qsTr("Omarchy’s own desktop is still on this computer, unchanged. Your files are the same in both."),
                qsTr("Choose it here, then log out: it opens the next time you log in, and stays until you change it."),
                qsTr("To come back, open a terminal in Omarchy, type “grassfield-login set grassfield”, then log out.")
            ],
            keys: [],
            action: "omarchy",
            words: qsTr("Omarchy, go back, leave Grassfield, uninstall, session")
        }
    ]
}
