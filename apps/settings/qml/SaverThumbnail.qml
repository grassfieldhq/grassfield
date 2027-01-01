pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Grassfield.Ui

// One screen saver's picture in Settings > Wallpaper > Screen Saver (ADR-0032), drawn the way the shell draws it
// (shell/saver/SaverView.qml): `choice` "artwork" (the Grassfield artwork), "wallpaperClock" (the artwork dimmed under the
// time), "slideshow" (a stack of pictures), "clock" (the time on black) or "moving" (the artwork with its clouds, held still
// here: ADR-0040 step 9). The drawing's proportions are tokens
// (settings.saverThumb*).
Item {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    property string choice: "artwork"

    readonly property date now: new Date()
    readonly property string time: Qt.formatTime(root.now, ClockHours.hour12(LockFace.clockFormat(Qt.locale().timeFormat(Locale.ShortFormat), Appearance.clockHours), root.now.getHours()))

    // The time as the saver draws it: the heading face's clock role (ClockText, R-5.3.2), at the thumbnail's scale.
    component Time: ClockText {
        text: root.time
        color: Tokens.colorDark.text
        pixelSize: Math.max(1, Math.round(root.height * Tokens.settingsSaverThumbClockSize))
    }

    Item {
        id: picture
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            // The mask's edge is smoothed, not cut at a threshold (audit 2, A2b-16: steps in the corners at 1.5).
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            maskSource: mask
        }

        Rectangle {
            anchors.fill: parent
            color: Tokens.colorDark.shadow
        }

        GrassfieldArtwork {
            anchors.fill: parent
            visible: root.choice === "artwork" || root.choice === "wallpaperClock" || root.choice === "moving"
            moving: root.choice === "moving"
        }

        // The wallpaper with a clock: dimmed as the shell dims it, the time in the middle.
        Rectangle {
            anchors.fill: parent
            visible: root.choice === "wallpaperClock"
            color: Tokens.colorDark.shadow
            opacity: Tokens.saverWallpaperDimOpacity
        }

        Time {
            anchors.centerIn: parent
            visible: root.choice === "wallpaperClock"
        }

        // The clock alone on black, off the centre (it moves every minute).
        Time {
            visible: root.choice === "clock"
            x: Math.round(parent.width * Tokens.settingsSaverThumbClockOnlyX)
            y: Math.round(parent.height * Tokens.settingsSaverThumbClockOnlyY)
            opacity: Tokens.saverClockOnlyOpacity
        }

        // The slideshow: two pictures, the back one tilted.
        Repeater {
            model: root.choice === "slideshow" ? [-Tokens.settingsSaverThumbPhotoTilt, 0] : []

            delegate: Rectangle {
                required property real modelData

                anchors.centerIn: parent
                width: Math.round(parent.width * (1 - 2 * Tokens.settingsSaverThumbPhotoInset))
                height: Math.round(parent.height * (1 - 2 * Tokens.settingsSaverThumbPhotoInset))
                rotation: modelData
                color: Tokens.colorDark.text
                antialiasing: true

                GrassfieldArtwork {
                    anchors.fill: parent
                    anchors.margins: Math.max(1, Math.round(root.height * Tokens.settingsSaverThumbPhotoBorder))
                }
            }
        }
    }

    Rectangle {
        id: mask
        visible: false
        layer.enabled: true
        width: root.width
        height: root.height
        radius: Tokens.settingsAppearanceThumbRadius
    }

    // The edge of a thumbnail that is not chosen (the chosen one has its accent ring).
    Rectangle {
        anchors.fill: parent
        radius: Tokens.settingsAppearanceThumbRadius
        color: "transparent"
        border.width: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
        border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }
}
