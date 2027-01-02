import QtQuick
import QtTest
import Grassfield.Ui

// The shell's forms recomposed by owner decision Q-35 (cahier des charges section 13) along the UI audit's directions
// (docs/testing/ui-audit-2026-12-09.md, 5.7 and 5.8): the OSD, the capture toolbar, the Apps panel's delete mode and Search's
// field. Each was the copy of another system's form; each now keeps its habit (what it does, its keys, its names for a screen
// reader) in Grassfield's own form. These surfaces need Quickshell and a compositor, so their sources are read and their tokens
// measured; the Switcher's form is tests/unit/tst_selectionroles.qml. Run with QML_XHR_ALLOW_FILE_READ=1.
TestCase {
    id: tc
    name: "ShellForms"
    width: 320
    height: 80
    visible: true
    when: windowShown

    // The one search field, as Search's Clipboard view uses it (its own glyph).
    SearchField {
        id: field
        width: 280
        glyph: "clipboard"
    }

    function findChild(item, name) {
        if (item.objectName === name)
            return item;
        for (let i = 0; i < item.children.length; i++) {
            const hit = findChild(item.children[i], name);
            if (hit)
                return hit;
        }
        return null;
    }

    // The file without its comments: a rule is what the code does, not what a comment says.
    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText.replace(/\/\/.*$/gm, "");
    }

    function raw(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        return xhr.responseText;
    }

    // ---- The OSD (UI audit 5.8: the former top-right pill was a copy) ----

    // The first card of the Feed's column: a banner's width, the column's inset, the floating corner (not a pill: no corner of
    // half its height), the gap of two banners to the one under it.
    function test_theOsdIsACardOfTheFeedsColumn() {
        compare(Tokens.osdWidth, Tokens.notificationBannerWidth, "a banner's width");
        compare(Tokens.osdTopInset, Tokens.notificationCenterInset, "the column's inset");
        compare(Tokens.osdGap, Tokens.notificationBannerGap, "the banners' gap");
        compare(Tokens.osdRadius, Tokens.radiusBanner, "the floating role");
        verify(Tokens.osdRadius < Tokens.osdHeight / 2, "a card, not a pill");
        const text = source("shell/osd/OsdWindow.qml");
        verify(!/radius: (card\.height|Tokens\.osdHeight) \/ 2/.test(text), "no corner of half the card's height");
        verify(/Material \{\s*mistClass: "panel"\s*anchors\.fill: parent\s*radius: Tokens\.osdRadius/.test(text), "the panel class, the floating corner");
        verify(/Region \{\s*id: blur\s*item: card\s*radius: Tokens\.osdRadius/.test(text), "its blur region, the same corner");
        verify(text.indexOf("y: Tokens.menubarHeight + Tokens.osdTopInset") >= 0, "the column's inset under the bar");
        // The banners still make room for it by its height and its gap (shell/notifications/Banners.qml).
        verify(source("shell/notifications/Banners.qml").indexOf("Tokens.osdHeight + Tokens.osdGap") >= 0);
        // The row, the gaps and the level line fit in the card.
        verify(Tokens.spacingMd + Tokens.osdRowHeight + Tokens.spacingSm + Tokens.osdLevelThickness + Tokens.spacingMd <= Tokens.osdHeight);
    }

    // The level drawn as the horizon line: the Dock's 2 px line over the whole range, thickening to 4 px over the level, in the
    // horizon line's colour (the text colour where it falls short on the Mist); the thickness tells the level, and so do the
    // words at the row's end (R-8.4).
    function test_theLevelIsTheHorizonLine() {
        compare(Tokens.osdLineThickness, Tokens.dockLineThickness, "the Dock's line");
        compare(Tokens.osdLevelThickness, Tokens.dockIndicatorThickness, "the Dock's thickened line");
        verify(Tokens.osdLevelThickness > Tokens.osdLineThickness, "the level is a shape");
        const text = source("shell/osd/OsdWindow.qml");
        verify(text.indexOf("Accent.focusRing(Appearance.colors.accentLine, Appearance.colors.materialTint, Appearance.colors.text, Tokens.controlFocusRingMinContrast)") >= 0, "the horizon line's colour");
        verify(/objectName: "osdLine"[\s\S]{0,300}height: Tokens\.osdLineThickness[\s\S]{0,120}color: win\.lineColor/.test(text), "the line");
        verify(/objectName: "osdLevel"[\s\S]{0,900}width: parent\.width \* \(Osd\.muted \? 0 : Math\.min\(1, Osd\.level \/ Osd\.full\)\)\s*height: Tokens\.osdLevelThickness[\s\S]{0,160}color: win\.lineColor/.test(text), "the level");
        verify(/objectName: "osdValue"[\s\S]{0,400}text: Osd\.valueText/.test(text), "the level in words");
        // The words are made once, for the card and for the menu bar's capsule.
        verify(/valueText: \{[\s\S]{0,800}return root\.leveled && !root\.muted \? qsTr\("%1%"\)\.arg\(Math\.round\(root\.level \* 100\)\)/.test(source("shell/osd/Osd.qml")), "a share of a hundred");
        verify(/font\.features: \{"tnum": 1\}/.test(text), "in tabular figures");
        verify(text.indexOf("osdBarHeight") < 0 && text.indexOf("id: track") < 0, "no bar");
        // Its names for a screen reader are kept, and the level still jumps under Reduce Motion.
        verify(text.indexOf('qsTr("Volume %1%")') >= 0 && text.indexOf('qsTr("Brightness %1%")') >= 0);
        verify(text.indexOf('qsTr("Keyboard brightness %1%")') >= 0 && text.indexOf('qsTr("Input source %1")') >= 0);
        verify(/Behavior on width \{\s*enabled: !Appearance\.reduceMotion && level\.steady/.test(text));
        verify(!/macOS|pill/.test(raw("shell/osd/OsdWindow.qml")), "no copied form named or justified");
    }

    // ---- The capture toolbar (UI audit 5.8: the former bar repeated another system's word for word) ----

    // A floating plate of Mist with the floating corner (not a capsule), built of the toolbar's one grammar: every button group is
    // a ToolbarGroup, the close is a single-button group with the one close symbol, the action the shared primary Button.
    function test_theCaptureBarSpeaksTheToolbarGrammar() {
        compare(Tokens.captureToolbarRadius, Tokens.radiusPanel, "the floating role");
        verify(Tokens.captureToolbarRadius < Tokens.captureToolbarHeight / 2, "not a capsule");
        compare(Tokens.captureToolbarHeight, Tokens.toolbarCapsule + 2 * Tokens.captureToolbarPadding, "a row of groups, spacing.md round it");
        compare(Tokens.captureToolbarPadding, Tokens.spacingMd);
        compare(Tokens.captureToolbarBottomGap, Tokens.spacingXl);
        const text = source("shell/capture/CaptureToolbar.qml");
        verify(/Material \{\s*mistClass: "panel"\s*anchors\.fill: parent\s*radius: Tokens\.captureToolbarRadius/.test(text), "the panel class, the floating corner");
        verify(/Region \{\s*id: blur\s*item: bar\s*radius: Tokens\.captureToolbarRadius/.test(text), "its blur region, the same corner");
        verify(text.indexOf("captureToolbarHeight / 2") < 0, "no round ends");
        for (const group of ["closeGroup", "kindGroup", "areaGroup", "optionsGroup"])
            verify(new RegExp("ToolbarGroup \\{\\s*objectName: \"" + group + "\"").test(text), group + " is a ToolbarGroup");
        verify(/objectName: "closeGroup"\s*ToolButton \{\s*capsule: true\s*iconName: "close-glyph"/.test(text), "the one close symbol");
        verify(/objectName: "captureAction"[\s\S]{0,200}primary: true\s*push: true/.test(text), "the shared primary button");
        verify(text.indexOf("component Divider") < 0 && text.indexOf("selectedFill") < 0, "no hand-made divider, no neutral plate of its own");
        verify(text.indexOf("Tokens.materialSelectionOpacity") < 0);
        verify(!/macOS|glass/.test(raw("shell/capture/CaptureToolbar.qml")), "no copied form named or justified");
    }

    // Two choices, what is made and of what, each a group of radio buttons; every area stays in its group whatever the kind, so the
    // bar keeps its width and nothing moves under the pointer; the words are Grassfield's (Q-25: the bar is Capture).
    function test_theCaptureBarHasItsOwnWords() {
        const text = source("shell/capture/CaptureToolbar.qml");
        verify(/model: Model\.AREAS\s/.test(text), "every area in the group");
        verify(text.indexOf("enabled: Model.areasFor(win.kind).some(a => a.id === button.modelData.id)") >= 0, "an area the kind does not offer is disabled");
        verify(text.indexOf("onClicked: root.controller.choose(Model.modeFor(win.kind, button.modelData.id))") >= 0);
        verify(text.indexOf('onClicked: root.controller.choose(Model.modeFor("video", win.area))') >= 0);
        verify(text.indexOf('Accessible.name: qsTr("Capture")') >= 0, "the bar is Capture");
        for (const word of ["Picture", "Video", "Whole Screen", "One Window", "An Area", "Text in an Area", "Destination", "Delay",
                            "Show a Thumbnail Afterwards", "Keep the Last Area", "Include the Pointer", "Freeze the Screen First", "Hide Icons on the Desktop",
                            "Calm While Recording", "Capture the Last Area Again", "Options", "Close", "Record"])
            verify(text.indexOf('qsTr("' + word + '")') >= 0, word);
        for (const copied of ["Show Floating Thumbnail", "Remember Last Selection", "Show Mouse Pointer", "Capture Previous Area",
                              "Capture Entire Screen", "Capture Selected Window", "Capture Selected Portion", "Record Entire Screen",
                              "Record Selected Portion", "Screenshot\")", "Save to"])
            verify(text.indexOf(copied) < 0, "no copied label: " + copied);
        // The keys are kept: Esc closes, Return acts, Left and Right walk the modes.
        verify(/case Qt\.Key_Escape:\s*root\.controller\.hide\(\);/.test(text));
        verify(/case Qt\.Key_Enter:\s*win\.act\(\);/.test(text));
        verify(/case Qt\.Key_Left:\s*root\.controller\.step\(-1\);/.test(text) && /case Qt\.Key_Right:\s*root\.controller\.step\(1\);/.test(text));
        // Esc closes from a control of the bar too, once Tab has put the keyboard there (VQ-058): the keys' item is no parent of the bar.
        verify(/Accessible\.role: Accessible\.ToolBar\s*Accessible\.name: qsTr\("Capture"\)\s*Keys\.onEscapePressed: root\.controller\.hide\(\)/.test(text), "Esc on a button closes");
    }

    // ---- The Apps panel's delete mode (UI audit 5.7: rocking icons with a red badge were a copy) ----

    // A static mode: nothing rocks; an app the Store may remove stands on a plate of Mist (the panel class, the card corner, no
    // shadow) with its Remove button, the shared push button whose name says the app (the visible word is in it, WCAG 2.5.3).
    function test_theDeleteModeIsStatic() {
        compare(Tokens.launcherRemovePlateRadius, Tokens.radiusGroup, "the card role");
        const cell = source("shell/apps/AppsCell.qml");
        // The hover plate's fade out (Q-46) is the cell's one animation: nothing jiggles, turns or loops for the mode.
        verify(!/jiggle|rotation|loops:/i.test(cell), "nothing moves to say the mode is on");
        compare((cell.match(/NumberAnimation/g) ?? []).length, 1, "one animation: the hover plate's fade out");
        verify(cell.indexOf("Tokens.colors.destructive") < 0 && cell.indexOf("colors.destructive") < 0, "no red badge");
        verify(cell.indexOf("CloseGlyph") < 0, "no cross on the icon");
        verify(/active: root\.removing\s[\s\S]{0,200}sourceComponent: Material \{\s*objectName: "appsRemovePlate"\s*mistClass: "panel"\s*shadowEnabled: false/.test(cell), "the plate of Mist");
        verify(/radius: Tokens\.launcherRemovePlateRadius/.test(cell));
        verify(/active: root\.removing\s[\s\S]{0,400}sourceComponent: Button \{\s*objectName: "appsRemove"/.test(cell), "the Remove button");
        verify(cell.indexOf("readonly property bool removing: root.editing && root.removable") > 0);
        // It stands in the place of the name, clear of the icon (audit A4-33).
        verify(/y: PixelGrid\.snap\(root\.list \? \(root\.cellH - height\) \/ 2 : root\.iconTop \+ Tokens\.launcherIconSize \+ Tokens\.launcherLabelGap, root\.pixelRatio\)/.test(cell), "under the icon");
        verify(/ElidedText \{\s*visible: !root\.list && !root\.removing/.test(cell), "in the place of the name");
        // The right button opens the item's menu, in the mode or not (audit A13-08).
        verify(/mouse\.button === Qt\.RightButton\)\s*root\.menuRequested\(mouse\.x, mouse\.y\);/.test(cell), "the right button is the menu");
        // The grid and the window name an item by its id, which the person's arrangement keeps, never by the model's key.
        verify(!/\.key\b/.test(source("shell/apps/AppsGrid.qml")), "ids in the grid");
        verify(!/(item|\]|modelData)\.key\b/.test(source("shell/apps/AppsWindow.qml")), "ids in the window");
        verify(/push: true[\s\S]{0,80}text: qsTr\("Remove"\)\s*Accessible\.name: qsTr\("Remove \u201c%1\u201d"\)\.arg\(root\.info\.name\)\s*onClicked: root\.deleteRequested\(\)/.test(cell), "the shared push button, named after the app");
        verify(/onClicked: mouse => \{[\s\S]{0,260}else if \(!hold\.done && \(!root\.editing \|\| root\.folder\)\)\s*root\.activated\(\);/.test(cell), "a click launches nothing in the mode, nor does the release of a hold");
        verify(source("shell/apps/AppsGrid.qml").indexOf("position: index") < 0, "no phase to hand each icon");
        // The keys: Return on the selected removable app is its Remove button; Alt starts and ends the mode, Esc ends it.
        const controller = source("shell/apps/AppsController.qml");
        verify(/if \(editing && !items\[at\]\.folder\)\s*requestDelete\(items\[at\]\);\s*else\s*activate\(items\[at\]\);/.test(controller), "Return in the mode");
        const win = source("shell/apps/AppsWindow.qml");
        verify(/case Qt\.Key_Alt:\s*if \(c\.editing\)\s*c\.stopEditing\(\);\s*else\s*c\.startEditing\(\);/.test(win));
        verify(/case Qt\.Key_Escape:\s*if \(c\.editing\) \{\s*c\.stopEditing\(\);/.test(win));
        verify(!/macOS|Launchpad/.test(raw("shell/apps/AppsCell.qml")), "no copied form named or justified");
        // The menu from the keyboard (apps.md A14; audit 10.6): the window's keys ask Model.opensMenuByKey with the Menu and F10 codes
        // before anything else, and open the selected item's menu under its icon.
        verify(/if \(Model\.opensMenuByKey\(\{[^}]*menuKey: Qt\.Key_Menu, f10Key: Qt\.Key_F10\}\)\) \{\s*win\.openSelectedMenu\(\);/.test(win), "the Menu key and Shift+F10");
        verify(/function openSelectedMenu\(\): void \{[\s\S]{0,400}win\.openMenu\(c\.items\[c\.selected\]\.id, cell, cell\.width \/ 2, cell\.iconTop \+ cell\.iconSize\);/.test(win), "under the selected icon");
    }

    // ---- Search's field (UI audit 5.7: an 85-tall field above the panel, its query at 22) ----

    // The field is the shared SearchField, the one of Apps and Settings; a host names the glyph at its start (Search's Clipboard
    // view: the clipboard), "search" otherwise.
    function test_theSearchFieldTakesItsHostsGlyph() {
        const glyph = findChild(field, "searchGlyph");
        verify(glyph !== null, "the field's glyph");
        compare(glyph.name, "clipboard");
        field.glyph = "search";
        compare(glyph.name, "search");
        compare(field.height, Tokens.toolbarSearchHeight, "one field, one height");
        compare(field.font.pixelSize, Tokens.typographyBodySize, "the body role, not 22");
        const panel = source("shell/search/SearchPanel.qml");
        verify(panel.indexOf("TextInput {") < 0, "no field of its own");
        verify(!/macOS|Spotlight/.test(raw("ui/Grassfield/Ui/SearchField.qml")), "no copied form named or justified");
    }
}
