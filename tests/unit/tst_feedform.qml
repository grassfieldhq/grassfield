import QtQuick
import QtTest
import Grassfield.Ui

// Le Fil / The Feed in Grassfield's form (lot 6 of ADR-0068; cahier des charges § 6.7, R-4.8.5, R-7.3, R-7.7, R-8.4;
// docs/design-system.md sections 4.3, 8 and 12.11): the title line and the groups modelled on another system are redrawn.
//  - the head: one Mist plate of the notification class with the Feed's name (the small heading), Calm's switch
//    (Calm, calm.on) and Clear All; no title drawn on the wallpaper in an ink chosen from it;
//  - a group that is not opened: its newest card and, on it, the line "N more" that opens it; no cards drawn behind it;
//  - an opened group's header: the app's name, its Counter, Show Less and a worded Clear All (no x that grows into a pill);
//  - the entrance from the right edge on motion.panel and the panel curve, a fade under Reduce Motion;
//  - the lexicon's words, never Notification Center, Do Not Disturb or Focus.
// The Feed's window and list need Quickshell (tests/shell/notif_center_list runs the list): read here as source.
TestCase {
    name: "FeedForm"

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    function code(path) {
        return source(path).replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/[^\n]*/g, "");
    }

    // The text between `from` and the next line that closes a block at the indentation `from` opens at.
    function block(text, from) {
        const at = text.indexOf(from);
        verify(at >= 0, from);
        const indent = text.slice(text.lastIndexOf("\n", at) + 1, at).match(/^ */)[0];
        const end = text.indexOf("\n" + indent + "}", at);
        return text.slice(at, end);
    }

    // The head's behaviour runs on the real component in tests/shell/quick_feed (its directory's singleton needs Quickshell): here,
    // its form as source.
    function test_theHeadIsAMistPlate() {
        const head = code("shell/notifications/FeedHead.qml");
        verify(/Material \{[^}]*?mistClass: "notification"/.test(head), "the head is Mist of the notification class");
        verify(/Material \{[^}]*?radius: Tokens\.radiusBanner/.test(head), "with the cards' corner");
        verify(/Heading \{[^}]*?role: "small"[^}]*?text: qsTr\("The Feed"\)/.test(head), "named The Feed, in the small heading");
        verify(/Toggle \{[^}]*?checked: root\.calm[^}]*?accessibleName: qsTr\("Calm"\)[^}]*?onToggled: value => root\.calmToggled\(value\)/.test(head),
               "Calm's switch, asking the host");
        verify(head.indexOf("text: qsTr(\"Calm\")") > 0, "the switch's name is written beside it");
        verify(/id: clearAllBadge\n[\s\S]*?visible: root\.clearShown/.test(head), "Clear All while there is something to clear");
        verify(/ToolButton \{\s*id: clearAll\n[\s\S]*?compact: true[\s\S]*?iconName: "close-glyph"/.test(head), "on the shared compact icon button (K3, K14)");
        verify(head.indexOf("implicitHeight: Math.max(Tokens.notificationHeadHeight, headTitle.implicitHeight + 2 * Tokens.spacingSm)") > 0,
               "it grows with Text Size");
        verify(Tokens.notificationHeadHeight >= Tokens.densityMinHit);
        verify(head.indexOf("GlassTint") < 0 && head.indexOf("Notifications.") < 0, "no ink read from the backdrop; the host owns the state");
    }

    function test_theFeedWiresItsHead() {
        const feed = code("shell/notifications/Feed.qml");
        const head = block(feed, "FeedHead {");
        verify(head.indexOf("calm: Notifications.calm") > 0 && head.indexOf("onCalmToggled: on => Notifications.setCalm(on)") > 0, "Calm is calm.on");
        verify(head.indexOf("clearShown: list.count > 0") > 0 && head.indexOf("onClearAllRequested: Notifications.clearAll()") > 0);
        verify(head.indexOf("hostItem.addSurface(head.plate, false, Tokens.radiusBanner, null)") > 0, "its plate is blurred");
        verify(head.indexOf("undoShown: Notifications.canUndoClear") > 0 && head.indexOf("onUndoRequested: Notifications.undoClear()") > 0 && feed.indexOf("undoTarget: head.undoButton") > 0,
               "Undo after a clear (audit of 2026-12-24, U5)");
        verify(feed.indexOf("headTarget: head.calmSwitch") > 0 && feed.indexOf("clearTarget: head.clearAllButton") > 0, "the head's Tab stops");
        verify(feed.indexOf("Accessible.name: qsTr(\"The Feed\")") > 0, "the window's accessible name");
        // No more title on the wallpaper in an ink read from it, nor a plate that comes and goes.
        for (const gone of ["titleRow", "GlassTint.inkOn", "notificationTitleSize", "notificationTitlePlatePadding", "qsTr(\"Notifications\")"])
            verify(feed.indexOf(gone) < 0, gone + " is gone");
    }

    // Visual audit of January 2027, VQ-033: Undo and Your Day's two buttons were rounded rectangles among the Feed's capsules.
    function test_everyButtonOfTheFeedIsACapsule() {
        for (const f of ["FeedHead.qml", "FeedDay.qml", "Feed.qml", "NotificationList.qml", "NotificationContent.qml", "Banner.qml"]) {
            const text = code("shell/notifications/" + f);
            for (let at = text.search(/(^|[^A-Za-z.])Button \{/); at >= 0;) {
                const button = block(text.slice(at), "Button {");
                verify(/\b(push|capsule): true/.test(button), f + ": " + button.slice(0, 120));
                const next = text.slice(at + 8).search(/(^|[^A-Za-z.])Button \{/);
                at = next < 0 ? -1 : at + 8 + next;
            }
        }
    }

    // The Feed's list clips what stands out of a card: none of its cards has a shadow, the widgets' neither (audit of January 2027, VQ-004).
    function test_noCardOfTheFeedHasAShadowTheListWouldCut() {
        const host = block(code("shell/notifications/Feed.qml"), "WidgetHost {");
        verify(host.indexOf("shadowed: false") > 0, "a widget in the Feed is a card of the Feed");
        verify(code("shell/widgets/WidgetHost.qml").indexOf("shadowEnabled: root.shadowed") > 0, "the host decides");
        verify(!/shadowEnabled: true/.test(code("shell/notifications/NotificationList.qml")), "nor do the notifications");
    }

    function test_aGroupNotOpenedSaysHowManyInWords() {
        const list = code("shell/notifications/NotificationList.qml");
        for (const gone of ["notificationStack", "stackLayers", "stackSurface", "stacked"])
            verify(list.indexOf(gone) < 0, gone + " is gone: no cards drawn behind the front one");
        verify(list.indexOf("readonly property bool collapsed: toggleCount > 0 && !expanded") > 0);
        verify(list.indexOf("readonly property int moreCount: collapsed ? Math.max(0, toggleCount - Notifications.groupCollapsed) : 0") > 0);
        const line = block(list, "Item {\n                            id: toggle");
        verify(line.indexOf("objectName: \"moreLine\"") > 0);
        verify(line.indexOf("visible: item.collapsed") > 0);
        verify(line.indexOf("height: visible ? Tokens.notificationMoreHeight : 0") > 0, "a line on the card, a hit target");
        verify(line.indexOf("text: item.moreCount === 1 ? qsTr(\"1 more\") : qsTr(\"%1 more\").arg(item.moreCount)") > 0, "in words");
        verify(line.indexOf("Accessible.name: qsTr(\"Show All (%1)\").arg(item.toggleCount)") > 0, "named for assistive technology");
        verify(line.indexOf("activeFocusOnTab: true") > 0 && line.indexOf("FocusRing {") > 0, "reached and ringed by the keyboard");
        verify(Tokens.notificationMoreHeight >= Tokens.densityMinHit);
        compare(Tokens.notificationCenterGroupCollapsed, 1, "a group not opened shows its newest card");
        // The line is part of its card: the card's Mist covers it, nothing hangs under the card.
        verify(list.indexOf("implicitHeight: cardHeight\n") > 0);
    }

    function test_anOpenedGroupsHeaderHasItsCounterAndWords() {
        const list = code("shell/notifications/NotificationList.qml");
        verify(list.indexOf("objectName: \"groupCounter\"") > 0, "the Counter (R-4.8.5: Pastille -> Compteur)");
        verify(list.indexOf("Accessible.name: qsTr(\"%n notifications\", \"\", item.headCount)") > 0);
        const actions = list.substr(list.indexOf("id: groupActions"), 3500);
        for (const [id, text] of [["showLess", "Show Less"], ["clearGroup", "Clear All"]]) {
            const button = actions.substr(actions.indexOf("id: " + id), 1200);
            verify(button.indexOf("push: true") > 0 && button.indexOf('text: qsTr("' + text + '")') > 0, text + ": a worded push button (VQ-087)");
            verify(button.indexOf("if (!item.actable(" + id + "))") > 0, text + ": never on a card that is leaving (R12)");
        }
        verify(actions.indexOf("close-glyph") < 0, "no x that grows into a pill");
        // A long name ends before the buttons while they show (VQ-087).
        const name = list.substr(list.indexOf("objectName: \"groupName\"") - 60, 600);
        verify(name.indexOf("ElidedText {") > 0 && name.indexOf("groupHead.actionsShown ? groupActions.width") > 0, "the name leaves the buttons their room");
        // One height for every button of a card, the head and the foot: the push button's, never under the smallest target.
        for (const h of [Tokens.notificationActionHeight, Tokens.notificationCenterPillHeight])
            compare(h, Tokens.controlButtonHeight);
        verify(Tokens.controlButtonHeight >= Tokens.densityMinHit);
    }

    function test_theFeedComesInFromItsEdge() {
        // In over motion.panel on the panel curve, out over motion.normal on the exit curve, by PanelMotion (lot D;
        // tests/unit/tst_panelmotion.qml holds its timing).
        const feed = code("shell/notifications/Feed.qml");
        const motion = block(feed, "readonly property PanelMotion panelMotion: PanelMotion {");
        verify(motion.indexOf('enter: "panel"') > 0 && motion.indexOf("fades: true") < 0, "a panel: it slides");
        verify(motion.indexOf("shown: win.open") > 0, "it leaves when the Feed closes here");
        verify(feed.indexOf("readonly property real slideOffset: hostItem.panelMotion.away * (width + Tokens.notificationCenterInset)") > 0,
               "from the screen's right edge, and back to it");
        verify(feed.indexOf("opacity: hostItem.panelMotion.opacity") > 0, "under Reduce Motion it fades in place");
        verify(feed.indexOf("Behavior on slideOffset") < 0, "one owner of the motion");
        Appearance.reduceMotion = true;
        verify(Appearance.duration(Tokens.motionNormal) <= Tokens.motionReducedMax, "a fade within motion.reducedMax");
        Appearance.reduceMotion = false;
    }

    // A banner leaves as an element leaving (docs/design-system.md section 8, lot D): its slide and its fade over motion.normal
    // on the exit curve, a dismissal and a demotion alike; the slot closing under it is a move (the move curve); under Reduce
    // Motion the fade is within motion.reducedMax.
    function test_aBannerLeavesOnTheExitCurve() {
        const stack = code("shell/notifications/BannerStack.qml");
        verify(stack.indexOf("readonly property int fadeDuration: Appearance.duration(Tokens.motionNormal)") > 0, "220 ms, capped under Reduce Motion");
        verify(stack.indexOf("readonly property int moveDuration: still ? 0 : Appearance.duration(Tokens.motionNormal)") > 0);
        for (const id of ["id: exit", "id: demote"]) {
            const anim = block(stack, "SequentialAnimation {\n                    " + id);
            for (const prop of ["slide", "opacity"]) {
                const at = anim.indexOf("property: \"" + prop + "\"");
                verify(at > 0, id + ": " + prop);
                const one = anim.slice(at, anim.indexOf("}", at));
                verify(one.indexOf("easing.bezierCurve: Appearance.curveExit") > 0, id + ": the " + prop + " leaves on the exit curve");
            }
            const collapse = anim.slice(anim.indexOf("property: \"collapse\""));
            verify(/easing\.bezierCurve: Appearance\.curve\n/.test(collapse.slice(0, collapse.indexOf("}") + 1)), id + ": the slot closes on the move curve");
        }
        Appearance.reduceMotion = true;
        verify(Appearance.duration(Tokens.motionNormal) <= Tokens.motionReducedMax);
        Appearance.reduceMotion = false;
    }

    function test_theWordsAreTheLexicons() {
        const visible = /qsTr\(\s*"([^"]*)"/g;
        for (const f of ["Feed.qml", "FeedHead.qml", "NotificationList.qml", "NotificationContent.qml", "Banner.qml", "BannerStack.qml", "Banners.qml", "Notifications.qml"]) {
            const text = code("shell/notifications/" + f);
            let m;
            while ((m = visible.exec(text)) !== null)
                verify(!/Do Not Disturb|Notification Cent(er|re)|Control Cent(er|re)|\bFocus\b/.test(m[1]), f + ": " + m[1]);
        }
        verify(code("shell/shell.qml").indexOf("    Feed {}") > 0, "the reworked view lost its old name (R-4.8.3)");
    }
}
