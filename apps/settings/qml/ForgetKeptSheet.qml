import QtQuick
import Grassfield.Ui

// José > What José Keeps > Forget Everything…: the confirmation.
Sheet {
    title: qsTr("Forget everything José keeps?")
    message: qsTr("All that you told her to keep is deleted from this computer. This can’t be undone.")
    confirmText: qsTr("Forget Everything")
    destructive: true
}
