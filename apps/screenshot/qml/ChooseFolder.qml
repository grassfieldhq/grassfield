import QtQuick.Dialogs

// The folder captures go to (the capture toolbar's Options > Other Folder…): the session's own folder panel, through its portal. The
// toolbar runs `grassfield-screenshot --choose-folder` and reads the path (src/main.cpp).
FolderDialog {
    title: qsTr("Choose a folder for your captures")
}
