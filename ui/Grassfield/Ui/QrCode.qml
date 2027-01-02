pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "QrRuns.js" as QrRuns

// A QR code on its small card (Wi-Fi's Share Network…, Connect's Add Phone…, the phone as a camera), module by module, dark on white whatever the appearance:
// cameras read light-on-dark codes poorly (ADR-0045 OC-10). `code` is {size, rows} with its quiet zone, null for none.
Rectangle {
    id: root

    property var code: null
    // The width there is: a module has the token's size, less for a code that would be wider.
    property real room: Infinity
    property string accessibleName: ""
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073): every module takes the same whole number of them.
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property int size: root.code ? root.code.size : 0
    readonly property real module: root.size > 0 ? Math.max(1, Math.floor(Math.min(Tokens.qrModule, root.room / root.size) * root.pixelRatio)) / root.pixelRatio : 0

    visible: root.code !== null
    width: root.size * root.module
    height: root.width
    radius: Tokens.qrRadius
    color: Tokens.qrLight
    Accessible.role: Accessible.Graphic
    Accessible.name: root.accessibleName

    Repeater {
        model: QrRuns.runs(root.code)

        Rectangle {
            required property var modelData
            x: modelData.x * root.module
            y: modelData.y * root.module
            width: modelData.w * root.module
            height: root.module
            color: Tokens.qrDark
            antialiasing: false
        }
    }
}
