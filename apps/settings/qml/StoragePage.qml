pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "General.js" as General

// General > Storage (docs/audits/settings-parity-2026-10-26.md § Storage): the start-up
// volume ("X of Y used", a bar of what uses it, a legend, All Volumes…), then one row per category with its size. Read-only:
// the volume from QStorageInfo, the installed packages from `pacman -Qi`, the user's folders from `du` (both read-only queries
// of systemguard.cpp, in the background for up to settings.storageCountMs); "Other" is the rest of what is used. A folder's row opens
// it in Files, and the Trash's has Empty… (asked first, Main.qml: emptyTrash). Not built (docs/specs/settings.md): Recommendations.
SettingsPage {
    id: root

    required property var backend
    required property var system

    // All Volumes…: Main.qml opens VolumesSheet; Empty…: Main.qml asks first, then calls emptyTrash.
    signal allVolumesRequested
    signal emptyTrashRequested

    title: qsTr("Storage")

    property var volume: root.backend ? General.startupVolume(root.backend.volumes()) : null
    readonly property var folders: root.backend.userFolders ?? ({})
    property bool emptying: false
    property var folderBytes: ({})
    property real packageBytes: 0
    // The counts still running (du, pacman).
    property int counting: 2

    readonly property var categories: root.backend ? General.categories(root.volume, root.folderBytes, root.packageBytes, root.backend.homeDir, root.folders)
        .filter(c => c.bytes > 0) : []

    // Decimal units, as disks are labelled ("210.39 GB").
    function sizeText(bytes: real): string {
        return Qt.locale().formattedDataSize(bytes, 2, Locale.DataSizeSIFormat);
    }

    function label(id: string): string {
        switch (id) {
        case "applications":
            return qsTr("Installed Software");
        case "documents":
            return qsTr("Documents");
        case "downloads":
            return qsTr("Downloads");
        case "desktop":
            return qsTr("Desktop");
        case "pictures":
            return qsTr("Pictures");
        case "music":
            return qsTr("Music");
        case "videos":
            return qsTr("Videos");
        case "trash":
            return qsTr("Trash");
        }
        return qsTr("Other");
    }

    function glyph(id: string): string {
        return ({applications: "apps", documents: "document", downloads: "download", desktop: "display", pictures: "wallpaper",
                music: "now-playing", videos: "media-play", trash: "trash"})[id] || "drive";
    }

    // The category's colour, the same in the bar and the legend, from the brand palette (docs/design-system.md section 2.1: Ocre,
    // Lac, Sauge, Ardoise, Terre, Or, Vert Grassfield; Lichen for the rest). The legend names each one, so the colour is never the
    // only sign (R-8.4); the rows carry the category's symbol alone, monochrome (UI audit of 2026-12-09, 5.10).
    function tile(id: string): string {
        return ({applications: "ochre", documents: "lake", downloads: "sage", desktop: "slate", pictures: "terre", music: "gold",
                videos: "green"})[id] || "lichen";
    }

    // "used": what is used while the counts run.
    function tileColor(id: string): color {
        return id === "used" ? Appearance.withAlpha(Appearance.colors.text, 2 * Tokens.settingsStorageFreeOpacity) : Tokens.colorBrand[root.tile(id)];
    }

    // Only a folder and the Trash open; the packages and the rest have no place of their own.
    function open(category: var): void {
        root.system.launch("open a folder", General.openFolderArgv(category));
    }

    function emptyTrash(): void {
        root.emptying = root.system.act("empty the Trash", General.EMPTY_TRASH_ARGV, "storage.act");
    }

    // Shared: the page shown again while the counts run gets their answers instead of starting them again (Backend.query).
    Component.onCompleted: {
        root.backend.query(General.duArgv(root.backend.homeDir, root.folders), "storage.du", Tokens.settingsStorageCountMs, true);
        // The Backend adds the sizes up itself (installedSize: the page gets a number, not pacman's megabyte of text); a
        // backend without it (a test's) answers pacman's text.
        if (typeof root.backend.installedSize === "function")
            root.backend.installedSize("storage.packages", Tokens.settingsStorageCountMs);
        else
            root.backend.query(["pacman", "-Qi"], "storage.packages", Tokens.settingsStorageCountMs, true);
    }

    Connections {
        target: root.backend

        // du exits non-zero when it cannot read a folder of the home: what it counted still holds.
        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "storage.du") {
                root.folderBytes = General.parseDu(output);
                root.counting = Math.max(0, root.counting - 1);
            } else if (tag === "storage.act") {
                // What the Trash gave back shows at once: the folders are counted again, behind the sizes shown.
                root.emptying = false;
                root.volume = General.startupVolume(root.backend.volumes());
                root.backend.query(General.duArgv(root.backend.homeDir, root.folders), "storage.du", Tokens.settingsStorageCountMs, true);
            } else if (tag === "storage.packages") {
                root.packageBytes = General.packagesBytes(output);
                root.counting = Math.max(0, root.counting - 1);
            }
        }
    }

    SettingsGroup {
        visible: root.volume !== null

        Item {
            id: card
            width: parent.width
            // A legend of many categories wraps: the card grows by its extra lines.
            height: Math.max(Tokens.settingsStorageCardHeight + card.drop, Math.ceil(legend.y + legend.height + Tokens.settingsStorageCardHeight
                - Tokens.settingsStorageLegendBaseline - legendMetrics.descent))
            // The name and what is used side by side when both fit before the button; else what is used has the line under the name,
            // and the rest of the card goes down by it (R-8.5: neither is cut; audit 2, A2a-38).
            readonly property bool stacked: nameMetrics.advanceWidth + Tokens.spacingLg + usedText.implicitWidth > allVolumes.x - Tokens.spacingSm - Tokens.settingsRowInset
            readonly property real drop: card.stacked ? Tokens.typographyBodyLineHeight : 0

            TextMetrics {
                id: nameMetrics
                font: name.font
                text: name.text
            }
            readonly property real used: root.volume ? Math.max(0, root.volume.total - root.volume.available) : 0
            // While the counts run, one segment for what is used ("Calculating…").
            readonly property var parts: root.counting > 0 ? [{id: "used", bytes: card.used}] : root.categories
            readonly property var widths: General.barWidths(card.parts.map(p => p.bytes).concat([root.volume ? root.volume.available : 0]),
                bar.width, Tokens.settingsStorageSegmentGap, Tokens.settingsStorageSegmentMin)

            Accessible.role: Accessible.StaticText
            Accessible.name: name.text + ", " + usedText.text

            ElidedText {
                id: name
                textFormat: Text.PlainText
                x: Tokens.settingsRowInset
                y: Tokens.settingsStorageNameBaseline - baselineOffset
                width: Math.min(implicitWidth, (card.stacked ? allVolumes.x - Tokens.spacingSm : usedText.x - Tokens.spacingLg) - x)
                text: root.volume && root.volume.name !== "" ? root.volume.name : qsTr("Startup Disk")
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }
            Text {
                id: usedText
                textFormat: Text.PlainText
                x: card.stacked ? Tokens.settingsRowInset : allVolumes.x - Tokens.spacingSm - width
                y: Tokens.settingsStorageNameBaseline + card.drop - baselineOffset
                text: qsTr("%1 of %2 used").arg(root.sizeText(card.used)).arg(root.sizeText(root.volume ? root.volume.total : 0))
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }
            Button {
                id: allVolumes
                x: parent.width - Tokens.settingsRowInset - width
                y: Tokens.settingsStorageButtonTop
                push: true
                text: qsTr("All Volumes…")
                onClicked: root.allVolumesRequested()
            }

            // The bar: the categories, then the free space with its size.
            Rectangle {
                id: bar
                x: Tokens.settingsRowInset
                y: Tokens.settingsStorageBarTop + card.drop
                width: parent.width - 2 * Tokens.settingsRowInset
                height: Tokens.settingsStorageBarHeight
                radius: Tokens.settingsStorageBarRadius
                // The gaps between the segments.
                color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
                clip: true
                layer.enabled: true

                Row {
                    spacing: Tokens.settingsStorageSegmentGap

                    Repeater {
                        model: card.parts

                        Rectangle {
                            required property var modelData
                            required property int index
                            width: card.widths[index] ?? 0
                            height: bar.height
                            color: root.tileColor(modelData.id)
                        }
                    }
                    Rectangle {
                        id: free
                        width: card.widths[card.parts.length] ?? 0
                        height: bar.height
                        color: Appearance.colors.storageFree

                        Text {
                            textFormat: Text.PlainText
                            anchors.centerIn: parent
                            visible: implicitWidth + 2 * Tokens.spacingSm <= parent.width
                            text: root.sizeText(root.volume ? root.volume.available : 0)
                            color: Appearance.colors.text
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyCaptionSize
                        }
                    }
                }
            }

            // The legend: a dot and a name per category in the bar.
            Flow {
                id: legend
                x: Tokens.settingsRowInset
                y: Tokens.settingsStorageLegendBaseline + card.drop - legendMetrics.ascent
                width: bar.width
                spacing: Tokens.settingsStorageLegendItemGap

                FontMetrics {
                    id: legendMetrics
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.settingsStorageLegendSize
                }

                Text {
                    textFormat: Text.PlainText
                    visible: root.counting > 0
                    text: qsTr("Calculating…")
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.settingsStorageLegendSize
                }
                Repeater {
                    model: root.counting > 0 ? [] : root.categories

                    Row {
                        id: entry
                        required property var modelData
                        spacing: Tokens.settingsStorageLegendDotGap

                        Rectangle {
                            y: Math.round((legendLabel.height - height) / 2)
                            width: Tokens.settingsStorageLegendDot
                            height: width
                            radius: width / 2
                            color: root.tileColor(entry.modelData.id)
                        }
                        Text {
                            id: legendLabel
                            textFormat: Text.PlainText
                            text: root.label(entry.modelData.id)
                            color: Appearance.windowSecondary
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.settingsStorageLegendSize
                        }
                    }
                }
            }
        }
    }

    // One row per category, largest first ("Other" last).
    SettingsGroup {
        visible: root.volume !== null && root.counting === 0

        Repeater {
            model: root.categories

            SettingsRow {
                id: categoryRow
                required property var modelData
                title: root.label(categoryRow.modelData.id)
                symbol: root.glyph(categoryRow.modelData.id)
                valueText: root.sizeText(categoryRow.modelData.bytes)
                navigation: categoryRow.modelData.path !== undefined
                onClicked: root.open(categoryRow.modelData)

                Button {
                    visible: categoryRow.modelData.id === "trash"
                    push: true
                    enabled: !root.emptying
                    text: qsTr("Empty…")
                    Accessible.name: qsTr("Empty the Trash…")
                    onClicked: root.emptyTrashRequested()
                }
            }
        }
    }

    ErrorNote {
        system: root.system
        tag: "storage.act"
    }

    // A backup of one's documents (audit 2, A11-41): Grassfield has none of its own and says so, with the way to an app made for it. Back
    // to the page with the app installed, the button opens it.
    SettingsGroup {
        id: backup
        property bool installed: root.backend?.hasCommand("deja-dup") ?? false
        caption: qsTr("Backup")

        SettingsRow {
            place: "backup"
            title: qsTr("A copy of your documents")
            subtitle: backup.installed ? qsTr("Déjà Dup keeps it: open it to see when the last copy was made, or to get a file back.")
                : qsTr("Nothing copies your documents elsewhere by itself: system snapshots keep the system only. Déjà Dup, a free app, can do it each day or each week, onto a disk you plug in or another computer.")

            Button {
                push: true
                text: backup.installed ? qsTr("Open") : qsTr("See in the Store")
                Accessible.name: backup.installed ? qsTr("Open Déjà Dup") : qsTr("See Déjà Dup in the Store")
                onClicked: root.system.launch("open the backup app", backup.installed ? General.BACKUP_ARGV : General.BACKUP_STORE_ARGV)
            }
        }
    }

    ActiveAgain {
        onReturned: backup.installed = root.backend.hasCommand("deja-dup")
    }

    DevNote {
        system: root.system
    }
}
