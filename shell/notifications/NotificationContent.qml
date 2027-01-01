pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Grassfield.Ui

// Icon, title, relative time, sanitized body, the field that answers it and the action buttons of one notification. Used by
// banners and by the Notification Center rows. Pure presentation: actions and answers are reported through
// signals (the host decides what they do).
Item {
    id: root

    // Model row fields (see Notifications.rowOf). live: the sender still holds the notification.
    property string summary: ""
    property string appName: ""
    property int urgency: 1
    property string actionsJson: "[]"
    property bool live: false
    property int maxBodyLines: Tokens.notificationBannerBodyLines
    property string body: ""
    property string timeText: ""
    // The application it comes from, before the time ("" when the title is that name, or the sender names no application; a phone's
    // is said with the phone, `origin`).
    property string sender: ""
    // The app's icon (the tile at the leading edge, always: UI audit 2026-11-05 U27) and the picture the app attached,
    // shown as a rounded thumbnail at the trailing edge; "" for none.
    property string iconSource: ""
    // A note of José's: the colour of her headscarf, "" for anybody else's. Her portrait stands where the icon does.
    property string josesScarf: ""
    readonly property bool joses: root.josesScarf !== ""
    property string imageSource: ""
    readonly property bool hasThumbnail: imageSource !== "" && !thumbCanvas.failed
    // "default" is the click action, never a button. Dead and restored entries have none.
    readonly property var buttons: live ? JSON.parse(actionsJson).filter(a => a.id !== "default" && a.id !== "") : []
    property bool moreOpen: false
    // Space kept free at the right of the title row (the Center's remove button).
    property real trailingReserve: 0
    // The device the notification comes from, "" for this computer: said in words under the text ("WhatsApp on Pixel 9").
    property string origin: ""
    // What the field that answers it says while it is empty, "" for a notification that takes no answer (or not now).
    property string replyTo: ""
    readonly property bool takesReply: live && replyTo !== ""
    // Gives the text typed before, asked when the field is made (it is made again after an answer that nobody took).
    property var replyDraft: () => ""
    // The answer is on its way: "Sending…" in the field's place.
    property bool replySending: false

    signal actionTriggered(string actionId)
    // The field was pressed, its text changed, Return or the button beside it sent it, Escape left it.
    signal replyEntered
    signal replyEdited(string text)
    signal replySent(string text)
    signal replyLeft
    // The set of focusable action buttons changed (the sender's actions went away, More revealed the rest): the Center's focus
    // resolver (NotificationList.resolveFocus) re-checks where the keyboard focus is.
    signal controlsChanged
    // The Flow of action buttons (null unless the entry is live and has buttons).
    readonly property var actionFlow: actionLoader.item

    // The field that answers the notification, null while there is none, and its button.
    readonly property TextField replyField: replyLoader.item ? (replyLoader.item as ReplyRow).field : null

    // The keyboard goes to the field, after what was typed there before.
    function focusReply(): void {
        const field = root.replyField;
        if (!field)
            return;
        field.forceActiveFocus();
        field.cursorPosition = field.length;
    }

    // The focusable items of this content in Tab order, usable or not: {role: "reply", "send", "action:<id>" or "more", item}.
    function focusItems(): var {
        const out = [];
        const row = replyLoader.item as ReplyRow;
        if (row)
            out.push({role: "reply", item: row.field}, {role: "send", item: row.button});
        const flow = root.actionFlow;
        if (!flow)
            return out;
        for (let i = 0; i < flow.repeater.count; i++) {
            const b = flow.repeater.itemAt(i);
            if (b)
                out.push({role: "action:" + b.modelData.id, item: b});
        }
        out.push({role: "more", item: flow.moreButton});
        return out;
    }

    implicitWidth: Tokens.notificationBannerWidth
    implicitHeight: Math.max(Tokens.notificationBannerIconSize, root.hasThumbnail ? Tokens.notificationThumbnailSize : 0, column.implicitHeight)

    // Icon tile: the app icon, or a bell on a neutral tile.
    Item {
        id: iconTile
        x: Tokens.notificationIconInset
        // Centred on the whole card, as in the reference (also beside a five-line body).
        y: Math.max(0, (root.implicitHeight - height) / 2)
        width: Tokens.notificationBannerIconSize
        height: Tokens.notificationBannerIconSize

        Rectangle {
            anchors.fill: parent
            // An app icon's corner at its size, no longer the Dock's (ADR-0039 step 13, G5).
            radius: Tokens.notificationIconRadius
            color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
            visible: !root.joses && appImage.status !== Image.Ready
        }

        Loader {
            objectName: "notificationJose"
            active: root.joses
            sourceComponent: JosePortrait {
                size: Tokens.notificationBannerIconSize
                scarf: root.josesScarf
            }
        }

        Icon {
            anchors.centerIn: parent
            size: Tokens.menuIconSize + Tokens.notificationIconGlyphExtra
            name: "bell"
            visible: !root.joses && appImage.status !== Image.Ready
        }

        Image {
            id: appImage
            anchors.fill: parent
            source: root.iconSource
            // Images are limited to 256 px (N9).
            sourceSize: Qt.size(Tokens.notificationImageMax, Tokens.notificationImageMax)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
            mipmap: true
        }
    }

    Column {
        id: column
        x: iconTile.x + iconTile.width + Tokens.notificationTextGap
        width: root.width - x - (root.hasThumbnail ? Tokens.notificationThumbnailSize + Tokens.notificationThumbnailGap : 0)
        spacing: Tokens.notificationLineGap

        Item {
            id: head
            // The sender's application has no room beside the title (a long title, a larger text size, a long name): it takes a line of
            // its own above it with the time, and the title the whole width. The application that speaks is always named (R-8.5).
            readonly property bool apart: from.text !== "" && Math.ceil(titleMetrics.advanceWidth) + from.wanted > width - dotMetrics.advanceWidth - Tokens.spacingSm - root.trailingReserve
            width: parent.width
            height: title.y + title.implicitHeight

            // Beside the title, on its baseline (LOW, UI audit 2026-11-05: the smaller caption sat above it), or after the sender on
            // the line above.
            Text {
                textFormat: Text.PlainText
                id: stamp
                x: head.apart ? from.width : head.width - root.trailingReserve - width
                y: head.apart ? 0 : title.baselineOffset - baselineOffset
                text: from.visible ? " · " + root.timeText : root.timeText
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
                font.weight: Tokens.typographySmallWeight
            }

            // The sender's application, before the time and in its ink: at most notification.senderShare of the title's line, the
            // whole of its own.
            ElidedText {
                id: from
                objectName: "senderName"
                readonly property real natural: Math.ceil(fromMetrics.advanceWidth)
                readonly property real wanted: Math.min(from.natural, Math.floor(head.width * Tokens.notificationSenderShare))
                visible: text !== ""
                x: head.apart ? 0 : stamp.x - width
                y: head.apart ? 0 : title.baselineOffset - baselineOffset
                // Its natural width measured apart: the text's own implicit width stayed 0 in a banner made before it showed.
                width: text === "" ? 0 : head.apart ? Math.min(from.natural, head.width - dotMetrics.advanceWidth - root.trailingReserve) : from.wanted
                text: root.origin === "" && root.sender !== title.text ? root.sender : ""
                textFormat: Text.PlainText
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
                font.weight: Tokens.typographySmallWeight
            }

            TextMetrics {
                id: fromMetrics
                font: from.font
                text: from.text
            }

            TextMetrics {
                id: titleMetrics
                font: title.font
                text: title.text
            }

            // The time as it reads after the name.
            TextMetrics {
                id: dotMetrics
                font: stamp.font
                text: " · " + root.timeText
            }

            // Two lines at most, then an ellipsis with the whole title in the tooltip.
            ElidedText {
                id: title
                objectName: "notificationTitle"
                y: head.apart ? stamp.implicitHeight + Tokens.notificationLineGap : 0
                width: head.apart ? head.width : head.width - stamp.implicitWidth - from.width - Tokens.spacingSm - root.trailingReserve
                text: root.summary !== "" ? root.summary : root.appName
                textFormat: Text.PlainText
                color: root.urgency === 2 ? Appearance.colors.danger : Appearance.colors.text
                wrapMode: Text.Wrap
                maximumLineCount: 2
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographyTitleWeight
            }
        }

        // The body: its lines, then an ellipsis and the whole body in the shared tooltip (R-8.5; UI audit of 2026-12-12, T11).
        ElidedText {
            width: parent.width
            visible: text !== ""
            text: root.body
            textFormat: Text.StyledText
            color: Appearance.colors.text
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            maximumLineCount: root.maxBodyLines
            elide: Text.ElideRight
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyMenuWeight
        }

        Text {
            objectName: "origin"
            width: parent.width
            visible: root.origin !== ""
            //: Where a phone's notification comes from: %1 is the app (WhatsApp), %2 the device (Pixel 9)
            text: root.appName !== "" ? qsTr("%1 on %2").arg(root.appName).arg(root.origin) : root.origin
            textFormat: Text.PlainText
            color: Appearance.colors.textSecondary
            elide: Text.ElideRight
            topPadding: Tokens.spacingXs
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            font.weight: Tokens.typographySmallWeight
        }

        Loader {
            id: replyLoader
            width: parent.width
            active: root.takesReply && !root.replySending
            visible: active
            sourceComponent: ReplyRow {}
            onItemChanged: root.controlsChanged()
        }

        // In the field's place, as tall: the card does not move.
        Item {
            objectName: "sending"
            width: parent.width
            visible: root.takesReply && root.replySending
            height: Tokens.spacingSm + Tokens.controlToolButtonCompactSize

            Row {
                y: Tokens.spacingSm
                height: parent.height - y
                spacing: Tokens.spacingSm

                Spinner {
                    anchors.verticalCenter: parent.verticalCenter
                    running: root.replySending
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Sending…")
                    textFormat: Text.PlainText
                    color: Appearance.colors.textSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCalloutSize
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }
            }
        }

        // No delegate exists unless the notification is live and has buttons: a sender's labels
        // never instantiate for dead, expired or restored entries.
        Loader {
            id: actionLoader
            width: parent.width
            active: root.buttons.length > 0
            visible: active
            sourceComponent: actionRow
            onItemChanged: root.controlsChanged()
        }
    }

    // The attached picture: a rounded thumbnail at the trailing edge, centred on the card as the icon tile (U27). Drawn once
    // into a Canvas the thumbnail's size, cropped and with its rounded corners (audit B-19): the picture an app attaches as
    // image data comes from Quickshell's image provider at the size it was sent (the provider ignores the requested size), up
    // to about 5.7k x 5.7k pixels, and an Image held that whole texture for a 40 px thumbnail, per notification, behind a
    // mask layer (two FBOs). The full picture is only decoded for the draw and let go after it; what stays is the Canvas's
    // own small image.
    Item {
        id: thumbnail
        visible: root.hasThumbnail
        x: root.width - width
        y: Math.max(0, (root.implicitHeight - height) / 2)
        width: Tokens.notificationThumbnailSize
        height: width

        Rectangle {
            anchors.fill: parent
            radius: Tokens.notificationThumbnailRadius
            color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
            visible: !thumbCanvas.drawn
        }

        // Reads the picture's size (never drawn: an invisible Image makes no texture); its source is let go once drawn.
        Image {
            id: thumbImage
            visible: false
            source: thumbCanvas.drawn ? "" : thumbCanvas.wanted
            asynchronous: true
            onStatusChanged: {
                if (status === Image.Ready) {
                    thumbCanvas.natural = Qt.size(implicitWidth, implicitHeight);
                    thumbCanvas.loadImage(thumbCanvas.wanted);
                    // A picture the canvas already holds gives no imageLoaded.
                    if (thumbCanvas.isImageLoaded(thumbCanvas.wanted))
                        thumbCanvas.requestPaint();
                } else if (status === Image.Error)
                    thumbCanvas.failed = true;
            }
        }

        Canvas {
            id: thumbCanvas

            // The picture to draw; `drawnFrom` is the one on the canvas now.
            readonly property string wanted: root.imageSource
            property string drawnFrom: ""
            readonly property bool drawn: drawnFrom !== "" && drawnFrom === wanted
            // The picture's size in pixels (thumbImage's), read before its source is let go.
            property size natural: Qt.size(0, 0)
            // It could not be read (the card then shows no thumbnail).
            property bool failed: false

            anchors.fill: parent
            onWantedChanged: {
                failed = false;
                drawnFrom = "";
                requestPaint();
            }
            onImageLoaded: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const url = thumbCanvas.wanted;
                if (url === "" || !thumbCanvas.isImageLoaded(url) || natural.width <= 0 || natural.height <= 0)
                    return;
                // Rounded corners, then the picture cropped to fill the square (PreserveAspectCrop).
                const r = Math.min(Tokens.notificationThumbnailRadius, width / 2, height / 2);
                ctx.beginPath();
                ctx.roundedRect(0, 0, width, height, r, r);
                ctx.clip();
                const scale = Math.max(width / natural.width, height / natural.height);
                const w = natural.width * scale;
                const h = natural.height * scale;
                ctx.drawImage(url, (width - w) / 2, (height - h) / 2, w, h);
                thumbCanvas.unloadImage(url);
                thumbCanvas.drawnFrom = url;
                // The full picture is not needed any more (`drawn` lets thumbImage's source go).
            }
        }
    }

    // The field that answers the notification and its button: Return sends, Escape leaves the field with its text. A text too
    // long for it scrolls; Shift+Return does nothing more: an answer is one line.
    component ReplyRow: Item {
        id: replyRow

        readonly property TextField field: input
        readonly property ToolButton button: sender

        implicitHeight: Tokens.spacingSm + Tokens.controlToolButtonCompactSize

        TextField {
            id: input
            objectName: "replyField"
            y: Tokens.spacingSm
            width: parent.width - sender.width - Tokens.spacingXs
            height: Tokens.controlToolButtonCompactSize
            fieldRadius: height / 2
            leftPadding: Tokens.spacingMd
            rightPadding: Tokens.spacingMd
            placeholderText: root.replyTo
            accessibleName: root.replyTo
            maximumLength: Tokens.notificationReplyMaxLength
            Component.onCompleted: text = root.replyDraft()
            onPressed: root.replyEntered()
            onTextEdited: root.replyEdited(text)
            // Every key it takes stays in it: the card under it clears itself on Backspace and opens on Return.
            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    event.accepted = true;
                    if (!event.isAutoRepeat)
                        root.replySent(text);
                    break;
                case Qt.Key_Escape:
                    event.accepted = true;
                    root.replyLeft();
                    break;
                case Qt.Key_Backspace:
                case Qt.Key_Delete:
                    event.accepted = length === 0;
                    break;
                }
            }
        }

        ToolButton {
            id: sender
            anchors.right: parent.right
            y: Tokens.spacingSm
            compact: true
            capsule: true
            dimsWithWindow: false
            enabled: input.text.trim() !== ""
            iconName: "paperplane"
            accessibleName: qsTr("Send")
            // The banner's surface is as large as the banner: a tooltip would be cut by it.
            tooltip: ""
            onClicked: root.replySent(input.text)
        }
    }

    Component {
        id: actionRow

        Flow {
            id: actions
            width: column.width
            spacing: Tokens.spacingSm
            topPadding: Tokens.spacingXs
            readonly property Repeater repeater: rep
            readonly property Item moreButton: more

            // Equal-width capsules spanning the card (notification.actionHeight). More reveals the rest on further rows of the same
            // capsules (LOW, UI audit 2026-11-05: they were squeezed into one row down to "…"); never more than
            // notificationMaxActions + 1 to a row. Names that do not fit side by side stack at the card's width, as in an alert
            // (AlertButtons): a button never hides what it does behind an ellipsis (R-8.5).
            readonly property int shownCount: rep.count + (more.visible ? 1 : 0)
            readonly property int perRow: {
                const most = Math.min(shownCount, Tokens.notificationMaxActions + 1);
                if (most * widest + (most - 1) * spacing <= width)
                    return most;
                // Many of them (More): as many to a row as fit; a single row's few: one under the other.
                return shownCount > most ? Math.max(1, Math.floor((width + spacing) / (widest + spacing))) : 1;
            }
            readonly property real widest: {
                let w = more.visible ? more.implicitWidth : 0;
                for (let i = 0; i < rep.count; i++) {
                    const b = rep.itemAt(i);
                    w = Math.max(w, b ? b.implicitWidth : 0);
                }
                return w;
            }
            readonly property real equalWidth: perRow > 0 ? (width - (perRow - 1) * spacing) / perRow : width

            Repeater {
                id: rep
                onItemAdded: root.controlsChanged()
                onItemRemoved: root.controlsChanged()
                model: root.buttons.slice(0, root.moreOpen ? root.buttons.length : Tokens.notificationMaxActions)

                delegate: Button {
                    required property var modelData
                    width: actions.equalWidth
                    height: Tokens.notificationActionHeight
                    capsule: true
                    text: modelData.text
                    onClicked: root.actionTriggered(modelData.id)
                }
            }

            Button {
                id: more
                visible: !root.moreOpen && root.buttons.length > Tokens.notificationMaxActions
                onVisibleChanged: root.controlsChanged()
                width: actions.equalWidth
                height: Tokens.notificationActionHeight
                capsule: true
                text: qsTr("More")
                onClicked: root.moreOpen = true
            }
        }
    }
}
