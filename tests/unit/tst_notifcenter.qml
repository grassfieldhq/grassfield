import QtQuick
import QtTest
import "../../shell/notifications/CenterLogic.js" as CenterLogic

// Focus choice after a card leaves the displayed rows, hover counting and the head's Tab stops of Le Fil / The Feed
// (shell/notifications/CenterLogic.js).
TestCase {
    name: "FeedLogic"

    // Displayed rows from "app:key" words.
    function rows(spec) {
        return spec.split(" ").filter(w => w !== "").map(w => ({appName: w.split(":")[0], key: w.split(":")[1]}));
    }

    // The card `key` was displayed in `before` and is no longer displayed in `after`: where the focus goes (CenterLogic.focusAfterGone,
    // fed the way the list feeds it: the card's group and rank, the old keys, the rows now).
    function gone(before, after, key) {
        const old = rows(before);
        const at = old.findIndex(r => r.key === key);
        let rank = 0;
        for (let i = 0; i < at; i++) {
            if (old[i].appName === old[at].appName)
                rank++;
        }
        return CenterLogic.focusAfterGone({key: key, app: old[at].appName, rank: rank}, old.map(r => r.key), rows(after));
    }

    // Clear of a collapsed group's card: the card revealed into its slot, not another group's.
    function test_collapsedGroupRevealedCardTakesFocus() {
        compare(gone("mail:m1 mail:m2 mail:m3 cal:c1", "mail:m1 mail:m2 mail:m4 cal:c1", "m3"), "m4");
        compare(gone("mail:m1 mail:m2 mail:m4 cal:c1", "mail:m1 mail:m2 mail:m5 cal:c1", "m4"), "m5");
    }

    // Nothing left to reveal: the group's new last card.
    function test_lastCardOfGroupFocusesTheGroupsNewLastCard() {
        compare(gone("mail:m1 mail:m2 mail:m3 cal:c1", "mail:m1 mail:m2 cal:c1", "m3"), "m2");
        compare(gone("mail:m1 mail:m2 mail:m3 cal:c1 chat:h1", "mail:m1 mail:m2 cal:c1 chat:h1", "m3"), "m2");
    }

    // Middle of a group: the card that moved up takes the slot.
    function test_middleCardOfGroupFocusesTheNextOfTheGroup() {
        compare(gone("mail:m1 mail:m2 mail:m3 cal:c1", "mail:m1 mail:m3 cal:c1", "m2"), "m3");
        compare(gone("mail:m1 mail:m2 mail:m3 cal:c1", "mail:m2 mail:m3 cal:c1", "m1"), "m2");
    }

    // A group's only card (or a whole group): the next group's first card, else the previous.
    function test_goneGroupFocusesNextThenPrevious() {
        compare(gone("mail:m1 chat:h1 cal:c1 cal:c2", "mail:m1 cal:c1 cal:c2", "h1"), "c1");
        compare(gone("mail:m1 mail:m2 cal:c1", "mail:m1 mail:m2", "c1"), "m2");
        compare(gone("mail:m1 mail:m2 cal:c1 cal:c2", "cal:c1 cal:c2", "m2"), "c1");
        compare(gone("mail:m1 cal:c1 cal:c2", "mail:m1 cal:c2", "c1"), "c2");
        compare(gone("mail:m1 cal:c1", "mail:m1", "c1"), "m1");
    }

    function test_nothingLeftFocusesNothing() {
        compare(gone("mail:m1", "", "m1"), "");
    }

    // The focused card left the displayed rows by an arrival.
    function test_goneArrivalPushedTheThirdCardOut() {
        // mail m3 m2 m1 collapsed (3 shown), a new mail m4 arrives: m1 is pushed out; the card in its slot (rank 2) is m2
        compare(gone("mail:m3 mail:m2 mail:m1 cal:c1", "mail:m4 mail:m3 mail:m2 cal:c1", "m1"), "m2");
        // the group moved to the top: same rank, not the same absolute slot
        compare(gone("cal:c1 mail:m3 mail:m2 mail:m1", "mail:m4 mail:m3 mail:m2 cal:c1", "m1"), "m2");
    }

    function test_goneShowLessOnTheFifthCardFocusesTheLastDisplayed() {
        const before = "mail:m6 mail:m5 mail:m4 mail:m3 mail:m2 mail:m1 cal:c1";
        const after = "mail:m6 mail:m5 mail:m4 cal:c1";
        compare(gone(before, after, "m2"), "m4");
        compare(gone(before, after, "m1"), "m4");
    }

    // Several changes in one turn: only the settled rows before and the rows now count, nothing is read from in between.
    function test_goneAfterTwoChangesInOneTurn() {
        // two arrivals: the 3rd card is pushed to the 5th place and out; the card in its slot is the 3rd now
        compare(gone("mail:m3 mail:m2 mail:m1 cal:c1", "mail:m5 mail:m4 mail:m3 cal:c1", "m1"), "m3");
        // the focused card and its neighbour closed together: the group's slot is clamped to its last card
        compare(gone("mail:m4 mail:m3 mail:m2 cal:c1", "mail:m4 cal:c1", "m2"), "m4");
        // the focused card's whole group went with an arrival of another app
        compare(gone("mail:m2 mail:m1 cal:c1", "chat:h1 cal:c1", "m2"), "c1");
    }

    // The card was never in the settled rows (focused and removed within one turn): a card that exists, else nothing.
    function test_goneUnknownCardFocusesTheFirstRow() {
        compare(CenterLogic.focusAfterGone({key: "zz", app: "mail", rank: 0}, [], rows("cal:c1 cal:c2")), "c1");
        compare(CenterLogic.focusAfterGone({key: "zz", app: "mail", rank: 0}, [], []), "");
    }

    // The x sticks out of the card: the pointer can enter it before it leaves the card, or after; the group stays hot.
    function test_hoverCountsKeepTheGroupWhileAnyPartIsHovered() {
        let c = {};
        c = CenterLogic.hoverStep(c, "mail", true);   // card
        verify(CenterLogic.isHovered(c, "mail"));
        c = CenterLogic.hoverStep(c, "mail", true);   // x entered first or second: both orders
        c = CenterLogic.hoverStep(c, "mail", false);  // card left
        verify(CenterLogic.isHovered(c, "mail"));
        c = CenterLogic.hoverStep(c, "mail", false);  // x left
        verify(!CenterLogic.isHovered(c, "mail"));
        // An app named like a member of Object.prototype counts like any other.
        ["constructor", "__proto__"].forEach(app => {
            let d = {};
            verify(!CenterLogic.isHovered(d, app));
            d = CenterLogic.hoverStep(d, app, true);
            verify(CenterLogic.isHovered(d, app));
            d = CenterLogic.hoverStep(d, app, false);
            verify(!CenterLogic.isHovered(d, app));
        });
    }

    function test_hoverCountsAreNeverNegativeAndIndependentPerApp() {
        let c = CenterLogic.hoverStep({}, "mail", false);
        compare(c.mail, 0);
        c = CenterLogic.hoverStep(c, "cal", true);
        verify(!CenterLogic.isHovered(c, "mail"));
        verify(CenterLogic.isHovered(c, "cal"));
        const frozen = {mail: 1};
        CenterLogic.hoverStep(frozen, "mail", true);
        compare(frozen.mail, 1);
    }

    // The widget gallery keeps clear of the Dock on every edge (capture defect 1: it covered the left of a bottom Dock).
    readonly property var galleryTokens: ({menubar: 24, inset: 16, insetLeft: 41, width: 360, maxHeight: 720, fraction: 0.62})

    function test_galleryClearsABottomDock() {
        const r = CenterLogic.galleryRect(1920, 1080, galleryTokens, {left: 0, right: 0, bottom: 80});
        compare(r.x, 41);
        compare(r.width, 360);
        verify(r.y + r.height + 80 <= 1080, "the panel ends above the Dock");
        compare(r.y + r.height, 1080 - 16 - 80);
        verify(r.y >= 24, "and stays under the menu bar");
    }

    function test_galleryClearsASideDockAndIgnoresAnAbsentOne() {
        const left = CenterLogic.galleryRect(1920, 1080, galleryTokens, {left: 80, right: 0, bottom: 0});
        compare(left.x, 41 + 80);
        compare(left.y + left.height, 1080 - 16);
        const none = CenterLogic.galleryRect(1920, 1080, galleryTokens, {left: 0, right: 0, bottom: 0});
        compare(none.x, 41);
        compare(none.height, Math.min(720, (1080 - 24) * 0.62));
        const right = CenterLogic.galleryRect(1920, 1080, galleryTokens, {left: 0, right: 80, bottom: 0});
        compare(right.x, 41);
    }

    function test_galleryNeverGoesNegativeOnATinyOutput() {
        const r = CenterLogic.galleryRect(300, 90, galleryTokens, {left: 0, right: 0, bottom: 80});
        compare(r.height, 0);
    }

    // The Feed's head is the first Tab stops (ADR-0039 step 7; docs/design-system.md 12.11): Calm's switch, then Clear All
    // while it shows, then the cards (lot 6 redrew the head: the title row's Clear All was the only stop before).
    function test_theHeadsStopsComeBeforeTheCards() {
        compare(CenterLogic.headStep("close", true, true, true), "calm", "Tab from the close disc: Calm");
        compare(CenterLogic.headStep("panel", true, true, true), "calm", "the first Tab: Calm");
        compare(CenterLogic.headStep("calm", true, true, true), "clear", "Tab from Calm: Clear All");
        compare(CenterLogic.headStep("clear", true, true, true), "firstCard", "Tab from Clear All: the top card");
        compare(CenterLogic.headStep("clear", false, true, true), "calm", "Shift+Tab from Clear All: Calm");
        compare(["clear", "day", "timers"].map(at => CenterLogic.headStep(at, true, true, true, false, true, true)), ["day", "timers", "firstCard"], "Tab through the day's card and the timers'");
        compare(["cardsStart", "timers", "day"].map(at => CenterLogic.headStep(at, false, true, true, false, true, true)), ["timers", "day", "clear"], "Shift+Tab through them");
        compare(CenterLogic.headStep("clear", true, true, true, false, true, false), "timers", "no day to tell: the timers");
        compare(CenterLogic.headStep("calm", false, true, true), "close", "Shift+Tab from Calm: the close disc");
        compare(CenterLogic.headStep("cardsStart", false, true, true), "clear", "Shift+Tab out of the top card: Clear All");
        compare(CenterLogic.headStep("cardsEnd", true, true, true), "edit", "Tab out of the last card: the edit button");
        compare(CenterLogic.headStep("panel", false, true, true), "close", "the first Shift+Tab: the last control");
        compare(CenterLogic.headStep("close", false, true, true), "", "Shift+Tab from the close disc: Qt's own chain");
    }

    // Audit of 2026-12-24, U5: Undo, on the left of Calm, for a while after a clear.
    function test_undoComesFirst() {
        for (const clear of [true, false]) {
            compare(CenterLogic.headStep("panel", true, true, clear, true), "undo");
            compare(CenterLogic.headStep("close", true, true, clear, true), "undo");
            compare(CenterLogic.headStep("undo", true, true, clear, true), "calm");
            compare(CenterLogic.headStep("undo", false, true, clear, true), "close");
            compare(CenterLogic.headStep("calm", false, true, clear, true), "undo");
        }
        compare(CenterLogic.headStep("undo", true, false, false, true), "firstCard");
        compare(CenterLogic.headStep("cardsStart", false, false, false, true), "undo");
        compare(CenterLogic.headStep("calm", false, true, true, undefined), "close", "no Undo: not a stop");
    }

    // No notification to clear: Clear All is hidden and the order skips it; Calm stays.
    function test_withNothingToClearCalmLeadsToTheCards() {
        compare(CenterLogic.headStep("calm", true, true, false), "firstCard");
        compare(CenterLogic.headStep("cardsStart", false, true, false), "calm");
        compare(CenterLogic.headStep("close", true, true, false), "calm");
    }

    // A list with no head (the focus tests' harness): the cards and the footer alone.
    function test_withNoHeadTheOrderIsTheList() {
        compare(CenterLogic.headStep("close", true, false, false), "firstCard");
        compare(CenterLogic.headStep("panel", true, false, false), "firstCard");
        compare(CenterLogic.headStep("cardsStart", false, false, false), "close");
        compare(CenterLogic.headStep("clear", false, false, true), "close", "Clear All with no Calm before it");
        compare(CenterLogic.headStep("close", true, false, true), "clear");
    }

    // The clock's card (timers and reminders), under the head: after Clear All, before the first card.
    function test_headStepTimers() {
        compare(CenterLogic.headStep("clear", true, true, true, false, true), "timers");
        compare(CenterLogic.headStep("calm", true, true, false, false, true), "timers");
        compare(CenterLogic.headStep("timers", true, true, true, false, true), "firstCard");
        compare(CenterLogic.headStep("timers", false, true, true, false, true), "clear");
        compare(CenterLogic.headStep("timers", false, true, false, false, true), "calm");
        compare(CenterLogic.headStep("cardsStart", false, true, true, false, true), "timers");
        compare(CenterLogic.headStep("panel", true, false, false, false, true), "timers");
    }

    // S1-16, S1-17: what a click does, for each notification (a default action, other actions, none) with its application open or closed,
    // in the Feed and on a banner.
    function test_clickPlan() {
        const plan = c => CenterLogic.clickPlan(Object.assign({own: false, action: false, app: true, windows: 1, feed: true}, c));
        compare(plan({action: true}), {stay: false, run: true, show: "window"}, "a default action, the app open: both");
        compare(plan({action: true, windows: 0}), {stay: false, run: true, show: ""}, "the app has no window: its action opens one");
        compare(plan({}), {stay: false, run: false, show: "window"}, "no default action (other ones or none): the app comes forward");
        compare(plan({windows: 0}), {stay: false, run: false, show: "launch"}, "the app is closed: it starts");
        compare(plan({app: false, windows: 0}), {stay: true, run: false, show: ""}, "from nobody known: the card is not erased for nothing");
        compare(plan({app: false, windows: 0, feed: false}), {stay: false, run: false, show: ""}, "a banner goes");
        compare(plan({app: false, windows: 0, action: true}), {stay: false, run: true, show: ""});
        compare(plan({own: true, app: false, windows: 0}), {stay: false, run: true, show: ""}, "a notice of the shell");
        compare(plan({feed: false}), {stay: false, run: false, show: "window"}, "a banner leads to the app too");
        compare(plan({feed: false, windows: 0}).show, "launch");
    }

    // The window comes forward once the Feed's layer is gone (Hyprland refuses it the focus before), the Feed closed first.
    // Visual audit of January 2027, VQ-035: the volume's capsule hung over a banner's title, one read through the other.
    function test_theBannersComeUnderTheCapsule() {
        const laptop = {name: "eDP-1", width: 1366};
        const hang = {screen: "eDP-1", left: 1092, right: 1332, foot: 64};
        compare(CenterLogic.underCapsule(hang, laptop, 360, 40, 8), 32, "a gap under its foot");
        compare(CenterLogic.underCapsule(null, laptop, 360, 40, 8), 0);
        compare(CenterLogic.underCapsule(hang, null, 360, 40, 8), 0);
        compare(CenterLogic.underCapsule(hang, {name: "HDMI-A-1", width: 1920}, 360, 40, 8), 0, "on another display");
        compare(CenterLogic.underCapsule({screen: "eDP-1", left: 500, right: 800, foot: 64}, laptop, 360, 40, 8), 0, "clear of their column");
        compare(CenterLogic.underCapsule(hang, laptop, 360, 108, 8), 0, "they are lower already");
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/notifications/Banners.qml"), false);
        xhr.send();
        verify(xhr.responseText.indexOf("CenterLogic.underCapsule(Popups.capsuleHang, targetScreen,") > 0, "the window asks it");
        verify(xhr.responseText.indexOf("panelOffset: Math.max(win.panelOffset, win.capsuleOffset)") > 0, "and the stack moves by it");
    }

    function test_clickWaitsForTheFeed() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/notifications/Notifications.qml"), false);
        xhr.send();
        const text = xhr.responseText;
        const body = text.slice(text.indexOf("function activateDefault("), text.indexOf("function invokeAction("));
        verify(body.length > 200, "read (QML_XHR_ALLOW_FILE_READ=1)");
        verify(body.indexOf("closeCenter()") < body.indexOf("activateAfterLayer(Compositor.mostRecent(windows), surface, true)"));
        verify(body.indexOf("runAfterLayer(surface, own)") > 0);
        verify(text.indexOf("Compositor.toplevelsFor(n.desktopEntry)") < 0, "never by the launcher's id alone");
    }
}
