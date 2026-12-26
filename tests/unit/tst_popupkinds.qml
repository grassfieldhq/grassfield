import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/services/PopupKinds.js" as PopupKinds

// The popup kinds Popups.open accepts (shell/services/PopupKinds.js): exactly the kinds the Overlay draws, read from its
// Loader's switch the way tests/unit/tst_barbandwiring.qml reads the sources, and Popups.open asks for one. A kind the Overlay
// does not draw would map an empty overlay that takes the keyboard (the retired "about", review of ce69dc6); the refusal
// itself, on the real Popups, is in tests/security/lock_surfaces/shell.qml.
TestCase {
    name: "PopupKinds"

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText.replace(/\/\/.*$/gm, "");
    }

    // ADR-0041 S2 (the opus review of 77a0ceb3, MAJOR-1): only the Grassfield menu and its confirmation open while the UI reads
    // locked only because the security process is down; every other kind keeps the GF-116 refusal.
    function test_onlyTheSessionKindsLockOrEnd() {
        verify(PopupKinds.endsOrLocks("system", {}));
        verify(PopupKinds.endsOrLocks("system", null));
        for (const a of ["logout", "restart", "shutdown"])
            verify(PopupKinds.endsOrLocks("confirm", {action: a}), a);
        for (const a of ["emptytrash", "forcequit", "", "LOGOUT", undefined])
            verify(!PopupKinds.endsOrLocks("confirm", {action: a}), "confirm " + a);
        verify(!PopupKinds.endsOrLocks("confirm", null));
        verify(!PopupKinds.endsOrLocks("confirm", "logout"));
        for (const k of ["app", "controlcenter", "notice", "dock", "tray", "nowplaying", "emoji", "sharePicker", "screenshare", "forcequit", "", "bogus"])
            verify(!PopupKinds.endsOrLocks(k, {action: "logout"}), k);
    }

    function test_unknownKindsAreRefused() {
        verify(!PopupKinds.known("about"));
        verify(!PopupKinds.known(""));
        verify(!PopupKinds.known("Forcequit"));
        verify(!PopupKinds.known(undefined));
        verify(PopupKinds.known("forcequit"));
        verify(PopupKinds.known("appabout"));
    }

    // A quick click on a bar title (press and release on the title) leaves its menu open: the release runs no row, even when
    // the sprouting menu's first row lies under the title (owner report 2026-12-13: About Grassfield opened). Only a release
    // below the bar runs one; Popups.releasePointer asks this with the bar's height.
    function test_aReleaseOnTheBarRunsNoRow() {
        const h = Tokens.menubarHeight;
        verify(!PopupKinds.releaseRunsRow(0, h));
        verify(!PopupKinds.releaseRunsRow(h / 2, h));
        verify(!PopupKinds.releaseRunsRow(h - 0.5, h));
        verify(PopupKinds.releaseRunsRow(h, h));
        verify(PopupKinds.releaseRunsRow(h + 40, h));
        const popups = source("shell/services/Popups.qml");
        verify(/PopupKinds\.releaseRunsRow\(y, Tokens\.menubarHeight\)/.test(popups), "Popups.releasePointer guards the release");
    }

    // R7-FUN-08 / GF-002: the Overlay's keyboard mode and mask do not follow the loaded item, which is null for an instant at
    // each swap of one popup for another; they follow the kind.
    function test_theKeyboardIsHeldThroughASwap() {
        verify(PopupKinds.holdsKeyboard(true, "system", false));
        verify(PopupKinds.holdsKeyboard(true, "app", false), "the swap system -> app keeps the keyboard");
        verify(PopupKinds.holdsKeyboard(true, "appbridge", false));
        verify(!PopupKinds.holdsKeyboard(false, "system", false), "closed");
        verify(!PopupKinds.holdsKeyboard(true, "", false), "no kind");
        verify(!PopupKinds.holdsKeyboard(true, "about", false), "an unknown kind never holds the keyboard");
        verify(!PopupKinds.holdsKeyboard(true, "system", true), "a Loader in error never holds the keyboard");
        verify(!PopupKinds.holdsKeyboard(undefined, "system", false));
    }

    // The Overlay uses it for both the keyboard mode and the input mask (a flapping mask is committed too).
    function test_theOverlayUsesIt() {
        const overlay = source("shell/overlay/Overlay.qml");
        verify(overlay.indexOf("PopupKinds.holdsKeyboard(open, Popups.kind") >= 0);
        verify(/keyboardFocus: engaged &&/.test(overlay), "keyboard mode follows engaged");
        verify(/mask: win\.engaged &&/.test(overlay), "mask follows engaged");
        verify(!/keyboardFocus: hasPopup/.test(overlay), "not the loaded item");
    }

    function test_theListIsTheOverlays() {
        const overlay = source("shell/overlay/Overlay.qml");
        const start = overlay.indexOf("sourceComponent: {");
        verify(start >= 0, "the Overlay's Loader switch");
        const end = overlay.indexOf("return null;", start);
        verify(end > start);
        const drawn = [];
        const pattern = /case "([A-Za-z]+)":/g;
        const body = overlay.slice(start, end);
        for (let m = pattern.exec(body); m !== null; m = pattern.exec(body))
            drawn.push(m[1]);
        drawn.sort();
        compare(drawn, PopupKinds.kinds.slice().sort());
    }

    // ADR-0040 IQ-B1 B (the review of 52b2bec): a notice shows its subject's symbol, the information symbol when the caller
    // gives none; a missing symbol through a string-typed parameter arrives as "undefined" and drew an empty frame.
    // Leaving (docs/design-system.md section 8; lot D): menus, status menus and dialogs fade out over motion.fast in the Overlay,
    // the panels run their own exit, the bar's keyboard mode (nothing drawn) goes at once.
    function test_whatFadesOut() {
        for (const k of ["system", "app", "appfile", "appwindow", "appbridge", "tray", "volume", "network", "battery", "screenshare",
                "input", "dock", "dockstack", "tiling", "tilingSuggest", "forcequit", "confirm", "appabout", "notice", "sharePicker", "shortcuts", "power"])
            verify(PopupKinds.fadesOut(k), k + " fades out");
        for (const k of PopupKinds.panels)
            verify(!PopupKinds.fadesOut(k), k + ": its own exit");
        verify(!PopupKinds.fadesOut("barnav"), "nothing drawn, nothing to fade");
        verify(!PopupKinds.fadesOut("") && !PopupKinds.fadesOut("about"), "no kind, an unknown kind");
        // Every kind the Overlay draws leaves one way or the other.
        for (const k of PopupKinds.kinds)
            verify(PopupKinds.fadesOut(k) || PopupKinds.panels.indexOf(k) >= 0 || k === "barnav", k);
    }

    // Entering (owner decision Q-54): menus, status menus, the Dock's menus and folder panels and the tiling popovers sprout from
    // their source in the Overlay; the panels run their own entrance, the dialogs an alert's, the bar's keyboard mode draws nothing.
    function test_whatSprouts() {
        for (const k of ["system", "app", "appfile", "appwindow", "appbridge", "tray", "volume", "network", "battery", "screenshare",
                "input", "dock", "dockstack", "tiling", "tilingSuggest", "nowplaying", "worldclock"])
            verify(PopupKinds.sprouts(k), k + " sprouts");
        for (const k of ["controlcenter", "ongoing", "emoji"].concat(PopupKinds.dialogs, ["barnav", "", "about"]))
            verify(!PopupKinds.sprouts(k), k + ": not the Overlay's sprout");
        // Now Playing's own motion has no entrance: the sprout is its way in, its PanelMotion its way out.
        verify(/enter: "none"/.test(source("shell/overlay/NowPlayingPopover.qml")));
    }

    // The Overlay grows a popup from the payload's source with Grassfield.Ui's SproutScale, its blur region follows the drawn
    // box, and the places that open a popup from something visible pass that thing's rectangle (Q-54).
    function test_popupsSproutFromTheirSource() {
        const overlay = source("shell/overlay/Overlay.qml");
        verify(/const s = Popups\.data\.source;/.test(overlay), "the payload's source");
        verify(/transform: SproutScale \{\s*id: sprout/.test(overlay), "the shared transform");
        verify(/opacity: \(item\b.*\? 1 : 0\) \* win\.menuFade \* sprout\.ink/.test(overlay), "its ink");
        verify(/x: holder\.drawn\.x/.test(overlay) && /SproutPath\.drawnRect\(/.test(overlay), "the blur follows the drawn box");
        verify(/if \(win\.open && !holder\.swapping && PopupKinds\.sprouts\(Popups\.kind\)\)\s*sprout\.play\(\);/.test(overlay), "only a popup that opens on a closed overlay sprouts");
        const bar = source("shell/menubar/MenuBar.qml");
        verify(/Popups\.toggle\(kind, [^\n]*source: win\.sourceOf\(button\)/.test(bar), "the bar's menus from their title");
        verify((bar.match(/source: win\.sourceOf\(button\)/g) || []).length >= 4, "the app's own menus, the overflow and the status items too");
        const dock = source("shell/dock/Dock.qml");
        verify(/Popups\.toggle\("dockstack", [^\n]*source: win\.tileSource\(index\)/.test(dock), "a Dock folder's panel from its tile");
        verify((dock.match(/source: win\.tileSource\(index\)/g) || []).length >= 4, "the Dock's menus from their tile");
        verify(/source: anchor\.light/.test(source("shell/services/TilingHover.qml")), "the tiling popover from the zoom light");
    }

    // The panels are the Overlay's: each one it holds by its PanelMotion is in PopupKinds.panels, and the other way round.
    function test_thePanelsAreTheOverlays() {
        const overlay = source("shell/overlay/Overlay.qml");
        const line = overlay.slice(overlay.indexOf("readonly property PanelMotion panelMotion:"), overlay.indexOf("\n", overlay.indexOf("readonly property PanelMotion panelMotion:")));
        const types = {controlcenter: "QuickSettings", nowplaying: "NowPlayingPopover", worldclock: "WorldClockPopover", ongoing: "OngoingPopover", emoji: "EmojiPanel"};
        compare(PopupKinds.panels.slice().sort(), Object.keys(types).sort());
        for (const k of PopupKinds.panels)
            verify(line.indexOf("(holder.item as " + types[k] + ")?.panelMotion") > 0, k);
    }

    function test_aNoticeWithoutASymbolShowsInfo() {
        compare(PopupKinds.noticeSymbol("moon"), "moon");
        compare(PopupKinds.noticeSymbol(undefined), "info");
        compare(PopupKinds.noticeSymbol("undefined"), "info");
        compare(PopupKinds.noticeSymbol(""), "info");
        compare(PopupKinds.noticeSymbol(null), "info");
        const popups = source("shell/services/Popups.qml");
        verify(/function notice\(title: string, message: string, symbol\): void \{\s*openCentered\("notice", \{title: title, message: message, symbol: PopupKinds\.noticeSymbol\(symbol\)\}\);/.test(popups),
               "Popups.notice passes its untyped symbol through PopupKinds.noticeSymbol");
    }

    function test_openAsksForAKnownKind() {
        const popups = source("shell/services/Popups.qml");
        verify(popups.indexOf("if (!PopupKinds.known(popupKind)) {") > popups.indexOf("function open(popupKind"), "Popups.open checks the kind");
    }

    // ADR-0040 ID-21: Log Out, Restart and Shut Down count down and proceed by themselves; Force Quit and Empty Trash never act
    // without a click.
    function test_onlyTheSessionsEndCountsDown() {
        verify(PopupKinds.countsDown("logout"));
        verify(PopupKinds.countsDown("restart"));
        verify(PopupKinds.countsDown("shutdown"));
        verify(!PopupKinds.countsDown("forcequit"));
        verify(!PopupKinds.countsDown("emptytrash"));
        verify(!PopupKinds.countsDown(""));
        verify(!PopupKinds.countsDown(undefined));
    }

    function test_theCountdownSentence() {
        compare(PopupKinds.countdownMessage("restart", 60), "If you do nothing, the computer will restart automatically in 60 seconds.");
        compare(PopupKinds.countdownMessage("shutdown", 2), "If you do nothing, the computer will shut down automatically in 2 seconds.");
        compare(PopupKinds.countdownMessage("logout", 1), "If you do nothing, you will be logged out automatically in 1 second.");
        compare(PopupKinds.countdownMessage("restart", 1), "If you do nothing, the computer will restart automatically in 1 second.");
        compare(PopupKinds.countdownMessage("shutdown", 1), "If you do nothing, the computer will shut down automatically in 1 second.");
        compare(PopupKinds.countdownMessage("forcequit", 60), "");
        for (const action of PopupKinds.countdowns)
            verify(PopupKinds.countdownMessage(action, Tokens.sessionExitCountdownSeconds).indexOf(" " + Tokens.sessionExitCountdownSeconds + " seconds.") > 0, action);
    }

    // The confirmation (it needs Quickshell, so it is read from its source): the countdown is its message for those actions, it
    // starts again for each confirmation and confirms at zero; the System menu and Search give those actions no message of their
    // own (the countdown replaces it).
    function test_theConfirmationCountsDown() {
        const dialog = source("shell/overlay/ConfirmDialog.qml");
        verify(/message: countsDown \? PopupKinds\.countdownMessage\(info\.action, secondsLeft\)/.test(dialog), "the message is the countdown");
        verify(/readonly property bool countsDown: PopupKinds\.countsDown\(info\.action\)/.test(dialog));
        verify(/property int secondsLeft: Tokens\.sessionExitCountdownSeconds/.test(dialog));
        verify(/onInfoChanged: secondsLeft = Tokens\.sessionExitCountdownSeconds/.test(dialog), "each confirmation starts its own count");
        verify(/running: root\.countsDown && root\.secondsLeft > 0 && Popups\.kind === "confirm"/.test(dialog),
               "never counts on while it fades out after Cancel (Popups.leavingKind keeps it drawn)");
        verify(/root\.secondsLeft--;\s*if \(root\.secondsLeft <= 0\)\s*root\.confirm\(\);/.test(dialog), "zero confirms");
        for (const path of ["shell/overlay/SystemMenu.qml", "shell/search/Search.qml"]) {
            const calls = source(path).match(/Popups\.confirm\([^;]*?"(logout|restart|shutdown)", \{\}/g) || [];
            compare(calls.length, 3, path + ": Restart, Shut Down and Log Out");
            for (const call of calls)
                verify(/^Popups\.confirm\(qs(?:Tr|Translate)\((?:"(?:SystemMenu|Search)", )?"[^"]*"\)(\.arg\([A-Za-z.]*\))?, "", qs(?:Tr|Translate)\(/.test(call), call);
        }
    }

    // A4-01: a pointer at rest on a title never takes the menu back from Left and Right; one that moves switches menus.
    function test_onlyAPointerThatMovedSwitchesMenus() {
        verify(!PopupKinds.pointerMoved({x: 100, y: 12}, 100, 12, true), "reported again where it was");
        verify(!PopupKinds.pointerMoved({x: 100, y: 12}, 100.4, 12, false));
        verify(PopupKinds.pointerMoved({x: 100, y: 12}, 101, 12, false));
        verify(PopupKinds.pointerMoved({x: 100, y: 12}, 100, 14, false));
        // The first report on a surface that just mapped: a motion only when the pointer opened the popup.
        verify(!PopupKinds.pointerMoved(null, 100, 12, false));
        verify(PopupKinds.pointerMoved(null, 100, 12, true));
        const overlay = source("shell/overlay/Overlay.qml");
        verify(/pointerMoved\(win\.lastPointer, at\.x, at\.y, Popups\.openedByPointer\)/.test(overlay));
        verify(/if \(win\.open && moved\)\s*strip\.pointerAt\(at\.x, at\.y\);/.test(overlay), "the strip hears of a motion only");
        compare((overlay.match(/bar\.trackAt\(/g) || []).length, 1, "and nothing else tracks the bar's titles");
    }

    // A3-07: a centred sheet stays under the menu bar on the smallest screens, and its list gives way when there is no room.
    function test_aCentredPopupStaysUnderTheMenuBar() {
        const top = (output, popup) => PopupKinds.centredTop({output: output, popup: popup, raise: Tokens.panelDialogRaise, bar: Tokens.menubarHeight, margin: Tokens.panelPopupMargin});
        compare(top(720, 576), Tokens.menubarHeight + Tokens.panelPopupMargin, "a 14-inch panel at 1.5");
        verify(top(1080, 300) > 200, "a small alert keeps its place");
        verify(top(1080, 300) < (1080 - 300) / 2, "raised a little");
        const room = output => PopupKinds.listRoom({wanted: Tokens.panelShortcutsListHeight, least: 96, output: output, bar: Tokens.menubarHeight, margin: Tokens.panelPopupMargin, chrome: 216});
        compare(room(1080), Tokens.panelShortcutsListHeight);
        for (const output of [600, 640, 720, 768])
            verify(room(output) + 216 + Tokens.menubarHeight + 2 * Tokens.panelPopupMargin <= output, "fits in " + output);
        compare(room(200), 96);
    }

    // A1-26: Return does what waiting does; an action that never happens by itself keeps Cancel as its default.
    function test_theCountdownsActionIsTheDefault() {
        const dialog = source("shell/overlay/ConfirmDialog.qml");
        verify(/readonly property bool cancelFirst: info\.destructive === true && !countsDown/.test(dialog));
        compare((dialog.match(/focus: root\.cancelFirst/g) || []).length, 1);
        compare((dialog.match(/focus: !root\.cancelFirst/g) || []).length, 1);
        compare((dialog.match(/primary: !root\.cancelFirst/g) || []).length, 1);
    }

    // A panel that opens at the pointer stays clear of the menu bar on a laptop's screen (audit A4-27: 1280 x 720, the emoji panel 380
    // tall over a pointer in the middle stood at 17, over the bar).
    function test_aPanelAtThePointerStaysUnderTheBar() {
        const top = (wanted, free, output) => PopupKinds.keptTop({wanted: wanted, output: output ?? 720, popup: 380, free: free, bar: 24, margin: 6});
        compare(top(16, true), 30);
        compare(top(200, true), 200);
        compare(top(500, true), 334, "its foot above the bottom edge");
        compare(top(24, false), 24, "a menu of the bar hangs right under it");
        compare(top(-10, false), 0);
        compare(top(300, true, 390), 30, "an output lower than the panel: the bar stays free");
    }
}
