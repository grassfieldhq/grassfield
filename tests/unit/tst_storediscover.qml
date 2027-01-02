import QtQuick
import QtTest
import Grassfield.Ui
import "store"
import "rings.js" as Rings
import "../../apps/store/qml/Store.js" as Store

// The Store by its categories (ADR-0107, docs/specs/store.md SR1, SR4, SR8, SR11, SR19, SR24; docs/design-system.md section 12.29): where the
// cards go on two, three and four columns and where the arrows lead, the text of a card clear of its near hill at every text size, the
// plates and the banner, the blocks of Discover, the sidebar's groups, the facts and the band of an app's page, the system card of
// Updates and the words said when an operation ends.
TestCase {
    id: testCase
    name: "StoreDiscover"
    width: 1300
    height: 900
    visible: true
    when: windowShown

    readonly property var symbols: ["productivity", "graphics", "photo-video", "music-audio", "developer-tools", "games", "internet",
                                    "education", "utilities"]
    readonly property var nine: symbols.map((s, i) => ({id: s, title: s, symbol: "category-" + s, count: i + 1, icons: ["a.png", "b.png", "c.png"]}))

    Component {
        id: fakeBackend
        FakeStoreBackend {}
    }

    function cleanup() {
        Appearance.textScale = 1;
        Appearance.increaseContrast = false;
        Appearance.dark = false;
    }

    function part(name, props) {
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/store/qml/" + name + ".qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        const item = createTemporaryObject(comp, testCase, props || {});
        verify(item, name);
        return item;
    }

    function make(props, before) {
        const backend = fakeBackend.createObject(testCase);
        if (before)
            before(backend);
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/store/qml/Main.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        const win = createTemporaryObject(comp, testCase, Object.assign({backend: backend, globalMenu: false}, props || {}));
        verify(win);
        win.requestActivate();
        tryVerify(() => win.active, 2000, "the window is active");
        tryVerify(() => win.page !== null);
        return {backend: backend, win: win};
    }

    function all(item, pred, out) {
        out = out || [];
        if (!item)
            return out;
        if (pred(item))
            out.push(item);
        for (const k of item.children || [])
            all(k, pred, out);
        return out;
    }
    function named(item, name) {
        return all(item, i => i.objectName === name);
    }

    function findPopup(item, pred, seen) {
        seen = seen || [];
        if (!item || seen.indexOf(item) >= 0)
            return null;
        seen.push(item);
        if (item.openAt !== undefined && item.closePolicy !== undefined && pred(item))
            return item;
        for (const k of item.data || item.children || []) {
            const hit = findPopup(k, pred, seen);
            if (hit)
                return hit;
        }
        return item.contentItem && item.contentItem !== item ? findPopup(item.contentItem, pred, seen) : null;
    }

    // ---- The mosaic's arithmetic.

    function test_columns() {
        const columns = w => Store.mosaicColumns(w, Tokens.storeMosaicMinWidth, Tokens.storeMosaicGap, Tokens.storeMosaicMaxColumns);
        compare(columns(880), 4, "the default window");
        compare(columns(4 * Tokens.storeMosaicMinWidth + 3 * Tokens.storeMosaicGap), 4);
        compare(columns(4 * Tokens.storeMosaicMinWidth + 3 * Tokens.storeMosaicGap - 1), 3);
        compare(columns(300), 2, "never one: the large card needs two");
        compare(columns(3000), 4, "never more");
    }

    // The large card on two by two, the others in the free places row by row, no two on one place, no hole.
    function test_cells_data() {
        return [{columns: 4, rows: 3}, {columns: 3, rows: 4}, {columns: 2, rows: 6}];
    }
    function test_cells(data) {
        const cells = Store.mosaicCells(9, data.columns);
        compare(cells.length, 9);
        compare(cells[0], {column: 0, row: 0, span: 2});
        const taken = {};
        for (const c of cells) {
            for (let x = c.column; x < c.column + c.span; x++) {
                for (let y = c.row; y < c.row + c.span; y++) {
                    verify(x < data.columns, "inside the columns");
                    verify(!taken[x + "," + y], "one card on each place: " + x + "," + y);
                    taken[x + "," + y] = true;
                }
            }
        }
        compare(Object.keys(taken).length, data.columns * data.rows, "nine cards and the large one's three more places fill " + data.rows + " rows");
        compare(Store.mosaicCells(0, 4), []);
        compare(Store.mosaicCells(1, 4).length, 1);
    }

    // Graphics is the large one, the others in the catalogue's order; without Graphics the first category is.
    function test_order() {
        compare(Store.mosaicOrder(nine).map(c => c.id), ["graphics", "productivity", "photo-video", "music-audio", "developer-tools", "games",
                                                         "internet", "education", "utilities"]);
        compare(Store.mosaicOrder(nine.filter(c => c.id !== "graphics"))[0].id, "productivity");
        compare(Store.mosaicOrder([]), []);
    }

    // The arrows on four columns: 0 is the large card, 1 and 2 beside its first row, 3 and 4 beside its second, 5 to 8 under them.
    function test_steps() {
        const cells = Store.mosaicCells(9, 4);
        const step = (i, dx, dy) => Store.mosaicStep(cells, i, dx, dy);
        compare(step(0, 1, 0), 1);
        compare(step(1, 1, 0), 2);
        compare(step(2, 1, 0), -1, "the row's end");
        compare(step(1, -1, 0), 0);
        compare(step(3, -1, 0), 0, "the large card is beside both rows");
        compare(step(0, 0, 1), 5);
        compare(step(1, 0, 1), 3);
        compare(step(4, 0, 1), 8);
        compare(step(5, 0, -1), 0);
        compare(step(6, 0, -1), 0, "under the large card's second column");
        compare(step(8, 0, -1), 4);
        compare(step(8, 0, 1), -1, "the page scrolls then");
        compare(step(0, 0, -1), -1);
        compare(step(42, 1, 0), -1);
        // Every card is reached from the first one, on each number of columns.
        for (const columns of [2, 3, 4]) {
            const places = Store.mosaicCells(9, columns);
            const seen = [0];
            for (let k = 0; k < seen.length; k++) {
                for (const d of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
                    const to = Store.mosaicStep(places, seen[k], d[0], d[1]);
                    if (to >= 0 && !seen.includes(to))
                        seen.push(to);
                }
            }
            compare(seen.length, 9, columns + " columns");
        }
    }

    // ---- The grounds.

    // Gate A2: white text holds on the ground and its far hill (tests/visual/test_contrast_tokens.py), not on the near one. The near hill's
    // curve lies inside the hull of its points: none is above the crest.
    function test_theNearHillStaysUnderItsCrest() {
        for (let landscape = 0; landscape < Store.HILLS.length; landscape++) {
            for (const crest of [Tokens.storeGroundNearCrest, Tokens.storeBannerNearCrest]) {
                const curve = Store.nearHill(landscape, crest);
                compare(curve.length, 12);
                for (const i of [0, 2, 4, 6, 8, 10, 11])
                    verify(curve[i] >= crest - 1e-9 && curve[i] <= 1, "landscape " + landscape + ", point " + i + ": " + curve[i]);
            }
        }
    }

    function test_theWordsAreClearOfTheNearHill_data() {
        const rows = [];
        for (const width of [Tokens.storeMosaicMinWidth * 2 + Tokens.storeMosaicGap, 700, 880, 1200])
            for (const scale of [1, 1.15, 1.3])
                rows.push({tag: width + " wide, text at " + scale, width: width, scale: scale});
        return rows;
    }
    function test_theWordsAreClearOfTheNearHill(data) {
        Appearance.textScale = data.scale;
        const mosaic = part("CategoryMosaic", {width: data.width, categories: nine});
        const cards = named(mosaic, "categoryCard");
        compare(cards.length, 9);
        for (const card of cards) {
            const words = named(card, "categoryWords")[0];
            const plates = named(card, "categoryPlates")[0];
            const crest = card.height * Tokens.storeGroundNearCrest;
            const last = words.children.filter(c => c.visible && c.text !== undefined).pop();
            const foot = words.y + words.height;
            verify(foot <= crest, card.category.id + ": its words end at " + foot + ", the hill begins at " + crest);
            verify(words.y >= 0 && last.text !== "");
            // The words and the plates do not meet, and the plates stay inside the card.
            verify(words.y + words.height <= plates.y || words.x + Math.min(words.width, Tokens.storeFeatureTextWidth) <= plates.x,
                   card.category.id + ": the words end at " + foot + ", the plates begin at " + plates.y);
            verify(plates.x >= 0 && plates.y + plates.height <= card.height, card.category.id + ": the plates are inside");
        }
        const banner = part("CategoryBanner", {width: data.width, title: "Productivity", symbol: "category-productivity", icons: ["a", "b", "c"]});
        const words = named(banner, "bannerWords")[0];
        verify(words.y >= 0 && words.y + words.height <= banner.height * Tokens.storeBannerNearCrest,
               "the banner's words end at " + (words.y + words.height));
        const plates = named(banner, "bannerPlates")[0];
        verify(words.x + words.width <= plates.x, "beside the plates, never under them");
        verify(words.width >= Tokens.storeBannerTextMinWidth, "the title keeps its room: " + words.width);
    }

    // Increase Contrast: no hill, an outline (CLAUDE.md section 4).
    function test_increaseContrast() {
        const ground = part("Ground", {width: 200, height: 120, symbol: "category-games"});
        const hills = () => named(ground, "farHill").concat(named(ground, "nearHill")).filter(h => h.visible).length;
        const outline = () => all(ground, i => i.border !== undefined && i.border.width > 0 && i.visible && Qt.colorEqual(i.color, "transparent")).length;
        compare(hills(), 2);
        compare(outline(), 0);
        verify(Qt.colorEqual(ground.colour, Tokens.colorCategory.games));
        Appearance.increaseContrast = true;
        compare(hills(), 0);
        compare(outline(), 1);
        ground.symbol = "category-of-another-day";
        verify(Qt.colorEqual(ground.colour, Tokens.colorBrand.slate), "a category that is none of the nine");
        // The facts' cards are outlined too, as a group of Settings.
        const card = named(part("FactCards", {width: 880, facts: Store.factCards({kind: "repo", repo: "extra"}, {}, {})}), "factCard")[0];
        compare(card.border.width, Tokens.controlBorderWidth);
        Appearance.increaseContrast = false;
        compare(card.border.width, 0);
    }

    // ---- The cards.

    // The cards block shows whole pages, so its view cuts at their edges: the ring of the card the keys are on is outside it (VQ-075), and
    // sits round that card once the page has turned.
    function test_theRingOfAStory() {
        const story = id => ({app: {id: id, name: id, icon: ""}, eyebrow: "Games", title: "A title", text: "A text", tint: ""});
        const shelf = part("CardShelf", {width: 880, items: ["a", "b", "c", "d"].map(story)});
        shelf.forceActiveFocus(Qt.TabFocusReason);
        for (const key of ["", Qt.Key_Right, Qt.Key_Right, Qt.Key_Right, Qt.Key_Left]) {
            if (key !== "")
                keyClick(key);
            tryCompare(Rings.shown(shelf), "length", 1);
            tryVerify(() => Rings.wrong(shelf) === "", 1000, Rings.wrong(shelf));
            const ring = Rings.shown(shelf)[0];
            const box = ring.parent.mapToItem(shelf, 0, 0);
            verify(box.x >= -0.5 && box.x + ring.parent.width <= shelf.width + 0.5, "round a card of the page: " + box.x);
            compare(ring.parent.width, shelf.cardWidth);
        }
    }

    function test_aCard() {
        const mosaic = part("CategoryMosaic", {width: 880, categories: nine});
        const cards = named(mosaic, "categoryCard");
        const large = cards[0], small = cards[1];
        compare(large.Accessible.name, "graphics, apps: 2");
        compare(large.Accessible.role, Accessible.Button);
        compare(large.Accessible.description, Store.categoryText("category-graphics"), "its sentence is drawn, and said");
        compare(small.Accessible.description, "");
        verify(all(large, i => i.text === Store.categoryText("category-graphics") && i.visible).length === 1);
        verify(all(small, i => i.text === Store.categoryText("category-productivity") && i.visible).length === 0);
        verify(all(small, i => i.text === "1 app" && i.visible).length === 1);
        verify(all(large, i => i.text === "2 apps" && i.visible).length === 1);
        // Its plates: the largest is the first app's, nearest to the corner; the small cards' are of one size.
        const plates = c => named(c, "categoryPlates")[0].children.filter(p => p.size !== undefined);
        compare(plates(large).map(p => p.size), [Tokens.storeFeaturePlateMain, Tokens.storeFeaturePlate, Tokens.storeFeaturePlate]);
        verify(plates(large)[0].x > plates(large)[1].x);
        compare(plates(small).map(p => p.size), [Tokens.storeMosaicPlate, Tokens.storeMosaicPlate, Tokens.storeMosaicPlate]);
        // The pointer, and the keyboard with its ring.
        const asked = [];
        mosaic.categoryRequested.connect(id => asked.push(id));
        mouseClick(small, 20, small.height - 8);
        compare(asked, ["productivity"]);
        large.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(asked, ["productivity", "graphics"]);
        keyClick(Qt.Key_Right);
        verify(small.activeFocus);
        keyClick(Qt.Key_Space);
        compare(asked, ["productivity", "graphics", "productivity"]);
        // Every one of the nine has its colour and its sentence.
        const colours = new Set(nine.map(c => String(Store.groundColour(Tokens, c.symbol))));
        compare(colours.size, 9);
        compare(new Set(nine.map(c => Store.categoryText(c.symbol))).size, 9);
        compare(Store.categoryText("category-of-another-day"), "");
    }

    // A narrow window: the banner leaves out the plates that do not fit, the title stays whole.
    function test_theBannerInANarrowWindow() {
        const banner = part("CategoryBanner", {width: 880, title: "Graphics", symbol: "category-graphics", icons: ["a", "b", "c"]});
        compare(banner.plates, 3);
        banner.width = 460;
        verify(banner.plates < 3);
        banner.width = 300;
        compare(banner.plates, 0);
        tryVerify(() => named(banner, "bannerWords")[0].width > Tokens.storeBannerTextMinWidth - 2 * Tokens.storeBannerInset); // the row of plates lays out at the next frame
        tryVerify(() => !named(banner, "pageHeading")[0].truncated);
        banner.icons = [];
        banner.width = 880;
        compare(banner.plates, 0, "an empty category has none");
    }

    // The words first: a long title in large text loses its plates, not its letters (seen in French at Text Size 1.3, 760 px wide).
    function test_theBannersWordsComeFirst() {
        Appearance.textScale = 1.3;
        const banner = part("CategoryBanner", {width: 460, title: "Musique et audio", symbol: "category-music-audio", icons: ["a", "b", "c"]});
        const words = named(banner, "bannerWords")[0];
        tryVerify(() => !named(banner, "pageHeading")[0].truncated && all(words, i => i.truncated === true).length === 0);
        verify(words.x + words.width <= banner.width - Tokens.storeBannerInset);
        banner.width = 1200;
        compare(banner.plates, 3);
        tryVerify(() => words.x + words.width <= named(banner, "bannerPlates")[0].x);
    }

    // ---- Discover.

    function test_blocks() {
        const recent = [{id: "a", name: "A", summary: "Its own words", version: "2.0", date: "December 14"}];
        const kinds = (own, c, r) => Store.discoverBlocks(own, c, r).map(b => b.kind + (b.title ? ":" + b.title : ""));
        const own = [{kind: "hero"}, {kind: "cards"}, {kind: "row", title: "Make something"}, {kind: "cards"}];
        compare(kinds(own, nine, recent), ["hero", "cards", "categories", "row:Recently Updated", "row:Make something", "cards"],
                "the catalogue's opening first, then the categories");
        compare(kinds([], nine, []), ["categories"], "no catalogue, nothing recent");
        compare(kinds([], [], []), [], "nothing at all: the page says why");
        compare(kinds(undefined, undefined, undefined), []);
        compare(Store.discoverBlocks([], [], recent)[0].apps[0].summary, "Version 2.0 · December 14");
        compare(recent[0].summary, "Its own words", "the app itself is not changed");
    }

    function test_discoverPage() {
        const t = make({width: 1180, height: 820}, b => {
            b.recentList = [Object.assign({}, b.find("org.example.Photo"), {version: "3.1", date: "December 14"})];
        });
        const page = t.win.page;
        verify(all(page, i => i.text === "Recently Updated" && i.visible).length === 1);
        tryVerify(() => all(page, i => i.text === "Version 3.1 · December 14" && i.visible).length === 1);
        const cards = named(page, "categoryCard");
        compare(cards.map(c => c.category.id), ["graphics", "games"]);
        cards[1].opened("games");
        compare(t.win.pageKind, "category");
        compare(t.win.current.tab, "category:games");
        compare(t.win.page.category.title, "Games");
        compare(named(t.win.page, "pageHeading").filter(h => h.visible).map(h => h.text), ["Games"], "one title, on its ground");
        // The catalogue's other sections have neither.
        t.win.openPage("section:play");
        compare(named(t.win.page, "categoryCard").length, 0);
        verify(all(t.win.page, i => i.text === "Recently Updated").length === 0);
    }

    // A new snapshot changes what the cards say, never the cards (SU-06): the one with the keyboard's focus keeps it.
    function test_theCardsStayAcrossSnapshots() {
        const t = make({width: 1180, height: 820}, b => b.categoryList = nine);
        const games = () => named(t.win.page, "categoryCard").find(c => c.category.id === "games");
        const card = games();
        card.forceActiveFocus(Qt.TabFocusReason);
        verify(card.activeFocus);
        t.backend.categoryList = nine.map(c => Object.assign({}, c, {count: c.count + 10}));
        t.backend.dataChanged();
        tryVerify(() => all(t.win.page, i => i.text === "16 apps" && i.visible).length === 1);
        verify(games() === card, "the same card");
        verify(card.activeFocus, "with the focus");
        // A category that comes or goes leaves the others where they are.
        t.backend.categoryList = nine.filter(c => c.id !== "education");
        t.backend.dataChanged();
        tryVerify(() => named(t.win.page, "categoryCard").length === 8);
        verify(games() === card && card.activeFocus);
        keyClick(Qt.Key_Return);
        compare(t.win.current.id, "games");
    }

    // ---- The sidebar.

    // The three keys are the same from the first moment, before the first snapshot too (Q-144).
    function test_theKeysBeforeTheFirstSnapshot() {
        const t = make({width: 1180, height: 820}, b => {
            b.revision = 0;
            b.loading = true;
            b.sectionList = [];
            b.categoryList = [];
        });
        compare(t.win.keyItems.map(i => i.key), ["section:discover", "updates", "installed"]);
        compare(t.win.keyItems[0].title, "Discover");
        t.win.pick("installed");
        keyClick(Qt.Key_1, Qt.ControlModifier);
        compare(t.win.current.tab, "section:discover");
        keyClick(Qt.Key_2, Qt.ControlModifier);
        compare(t.win.current.tab, "updates");
    }

    function test_theSidebarsGroups() {
        const t = make({width: 1180, height: 820});
        const headers = () => all(t.win.contentItem, i => i.Accessible.role === Accessible.Heading && i.font !== undefined
                                  && i.font.capitalization === Font.AllUppercase && i.visible).map(i => i.text);
        tryVerify(() => headers().length === 2);
        compare(headers().sort(), ["Categories", "On This Computer"]);
        // Down goes through the groups, and a category's page keeps its own row.
        t.win.pick("section:play");
        t.win.pick("category:games");
        compare(t.win.pageKind, "category");
        compare(t.win.current.tab, "category:games");
        t.win.goBack();
        compare(t.win.current.tab, "section:play");
    }

    // A low window: the list scrolls, and the row that is chosen comes into sight.
    function test_theSelectedRowInALowWindow() {
        const t = make({width: 900, height: 360}, b => b.categoryList = nine);
        const list = all(t.win.contentItem, i => i.positionViewAtIndex !== undefined && i.showCurrent !== undefined)[0];
        verify(list && list.contentHeight > list.height);
        const seen = () => {
            const r = list.currentItem;
            return r && r.y >= list.contentY - 1 && r.y + r.height <= list.contentY + list.height + 1;
        };
        t.win.pick("installed");
        tryVerify(seen, 2000, "Installed, the last one");
        t.backend.updates = Object.assign({}, t.backend.updates, {count: 5});
        tryVerify(seen, 2000, "the items read again");
        t.win.pick("section:discover");
        tryVerify(seen, 2000, "Discover, the first one");
    }

    // ---- An app's page.

    function test_facts() {
        const cards = (app, facts, aur) => Store.factCards(app, facts, aur).map(f => f.key + "=" + f.value);
        compare(cards({kind: "repo", repo: "extra", license: "MIT"}, {}), ["source=Arch Linux · extra", "version=", "download=", "licence=MIT"]);
        compare(cards({kind: "repo", repo: "extra"}, {version: "1-1", downloadSize: "5 MB"}),
                ["source=Arch Linux · extra", "version=1-1", "download=5 MB", "licence=Not stated"]);
        compare(cards({kind: "webapp", webUrl: "https://mail.example.com/inbox", license: ""}, {}),
                ["source=Web app", "opens=Your browser", "address=mail.example.com", "licence=Not stated"]);
        // The AUR's search gives a version and no licence: "Not stated" waits for its full answer.
        compare(cards({kind: "aur", aurRead: false}, {}, {version: "2-1", votes: 0}), ["source=AUR", "version=2-1", "votes=0", "licence="]);
        compare(cards({kind: "aur", aurRead: true}, {}, {version: "2-1", votes: 0}), ["source=AUR", "version=2-1", "votes=0", "licence=Not stated"]);
        // An installed Flatpak has no download any more: what it takes on the disk, never a dash for good.
        compare(cards({kind: "flatpak", license: "MIT", installed: true}, {version: "4.1", downloadSize: "", installedSize: "310 MB"}),
                ["source=Flathub", "version=4.1", "installedSize=310 MB", "licence=MIT"]);
        compare(cards({kind: "setup", packages: ["a", "b"]}, {version: "1-1", licenses: "MIT"}),
                ["source=Omarchy setup", "count=2", "version=1-1", "licence=MIT"], "several packages: never the size of the first");
        compare(Store.factCards({kind: "setup", packages: ["a"]}, {}, {})[2].key, "download");
    }

    function test_factCardsLayout() {
        const facts = Store.factCards({kind: "repo", repo: "extra"}, {version: "1-1", downloadSize: "5 MB", licenses: "GPL-2.0-or-later AND LGPL-2.1-or-later AND MIT"}, {});
        const cards = part("FactCards", {width: 880, facts: facts});
        compare(cards.columns, 4);
        const each = () => named(cards, "factCard");
        compare(each().map(c => c.Accessible.name)[1], "Version: 1-1");
        verify(each().every(c => c.height === each()[0].height), "one height for the row, a long licence on two lines");
        cards.width = 600;
        compare(cards.columns, 2, "two and two, never three and one");
        cards.width = 300;
        compare(cards.columns, 1);
        cards.facts = Store.factCards({kind: "repo", repo: "extra"}, {}, {});
        compare(named(cards, "factValue")[1].text, "—", "not known yet");
        compare(each()[1].Accessible.name, "Version: Not known");
    }

    // The band behind the header: the category's colour, light, ending under the header; none on a page without an app.
    function test_theBand() {
        const t = make({width: 1180, height: 820, startPage: "app:org.example.Paint"});
        const page = t.win.page;
        const band = named(page, "pageBand")[0];
        verify(band.visible);
        verify(Qt.colorEqual(band.color, Appearance.withAlpha(Tokens.colorCategory.graphics, Tokens.storeProductBandOpacity)));
        const cards = named(page, "factCard");
        verify(cards.length === 4);
        verify(cards[0].mapToItem(band, 0, 0).y > band.height, "the facts are under it");
        const button = all(page, i => i.large === true && i.canAct !== undefined && i.visible)[0];
        verify(button && button.mapToItem(band, 0, button.height).y < band.height, "the button is on it");
        t.backend.dark = true;
        tryVerify(() => Qt.colorEqual(band.color, Appearance.withAlpha(Tokens.colorCategory.graphics, Tokens.storeProductBandOpacityDark)));
        t.backend.dark = false;
        t.win.openPage("app:org.example.Gone");
        verify(!named(t.win.page, "pageBand")[0].visible);
    }

    // The page's own button is the filled one; a list's stays grey.
    function test_theMainButton() {
        const t = make({width: 1180, height: 820, startPage: "app:org.example.Paint"});
        const inner = root => all(root, i => i.accentFill !== undefined && i.visible)[0];
        const main = all(t.win.page, i => i.large === true && i.canAct !== undefined && i.visible)[0];
        verify(main.canAct);
        verify(inner(main).primary);
        t.win.openPage("category:graphics");
        tryVerify(() => all(t.win.page, i => i.large === false && i.canAct === true && i.visible).length > 0);
        verify(all(t.win.page, i => i.large === false && i.canAct === true && i.visible).every(b => !inner(b).primary));
    }

    // ---- Updates, and an operation's end.

    function test_theSystemCard() {
        const t = make({width: 1180, height: 820, startPage: "updates"});
        const card = named(t.win.page, "systemCard")[0];
        verify(card.visible);
        verify(Qt.colorEqual(card.color, Appearance.colors.groupFill));
        const state = named(card, "updatesState")[0];
        verify(state.text !== "");
        const update = all(card, i => i.text === "Update All…" && i.visible && i.clicked !== undefined)[0];
        verify(update && update.primary, "one main button, for the whole system");
        verify(all(card, i => i.text === "Check Now").length === 0);
        verify(all(t.win.page, i => i.text === "Check Now" && i.visible && i.clicked !== undefined).length === 1, "on the title's line");
        // An app of it: what changes, that it goes with the system, and its page.
        const row = all(card, i => i.versions !== undefined && i.visible)[0];
        verify(row);
        compare(row.Accessible.name, [row.app.name, row.versions, "Updates with the system"].join(", "));
        verify(all(row, i => i.text === "Update" && i.visible).length === 0, "never one by one");
        row.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(t.win.pageKind, "app");
    }

    // The context menu of an installed app is on this row as on every other of the Store (SR22): the pointer's and the keyboard's.
    function test_theSystemCardsRowHasItsMenu() {
        const t = make({width: 1180, height: 820, startPage: "updates"});
        const row = all(t.win.page, i => i.versions !== undefined && i.visible)[0];
        const popup = findPopup(t.win.contentItem, i => i.app !== undefined);
        const menu = () => popup;
        mouseClick(row, 20, 10, Qt.RightButton);
        tryVerify(() => menu().opened);
        compare(menu().items.filter(i => i.id).map(i => i.id), ["open", "page", "uninstall"]);
        compare(menu().app.id, row.app.id);
        compare(t.win.pageKind, "updates", "the right click opens no page");
        menu().close();
        tryVerify(() => !menu().visible);
        for (const key of [[Qt.Key_Menu, Qt.NoModifier], [Qt.Key_F10, Qt.ShiftModifier]]) {
            row.forceActiveFocus(Qt.TabFocusReason);
            keyClick(key[0], key[1]);
            tryVerify(() => menu().opened);
            menu().close();
            tryVerify(() => !menu().visible);
        }
    }

    // The action on the title's line scrolls with the page: the keyboard's focus brings it back into sight.
    function test_theTitlesActionComesIntoSight() {
        const t = make({width: 1180, height: 420, startPage: "updates"});
        const page = t.win.page;
        const check = all(page, i => i.text === "Check Now" && i.visible && i.clicked !== undefined)[0];
        page.flickable.contentY = page.flickable.contentHeight - page.flickable.height;
        verify(check.mapToItem(page, 0, 0).y < Tokens.windowUnifiedHeight, "scrolled away: " + check.mapToItem(page, 0, 0).y);
        check.forceActiveFocus(Qt.TabFocusReason);
        tryVerify(() => check.mapToItem(page, 0, 0).y >= Tokens.windowUnifiedHeight, 1000, "below the toolbar");
    }

    // What a Flatpak's update asks for is read on the list (ADR-0049): the apps are one under the other, as wide as the page.
    function test_theFlatpaksAreOnePerLine() {
        const t = make({width: 1180, height: 820, startPage: "updates"}, b => {
            const one = b.updates.flatpak.apps[0];
            const changes = ["filesystem", "network", "devices"].map(key => ({change: "added", key: key, name: "", level: 3}));
            b.updates = Object.assign({}, b.updates, {flatpak: Object.assign({}, b.updates.flatpak, {
                apps: [Object.assign({}, one, {asksForMore: true, permissionChanges: changes}), Object.assign({}, one, {id: "flatpak:org.example.Two", name: "Two"})]})});
        });
        const lockups = () => all(t.win.page, i => i.openable !== undefined && i.showButton === true && i.visible);
        tryVerify(() => lockups().length === 2);
        verify(lockups().every(l => l.width === t.win.page.contentWidth), "each as wide as the page");
        verify(lockups()[0].y !== lockups()[1].y);
        const asks = all(t.win.page, i => i.text !== undefined && String(i.text).startsWith("Asks for more") && i.visible)[0];
        verify(asks && !asks.truncated, asks ? asks.text : "nothing said");
    }

    function test_theEndOfAnOperation() {
        compare(Store.doneText("a", "install", "Krita"), "“Krita” is installed");
        compare(Store.doneText("a", "remove", "Krita"), "“Krita” is uninstalled");
        compare(Store.doneText("a", "update", "Krita"), "“Krita” is updated");
        compare(Store.doneText("store:flatpak-updates", "update", ""), "Your Flatpak apps are updated");
        compare(Store.doneText("store:translations", "install", ""), "The translations are installed");
        const t = make({width: 1180, height: 820});
        const said = named(t.win.contentItem, "said")[0];
        verify(said);
        verify(!said.visible || said.opacity === 0, "nothing said at first");
        t.backend.operationDone("org.example.Paint", "install", "Paint");
        compare(t.win.said, "“Paint” is installed");
        tryVerify(() => said.visible && said.opacity === 1);
        verify(said.y + said.height <= said.parent.height, "inside the window");
        // Above a notice, never over it.
        t.backend.online = false;
        const notice = named(t.win.contentItem, "offlineNotice")[0];
        tryVerify(() => notice.visible);
        tryVerify(() => said.y + said.height <= notice.y, 2000, "above the notice");
        t.backend.online = true;
        tryCompare(t.win, "said", "", Tokens.storeNoticeLifetime + 2000);
    }
}
