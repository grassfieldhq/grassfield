pragma ComponentBehavior: Bound
import QtQuick
import "JoseGestures.js" as Gestures
import "Scarves.js" as Scarves

// José's face (ADR-0126, docs/design-system.md section 12.30; owner decisions Q-191 and Q-192): the portrait of the system's AI, in the layers that branding/jose/build.py writes.
// Small, among controls, she stands on ndop, the cloth of the Grassfields, on the tile of the app icons; with a page to herself, nothing is behind her. Under
// jose.portraitMinSize her features close up: a smaller place takes the symbol `jose` (Icon).
// She moves when something happens and at no other time: she greets when she comes into view, leans while she listens, looks aside while an answer is awaited, nods when it is
// there. Between two poses nothing runs. A gesture says nothing alone: a word and the horizon line say the same. Under Reduce Motion she is still.
Item {
    id: root

    // Her height.
    property real size: Tokens.josePortraitSize
    property bool cloth: root.size < Tokens.josePortraitLargeSize
    // The colour of her headscarf (jose.scarf of the settings, Q-194): one of Scarves.NAMES, pink for anything else.
    property string scarf: ""
    readonly property string worn: Scarves.worn(root.scarf)
    // What goes on, for as long as it does: "listening", "waiting", "offered" (something is brought to her, `toward`), "" for nothing.
    property string doing: ""
    // Where it is from her face, -1 to 1 each way (`towards`).
    property point toward: Qt.point(0, 0)
    // A picture beside her name says nothing more than the name: hidden from assistive technology unless a host names it.
    property string accessibleName: ""
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    // The part of the drawing that is her, of the 104 units of its side: without the tile, it is what the portrait measures.
    readonly property rect figure: Qt.rect(13 / 104, 4 / 104, 80 / 104, 100 / 104)
    readonly property int devicePixels: PixelGrid.devicePixels(Math.max(Tokens.josePortraitMinSize, root.size) / (root.cloth ? 1 : root.figure.height), root.pixelRatio)
    readonly property real side: root.devicePixels / root.pixelRatio
    // The pictures are there (tests).
    readonly property bool ready: [ground, leftHoop, rightHoop, whites, irises, face, lashes, lids, brows, mouth, smile, turns, knot].every(p => p.status === Image.Ready)

    // ---- what she does -------------------------------------------------------------------------------------------------------------------

    // A gesture that ends by itself, "" for none; it goes before `doing`.
    property string once: ""
    readonly property string gesture: !root.visible || Appearance.reduceMotion ? "" : root.once !== "" ? root.once : root.doing
    readonly property var poses: Gestures.poses(root.gesture, Tokens, root.toward)
    property int step: 0
    readonly property var pose: root.poses[root.step] ?? Gestures.REST

    // The direction of `at`, a point of `item`, in quarters: she does not follow every pixel.
    function towards(item: Item, at: point): point {
        const from = root.mapToItem(item, root.width / 2, root.height / 2);
        const reach = Math.max(1, item.width / 2);
        const turn = far => Math.round(4 * Math.max(-1, Math.min(1, far / reach))) / 4;
        return Qt.point(turn(at.x - from.x), turn(at.y - from.y));
    }

    function greet(): void {
        root.play("greeting");
    }

    function nod(): void {
        root.play("nodding");
    }

    function play(gesture: string): void {
        root.step = 0;
        root.once = Appearance.reduceMotion ? "" : gesture;
    }

    onPosesChanged: root.step = 0
    onPoseChanged: if (root.pose.blink)
        blink.restart()
    onVisibleChanged: {
        if (root.visible)
            root.greet();
        else
            root.once = "";
    }
    Component.onCompleted: if (root.visible)
        root.greet()

    Timer {
        interval: root.pose.ms
        running: root.pose.ms > 0
        repeat: true
        onTriggered: {
            if (root.step + 1 < root.poses.length)
                root.step++;
            else {
                root.step = 0;
                root.once = "";
            }
        }
    }

    // Her head, and what hangs from it: the hoops and the ends of the headscarf follow it with a swing.
    property real lean: root.pose.lean
    Behavior on lean {
        enabled: !Appearance.reduceMotion
        NumberAnimation {
            duration: Tokens.motionPanel
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
    }
    property real swing: root.pose.lean
    Behavior on swing {
        enabled: !Appearance.reduceMotion
        NumberAnimation {
            duration: Tokens.motionPanel
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Tokens.motionCurveSprout
        }
    }
    property real lift: root.pose.lift
    Behavior on lift {
        enabled: !Appearance.reduceMotion
        NumberAnimation {
            duration: Tokens.motionNormal
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
    }

    SequentialAnimation {
        id: blink
        NumberAnimation {
            target: lids
            property: "opacity"
            to: 1
            duration: Tokens.motionFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
        NumberAnimation {
            target: lids
            property: "opacity"
            to: 0
            duration: Tokens.motionFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
    }

    // ---- the drawing ---------------------------------------------------------------------------------------------------------------------

    // A layer. All have the frame of the whole drawing: put one over the other, they fall into place.
    component Layer: Image {
        required property string name

        width: root.side
        height: root.side
        source: Qt.resolvedUrl("jose/" + name + ".svg")
        // An SVG's sourceSize counts device pixels: decoded at the size it is drawn.
        sourceSize: Qt.size(root.devicePixels, root.devicePixels)
        smooth: true
    }

    // One that goes round a point of the drawing, in units.
    component Hanging: Layer {
        id: hanging

        property real pivotX: 0
        property real pivotY: 0
        property real angle: 0

        transform: Rotation {
            origin.x: hanging.pivotX * root.side / 104
            origin.y: hanging.pivotY * root.side / 104
            angle: hanging.angle
        }
    }

    // One that slides, by units of the drawing.
    component Sliding: Layer {
        id: sliding

        property real slideX: 0
        property real slideY: 0

        transform: Translate {
            x: sliding.slideX * root.side / 104
            y: sliding.slideY * root.side / 104
        }

        Behavior on slideX {
            enabled: !Appearance.reduceMotion
            NumberAnimation {
                duration: Tokens.motionNormal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
        Behavior on slideY {
            enabled: !Appearance.reduceMotion
            NumberAnimation {
                duration: Tokens.motionNormal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
    }

    implicitWidth: root.cloth ? root.side : PixelGrid.snapUp(root.side * root.figure.width, root.pixelRatio)
    implicitHeight: root.cloth ? root.side : PixelGrid.snapUp(root.side * root.figure.height, root.pixelRatio)
    width: implicitWidth
    height: implicitHeight
    Accessible.role: Accessible.Graphic
    Accessible.name: root.accessibleName
    Accessible.ignored: root.accessibleName === ""

    Item {
        id: drawing
        x: root.cloth ? 0 : -PixelGrid.snap(root.side * root.figure.x, root.pixelRatio)
        y: root.cloth ? 0 : root.implicitHeight - root.side
        width: root.side
        height: root.side

        Layer {
            id: ground
            name: root.cloth ? "cloth" : Appearance.dark ? "bare-dark" : "bare"
        }

        Item {
            width: root.side
            height: root.side
            // Round the top of her neck.
            transform: [
                Rotation {
                    origin.x: 53.9 * root.side / 104
                    origin.y: 75.6 * root.side / 104
                    angle: root.lean
                },
                Translate {
                    y: root.lift * root.side / 104
                }
            ]

            // From the lobes of her ears.
            Hanging {
                id: leftHoop
                name: "hoop-left"
                pivotX: 36.7
                pivotY: 58.7
                angle: 2 * root.lean - 3 * root.swing
            }

            Hanging {
                id: rightHoop
                name: "hoop-right"
                pivotX: 71.1
                pivotY: 58.7
                angle: leftHoop.angle
            }

            Layer {
                id: whites
                name: "whites"
            }

            Sliding {
                id: irises
                name: "irises"
                slideX: root.pose.gazeX
                slideY: root.pose.gazeY
            }

            Layer {
                id: face
                name: "head"
            }

            Layer {
                id: turns
                name: "scarf-" + root.worn
            }

            Layer {
                id: lashes
                name: "lashes"
                opacity: 1 - lids.opacity
            }

            Layer {
                id: lids
                name: "lids"
                opacity: 0
            }

            Sliding {
                id: brows
                name: "brows"
                slideY: root.pose.brow
            }

            Layer {
                id: mouth
                name: "mouth"
                opacity: 1 - smile.opacity
            }

            Layer {
                id: smile
                name: "smile"
                opacity: root.pose.smile ? 1 : 0

                Behavior on opacity {
                    enabled: !Appearance.reduceMotion
                    NumberAnimation {
                        duration: Tokens.motionNormal
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.curve
                    }
                }
            }

            Hanging {
                id: knot
                name: "knot-" + root.worn
                pivotX: 43.7
                pivotY: 27.1
                angle: root.lean - root.swing
            }
        }
    }
}
