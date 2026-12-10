pragma ComponentBehavior: Bound
import QtQuick
import QtMultimedia
import Grassfield.Ui

// Audio and video from a local file (the backend only passes file: URLs): play/pause and seeking.
FocusScope {
    id: root

    property var info: ({})
    property int fileIndex: 0
    // Start playing as soon as the media is loaded (Glance, and a file opened in the Preview window).
    property bool autoplay: false
    // The same rule whichever comes last, the media or the setting (the property is bound after the viewer is created).
    function startIfAutoplay(): void {
        if (root.autoplay && player.mediaStatus === MediaPlayer.LoadedMedia && player.playbackState === MediaPlayer.StoppedState && player.position === 0)
            player.play();
    }
    onAutoplayChanged: root.startIfAutoplay()

    readonly property bool canZoom: false
    readonly property bool canRotate: false
    readonly property bool canSearch: false
    readonly property string zoomLabel: ""
    readonly property int pageCount: 1
    property int currentPage: 0
    readonly property bool isVideo: (root.info.kind ?? "") === "video"
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    property string failure: ""
    // The media framework's own text about the failure (Show Details), "" when it did not fail.
    property string failureDetail: ""

    Accessible.role: Accessible.Window
    Accessible.name: root.isVideo ? qsTr("Video %1").arg(DisplayName.text(root.info.name)) : qsTr("Audio %1").arg(DisplayName.text(root.info.name))

    function zoomIn(): void {
    }
    function zoomOut(): void {
    }
    function fit(): void {
    }
    function actualSize(): void {
    }
    function rotate(direction: int): void {
    }
    function goToPage(page: int): void {
    }
    function togglePlay(): void {
        if (root.playing)
            player.pause();
        else
            player.play();
    }

    function clock(ms: real): string {
        const total = Math.max(0, Math.round(ms / 1000));
        const s = total % 60;
        return Math.floor(total / 60) + ":" + (s < 10 ? "0" : "") + s;
    }

    MediaPlayer {
        id: player
        source: root.info.url ?? ""
        videoOutput: video
        audioOutput: AudioOutput {
        }
        onMediaStatusChanged: root.startIfAutoplay()
        // A written sentence for the kind of error; the media framework's own words go to the journal and behind Show Details
        // (UI audit 2026-12-09, section 10.6).
        onErrorOccurred: (error, errorString) => {
            console.warn("viewer: the media player failed (" + error + "): " + errorString);
            root.failureDetail = errorString;
            root.failure = error === MediaPlayer.FormatError ? qsTr("This kind of audio or video cannot be played here.")
                : error === MediaPlayer.AccessDeniedError ? qsTr("You do not have permission to open this file.")
                : error === MediaPlayer.NetworkError ? qsTr("The file could not be reached.")
                : qsTr("The file could not be read.");
        }
    }

    VideoOutput {
        id: video
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            bottom: bar.top
        }
        visible: root.isVideo && root.failure === ""
    }

    Message {
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            bottom: bar.top
        }
        visible: !video.visible
        title: root.failure === "" ? DisplayName.text(root.info.name) : qsTr("This file cannot be played.")
        text: root.failure === "" ? root.info.size ?? "" : root.failure
        alert: root.failure !== ""
        details: root.failureDetail
    }

    Item {
        id: bar
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: Tokens.previewControlsHeight

        Rectangle {
            width: parent.width
            height: 1
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        Item {
            id: playButton
            x: Tokens.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.previewToolbarButtonSize
            height: Tokens.previewToolbarButtonSize
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: root.playing ? qsTr("Pause") : qsTr("Play")
            Accessible.focusable: true
            Accessible.onPressAction: root.togglePlay()

            Rectangle {
                anchors.fill: parent
                radius: Tokens.radiusControl
                color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)
                visible: playMouse.containsMouse || playButton.activeFocus
            }
            Icon {
                anchors.centerIn: parent
                name: root.playing ? "media-pause" : "media-play"
                size: Tokens.menuIconSize
                color: Appearance.colors.text
            }
            MouseArea {
                id: playMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.togglePlay()
            }
        }

        Text {
            id: elapsed
            anchors {
                left: playButton.right
                leftMargin: Tokens.spacingSm
                verticalCenter: parent.verticalCenter
            }
            textFormat: Text.PlainText
            text: root.clock(player.position)
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }

        Text {
            id: total
            anchors {
                right: parent.right
                rightMargin: Tokens.spacingMd
                verticalCenter: parent.verticalCenter
            }
            textFormat: Text.PlainText
            text: root.clock(player.duration)
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }

        Slider {
            anchors {
                left: elapsed.right
                leftMargin: Tokens.spacingSm
                right: total.left
                rightMargin: Tokens.spacingSm
                verticalCenter: parent.verticalCenter
            }
            from: 0
            to: Math.max(1, player.duration)
            value: player.position
            accessibleName: qsTr("Position")
            onMoved: value => player.position = value
        }
    }
}
