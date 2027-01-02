import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml
import "../../apps/settings/qml/DefaultBrowser.js" as DefaultBrowserJs
import "../../apps/settings/qml/DefaultApps.js" as DefaultAppsJs

// Settings > Desktop & Dock, Windows and General > Default Apps (the pane of nine groups split in three, UI audit of 2026-12-09,
// 5.10): the Dock form first (cahier des charges R-4.2.6: Horizon line or Mist shelf, one form for every display), the Size slider
// row and no magnification (R-4.2.1), the rows writing their keys, Show items as a check box, the Screen Corners sheet; the windows'
// rows and tiling in Windows; the default apps in their pane. The store is a fake.
TestCase {
    id: testCase
    name: "SettingsDesktop"
    width: 508
    height: 1600
    visible: true
    when: windowShown

    Component {
        id: storeComponent
        QtObject {
            property var values: Object.assign({}, SettingsContract.ALL_DEFAULTS)
            property var writes: []
            function value(key: string): var {
                return values[key];
            }
            function setMany(entries: var): bool {
                writes.push(entries);
                values = Object.assign({}, values, entries);
                return true;
            }
            // ConfigStore's throttled writes (a slider's drag): written at once here.
            function flush(): void {
            }
            function setSoon(key: string, v: var): void {
                set(key, v);
            }
            function setManySoon(entries: var): void {
                setMany(entries);
            }
            function set(key: string, v: var): bool {
                const e = {};
                e[key] = v;
                return setMany(e);
            }
        }
    }

    Component {
        id: pageComponent
        SettingsQml.DesktopPage {
            width: 508
            height: 1600
        }
    }

    Component {
        id: windowsComponent
        SettingsQml.WindowsPage {
            width: 508
            height: 1600
        }
    }

    Component {
        id: appsComponent
        SettingsQml.DefaultAppsPage {
            width: 508
            height: 1600
        }
    }

    Component {
        id: sheetComponent
        SettingsQml.ScreenCornersSheet {
            anchors.fill: parent
        }
    }

    // The Desktop & Dock pane, or the Windows pane with `windows`.
    function make(windows) {
        const store = createTemporaryObject(storeComponent, testCase);
        const page = createTemporaryObject(windows === true ? windowsComponent : pageComponent, testCase, {store: store});
        verify(page);
        return {store: store, page: page};
    }

    Component {
        id: layoutBackend
        QtObject {
            property var asked: []
            signal finished(string tag, bool ok, string output)
            function askShellForLayoutEditor(tag: string): void {
                asked = asked.concat([tag]);
            }
        }
    }

    // Windows › Edit Layouts… (docs/specs/tiling.md TL37): the shell opens the editor; the row says why when it does not.
    function test_editLayoutsAsksTheShell() {
        const t = make(true);
        const backend = createTemporaryObject(layoutBackend, testCase);
        t.page.system = {backend: backend, busy: tag => false};
        const button = find(t.page, i => i.text === "Edit Layouts…" && typeof i.clicked === "function");
        verify(button, "the button is there");
        button.clicked();
        compare(backend.asked, ["windows.layouts"]);
        backend.finished("windows.layouts", true, "ok\n");
        compare(t.page.editorProblem, "");
        backend.finished("windows.layouts", true, "unavailable\n");
        verify(t.page.editorProblem.indexOf("extension") > 0);
        backend.finished("windows.layouts", false, "");
        verify(t.page.editorProblem !== "" && t.page.editorProblem.indexOf("extension") < 0);
        button.clicked();
        compare(t.page.editorProblem, "", "asked again: the last answer goes");
    }

    function find(item, pred) {
        if (!item)
            return null;
        if (pred(item))
            return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++) {
            const hit = find(kids[i], pred);
            if (hit)
                return hit;
        }
        if (item.contentItem && item.contentItem !== item) {
            const hit = find(item.contentItem, pred);
            if (hit)
                return hit;
        }
        return null;
    }

    function named(root, name) {
        return find(root, i => i.accessibleName === name);
    }

    function last(store) {
        return store.writes[store.writes.length - 1];
    }

    // The Size slider is a slider row of the one anatomy (SettingsRow.wide: its title, the slider in the row's trailing half), and
    // no magnification anywhere on the page (R-4.2.1: not even as an option).
    function test_sizeSliderAndNoMagnification() {
        const t = make();
        waitForRendering(t.page);
        const size = named(t.page.contentItem, "Size");
        verify(size);
        const row = find(t.page.contentItem, i => i.title === "Size" && i.wide !== undefined);
        verify(row, "the Size row");
        verify(row.wide);
        verify(!row.stacked, "beside its title at 508");
        // The slider fills the row's control: the trailing half, never under the row's minimum for a wide control.
        verify(size.width >= Tokens.settingsRowWideControlMinWidth, "the slider is " + size.width + " wide");
        verify(size.mapToItem(row, 0, 0).x + size.width <= row.width - Tokens.settingsRowInset + 1e-6, "inside the row");
        // Ticks at the knob's two extremes.
        compare(size.dots, [0, 1]);
        verify(!named(t.page.contentItem, "Magnification"), "no Magnification slider");
        verify(!find(t.page.contentItem, i => typeof i.text === "string" && i.text.indexOf("Magnification") >= 0), "no text names the magnification");
        verify(!find(t.page.contentItem, i => typeof i.subtitle === "string" && i.subtitle.indexOf("Magnification") >= 0), "no row's sentence names it");
    }

    // The Dock form (cahier des charges R-4.2.6): a pop-up with the Horizon line (the default) and the Mist shelf, the first row
    // of the Dock under its caption, in a group of its own above the per-display group: it writes dock.form, never dock.outputs,
    // whatever display that group is set to.
    function test_dockForm() {
        const t = make();
        waitForRendering(t.page);
        const form = named(t.page.contentItem, "Dock form");
        verify(form, "the Dock form pop-up");
        verify(form.inline);
        compare(form.model.map(m => m.id), ["horizon", "shelf", "open"]);
        compare(form.model.map(m => m.text), ["Horizon line", "Mist shelf", "Open air"]);
        compare(form.value, "horizon", "the Horizon line by default (the token dock.form)");
        compare(form.value, SettingsContract.DEFAULTS["dock.form"]);
        form.picked("shelf");
        compare(last(t.store), {"dock.form": "shelf"});
        compare(form.value, "shelf", "the pop-up shows the stored form");
        form.picked("open");
        compare(last(t.store), {"dock.form": "open"}, "Open air (Q-58)");
        compare(form.value, "open");
        // Above the Size slider, under the Dock caption, and not in the group whose rows follow the display chosen.
        const size = named(t.page.contentItem, "Size");
        verify(form.mapToItem(t.page.contentItem, 0, 0).y < size.mapToItem(t.page.contentItem, 0, 0).y, "the form comes first");
        const group = find(t.page.contentItem, i => i.caption === "Dock" && i.footnote !== undefined);
        verify(group, "the Dock group");
        verify(find(group, i => i === form), "the form is in the captioned Dock group");
        verify(!find(group, i => i === size), "the Size slider is in the next group");
        t.page.displays = threeDisplays();
        t.page.displayId = "s:U2723QE|A1";
        form.picked("horizon");
        compare(last(t.store), {"dock.form": "horizon"}, "one form for every display");
        compare(t.store.value("dock.outputs"), []);
    }

    function test_sizeWritesWholePixels() {
        const t = make();
        const size = named(t.page.contentItem, "Size");
        compare(size.value, 48);
        size.moved(61.4);
        compare(last(t.store), {"dock.size": 61});
    }

    // A file written before the magnification was retired (R-4.2.1) still holds dock.magnification and an entry of dock.outputs with
    // magnification fields: the page reads the display's other fields as before, and its next write of that entry leaves the
    // retired fields out (the top-level ones stay in the file, unread).
    function test_retiredMagnificationOfAnOlderFile() {
        const t = make();
        t.store.values = Object.assign({}, t.store.values, {
            "dock.magnification": 2,
            "dock.magnificationEnabled": true,
            "dock.outputs": [{display: {name: "DP-1", model: "U2723QE", serial: "A1"}, size: 70, magnification: 2.2, magnificationEnabled: true}]
        });
        t.page.displays = threeDisplays();
        t.page.displayId = "s:U2723QE|A1";
        compare(t.page.scoped("size"), 70, "the display keeps its own size");
        compare(named(t.page.contentItem, "Size").value, 70);
        named(t.page.contentItem, "Automatically hide and show the Dock").toggled(true);
        compare(last(t.store), {"dock.outputs": [{display: {name: "DP-1", model: "U2723QE", serial: "A1"}, size: 70, autohide: true}]});
        t.page.displayId = "all";
        compare(t.page.scoped("size"), 48);
    }

    function test_dockRows() {
        const t = make();
        const position = named(t.page.contentItem, "Dock position on screen");
        verify(position.inline);
        position.picked("left");
        compare(last(t.store), {"dock.position": "left"});
        const toggles = [["Minimize windows into app icon", "dock.minimizeIntoApp"], ["Automatically hide and show the Dock", "dock.autohide"], ["Click an open app’s icon to minimize its windows", "dock.clickMinimizes"], ["Animate opening apps", "dock.animateOpening"], ["Show indicators for open apps", "dock.showIndicators"], ["Show only the windows of the current desktop", "dock.currentDesktopOnly"], ["Show recent apps in Dock", "dock.showRecents"], ["Show “Stop” in Dock menus", "dock.endTask"]];
        for (const [name, key] of toggles) {
            const toggle = named(t.page.contentItem, name);
            verify(toggle, name);
            toggle.toggled(!toggle.checked);
            compare(last(t.store)[key], t.store.value(key), name);
        }
        // The windows' own rows moved to Windows.
        for (const name of ["Minimized window animation", "Window controls", "Window title bar double-click action", "Plateaus"])
            verify(!named(t.page.contentItem, name), name + " is in Windows");
    }

    // Windows (split from Desktop & Dock): how a window minimizes, the side of its capsule and the title bar's double click.
    function test_windowRows() {
        const t = make(true);
        named(t.page.contentItem, "Minimized window animation").picked("shrink");
        compare(last(t.store), {"windows.dockEffect": "shrink"});
        // The side of the capsule (cahier des charges R-4.1.5): left by default, right as a choice.
        const side = named(t.page.contentItem, "Window controls");
        verify(side);
        compare(side.value, "left");
        side.picked("right");
        compare(last(t.store), {"windows.controlsSide": "right"});
        named(t.page.contentItem, "Window title bar double-click action").picked("minimize");
        compare(last(t.store), {"windows.titlebarDoubleClick": "minimize"});
        const plateaus = named(t.page.contentItem, "Plateaus");
        verify(plateaus);
        plateaus.toggled(!plateaus.checked);
        compare(last(t.store), {"windows.stages": !SettingsContract.ALL_DEFAULTS["windows.stages"]});
    }

    // R-4.2.5: the Dock can show the current desktop's windows only; off by default, its row says what it does under its title.
    function test_currentDesktopOnly() {
        const t = make();
        const toggle = named(t.page.contentItem, "Show only the windows of the current desktop");
        verify(toggle);
        compare(toggle.checked, false, "off by default");
        compare(SettingsContract.DEFAULTS["dock.currentDesktopOnly"], false);
        toggle.toggled(true);
        compare(last(t.store), {"dock.currentDesktopOnly": true});
    }

    function threeDisplays() {
        return [
            {key: "n:eDP-1", name: "eDP-1", model: "", serial: "", label: "Built-in Display"},
            {key: "s:U2723QE|A1", name: "DP-1", model: "U2723QE", serial: "A1", label: "U2723QE"},
            {key: "s:U2723QE|A2", name: "DP-2", model: "U2723QE", serial: "A2", label: "U2723QE (DP-2)"}
        ];
    }

    // The owner's report (2026-11-22): "for every setting, the current display or all displays". Under All Displays the four
    // per-display rows write the top-level keys; with a display chosen they write only that display's entry of dock.outputs and
    // leave the other displays alone; "Use All Displays" removes the entry.
    function test_dockScopeAllDisplaysThenOneDisplay() {
        const t = make();
        t.page.displays = threeDisplays();
        t.page.displayId = "all";
        named(t.page.contentItem, "Automatically hide and show the Dock").toggled(true);
        compare(last(t.store), {"dock.autohide": true});
        named(t.page.contentItem, "Dock position on screen").picked("left");
        compare(last(t.store), {"dock.position": "left"});
        // One display: its own entry, the global key untouched.
        t.page.displayId = "s:U2723QE|A1";
        named(t.page.contentItem, "Automatically hide and show the Dock").toggled(false);
        compare(last(t.store), {"dock.outputs": [{display: {name: "DP-1", model: "U2723QE", serial: "A1"}, autohide: false}]});
        compare(t.store.value("dock.autohide"), true);
        // The display reads its own value, the others the global one.
        verify(!t.page.scoped("autohide"));
        t.page.displayId = "n:eDP-1";
        verify(t.page.scoped("autohide"));
        compare(t.page.scoped("position"), "left");
        // A second field goes into the same entry; the position of the first display is its own now.
        t.page.displayId = "s:U2723QE|A1";
        named(t.page.contentItem, "Dock position on screen").picked("right");
        compare(last(t.store)["dock.outputs"].length, 1);
        compare(last(t.store)["dock.outputs"][0].position, "right");
        compare(last(t.store)["dock.outputs"][0].autohide, false);
        compare(t.page.scoped("position"), "right");
        // Size goes through the same entry.
        t.page.setScoped({"size": 80}, true);
        compare(t.page.scoped("size"), 80);
        compare(t.store.value("dock.size"), 48);
        // Back to All Displays: the entry goes, the display reads the global values again.
        t.page.useAllDisplays();
        compare(last(t.store), {"dock.outputs": []});
        verify(t.page.scoped("autohide"));
        compare(t.page.scoped("position"), "left");
    }

    // The owner's report (2026-11-22): every Dock setting must reach every display. With several displays the page offers the one
    // scope switch (dock.allDisplays, on by default); with one display there is nothing to choose and no row.
    function test_dockOnAllDisplaysRowNeedsSeveralDisplays() {
        const t = make();
        t.page.displays = [];
        const row = find(t.page.contentItem, i => i.title === "Show the Dock on all displays" && i.subtitle !== undefined);
        verify(row, "the row");
        verify(!row.visible, "no row with one display");
        t.page.displays = threeDisplays();
        verify(row.visible, "a row with three displays");
        const toggle = named(t.page.contentItem, "Show the Dock on all displays");
        verify(toggle.checked, "on by default");
        toggle.toggled(false);
        compare(last(t.store), {"dock.allDisplays": false});
    }

    // The owner's question (2026-11-07): whether apps stay in the Dock after they quit. A switch answers it; its row says
    // so under the title, and turning it off writes dock.showRecents false (the Dock drops the recent section at once).
    function test_recentAppsRowSaysAppsStayAfterTheyQuit() {
        const t = make();
        const row = find(t.page.contentItem, i => i.title === "Show recent apps in Dock" && i.subtitle !== undefined);
        verify(row, "the row");
        compare(row.subtitle, "Apps you quit that are not kept in the Dock stay in their own section until newer ones replace them.");
        const toggle = named(t.page.contentItem, "Show recent apps in Dock");
        verify(toggle.checked, "on by default");
        toggle.toggled(false);
        compare(last(t.store), {"dock.showRecents": false});
        compare(toggle.checked, false);
    }

    // TL32: the tiling switches in their order, each writing its key, under the compositor extension's footnote; the
    // double-click action offers Fill first.
    function test_windowsRows() {
        const t = make(true);
        const rows = [["Drag windows to left or right edge of screen to tile", "windows.tilingEdges"], ["Drag windows to menu bar to fill screen", "windows.tilingMenuBar"], ["Hold Alt key while dragging windows to tile", "windows.tilingOptionDrag"], ["Join windows brought side by side", "windows.tilingJoin"], ["Hold Shift key while dragging windows to show the layout’s zones", "windows.tilingShiftDrag"], ["Show layouts when dragging windows to top of screen", "windows.tilingStrip"], ["Tiled windows have margins", "windows.tilingMargins"], ["Show layouts when hovering over the zoom button", "windows.tilingLayouts"], ["Suggest windows to fill the rest of a layout", "windows.tilingSuggestions"], ["Bring tile groups forward together", "windows.tilingGroups"], ["Rebuild the window extension after Hyprland updates", "windows.rebuildExtension"]];

        let above = -1;
        for (const [name, key] of rows) {
            const toggle = named(t.page.contentItem, name);
            verify(toggle, name);
            const y = toggle.mapToItem(t.page.contentItem, 0, 0).y;
            verify(y > above, name + " comes after the row above it");
            above = y;
            compare(toggle.checked, SettingsContract.ALL_DEFAULTS[key], name);
            toggle.toggled(!toggle.checked);
            const e = {};
            e[key] = !SettingsContract.ALL_DEFAULTS[key];
            compare(last(t.store), e, name);
            compare(toggle.checked, !SettingsContract.ALL_DEFAULTS[key], name + " shows the stored value");
        }
        const group = find(t.page.contentItem, i => i.caption === "Tiling" && i.footnote !== undefined);
        verify(group);
        compare(group.footnote, "Needs the Grassfield window extension.");
        const action = named(t.page.contentItem, "Window title bar double-click action");
        compare(action.model.map(m => m.id), ["fill", "zoom", "minimize", "none"]);
        compare(action.model.map(m => m.text), ["Fill", "Zoom", "Minimize", "No Action"], "the action names (parity matrix M40)");
        action.picked("fill");
        compare(last(t.store), {"windows.titlebarDoubleClick": "fill"});
    }

    // M38: the Alt row names the key as the menus do (keyboard.shortcutStyle): its symbol in the "mac" style.
    function test_optionDragLabelFollowsShortcutStyle() {
        const before = Appearance.shortcutStyle;
        try {
            const t = make(true);
            Appearance.shortcutStyle = "mac";
            verify(!named(t.page.contentItem, "Hold Alt key while dragging windows to tile"));
            const mac = named(t.page.contentItem, "Hold ⌥ key while dragging windows to tile");
            verify(mac);
            mac.toggled(false);
            compare(last(t.store), {"windows.tilingOptionDrag": false});
            verify(named(t.page.contentItem, "Hold ⇧ key while dragging windows to show the layout’s zones"));
            Appearance.shortcutStyle = "pc";
            verify(named(t.page.contentItem, "Hold Alt key while dragging windows to tile"));
            verify(!named(t.page.contentItem, "Hold ⌥ key while dragging windows to tile"));
        } finally {
            Appearance.shortcutStyle = before;
        }
    }

    // Settings' own search and the shell's Search read one list (Grassfield.Ui SearchIndex): the tiling words find Windows and the
    // Dock's Desktop & Dock (integrator review of 1c08d6b, MINOR 5).
    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    function test_searchWordsFindTiling() {
        const page = id => SearchIndex.pages().find(p => p.id === id);
        const words = page("desktop").keywords.split(" ");
        for (const w of ["form", "horizon", "shelf", "corners"])
            verify(words.indexOf(w) >= 0, "Desktop & Dock for " + w);
        verify(words.indexOf("magnification") < 0, "no search word offers the retired magnification (R-4.2.1)");
        const windowWords = page("windows").keywords.split(" ");
        for (const w of ["tile", "tiling", "layouts", "plateaus", "capsule"]) {
            verify(windowWords.indexOf(w) >= 0, "Windows for " + w);
            verify(words.indexOf(w) < 0, "and not Desktop & Dock for " + w);
        }
        compare(page("windows").icon, "overview");
        compare(page("desktop").icon, "desktop");
        compare(page("default-apps").parent, "general", "Default Apps is a sub-pane of General");
        // Both searches take the list from there.
        verify(source("apps/settings/qml/Main.qml").indexOf("SearchIndex.pages()") >= 0);
        verify(source("shell/search/StepWords.qml").indexOf("SearchIndex.pages()") >= 0);
    }

    function test_showItemsOnDesktop() {
        const t = make();
        const box = named(t.page.contentItem, "Show items on the desktop");
        verify(box);
        compare(box.text, "On Desktop");
        verify(box.checked);
        mouseClick(box);
        compare(last(t.store), {"desktop.showIcons": false});
    }

    // A11-49: the drives and the size of the icons; both wait for the items to be shown at all.
    function test_drivesAndIconSizeOnDesktop() {
        const t = make();
        const box = named(t.page.contentItem, "Show memory sticks and external drives on the desktop");
        verify(box);
        verify(box.checked);
        mouseClick(box);
        compare(last(t.store), {"desktop.showVolumes": false});
        const group = named(t.page.contentItem, "Group the desktop’s files by kind");
        verify(group);
        verify(!group.checked);
        mouseClick(group);
        compare(last(t.store), {"desktop.groupKinds": true});
        const size = named(t.page.contentItem, "Icon size on the desktop");
        verify(size);
        compare(size.value, "medium");
        size.picked("large");
        compare(last(t.store), {"desktop.iconSize": "large"});
        t.store.set("desktop.showIcons", false);
        verify(!size.enabled);
        verify(!box.enabled);
    }

    function test_screenCorners() {
        const t = make();
        const button = find(t.page.contentItem, i => i.text === "Screen Corners…" && i.clicked !== undefined);
        verify(button);
        let asked = 0;
        t.page.screenCornersRequested.connect(() => asked++);
        button.clicked();
        compare(asked, 1);
        const sheet = createTemporaryObject(sheetComponent, testCase, {store: t.store});
        sheet.open();
        const corners = ["Top left corner", "Top right corner", "Bottom left corner", "Bottom right corner"];
        const keys = ["topLeft", "topRight", "bottomLeft", "bottomRight"];
        for (let i = 0; i < corners.length; i++) {
            const box = named(sheet, corners[i]);
            verify(box, corners[i]);
            compare(box.model.map(m => m.id), ["none", "overview", "notifications", "apps", "lock"]);
            box.picked("overview");
            compare(last(t.store), {["hotCorners." + keys[i]]: "overview"});
        }
    }

    // The owner's report (2026-11-22): the screen corners can be set for one display.
    function test_cornersScopeOneDisplay() {
        const t = make();
        const sheet = createTemporaryObject(sheetComponent, testCase, {store: t.store});
        sheet.open();
        sheet.scope.displays = threeDisplays();
        sheet.scope.displayId = "n:eDP-1";
        named(sheet, "Top left corner").picked("overview");
        compare(last(t.store), {"hotCorners.outputs": [{display: {name: "eDP-1", model: "", serial: ""}, topLeft: "overview"}]});
        compare(t.store.value("hotCorners.topLeft"), "none");
        sheet.scope.displayId = "all";
        named(sheet, "Top left corner").picked("lock");
        compare(last(t.store), {"hotCorners.topLeft": "lock"});
        verify(sheet.scope.displayCount > 1);
    }

    // The Size slider's control (LabelledSlider) at a row's control width, with French labels; a test sets other labels or widths.
    Component {
        id: dockSliderComponent
        SettingsQml.LabelledSlider {
            x: Tokens.settingsRowInset
            width: Tokens.settingsRowWideControlMinWidth
            title: "Size"
            labels: [{text: "Petit", at: 0}, {text: "Grand", at: 1}]
        }
    }

    // The end labels never overlap, whatever the language: each starts after the one before it plus a gap, in a long language as
    // in English; the first starts at the track's start and the last ends at its end.
    function test_sliderLabelsNeverOverlap() {
        for (const names of [["Petit", "Grand"], ["Small", "Large"]]) {
            const slider = createTemporaryObject(dockSliderComponent, testCase);
            verify(slider);
            slider.labels = [{text: names[0], at: 0}, {text: names[1], at: 1}];
            waitForRendering(slider);
            wait(50);
            const texts = names.map(w => find(slider, i => i.text === w && i.baselineOffset !== undefined));
            for (const t of texts)
                verify(t && t.visible, names[0]);
            compare(texts[0].x, 0, names[0] + " starts at the track's start");
            fuzzyCompare(texts[1].x + texts[1].width, slider.width, 1e-6, names[1] + " ends at the track's end");
            verify(texts[1].x >= texts[0].x + texts[0].width + Tokens.settingsSliderLabelGap, names[1] + " starts at " + texts[1].x + " after " + (texts[0].x + texts[0].width));
        }
    }

    // A slider that is off dims its labels with it (audit of January 2027, VQ-016).
    function test_sliderLabelsDimWithTheSlider() {
        const slider = createTemporaryObject(dockSliderComponent, testCase);
        const label = find(slider, i => i.text === "Petit" && i.baselineOffset !== undefined);
        compare(label.color.a, 1);
        slider.enabled = false;
        fuzzyCompare(label.color.a, Tokens.materialDisabledOpacity, 0.01);
        slider.enabled = true;
        compare(label.color.a, 1);
    }

    // The labels keep their places after a resize (the slider's travel changes after this item's width), and a label between the
    // ends (DockSlider's middle labels, none on the page today) is centred on its place along the knob's travel.
    function test_sliderLabelsKeepTheirPlaces() {
        const slider = createTemporaryObject(dockSliderComponent, testCase);
        slider.labels = [{text: "Small", at: 0}, {text: "Mid", at: 0.5}, {text: "Large", at: 1}];
        for (const w of [Tokens.settingsRowWideControlMinWidth, 200, 300]) {
            slider.width = w;
            waitForRendering(slider);
            wait(50);
            const small = find(slider, i => i.text === "Small" && i.baselineOffset !== undefined);
            const mid = find(slider, i => i.text === "Mid" && i.baselineOffset !== undefined);
            const large = find(slider, i => i.text === "Large" && i.baselineOffset !== undefined);
            verify(small && small.visible && mid && mid.visible && large && large.visible, "width " + w);
            compare(small.x, 0, "width " + w + ": Small at the start");
            fuzzyCompare(large.x + large.width, w, 1e-6, "width " + w + ": Large at the end");
            const centre = slider.slider.knobWidth / 2 + 0.5 * slider.slider.travel;
            verify(Math.abs(mid.x + mid.width / 2 - centre) <= 1, "width " + w + ": the middle label stays centred on its place (" + (mid.x + mid.width / 2) + " vs " + centre + ")");
        }
    }

    // At Settings' minimum window width the slider is only 40 wide: no label leaves the track and none overlaps another (a
    // label that cannot fit whole is left out), in French and English; the page's width shows them both.
    function test_sliderLabelsInsideTheTrackAtTheMinimumWidth() {
        const sets = [["Petit", "Grand"], ["Small", "Large"]];
        for (const names of sets) {
            const slider = createTemporaryObject(dockSliderComponent, testCase);
            slider.labels = [{text: names[0], at: 0}, {text: names[1], at: 1}];
            for (const w of [40, Tokens.settingsRowWideControlMinWidth]) {
                slider.width = w;
                waitForRendering(slider);
                wait(50);
                const shown = names.map(n => find(slider, i => i.text === n && i.baselineOffset !== undefined)).filter(t => t && t.visible);
                for (const t of shown)
                    verify(t.x >= 0 && t.x + t.width <= w, names[0] + " at " + w + ": " + t.text + " " + t.x + " to " + (t.x + t.width) + " leaves the track");
                for (let i = 1; i < shown.length; i++)
                    verify(shown[i].x >= shown[i - 1].x + shown[i - 1].width + Tokens.settingsSliderLabelGap, names[0] + " at " + w + ": " + shown[i].text + " overlaps " + shown[i - 1].text);
                if (w === Tokens.settingsRowWideControlMinWidth)
                    compare(shown.length, 2);
            }
        }
    }

    // ---- Default web browser (ADR-0055 D-6) ----------------------------------------------------------------------------
    // A backend on a map of files: the applications folder, the config folder and the state folder.
    Component {
        id: fakeBackendComponent
        QtObject {
            property string xdgConfigDir: "/cfg"
            property string grassfieldStateDir: "/state"
            property var applicationDirs: ["/apps"]
            property var currentDesktops: ["Grassfield", "Hyprland"]
            // $XDG_CONFIG_DIRS, each with autostart/ (Backend::systemAutostartDirs).
            property list<string> systemAutostartDirs: []
            property var unreadable: []
            // The programs that exist: names of $PATH and absolute paths.
            property var programs: ["sanaga", "chromium", "firefox", "zen-browser", "nocat", "nohttp", "hidden", "/usr/bin/fine", "wordcraft", "foot",
                "ghostty", "/usr/bin/webapp", "mailer"]
            // Default Apps: what the shared writer was asked (setDefaultApps, setDefaultTerminal) and the terminal query.
            property var appWrites: []
            property var terminalWrites: []
            property var queries: []
            property bool failApps: false
            function setDefaultApps(types: var, id: string): string {
                if (failApps)
                    return "not written";
                appWrites.push({types: types, id: id});
                let text = files["/cfg/grassfield-mimeapps.list"] ?? "";
                for (const t of types)
                    text = DefaultBrowserJs.withDefault(text, t, id);
                const next = Object.assign({}, files);
                next["/cfg/grassfield-mimeapps.list"] = text;
                files = next;
                return "";
            }
            function setDefaultTerminal(id: string): string {
                terminalWrites.push(id);
                const next = Object.assign({}, files);
                next["/cfg/grassfield-xdg-terminals.list"] = "# the session's terminal\n" + id + "\n";
                files = next;
                return "";
            }
            function readOnlyQuery(argv: var, tag: string): void {
                queries.push({argv: argv, tag: tag});
            }
            signal finished(string tag, bool ok, string output)
            property var files: ({})
            property bool failState: false
            property var writes: []
            function programExists(program: string): bool {
                return programs.indexOf(program) >= 0;
            }
            function desktopEntries(dir: string): var {
                const out = [];
                for (const path of Object.keys(files)) {
                    if (path.indexOf(dir + "/") === 0 && path.slice(dir.length + 1).indexOf("/") < 0 && path.endsWith(".desktop"))
                        out.push(path.slice(dir.length + 1));
                }
                return out.sort();
            }
            function readText(path: string): var {
                if (unreadable.indexOf(path) >= 0)
                    return {exists: true, ok: false, text: ""};
                return files[path] === undefined ? {exists: false, ok: false, text: ""} : {exists: true, ok: true, text: files[path]};
            }
            function writeDefaultAppsFile(path: string, text: string): string {
                if (failState && path.indexOf("/state/") === 0)
                    return "disk full";
                writes.push(path);
                const next = Object.assign({}, files);
                next[path] = text;
                files = next;
                return "";
            }
        }
    }

    function entry(name, exec, extra) {
        return "[Desktop Entry]\nType=Application\nName=" + name + "\nExec=" + exec + "\nCategories=Network;WebBrowser;\n"
            + "MimeType=x-scheme-handler/http;x-scheme-handler/https;text/html;\n" + (extra || "");
    }

    function browserFiles() {
        return {
            "/apps/sanaga.desktop": entry("Sanaga", "sanaga %U"),
            "/apps/chromium.desktop": entry("Chromium", "chromium %U"),
            "/apps/firefox.desktop": entry("Firefox", "firefox %u"),
            "/apps/omarchy-browser.desktop": entry("Browser", "omarchy-launch-browser %U"),
            "/apps/evil.desktop": entry("Evil", "xdg-open %u"),
            "/apps/launcher2.desktop": entry("Launcher", "/usr/bin/omarchy-launch-browser %U"),
            "/apps/hidden.desktop": entry("Hidden", "hidden %U", "NoDisplay=true\n"),
            // Each filter of the offer has its own entry that only it keeps out: a browser that is no WebBrowser, one that does not
            // handle http or https, a quoted launcher, a launcher behind uwsm; and a real browser behind uwsm that stays.
            "/apps/nocat.desktop": "[Desktop Entry]\nType=Application\nName=NoCategory\nExec=nocat %U\nCategories=Network;\nMimeType=x-scheme-handler/http;x-scheme-handler/https;\n",
            "/apps/nohttp.desktop": "[Desktop Entry]\nType=Application\nName=NoHttp\nExec=nohttp %U\nCategories=Network;WebBrowser;\nMimeType=text/html;\n",
            "/apps/quoted.desktop": entry("Quoted", "\"/usr/bin/xdg-open\" %u"),
            "/apps/uwsmlauncher.desktop": entry("UwsmLauncher", "uwsm app -- xdg-open %u"),
            "/apps/uwsmapp.desktop": entry("UwsmApp", "uwsm-app -- omarchy-launch-browser %U"),
            "/apps/zen.desktop": entry("Zen", "uwsm app -- zen-browser %u"),
            // An entry GLib could not run, or would read two ways, is never offered (delta review of PR #38).
            "/apps/gone.desktop": entry("Gone", "/nonexistent/bin/gone %u"),
            "/apps/gonewrap.desktop": entry("GoneWrap", "uwsm app -- no-such-browser %u"),
            "/apps/notry.desktop": entry("NoTry", "firefox %u", "TryExec=/nonexistent/bin/gone\n"),
            "/apps/dupexec1.desktop": entry("DupExec1", "firefox %u", "Exec=xdg-open %u\n"),
            "/apps/dupexec2.desktop": entry("DupExec2", "xdg-open %u", "Exec=firefox %u\n"),
            "/apps/duptry.desktop": entry("DupTry", "firefox %u", "TryExec=firefox\nTryExec=/nonexistent\n"),
            "/apps/duptype.desktop": entry("DupType", "firefox %u", "Type=Link\n"),
            "/apps/dupgroup.desktop": entry("DupGroup", "firefox %u", "[Desktop Action x]\nName=x\n[Desktop Entry]\nName=Again\n"),
            "/apps/dupindent.desktop": entry("DupIndent", "firefox %u", "  Exec=xdg-open %u\n"),
            "/apps/..-evil.desktop": entry("Evil", "firefox %u"),
            "/apps/tryok.desktop": entry("TryOk", "/usr/bin/fine %u", "TryExec=/usr/bin/fine\n"),
            "/apps/editor.desktop": "[Desktop Entry]\nType=Application\nName=Editor\nExec=editor %F\nCategories=Utility;\nMimeType=text/plain;\n",
            "/cfg/mimeapps.list": "[Default Applications]\ntext/html=chromium.desktop\nx-scheme-handler/http=chromium.desktop\nx-scheme-handler/https=chromium.desktop\n"
                + "x-scheme-handler/mailto=HEY.desktop\n",
            "/cfg/hyprland-mimeapps.list": "[Default Applications]\nx-scheme-handler/http=omarchy-browser.desktop\nx-scheme-handler/https=omarchy-browser.desktop\n"
        };
    }

    function makeWithBackend(files) {
        const backend = createTemporaryObject(fakeBackendComponent, testCase, {files: files});
        const page = createTemporaryObject(appsComponent, testCase, {backend: backend});
        verify(page);
        return {backend: backend, page: page};
    }

    // Only the installed browsers are offered, and never Omarchy's routing entry or an entry whose Exec is a launcher that
    // resolves the default again; the current one is read from the lists (the routing entry left out).
    function test_defaultBrowserOffersBrowsersOnly() {
        const t = makeWithBackend(browserFiles());
        compare(t.page.browserChoices.map(b => b.id).join(","), "chromium.desktop,firefox.desktop,sanaga.desktop,tryok.desktop,zen.desktop");
        compare(t.page.browserCurrent, "chromium.desktop");
        const box = named(t.page.contentItem, "Default web browser");
        verify(box, "the row is there");
    }

    // The row always shows the browser links open in now (never blank while a browser is installed). Stock chromium as the effective default
    // is shown (it is only no choice for the seed); the routing entry shows the browser the lists route to, else the first installed one;
    // a current entry that is not installed is passed over; picking the browser already shown is harmless; without any browser the row hides.
    function shownBrowser(t) {
        const box = named(t.page.contentItem, "Default web browser");
        verify(box, "the row is there");
        return box.value;
    }

    function test_defaultBrowserShowsTheEffectiveDefault() {
        // stock chromium named by Omarchy's mimeapps.list only
        let files = browserFiles();
        delete files["/cfg/hyprland-mimeapps.list"];
        let t = makeWithBackend(files);
        compare(t.page.browserCurrent, "chromium.desktop");
        compare(shownBrowser(t), "chromium.desktop");

        // only the routing entry names a browser, and a later item of the list does
        files = browserFiles();
        files["/cfg/mimeapps.list"] = "[Default Applications]\nx-scheme-handler/http=omarchy-browser.desktop;zen.desktop;\n";
        t = makeWithBackend(files);
        compare(t.page.browserCurrent, "zen.desktop", "the browser the lists route to");
        compare(shownBrowser(t), "zen.desktop");

        // the routing entry alone, nothing else named: the first installed browser
        files = browserFiles();
        files["/cfg/mimeapps.list"] = "[Default Applications]\nx-scheme-handler/http=omarchy-browser.desktop;\n";
        t = makeWithBackend(files);
        compare(t.page.browserCurrent, "chromium.desktop", "the first installed browser (by name)");
        compare(shownBrowser(t), "chromium.desktop");

        // no list at all
        files = browserFiles();
        delete files["/cfg/mimeapps.list"];
        delete files["/cfg/hyprland-mimeapps.list"];
        t = makeWithBackend(files);
        compare(shownBrowser(t), "chromium.desktop");

        // the current entry is missing (not installed, or a launcher): passed over, the next one named, else the first browser
        files = browserFiles();
        files["/cfg/mimeapps.list"] = "[Default Applications]\nx-scheme-handler/http=gone-forever.desktop;evil.desktop;firefox.desktop;\n";
        t = makeWithBackend(files);
        compare(shownBrowser(t), "firefox.desktop");
        files["/cfg/mimeapps.list"] = "[Default Applications]\nx-scheme-handler/http=gone-forever.desktop;\n";
        t = makeWithBackend(files);
        compare(shownBrowser(t), "chromium.desktop");

        // the session's list wins over the user's
        files = browserFiles();
        files["/cfg/grassfield-mimeapps.list"] = "[Default Applications]\nx-scheme-handler/http=sanaga.desktop;\n";
        t = makeWithBackend(files);
        compare(shownBrowser(t), "sanaga.desktop");

        // a user list that cannot be read: the row is not blank all the same
        files = browserFiles();
        t = makeWithBackend(files);
        t.backend.unreadable = ["/cfg/mimeapps.list"];
        t.page.readBrowsers();
        compare(shownBrowser(t), "chromium.desktop");
    }

    function test_defaultBrowserPickingTheShownOneIsHarmless() {
        const t = makeWithBackend(browserFiles());
        const shown = shownBrowser(t);
        verify(t.page.setBrowser(shown), "the shown browser can be picked again");
        compare(t.page.browserCurrent, shown);
        compare(t.page.browserError, "");
        verify(t.backend.files["/cfg/grassfield-mimeapps.list"].indexOf("x-scheme-handler/http=" + shown + ";\n") >= 0);
        compare(t.backend.files["/cfg/mimeapps.list"], browserFiles()["/cfg/mimeapps.list"], "the user's mimeapps.list is never written");
        // again: the same result
        verify(t.page.setBrowser(shown));
        compare(t.page.browserCurrent, shown);
    }

    function test_defaultBrowserRowHidesWithoutAnyBrowser() {
        const files = {
            "/apps/editor.desktop": "[Desktop Entry]\nType=Application\nName=Editor\nExec=editor %F\nCategories=Utility;\nMimeType=text/plain;\n",
            "/cfg/mimeapps.list": "[Default Applications]\nx-scheme-handler/http=chromium.desktop\n"
        };
        const t = makeWithBackend(files);
        compare(t.page.browserChoices.length, 0);
        compare(t.page.browserCurrent, "");
        const box = named(t.page.contentItem, "Default web browser");
        verify(!box || !box.visible, "the row is hidden");
    }

    function test_defaultBrowserRowIsHiddenWithoutBackend() {
        const t = {page: createTemporaryObject(appsComponent, testCase)};
        compare(t.page.browserChoices.length, 0);
        verify(!named(t.page.contentItem, "Default web browser") || !named(t.page.contentItem, "Default web browser").visible);
    }

    // The row writes the session's list (the four web types, the other lines kept) and records the choice as the user's.
    function test_defaultBrowserWritesTheListAndTheRecord() {
        const files = browserFiles();
        files["/cfg/grassfield-mimeapps.list"] = "# mine\n[Default Applications]\ninode/directory=org.grassfield.Files.desktop;\ntext/html=old.desktop;\n";
        files["/state/default-apps.state"] = "notes.state=seeded\nnotes.text/markdown=-\n";
        const t = makeWithBackend(files);
        named(t.page.contentItem, "Default web browser").picked("sanaga.desktop");
        const list = t.backend.files["/cfg/grassfield-mimeapps.list"];
        compare(list, "# mine\n[Default Applications]\ninode/directory=org.grassfield.Files.desktop;\ntext/html=sanaga.desktop;\nx-scheme-handler/http=sanaga.desktop;\n"
            + "x-scheme-handler/https=sanaga.desktop;\napplication/xhtml+xml=sanaga.desktop;\n");
        const state = t.backend.files["/state/default-apps.state"];
        verify(state.indexOf("web.state=user\n") >= 0, "recorded as the user's: " + state);
        verify(state.indexOf("web.chosen=sanaga.desktop\n") >= 0, "the choice is recorded: " + state);
        verify(state.indexOf("web.x-scheme-handler/http=chromium.desktop\n") >= 0 && state.indexOf("web.text/html=chromium.desktop\n") >= 0,
               "the baseline is what the user's own lists name (the routing entry left out): " + state);
        verify(state.indexOf("web.application/xhtml+xml=-\n") >= 0, "a type no list names is recorded as nothing: " + state);
        verify(state.indexOf("notes.state=seeded\n") >= 0 && state.indexOf("notes.text/markdown=-\n") >= 0, "the other group's record is kept");
        compare(t.page.browserCurrent, "sanaga.desktop");
        compare(t.backend.files["/cfg/mimeapps.list"], browserFiles()["/cfg/mimeapps.list"], "the user's mimeapps.list is never written");
        // Chromium again (stock Omarchy's browser): written all the same, as the user's choice.
        named(t.page.contentItem, "Default web browser").picked("chromium.desktop");
        verify(t.backend.files["/cfg/grassfield-mimeapps.list"].indexOf("x-scheme-handler/https=chromium.desktop;\n") > 0);
        verify(t.backend.files["/state/default-apps.state"].indexOf("web.state=user\n") >= 0);
    }

    // No launcher is ever chosen, nothing outside the offered list either; a record that cannot be written leaves the list as it was.
    function test_defaultBrowserNeverChoosesALauncherOrFailsHalfWay() {
        const t = makeWithBackend(browserFiles());
        for (const id of ["omarchy-browser.desktop", "evil.desktop", "launcher2.desktop", "hidden.desktop", "editor.desktop", "../x.desktop", "sanaga",
                          "nocat.desktop", "nohttp.desktop", "quoted.desktop", "uwsmlauncher.desktop", "uwsmapp.desktop", "gone.desktop", "gonewrap.desktop",
                          "notry.desktop", "dupexec1.desktop", "dupexec2.desktop", "duptry.desktop", "duptype.desktop", "dupgroup.desktop", "dupindent.desktop", "..-evil.desktop"])
            verify(!t.page.setBrowser(id), id + " is refused");
        compare(t.backend.writes.length, 0, "nothing was written");
        t.backend.failState = true;
        verify(!t.page.setBrowser("sanaga.desktop"));
        compare(t.backend.writes.length, 0, "the record failed first: the list is untouched");
        compare(t.page.browserCurrent, "chromium.desktop");
    }

    // A failed pick shows a short sentence under the row (Grassfield.Ui row subtitle) and leaves the lists as they were; the next
    // successful pick clears it. A list that is not valid UTF-8 (the backend answers ok false) is never rewritten.
    function test_defaultBrowserShowsAShortErrorOnFailure() {
        const t = makeWithBackend(browserFiles());
        t.backend.failState = true;
        verify(!t.page.setBrowser("sanaga.desktop"));
        verify(t.page.browserError !== "", "the page says it failed");
        const shown = find(t.page.contentItem, i => i.text === t.page.browserError && i.visible === true);
        verify(shown, "and the sentence is on screen");
        t.backend.failState = false;
        verify(t.page.setBrowser("sanaga.desktop"));
        compare(t.page.browserError, "");
        // not UTF-8: refused, no write at all
        const u = makeWithBackend(browserFiles());
        u.backend.unreadable = ["/cfg/mimeapps.list"];
        verify(!u.page.setBrowser("sanaga.desktop"));
        verify(u.page.browserError !== "");
        compare(u.backend.writes.length, 0);
        const v = makeWithBackend(browserFiles());
        v.backend.unreadable = ["/cfg/grassfield-mimeapps.list"];
        verify(!v.page.setBrowser("sanaga.desktop"));
        compare(v.backend.writes.length, 0);
    }

    // ---- Default Apps (owner report 2026-11-22) ------------------------------------------------------------------------------
    function defaultAppsFiles() {
        const f = browserFiles();
        f["/apps/wordcraft.desktop"] = "[Desktop Entry]\nType=Application\nName=WordCraft\nExec=wordcraft %F\n"
            + "MimeType=application/vnd.openxmlformats-officedocument.wordprocessingml.document;application/msword;\n";
        // An Omarchy-style web app: no MimeType at all, only Other… offers it.
        f["/apps/webapp-docs.desktop"] = "[Desktop Entry]\nType=Application\nName=Docs Web App\nExec=/usr/bin/webapp https://docs.example\n";
        f["/apps/mailer.desktop"] = "[Desktop Entry]\nType=Application\nName=Mailer\nExec=mailer %u\nMimeType=x-scheme-handler/mailto;\n";
        f["/apps/foot.desktop"] = "[Desktop Entry]\nType=Application\nName=Foot\nExec=foot\nCategories=System;TerminalEmulator;\n";
        f["/apps/foot-server.desktop"] = "[Desktop Entry]\nType=Application\nName=Foot Server\nExec=foot --server\nCategories=System;TerminalEmulator;\n";
        f["/apps/footclient.desktop"] = "[Desktop Entry]\nType=Application\nName=Foot Client\nExec=footclient\nCategories=System;TerminalEmulator;\n";
        f["/apps/com.mitchellh.ghostty.desktop"] = "[Desktop Entry]\nType=Application\nName=Ghostty\nExec=ghostty --gtk-single-instance=true\n"
            + "Categories=System;TerminalEmulator;\n";
        f["/cfg/grassfield-mimeapps.list"] = "[Default Applications]\napplication/msword=libreoffice-writer.desktop;\n";
        return f;
    }

    function row(page, id) {
        return id === "mail" ? page.mailRow : id === "terminal" ? page.terminalRow : page.kindRows.find(r => r.id === id);
    }

    // Each kind offers the apps that list its first type, the one the row shows, and Other… (any app); the row shows what the lists name; Terminal offers
    // the terminal emulators (never a server or client launcher, never Other…) and shows the one xdg-terminal-exec opens.
    function test_defaultAppsRowsOfferTheCapableAppsAndOther() {
        const t = makeWithBackend(defaultAppsFiles());
        const docs = row(t.page, "documents");
        verify(docs, "a Documents row");
        // LibreOffice Writer lists only a later type of the kind here: it is the current app all the same, so it is shown.
        compare(docs.choices.map(c => c.id).join(","), "wordcraft.desktop,libreoffice-writer.desktop,grassfield:other");
        compare(docs.current, "libreoffice-writer.desktop", "the session list's choice for the first type it names");
        compare(row(t.page, "mail").choices.map(c => c.id).join(","), "mailer.desktop,HEY.desktop,grassfield:other");
        compare(row(t.page, "mail").current, "HEY.desktop", "the user's own list");
        compare(row(t.page, "pdf").choices[0].id, "", "nothing set and nothing opens it: None first");
        const term = row(t.page, "terminal");
        compare(term.choices.map(c => c.id).join(","), "foot.desktop,com.mitchellh.ghostty.desktop", "terminals only (Foot, Ghostty), by name");
        verify(t.backend.queries.some(q => q.tag === "desktop.terminal" && q.argv.join(" ") === "xdg-terminal-exec --print-id"));
        t.backend.finished("desktop.terminal", true, "com.mitchellh.ghostty.desktop\n");
        compare(row(t.page, "terminal").current, "com.mitchellh.ghostty.desktop", "what xdg-terminal-exec opens now");
        verify(named(t.page.contentItem, "Documents"), "the Documents popup is on the page");
        verify(named(t.page.contentItem, "Default terminal"), "the Terminal popup is on the page");
    }

    // A pick goes through the backend's shared writer: a capable app gets the kind's types it lists; an app picked with Other…
    // (one that lists none, a web app) gets all of them; the terminal goes to the session's terminal list; a failure says so.
    function test_defaultAppsPicksWriteTheSessionList() {
        const t = makeWithBackend(defaultAppsFiles());
        t.page.pick(row(t.page, "documents"), "wordcraft.desktop");
        compare(t.backend.appWrites.length, 1);
        compare(t.backend.appWrites[0].types.join(","), "application/vnd.openxmlformats-officedocument.wordprocessingml.document,application/msword");
        compare(t.backend.appWrites[0].id, "wordcraft.desktop");
        compare(row(t.page, "documents").current, "wordcraft.desktop", "the row reads the list again");
        // Other…: the picker is asked, with every app; the one chosen gets every type of the kind.
        let asked = null;
        t.page.appPickerRequested.connect((apps, texts, chosen) => asked = {apps: apps, texts: texts, chosen: chosen});
        t.page.pick(row(t.page, "spreadsheets"), "grassfield:other");
        verify(asked !== null, "Other… opens the app picker");
        verify(asked.apps.some(a => a.file === "webapp-docs.desktop"), "every app, also one that lists no type");
        asked.chosen({file: "webapp-docs.desktop", name: "Docs Web App", icon: ""});
        const w = t.backend.appWrites[1];
        compare(w.id, "webapp-docs.desktop");
        compare(w.types.join(","), DefaultAppsJs.KINDS.find(k => k.id === "spreadsheets").types.join(","), "every spreadsheet type");
        compare(row(t.page, "spreadsheets").current, "webapp-docs.desktop");
        verify(row(t.page, "spreadsheets").choices.some(c => c.id === "webapp-docs.desktop"), "shown in the popup though it lists no type");
        // The terminal.
        compare(row(t.page, "terminal").current, "foot.desktop", "nothing printed or listed yet: the first terminal");
        t.page.pick(row(t.page, "terminal"), "com.mitchellh.ghostty.desktop");
        compare(t.backend.terminalWrites, ["com.mitchellh.ghostty.desktop"]);
        compare(row(t.page, "terminal").current, "com.mitchellh.ghostty.desktop");
        // Picking None or the shown app writes nothing; an app that is not installed is refused.
        t.page.pick(row(t.page, "pdf"), "");
        t.page.pick(row(t.page, "documents"), "wordcraft.desktop");
        verify(!t.page.choose(row(t.page, "pdf"), "nothere.desktop", false));
        compare(t.backend.appWrites.length, 2);
        // A failure: a short sentence under the row.
        t.backend.failApps = true;
        verify(!t.page.choose(row(t.page, "pdf"), "wordcraft.desktop", false));
        verify((t.page.rowErrors["pdf"] ?? "") !== "", "the row says it failed");
    }

    // Review of the Default Apps change: Other… sets every type of the kind, also for an app that lists some of them; a row with no
    // default named shows the app that opens the type anyway (the first installed one of the applications folders' mimeinfo.cache,
    // as GLib and xdg-mime resolve it), never None while one would; the kinds cover macro-enabled Office files, the templates,
    // .xz, .bz2 and Python 3.
    function test_defaultAppsOtherSetsEveryTypeAndRowsShowWhatOpens() {
        const f = defaultAppsFiles();
        f["/apps/mimeinfo.cache"] = "[MIME Cache]\nimage/jpeg=gone.desktop;wordcraft.desktop;mailer.desktop;\nvideo/mp4=gone.desktop;\n";
        const t = makeWithBackend(f);
        compare(row(t.page, "pictures").current, "wordcraft.desktop", "the first installed app of the cache line");
        compare(row(t.page, "videos").current, "", "no installed app opens it: None");
        let asked = null;
        t.page.appPickerRequested.connect((apps, texts, chosen) => asked = chosen);
        t.page.pick(row(t.page, "documents"), "grassfield:other");
        verify(asked !== null);
        asked({file: "wordcraft.desktop", name: "WordCraft", icon: ""});
        const w = t.backend.appWrites[t.backend.appWrites.length - 1];
        compare(w.id, "wordcraft.desktop");
        compare(w.types.join(","), DefaultAppsJs.KINDS.find(k => k.id === "documents").types.join(","), "Other…: every document type");
        const all = [].concat(...DefaultAppsJs.KINDS.map(k => k.types));
        for (const type of ["application/vnd.ms-word.document.macroEnabled.12", "application/vnd.ms-excel.sheet.macroEnabled.12",
                            "application/vnd.ms-powerpoint.presentation.macroEnabled.12", "application/vnd.openxmlformats-officedocument.presentationml.template",
                            "application/vnd.oasis.opendocument.text-template", "application/vnd.oasis.opendocument.spreadsheet-template",
                            "application/vnd.oasis.opendocument.presentation-template", "application/x-xz", "application/x-bzip2", "text/x-python3"])
            verify(all.indexOf(type) >= 0, type + " belongs to a kind");
        compare(DefaultAppsJs.typesFor({mimeTypes: ["application/msword"]}, ["application/msword", "application/rtf"], false).join(","), "application/msword",
                "picked in the popup: the types it lists");
    }

    // A choice is always the one the row then shows (audit 2, A2b-07): an app that reads JSON but not plain text is not offered for "Text
    // and code"; and the row names what really opens (A2b-06): the lists of XDG_CONFIG_DIRS come before the applications folders', and an
    // app that is not in the menus goes by its name, not by its file's.
    function test_defaultAppsShowWhatOpensByItsName() {
        const f = defaultAppsFiles();
        f["/apps/firebird.desktop"] = "[Desktop Entry]\nType=Application\nName=Firebird\nExec=sanaga %u\nMimeType=application/json;\n";
        f["/apps/plain.desktop"] = "[Desktop Entry]\nType=Application\nName=Plain\nExec=editor %F\nMimeType=text/plain;\n";
        f["/apps/hidden-editor.desktop"] = "[Desktop Entry]\nType=Application\nName=Editor\nExec=editor %F\nNoDisplay=true\nMimeType=text/plain;\n";
        f["/apps/mimeapps.list"] = "[Default Applications]\ntext/plain=hidden-editor.desktop;\n";
        f["/sys/mimeapps.list"] = "[Default Applications]\ntext/plain=plain.desktop;\n";
        const t = makeWithBackend(f);
        compare(row(t.page, "text").current, "hidden-editor.desktop");
        compare(row(t.page, "text").choices.find(c => c.id === "hidden-editor.desktop").text, "Editor");
        verify(!row(t.page, "text").choices.some(c => c.id === "firebird.desktop"), "it cannot open the type the row shows");
        t.backend.systemAutostartDirs = ["/sys/autostart"];
        t.page.refreshRows();
        compare(row(t.page, "text").current, "plain.desktop", "the system's configuration folders first");
        compare(DefaultAppsJs.lookupPaths("/cfg", ["/sys/autostart", "/etc/xdg/autostart"], ["/apps"], ["Hyprland"]),
            ["/cfg/hyprland-mimeapps.list", "/cfg/mimeapps.list", "/sys/hyprland-mimeapps.list", "/sys/mimeapps.list", "/etc/xdg/hyprland-mimeapps.list",
                "/etc/xdg/mimeapps.list", "/apps/hyprland-mimeapps.list", "/apps/mimeapps.list"]);
    }

    Component {
        id: folderListComp
        SettingsQml.FolderList {
            width: 440
            backend: QtObject {
                property string homeDir: "/home/ada"
            }
        }
    }

    // The folders in the Dock (audit 2, A2b-03): by their name and where they lie, once each however the path is written, and never a
    // button that does nothing.
    function test_folderList() {
        const list = createTemporaryObject(folderListComp, testCase, {folders: ["~/Projets", "/srv/films/"], most: 3});
        const edits = [];
        list.edited.connect(l => edits.push(l));
        compare([list.nameOf("~/Projets"), list.placeOf("~/Projets")], ["Projets", ""]);
        compare([list.nameOf("/srv/films/"), list.placeOf("/srv/films/")], ["films", "/srv"]);
        compare(list.placeOf("~/a/b"), "~/a");
        list.add("/home/ada/Projets");
        compare(edits.length, 0);
        compare(list.note, "“Projets” is already in the list.");
        list.add("/home/ada/Photos");
        compare(edits, [["~/Projets", "/srv/films/", "/home/ada/Photos"]]);
        compare(list.note, "");
        list.folders = edits[0];
        verify(list.full);
        list.add("/home/ada/Encore");
        compare(edits.length, 1, "full: the row says so and its button is off");
        list.remove("/srv/films/");
        compare(edits[1], ["~/Projets", "/home/ada/Photos"]);
    }
}
