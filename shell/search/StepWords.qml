pragma Singleton
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui
import "BuiltinCommands.js" as Builtin
import "../apps/Model.js" as Model // layering-exception: GF-087

// The closed list in words (Steps.js), and the names a sentence can hold: the apps and the pages of Settings. Search's rows, the commands the person keeps and José
// all say a step the same way (ADR-0123 D-2). Nothing here acts.
Singleton {
    id: root

    // What a step does, in the words of its row.
    function describe(step: var): string {
        const app = step.action === "open" ? step.value : step.app;
        const name = step.action === "settings" ? root.pages.find(p => p.id === step.value)?.title ?? step.value : app !== undefined ? Apps.displayName(Apps.lookup(app)) || app : "";
        return Builtin.stepTitle(root.words, step, name);
    }

    // Why the list `steps` cannot run now, "" when it can: all of a list runs, or none of it. `named`: the same steps as they are said, where a window that is not there has no step.
    function obstacle(steps: var, named: var): string {
        const why = Steps.obstacles(steps);
        const at = why.findIndex(w => w !== "");
        return at < 0 ? "" : root.missing[why[at]].arg(root.describe(named[at]));
    }

    readonly property var missing: ({
            app: qsTr("Can’t run: the app is not installed (%1)"),
            window: qsTr("Can’t run: no such window is open (%1)"),
            computer: qsTr("Can’t run on this computer now (%1)")
        })

    // The pages of Grassfield Settings (REQ-SRCH-PRV-d1): every page Settings has on this machine, under its
    // own name and words (Grassfield.Ui SearchIndex, the list and the matcher of Settings' own search). A machine's pointing
    // devices are not known here: both pages are offered, and Settings opens the one it has.
    readonly property var pages: {
        const pages = SearchIndex.available(SearchIndex.pages(), {battery: Battery.present, mouse: true, trackpad: true});
        return pages.concat(SearchIndex.placesOf(pages));
    }

    // The apps as Search finds them: name, generic name, comment and keywords in the shell's language (Apps.localized).
    function apps(): var {
        const out = [];
        for (const e of Apps.listed())
            out.push({id: e.id, name: Apps.displayName(e), genericName: Apps.displayGenericName(e), comment: Apps.displayComment(e),
                keywords: Apps.displayKeywords(e), icon: e.icon, entry: e});
        // Two apps of one name are told apart (Files and Files (GNOME)), as in Apps; nothing is hidden.
        return Model.disambiguate(out);
    }

    readonly property var places: ({
            "left": qsTr("Left"), "right": qsTranslate("StepWords", "Right"), "top": qsTr("Top"), "bottom": qsTr("Bottom"),
            "top-left": qsTr("Top Left"), "top-right": qsTr("Top Right"), "bottom-left": qsTr("Bottom Left"), "bottom-right": qsTr("Bottom Right"),
            "fill": qsTr("Fill"), "center": qsTr("Centre"), "previous": qsTr("Return to Previous Size")
        })

    readonly property var words: ({
            darkAppearance: qsTr("Dark Appearance"), lightAppearance: qsTr("Light Appearance"), autoAppearance: qsTr("Automatic Appearance"),
            volumeSetFmt: qsTr("Set Volume to %1%"), mute: qsTranslate("StepWords", "Mute"), unmute: qsTr("Unmute"),
            play: qsTr("Play"), pause: qsTr("Pause"), nextTrack: qsTr("Next Track"), previousTrack: qsTr("Previous Track"),
            tileFmt: qsTr("Move Window: %1"),
            arrangeFmt: qsTr("Arrange Windows: %1"),
            places: root.places,
            layouts: {
                "left-right": qsTr("Left & Right"), "right-left": qsTr("Right & Left"), "top-bottom": qsTr("Top & Bottom"), "bottom-top": qsTr("Bottom & Top"),
                "quarters": qsTr("Quarters"), "left-quarters": qsTr("Left & Quarters"), "right-quarters": qsTr("Right & Quarters"),
                "top-quarters": qsTr("Top & Quarters"), "bottom-quarters": qsTr("Bottom & Quarters")
            },
            openFmt: qsTr("Open %1", "an app's name"), settingsFmt: qsTr("Open Settings: %1", "a Settings page's name"),
            tileNamedFmt: qsTr("Move %1: %2", "an app's name, then a place on the screen"), minimizeNamedFmt: qsTr("Minimize %1", "an app's name"),
            minimize: qsTr("Minimize Window"),
            calmTurnOn: qsTr("Turn Calm On"), calmTurnOff: qsTr("Turn Calm Off"), calmHour: qsTr("Calm for 1 Hour"), calmTomorrow: qsTr("Calm Until Tomorrow"),
            nightLightTurnOn: qsTr("Turn Night Light On"), nightLightTurnOff: qsTr("Turn Night Light Off"),
            folderFmt: qsTr("Show %1", "a folder, opened in the file manager"),
            folders: {
                home: qsTr("Your Home Folder"), desktop: qsTr("Desktop", "a folder"), documents: qsTr("Documents", "a folder"), downloads: qsTr("Downloads", "a folder"),
                pictures: qsTr("Pictures", "a folder"), music: qsTr("Music", "a folder"), videos: qsTr("Videos", "a folder"), trash: qsTr("Trash", "a folder")
            },
            memoFmt: qsTr("New Memo: “%1”", "%1: its text"),
            captures: {
                screen: qsTr("Capture the Screen…"), window: qsTr("Capture a Window…"), area: qsTr("Capture an Area…"), record: qsTr("Record the Screen…"),
                color: qsTr("Pick Colour"), ruler: qsTr("Ruler"), draw: qsTr("Draw on Screen")
            }
        })
}
