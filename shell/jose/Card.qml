pragma ComponentBehavior: Bound
import qs.notifications
import qs.services
import QtQuick
import Grassfield.Ui
import "../notifications/CountdownsLogic.js" as Hours
import "../platform/Ongoing.js" as Ongoing

// The drawing under the heading of an answer (Known.qml gives it; ADR-0127 D-2, docs/design-system.md section 12.30): things in rows, a timer that runs, the appearance, the weather, a day. Each shows the thing itself, so what changes
// elsewhere changes here.
Rectangle {
    id: root

    property var card: null
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    signal pressed(string id)

    implicitHeight: content.item ? (content.item as Item).implicitHeight : 0
    visible: implicitHeight > 0
    radius: Tokens.radiusGroup
    color: Appearance.chipFill
    border.width: Appearance.increaseContrast ? PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio) : 0
    border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)

    Loader {
        id: content
        width: root.width
        sourceComponent: ({rows: rows, timer: timer, appearance: appearance, scarf: scarf, weather: weather, day: day, message: letter})[root.card?.type ?? ""] ?? null
    }

    // ---- rows ----

    Component {
        id: rows

        Column {
            id: list
            topPadding: Tokens.spacingXs
            bottomPadding: Tokens.spacingXs

            Repeater {
                // By its place: a row that changes is not made again.
                model: (root.card?.rows ?? []).length

                Row_ {
                    required property int index
                    width: root.width
                    first: index === 0
                    entry: root.card?.rows?.[index] ?? null
                }
            }
        }
    }

    // A tile, a name and a detail; at the end, how it went or a button.
    component Row_: Item {
        id: line

        property var entry: null
        property bool first: false
        readonly property string state_: line.entry?.state ?? ""
        readonly property string picture: line.entry?.app ? ThemeIcons.appIcon(Apps.lookup(line.entry.app)?.icon ?? "", "") : ""

        implicitHeight: Math.max(Tokens.joseRowHeight, names.implicitHeight + 2 * Tokens.spacingSm)
        Accessible.role: Accessible.ListItem
        Accessible.name: [line.entry?.title, line.entry?.detail, ended.words].filter(t => t).join(", ")

        Rectangle {
            x: tile.x + tile.width + Tokens.spacingMd
            width: parent.width - x
            height: PixelGrid.hairline(root.pixelRatio)
            visible: !line.first
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        Rectangle {
            id: tile
            x: Tokens.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.joseTileSize
            height: width
            radius: Math.round(width * Tokens.radiusTileRatio)
            color: line.picture !== "" ? "transparent" : Appearance.buttonFill

            Icon {
                anchors.centerIn: parent
                visible: line.picture === ""
                size: Tokens.controlToolIconSize
                name: line.entry?.icon ?? ""
            }

            Image {
                anchors.fill: parent
                visible: line.picture !== ""
                source: line.picture
                sourceSize: Qt.size(Math.round(width * root.pixelRatio), Math.round(height * root.pixelRatio))
                fillMode: Image.PreserveAspectFit
            }
        }

        Column {
            id: names
            x: tile.x + tile.width + Tokens.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - (button.visible ? button.width + Tokens.spacingMd : ended.visible ? ended.width + Tokens.spacingMd : 0) - Tokens.spacingMd

            Words {
                width: parent.width
                text: line.entry?.title ?? ""
                maximumLineCount: 2
                elide: Text.ElideRight
                font.weight: Tokens.typographyTitleWeight
                color: line.state_ === "undone" ? Appearance.colors.textSecondary : Appearance.colors.text
                Accessible.ignored: true
            }

            Words {
                width: parent.width
                visible: text !== ""
                small: true
                quiet: true
                maximumLineCount: 2
                elide: Text.ElideRight
                text: line.entry?.detail ?? ""
                Accessible.ignored: true
            }
        }

        Button {
            id: button
            anchors.right: parent.right
            anchors.rightMargin: Tokens.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            visible: (line.entry?.button ?? null) !== null
            push: true
            text: line.entry?.button?.text ?? ""
            Accessible.description: line.entry?.title ?? ""
            onClicked: root.pressed(line.entry.button.id)
        }

        // How it went: a symbol, and its word for a screen reader. A row that failed says why under its name.
        Icon {
            id: ended
            readonly property string words: ({done: qsTr("Done"), failed: qsTr("Not done"), undone: qsTr("Undone")})[line.state_] ?? ""
            anchors.right: parent.right
            anchors.rightMargin: Tokens.spacingLg
            anchors.verticalCenter: parent.verticalCenter
            visible: !button.visible && name !== ""
            size: Tokens.controlToolIconCompactSize
            name: ({done: "checkmark", failed: "exclamationmark-triangle", undone: "undo"})[line.state_] ?? ""
            color: line.state_ === "done" ? Appearance.colors.accentGlass : Appearance.colors.textSecondary
        }
    }

    // ---- a timer ----

    Component {
        id: timer

        Item {
            id: run

            readonly property var entry: Countdowns.items.find(i => i.id === root.card?.id) ?? null
            property double now: Date.now()
            readonly property bool paused: run.entry !== null && Hours.isPaused(run.entry)
            readonly property real remaining: run.entry === null ? 0 : run.entry.left ?? Math.max(0, run.entry.ends - run.now)

            implicitHeight: digits.implicitHeight + line.height + 3 * Tokens.spacingLg

            Timer {
                interval: 1000 - Date.now() % 1000
                running: run.visible && run.entry !== null && !run.paused
                repeat: true
                triggeredOnStart: true
                onTriggered: run.now = Date.now()
            }

            Column {
                id: digits
                x: Tokens.spacingLg
                y: Tokens.spacingLg

                Heading {
                    role: "large"
                    text: run.entry === null ? qsTr("Over", "a timer that ended or was stopped") : Ongoing.duration(Math.ceil(run.remaining / 1000))
                    font.features: ({tnum: 1})
                    Accessible.role: Accessible.StaticText
                }

                Words {
                    visible: run.entry !== null
                    small: true
                    quiet: true
                    text: run.entry === null ? "" : run.paused ? qsTr("Paused") : qsTr("Until %1", "an hour").arg(Countdowns.hourText(run.entry.ends))
                }
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: Tokens.spacingLg
                anchors.verticalCenter: digits.verticalCenter
                visible: run.entry !== null
                spacing: Tokens.spacingSm

                Button {
                    push: true
                    text: run.paused ? qsTr("Resume") : qsTr("+1 min", "a button: a timer lasts a minute more")
                    onClicked: {
                        if (run.paused)
                            Countdowns.hold(run.entry.id, false);
                        else
                            Countdowns.more(run.entry.id, 60000);
                    }
                }

                Button {
                    push: true
                    text: qsTr("Stop")
                    onClicked: Countdowns.remove(run.entry.id)
                }
            }

            HorizonProgress {
                id: line
                x: Tokens.spacingLg
                y: parent.height - Tokens.spacingLg - height
                width: parent.width - 2 * Tokens.spacingLg
                thickness: Tokens.horizonPagerThickness
                value: run.entry === null ? 1 : 1 - run.remaining / Math.max(1, run.entry.ends - run.entry.started)
                accessibleName: qsTr("Timer")
            }
        }
    }

    // ---- a message, before it is sent ----

    Component {
        id: letter

        Column {
            id: mail
            objectName: "joseLetter"

            readonly property int number: root.card?.id ?? 0
            readonly property var entry: Letter.all[mail.number] ?? null
            readonly property string words: mail.entry?.text ?? ""
            readonly property bool open: mail.entry !== null && Letter.open(mail.number)
            readonly property string phone: mail.entry?.to.phone ?? ""
            readonly property string told: ({sending: qsTr("Sending…"), sent: qsTr("Handed to “%1”, which sends it.").arg(mail.phone), dropped: qsTr("Nothing was sent."),
                unknown: qsTr("“%1” is not connected any more. Nothing was sent.").arg(mail.phone), invalid: qsTr("“%1” cannot send this.").arg(mail.phone),
                failed: qsTr("“%1” did not say that it took it. Look in Messages before you send it again.").arg(mail.phone)})[mail.entry?.phase ?? ""] ?? ""

            topPadding: Tokens.spacingXs
            bottomPadding: Tokens.spacingMd
            spacing: Tokens.spacingSm
            onToldChanged: if (mail.told !== "")
                root.Accessible.announce(mail.told)
            // To somebody, without a word yet: the words are what is missing.
            Component.onCompleted: if (mail.open && mail.words === "")
                field.focusField(Qt.OtherFocusReason)

            Row_ {
                width: root.width
                first: true
                entry: ({app: "org.grassfield.Messages", icon: "message", title: root.card?.name ?? "", detail: root.card?.number ?? ""})
            }

            // Return adds a line, and nothing here sends but the button under it.
            TextArea {
                id: field
                objectName: "joseLetterText"
                x: Tokens.spacingMd
                width: root.width - 2 * Tokens.spacingMd
                visible: mail.open
                textSize: Tokens.joseTextSize
                maximumHeight: Tokens.joseLetterMaxHeight
                placeholderText: qsTr("Your message")
                accessibleName: qsTr("Message to %1", "a person").arg(root.card?.name ?? "")
                text: mail.words
                onTextChanged: if (mail.open && text !== mail.words)
                    Letter.change(mail.number, {text: text})
            }

            Words {
                x: Tokens.spacingLg
                width: root.width - 2 * Tokens.spacingLg
                visible: !mail.open && text !== ""
                text: mail.words
            }

            Item {
                x: Tokens.spacingMd
                width: root.width - 2 * Tokens.spacingMd
                implicitHeight: Math.max(buttons.visible ? buttons.height : 0, how.visible ? how.implicitHeight : 0)

                Words {
                    id: how
                    objectName: "joseLetterTold"
                    x: Tokens.spacingXs
                    width: (buttons.visible ? buttons.x - Tokens.spacingMd : parent.width) - x
                    anchors.verticalCenter: parent.verticalCenter
                    visible: text !== ""
                    small: true
                    quiet: true
                    text: mail.told
                }

                Row {
                    id: buttons
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: mail.open
                    spacing: Tokens.spacingSm

                    Button {
                        objectName: "joseLetterDrop"
                        push: true
                        text: qsTr("Discard")
                        onClicked: Letter.drop(mail.number)
                    }

                    // (Return is for the default button of a surface: nobody sends a message by it)
                    Button {
                        id: go
                        objectName: "joseLetterSend"
                        push: true
                        primary: true
                        enabled: field.text.trim() !== ""
                        text: qsTr("Send")
                        Accessible.description: qsTr("To %1, by “%2”", "a person; the phone that sends the message").arg(root.card?.name ?? "").arg(mail.phone)
                        Keys.onReturnPressed: event => event.accepted = true
                        Keys.onEnterPressed: event => event.accepted = true
                        onClicked: Letter.send(mail.number)
                    }
                }
            }
        }
    }

    // ---- light or dark ----

    Component {
        id: appearance

        Item {
            implicitHeight: choice.implicitHeight + 2 * Tokens.spacingLg

            SegmentedControl {
                id: choice
                x: Tokens.spacingLg
                y: Tokens.spacingLg
                width: parent.width - 2 * Tokens.spacingLg
                fill: true
                accessibleName: qsTr("Appearance")
                model: [{id: "light", text: qsTr("Light")}, {id: "dark", text: qsTr("Dark")}, {id: "auto", text: qsTr("Auto")}]
                value: Settings.appearance
                onPicked: id => Settings.setAppearance(id)
            }
        }
    }

    // ---- her headscarf ----

    Component {
        id: scarf

        Item {
            implicitHeight: who.height + 2 * Tokens.spacingLg

            JosePortrait {
                id: who
                objectName: "joseScarfPortrait"
                x: Tokens.spacingLg
                y: Tokens.spacingLg
                size: Tokens.josePortraitLargeSize
                scarf: Settings.joseScarf
            }

            SwatchRow {
                objectName: "joseScarves"
                anchors.left: who.right
                anchors.leftMargin: Tokens.spacingLg
                anchors.verticalCenter: parent.verticalCenter
                accessibleName: qsTr("Her headscarf")
                exclusive: true
                swatchSize: Tokens.joseScarfSwatchSize
                caption: Scarves.title(Settings.joseScarf)
                model: Scarves.NAMES.map(n => ({id: n, name: Scarves.title(n), color: Scarves.color(n, Tokens), state: n === Settings.joseScarf ? 2 : 0}))
                onChosen: index => Settings.setJoseScarf(Scarves.NAMES[index])
            }
        }
    }

    // ---- the weather ----

    Component {
        id: weather

        Column {
            id: sky

            readonly property var now: root.card?.now ?? null

            padding: Tokens.spacingLg
            spacing: Tokens.spacingLg

            Row {
                visible: sky.now !== null
                spacing: Tokens.spacingMd

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: sky.now?.symbol ?? ""
                    size: Tokens.typographyHeadingLarge
                    followsText: false
                }

                Heading {
                    role: "large"
                    anchors.verticalCenter: parent.verticalCenter
                    text: sky.now?.temp ?? ""
                    Accessible.role: Accessible.StaticText
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter

                    Words {
                        text: root.card?.place ?? ""
                        font.weight: Tokens.typographyTitleWeight
                    }
                    Words {
                        visible: text !== ""
                        small: true
                        quiet: true
                        text: [sky.now?.name, sky.now?.range].filter(t => t).join(", ")
                    }
                }
            }

            Row {
                id: hours
                width: root.width - 2 * sky.padding
                visible: sky.now !== null && (root.card?.hours ?? []).length > 0

                Repeater {
                    model: root.card?.hours ?? []

                    Column {
                        id: hour
                        required property var modelData
                        width: hours.width / Math.max(1, (root.card?.hours ?? []).length)
                        spacing: Tokens.spacingXs

                        Words {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            small: true
                            quiet: true
                            text: hour.modelData.text
                        }
                        Icon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            size: Tokens.controlToolIconSize
                            name: hour.modelData.symbol
                        }
                        Words {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: hour.modelData.temp
                        }
                    }
                }
            }

            Column {
                width: root.width - 2 * sky.padding
                visible: sky.now === null
                spacing: Tokens.spacingMd

                Repeater {
                    model: sky.now === null ? root.card?.days ?? [] : []

                    Item {
                        id: one
                        required property var modelData
                        width: parent.width
                        height: Math.max(name.implicitHeight, glyph.height)

                        Icon {
                            id: glyph
                            anchors.verticalCenter: parent.verticalCenter
                            size: Tokens.controlToolIconSize
                            name: one.modelData.symbol
                        }
                        Words {
                            id: name
                            x: glyph.width + Tokens.spacingMd
                            width: temps.x - x - Tokens.spacingSm
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            font.weight: one.modelData.on ? Tokens.typographyTitleWeight : Tokens.typographyMenuWeight
                            text: qsTr("%1: %2", "a day; its weather").arg(one.modelData.title).arg(one.modelData.name)
                        }
                        Words {
                            id: temps
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            quiet: true
                            text: qsTr("%1 to %2", "the lowest and the highest temperature of a day").arg(one.modelData.low).arg(one.modelData.high)
                        }
                    }
                }
            }
        }
    }

    // ---- a day ----

    Component {
        id: day

        Column {
            id: whole

            readonly property string day: root.card?.day ?? ""
            readonly property var events: Agenda.on(whole.day)
            readonly property var timed: whole.events.filter(e => !e.allDay)
            readonly property var tasks: (whole.day === Tasks.today ? Tasks.pressing : Tasks.on(whole.day)).slice(0, Tokens.joseRows)

            Scene {
                objectName: "joseScene"
                width: root.width
                visible: whole.timed.length > 0
                height: visible ? implicitHeight : 0
                day: whole.day
                events: whole.timed
                corner: root.radius
            }

            Repeater {
                model: whole.events.slice(0, Tokens.joseRows).map(e => ({icon: "calendar", title: Agenda.titleOf(e), detail: [Agenda.hoursText(e), e.place].filter(t => t).join(", "), state: "", button: null}))
                    .concat(whole.tasks.map(t => ({icon: "tasks", title: t.text, detail: Tasks.late(t) ? Tasks.lateText(t) : "", state: "", button: null})))

                Row_ {
                    required property int index
                    required property var modelData
                    width: root.width
                    first: index === 0
                    entry: modelData
                }
            }
        }
    }
}
