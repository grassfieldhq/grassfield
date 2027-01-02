pragma ComponentBehavior: Bound
import QtQuick
import "Hills.js" as Hills

// The Grassfield hills as pictures (ADR-0129; docs/specs/desktop.md "The hills"): eight stills rendered once by branding/wallpapers,
// one per hour and appearance, and the layers of each hour for where they move. GrassfieldArtwork draws its own hills in their place
// when a file cannot be read (`failed`). It covers the item, its foot on the item's: what an output cuts is sky.
//
// The still is read at once (no `asynchronous`): a screen's first frame has its hills, and a tile's is a few milliseconds. One case
// waits: a picture that is being read aside at that moment (LockStill.qml) comes when that read ends, and the ground shows until then.
// The layers are read aside, and take over when the last one is there and the shader runs (a renderer without shaders keeps the still): at `motionMs` 0 they are the same picture, but for
// the edges of the clouds, so the still fades away over them (`playing`); a picture at rest changes at once.
Item {
    id: root

    // "<dawn|day|evening|night>.<light|dark>".
    required property string variant
    // The pictures are read (a hidden host keeps them out of memory).
    property bool active: true
    // Moving: the layers at `motionMs`, drawn again at each change of it, never on their own.
    property bool moving: false
    property real motionMs: 0
    property bool playing: false
    // Read aside: a host that only keeps the picture ready (LockStill.qml), outside any window, whose ratio it then gives.
    property alias asynchronous: still.asynchronous
    property real pixelRatio: Screen.devicePixelRatio // pixel-ok: it chooses a file's size, rounded up, before the window has a ratio
    readonly property bool failed: still.status === Image.Error
    readonly property bool movingNow: (layers.item as MovingHills)?.ready === true

    readonly property var place: Hills.frame(root.width, root.height)
    readonly property real deviceWidth: root.place.width * root.pixelRatio
    readonly property var file: Hills.file(root.variant, root.deviceWidth)

    Item {
        x: root.place.x
        y: root.place.y
        width: root.place.width
        height: root.place.height

        Image {
            id: still
            objectName: "still"
            anchors.fill: parent
            z: 1
            visible: opacity > 0
            opacity: root.movingNow ? 0 : 1
            source: root.active && root.width > 0 && root.height > 0 && Hills.known(root.variant) ? Qt.resolvedUrl(root.file.name) : ""
            sourceSize.width: root.file.width
            // A tile far under the picture's size takes its smaller copies.
            mipmap: root.deviceWidth * 2 < root.file.width

            Behavior on opacity {
                enabled: root.playing
                NumberAnimation {
                    duration: Tokens.wallpaperCrossfadeMs
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tokens.motionCurveStandard
                }
            }
        }

        Loader {
            id: layers
            objectName: "layers"
            anchors.fill: parent
            active: root.active && root.moving && still.status === Image.Ready && root.GraphicsInfo.api !== GraphicsInfo.Software
            sourceComponent: MovingHills {}
        }
    }

    component Part: Image {
        required property string part
        visible: false
        asynchronous: true
        source: Qt.resolvedUrl("hills/" + part)
    }

    component MovingHills: Item {
        id: hills

        readonly property string hour: root.variant.split(".")[0]
        readonly property var look: Hills.look(root.variant)
        readonly property bool ready: [landLayer, skyLayer, cloudsLayer, mistLayer, depthLayer, grainLayer].every(i => i.status === Image.Ready) && effect.status !== ShaderEffect.Error

        Part {
            id: landLayer
            part: hills.hour + "-land.webp"
        }
        Part {
            id: skyLayer
            part: hills.hour + "-sky.webp"
        }
        Part {
            id: cloudsLayer
            part: hills.hour + "-clouds.webp"
        }
        Part {
            id: mistLayer
            part: hills.hour + "-mist.webp"
        }
        // Two bytes of one number: never mixed with their neighbours'.
        Part {
            id: depthLayer
            part: "depth.png"
            smooth: false
        }
        Part {
            id: grainLayer
            part: "noise.png"
        }

        // The pictures are 2560 pixels wide: a larger output is drawn at that size and enlarged.
        ShaderEffect {
            id: effect

            // Uniforms of shaders/hills.frag (their names match it).
            readonly property Image land: landLayer
            readonly property Image sky: skyLayer
            readonly property Image clouds: cloudsLayer
            readonly property Image mist: mistLayer
            readonly property Image depth: depthLayer
            readonly property Image grain: grainLayer
            readonly property real time: root.motionMs / 1000
            readonly property real wind: 1000 / Tokens.wallpaperHillsCloudMs
            readonly property real shadows: hills.look ? hills.look.shadows : 0
            readonly property vector4d fog: hills.look ? Qt.vector4d(hills.look.fog[0], hills.look.fog[1], hills.look.fog[2], hills.look.fog[3]) : Qt.vector4d(0, 0, 0, 1)
            readonly property vector2d dark: hills.look ? Qt.vector2d(hills.look.dark[0], hills.look.dark[1]) : Qt.vector2d(1, 1)

            anchors.fill: parent
            visible: hills.ready
            blending: false
            fragmentShader: Qt.resolvedUrl("shaders/hills.frag.qsb")
            layer.enabled: root.deviceWidth > landLayer.implicitWidth && landLayer.implicitWidth > 0
            layer.smooth: true
            layer.textureSize: Qt.size(landLayer.implicitWidth, landLayer.implicitHeight)
        }
    }
}
