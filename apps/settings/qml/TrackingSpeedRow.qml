pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "MouseTrackpad.js" as MT

// Mouse and Trackpad > Tracking speed, a slider row of Settings' one anatomy (SettingsRow.wide): a slider of 10 stops
// (MouseTrackpad.TRACKING, Hyprland's input:sensitivity) with Slow and Fast under its ends (LabelledSlider). `picked` hands back
// the sensitivity of the stop moved to.
GestureRow {
    id: root

    property real sensitivity: 0

    signal picked(real sensitivity)

    title: qsTr("Tracking speed")
    wide: true

    LabelledSlider {
        width: parent.width
        title: root.title
        labels: [{text: qsTr("Slow"), at: 0}, {text: qsTr("Fast"), at: 1}]
        slider.from: 0
        slider.to: MT.TRACKING.length - 1
        slider.stops: MT.TRACKING.length
        slider.value: MT.trackingIndex(root.sensitivity)
        onMoved: v => root.picked(MT.TRACKING[Math.round(v)])
    }
}
