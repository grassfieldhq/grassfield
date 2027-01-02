import QtQuick
import Grassfield.Ui

// The scrolling page of Files' small windows (the cards, the settings): the wheel scrolls it, a drag does not, and the control
// that takes the keyboard comes into view with a margin round it (R-6.13.9: Tab went to controls below the window's edge).
Flickable {
    id: root

    acceptedButtons: Qt.NoButton
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    FocusInView {
        view: root
    }
}
