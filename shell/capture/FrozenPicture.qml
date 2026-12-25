import QtQuick
import Grassfield.Ui
import "CaptureThumbs.js" as Thumbs

// One display's frozen picture (CaptureFile.frames: {output, path, rect, scale}): the helper's own frame (a binary PPM, 0600 in its
// 0700 folder), never kept in the pixmap cache, at the display's logical size. Drawn pixel for pixel when the window has the
// picture's size in device pixels, smoothed otherwise.
Image {
    id: root

    property var frame: null
    // The display's logical size and the picture's in device pixels.
    readonly property var bounds: root.frame ? {w: root.frame.rect.w, h: root.frame.rect.h} : {w: 0, h: 0}
    readonly property var pixels: ({w: root.implicitWidth, h: root.implicitHeight})
    readonly property bool ready: root.frame !== null && root.status === Image.Ready
    readonly property real ratio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    // The picture could not be read.
    signal failed

    width: root.bounds.w
    height: root.bounds.h
    source: root.frame ? Thumbs.fileUrl(root.frame.path) : ""
    visible: root.ready
    asynchronous: true
    cache: false
    autoTransform: false
    smooth: PixelGrid.devicePixels(root.width, root.ratio) !== root.implicitWidth || PixelGrid.devicePixels(root.height, root.ratio) !== root.implicitHeight
    onStatusChanged: {
        if (root.status === Image.Error)
            root.failed();
    }
}
