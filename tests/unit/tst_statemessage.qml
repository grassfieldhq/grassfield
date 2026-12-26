import QtQuick
import QtTest
import Grassfield.Ui

// StateMessage (UI audit 2026-12-09, section 10.6; docs/design-system.md section 12, States): the one component of an empty,
// loading, failed, missing-service or offline view. One sentence at body size in the secondary colour, the Spinner in the
// glyph's place while busy, an action, and the raw text only behind Show Details.
TestCase {
    id: tc
    name: "StateMessage"
    width: 480
    height: 320
    visible: true
    when: windowShown

    Component {
        id: maker
        StateMessage {}
    }

    // A message as large as the test case, with `props`.
    function make(props: var): var {
        return createTemporaryObject(maker, tc, Object.assign({width: tc.width, height: tc.height}, props));
    }

    SignalSpy {
        id: actionSpy
        signalName: "actionTriggered"
    }

    function find(item: var, name: string): var {
        if (item.objectName === name)
            return item;
        for (let i = 0; i < item.children.length; i++) {
            const hit = find(item.children[i], name);
            if (hit)
                return hit;
        }
        return null;
    }

    function spinnerIn(item: var): var {
        for (let i = 0; i < item.children.length; i++) {
            const c = item.children[i];
            if (c.running !== undefined && c.angle !== undefined)
                return c;
            const hit = spinnerIn(c);
            if (hit)
                return hit;
        }
        return null;
    }

    // The buttons show whenever the message has an action or details: made hidden and shown later (an error note, an update's
    // note), or given them later (the update that ends with « terminal »).
    function test_theButtonsOfAMessageMadeHidden() {
        const m = make({visible: false, text: "The update goes on in the terminal.", actionText: "Update in Terminal…", details: "raw", leading: true});
        m.visible = true;
        verify(find(m, "stateAction").visible, "the action");
        verify(find(m, "stateDisclose").visible, "Show Details");
        actionSpy.target = m;
        actionSpy.clear();
        waitForRendering(m);
        mouseClick(find(m, "stateAction"));
        compare(actionSpy.count, 1);
    }

    function test_theButtonsThatComeLater() {
        const m = make({text: "Could not read the list."});
        verify(!find(m, "stateAction").visible);
        const height = m.implicitHeight;
        m.actionText = "Try Again";
        verify(find(m, "stateAction").visible, "the action that came later");
        m.details = "raw";
        verify(find(m, "stateDisclose").visible);
        tryVerify(() => m.implicitHeight > height, 1000, "and the message grew by their row");
        m.actionText = "";
        m.details = "";
        tryCompare(m, "implicitHeight", height);
    }

    function test_sentence() {
        const m = make({text: "No notifications"});
        const s = find(m, "stateSentence");
        verify(s !== null);
        compare(s.text, "No notifications");
        compare(s.font.pixelSize, Tokens.typographyBodySize, "the sentence is at body size");
        compare(String(s.color), String(Appearance.windowSecondary), "in the secondary colour of its surface");
        compare(s.horizontalAlignment, Text.AlignHCenter, "centred by default");
        verify(s.width <= Tokens.stateMessageMaxWidth, "within its text column");
        compare(m.Accessible.role, Accessible.StaticText);
        compare(m.Accessible.name, "No notifications");
        verify(!find(m, "stateDetail").visible, "no detail line without a detail");
        verify(!find(m, "stateAction").visible, "no button without an action");
        verify(!find(m, "stateDisclose").visible, "no Show Details without details");
    }

    function test_leading() {
        const m = make({text: "The change could not be made.", leading: true});
        const s = find(m, "stateSentence");
        compare(s.horizontalAlignment, Text.AlignLeft, "a leading message starts at its column's edge");
        compare(s.width, m.width, "and takes the whole width, without padding");
    }

    function test_busy() {
        const m = make({text: "Searching for networks…", busy: true});
        const sp = spinnerIn(m);
        verify(sp !== null, "the shared Spinner");
        verify(sp.visible && sp.running, "runs while busy");
        compare(m.Accessible.role, Accessible.ProgressBar);
        m.busy = false;
        verify(!sp.visible && !sp.running, "and goes when it is done");
    }

    function test_detailAndAction() {
        const m = make({text: "No paired devices", detail: "Pair a device in Bluetooth Settings.", actionText: "Bluetooth Settings…"});
        compare(find(m, "stateDetail").font.pixelSize, Tokens.typographyCalloutSize, "the detail is a callout");
        compare(m.Accessible.name, "No paired devices Pair a device in Bluetooth Settings.");
        const b = find(m, "stateAction");
        verify(b.visible);
        compare(b.Accessible.name, "Bluetooth Settings…", "the action is named");
        actionSpy.target = m;
        actionSpy.clear();
        mouseClick(b);
        compare(actionSpy.count, 1, "the button triggers the action");
    }

    function test_detailsOnlyOnRequest() {
        const m = make({text: "The change could not be made.", alert: true, details: "wpctl: Connection refused"});
        compare(m.Accessible.role, Accessible.AlertMessage, "a failure is an alert");
        const raw = find(m, "stateDetails");
        const d = find(m, "stateDisclose");
        verify(d.visible, "Show Details is offered");
        verify(!raw.visible, "the raw text is not shown at first");
        verify(find(m, "stateSentence").text.indexOf("wpctl") < 0, "the sentence never carries the raw text");
        mouseClick(d);
        verify(raw.visible, "Show Details reveals it");
        compare(raw.text, "wpctl: Connection refused");
        verify(raw.readOnly, "read-only");
        compare(raw.textFormat, TextEdit.PlainText, "plain text");
        m.details = "another failure";
        verify(!m.detailsShown, "a new failure closes the details of the last one");
    }

    function test_glyph() {
        const m = make({text: "This computer is offline.", glyph: "wifi-off"});
        verify(spinnerIn(m) === null || !spinnerIn(m).visible, "no spinner when not busy");
    }
    // The illustration slot (owner decision Q-55): a small Highlands scene of the artwork family above the sentence, in the
    // glyph's place; decorative (the sentence carries the meaning), within its tokens, on the picture corner, centred on whole
    // device pixels; light, dark and Increase Contrast forms in brand colours only.
    function test_scene() {
        const m = make({text: "This folder is empty.", glyph: "folder", scene: "folder"});
        const scene = find(m, "stateScene");
        verify(scene !== null, "the slot exists");
        verify(scene.visible, "a known scene is drawn");
        compare(scene.width, Tokens.stateMessageSceneWidth);
        compare(scene.height, Tokens.stateMessageSceneHeight);
        verify(scene.width <= 132 && scene.height <= 88, "at most 132 x 88");
        compare(scene.corner, Tokens.radiusArtwork, "the picture corner");
        verify(scene.Accessible.ignored, "decorative: assistive technologies skip it");
        compare(m.Accessible.name, "This folder is empty.", "the message's name is its sentence alone");
        const pos = scene.mapToItem(m, 0, 0);
        const r = scene.pixelRatio;
        verify(Math.abs(pos.x * r - Math.round(pos.x * r)) < 1e-6 && Math.abs(pos.y * r - Math.round(pos.y * r)) < 1e-6, "on whole device pixels: " + pos.x + ", " + pos.y + " at " + r);
        verify(Math.abs(scene.width * r - Math.round(scene.width * r)) < 1e-6, "as wide as whole device pixels");
        fuzzyCompare(pos.x + scene.width / 2, m.width / 2, 1, "centred over the sentence");
        const s = find(m, "stateSentence");
        verify(s.mapToItem(m, 0, 0).y >= pos.y + scene.height, "above the sentence");
        m.busy = true;
        verify(!scene.visible, "the Spinner takes the slot while busy");
        m.busy = false;
        m.scene = "nonsense";
        verify(!scene.visible, "an unknown scene draws nothing");
        m.scene = "";
        verify(!scene.visible, "no scene by default");
    }

    function test_sceneKindsAndForms() {
        const brand = Object.values(Tokens.colorBrand).map(c => String(c).toLowerCase());
        const darkWas = Appearance.dark, contrastWas = Appearance.increaseContrast;
        for (const kind of ["folder", "search", "feed", "memo"]) {
            const m = make({text: "Empty", scene: kind});
            const scene = find(m, "stateScene");
            verify(scene.visible, kind + " is drawn");
            const subject = scene.subject.behind.concat(scene.subject.front);
            verify(subject.length > 0, kind + " has its subject");
            for (const dark of [false, true]) {
                for (const contrast of [false, true]) {
                    Appearance.dark = dark;
                    Appearance.increaseContrast = contrast;
                    const pal = scene.colours;
                    const used = pal.sky.concat(pal.hills, subject.map(p => scene.paletteColour(p.part)));
                    for (const c of used)
                        verify(brand.indexOf(String(c).toLowerCase()) >= 0, kind + ": brand colours only, " + c);
                    compare(find(scene, "sceneEdge").visible, contrast, "Increase Contrast outlines the picture");
                    verify(String(pal.hills[2]) !== String(pal.sky[0]), "the near hill stands off the sky");
                }
            }
            Appearance.dark = darkWas;
            Appearance.increaseContrast = contrastWas;
        }
    }
    // The scene needs room: a leading message (a note under a list, a menu line) and a column narrower than the picture keep the
    // glyph; the scene's form follows `sceneDark` (a memo's paper keeps the light one).
    function test_sceneNeedsRoom() {
        const narrow = make({text: "This folder is empty.", glyph: "folder", scene: "folder", width: Tokens.stateMessageSceneWidth});
        verify(!find(narrow, "stateScene").visible, "a column narrower than the picture: no scene");
        const lead = make({text: "This folder is empty.", scene: "folder", leading: true});
        verify(!find(lead, "stateScene").visible, "a leading message: no scene");
        const light = make({text: "Your first memo", scene: "memo", sceneDark: false});
        const darkWas = Appearance.dark;
        Appearance.dark = true;
        verify(!find(light, "stateScene").dark, "the light form on a light paper, in the dark appearance too");
        Appearance.dark = darkWas;
    }

    function source(path: string): string {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        return xhr.responseText;
    }

    // The twelve hand-made states of the UI audit of 2026-12-12 (K8) say their state with StateMessage, and the empty views of
    // owner decision Q-55 show their scene: no Spinner and Text pair, no bare Text of their own.
    function test_theHandMadeStatesUseStateMessage_data() {
        return [
            {tag: "Store category", path: "apps/store/qml/CategoryPage.qml", says: "No apps in this category."},
            {tag: "Store search", path: "apps/store/qml/SearchPage.qml", says: "No Results for", scene: "search"},
            {tag: "Store document type", path: "apps/store/qml/TypePage.qml", says: "No apps in the Store open"},
            {tag: "Store installed", path: "apps/store/qml/InstalledPage.qml", says: "No apps from the Store’s sources are installed."},
            {tag: "Store loading", path: "apps/store/qml/Main.qml", says: "Loading apps…"},
            {tag: "Files listing", path: "apps/files/qml/BrowserTab.qml", says: "Loading…"},
            {tag: "Files column", path: "apps/files/qml/ColumnView.qml", says: "Loading…"},
            {tag: "Files empty folder", path: "apps/files/qml/FolderState.qml", says: "This folder is empty.", scene: "folder"},
            {tag: "Settings layouts", path: "apps/settings/qml/LayoutPickerSheet.qml", says: "No layouts"},
            {tag: "Settings printers", path: "apps/settings/qml/AddPrinterSheet.qml", says: "Looking for printers…"},
            {tag: "Settings applications", path: "apps/settings/qml/AppPickerSheet.qml", says: "No apps"},
            {tag: "Settings pictures", path: "apps/settings/qml/WallpaperPage.qml", says: "No pictures were found in the Pictures folder."},
            {tag: "Share picker", path: "shell/overlay/SharePickerPanel.qml", says: "No window can be shared."},
            {tag: "The Feed", path: "shell/notifications/NotificationList.qml", says: "No notifications", scene: "feed"},
            {tag: "The first memo", path: "apps/memos/qml/MemoWindow.qml", says: "Your first memo", scene: "memo"}
        ];
    }

    // The text of every `StateMessage {` block of a file (a file that is one, FolderState, counts whole).
    function stateBlocks(text: string): var {
        const out = [];
        if (/^StateMessage \{/m.test(text) && text.indexOf("\nStateMessage {") >= 0)
            out.push(text);
        let from = 0;
        for (;;) {
            const at = text.indexOf("StateMessage {", from);
            if (at < 0)
                break;
            let depth = 0, end = at;
            for (let i = text.indexOf("{", at); i < text.length; i++) {
                if (text[i] === "{")
                    depth++;
                else if (text[i] === "}" && --depth === 0) {
                    end = i;
                    break;
                }
            }
            out.push(text.substring(at, end + 1));
            from = end + 1;
        }
        return out;
    }

    function test_theHandMadeStatesUseStateMessage(data) {
        const text = source(data.path);
        verify(text.length > 0, data.path);
        const block = stateBlocks(text).find(b => b.indexOf(data.says) >= 0);
        verify(block !== undefined, "says " + data.says + " in a StateMessage: " + data.path);
        if (data.scene)
            verify(block.indexOf("scene:") >= 0 && block.indexOf("\"" + data.scene + "\"") >= 0, "with its scene, " + data.scene);
        verify(!/Spinner \{[^}]*\}\s*Text \{/.test(text), "no Spinner and Text pair of its own");
    }
}
