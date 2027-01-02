import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml/ConnectApp.js" as ConnectApp
import "../../apps/settings/qml" as SettingsQml

// Connect > Add Phone… (docs/specs/connect.md CN-24): the QR codes written in ConnectApp.js, read back module by module to the address they
// lead to, the card that draws them, and the guide's pictures.
TestCase {
    id: testCase
    name: "ConnectApp"
    width: 600
    height: 400
    visible: true
    when: windowShown

    Component {
        id: qrComp
        QrCode {}
    }
    Component {
        id: pictureComp
        SettingsQml.ConnectPicture {
            width: 164
            height: 164
        }
    }
    Component {
        id: stepsComp
        SettingsQml.ConnectSteps {}
    }

    // ---- a reader of version 4, level L codes (ISO/IEC 18004), written for this test and sharing nothing with the drawing ----

    readonly property int side: 33

    // Every module that is not data: "1" dark, "0" light, "" data, "?" the format's.
    function pattern(): var {
        const n = testCase.side;
        const grid = Array.from({length: n}, () => Array(n).fill(""));
        for (let i = 0; i < n; i++)
            grid[6][i] = grid[i][6] = i % 2 === 0 ? "1" : "0";
        for (let i = 0; i < 9; i++) {
            for (const [y, x] of [[8, i], [i, 8]]) {
                if (grid[y][x] === "")
                    grid[y][x] = "?";
            }
            if (i < 8)
                grid[8][n - 1 - i] = grid[n - 1 - i][8] = "?";
        }
        grid[n - 8][8] = "1";
        // The finders with the light line round them, then the alignment pattern.
        for (const [top, left] of [[0, 0], [0, n - 7], [n - 7, 0]]) {
            for (let y = -1; y <= 7; y++) {
                for (let x = -1; x <= 7; x++) {
                    if (top + y < 0 || top + y >= n || left + x < 0 || left + x >= n)
                        continue;
                    const ring = Math.max(Math.abs(y - 3), Math.abs(x - 3));
                    grid[top + y][left + x] = ring === 2 || ring === 4 ? "0" : "1";
                }
            }
        }
        for (let y = -2; y <= 2; y++) {
            for (let x = -2; x <= 2; x++)
                grid[26 + y][26 + x] = Math.max(Math.abs(y), Math.abs(x)) === 1 ? "0" : "1";
        }
        return grid;
    }

    // The mask of a level L code, -1 when its two format strings are not one of level L's.
    function maskOf(rows: var): int {
        const n = testCase.side;
        const near = [[8, 0], [8, 1], [8, 2], [8, 3], [8, 4], [8, 5], [8, 7], [8, 8], [7, 8], [5, 8], [4, 8], [3, 8], [2, 8], [1, 8], [0, 8]];
        const far = [0, 1, 2, 3, 4, 5, 6].map(i => [n - 1 - i, 8]).concat([0, 1, 2, 3, 4, 5, 6, 7].map(i => [8, n - 8 + i]));
        for (let mask = 0; mask < 8; mask++) {
            // Level L is 01; the ten check bits of BCH (15, 5), then the fixed mask.
            const data = 8 | mask;
            let rest = data << 10;
            for (let bit = 14; bit >= 10; bit--) {
                if (rest & (1 << bit))
                    rest ^= 0x537 << (bit - 10);
            }
            const word = ((data << 10) | rest) ^ 0x5412;
            const said = places => places.every(([y, x], i) => rows[y][x] === ((word >> (14 - i)) & 1 ? "1" : "0"));
            if (said(near) && said(far))
                return mask;
        }
        return -1;
    }

    function flipped(mask: int, y: int, x: int): bool {
        switch (mask) {
        case 0:
            return (y + x) % 2 === 0;
        case 1:
            return y % 2 === 0;
        case 2:
            return x % 3 === 0;
        case 3:
            return (y + x) % 3 === 0;
        case 4:
            return (Math.floor(y / 2) + Math.floor(x / 3)) % 2 === 0;
        case 5:
            return (y * x) % 2 + (y * x) % 3 === 0;
        case 6:
            return ((y * x) % 2 + (y * x) % 3) % 2 === 0;
        default:
            return ((y + x) % 2 + (y * x) % 3) % 2 === 0;
        }
    }

    // What a code says, or why it cannot be read ("!…"). No correction: a code of ours has no wrong module.
    function read(rows: var): string {
        const n = testCase.side;
        if (rows.length !== n || rows.some(r => !/^[01]{33}$/.test(r)))
            return "!size";
        const fixed = testCase.pattern();
        for (let y = 0; y < n; y++) {
            for (let x = 0; x < n; x++) {
                if ((fixed[y][x] === "0" || fixed[y][x] === "1") && rows[y][x] !== fixed[y][x])
                    return `!pattern ${y} ${x}`;
            }
        }
        const mask = testCase.maskOf(rows);
        if (mask < 0)
            return "!format";
        let bits = "";
        let up = true;
        for (let right = n - 1; right > 0; right -= 2) {
            if (right === 6)
                right = 5;
            for (let i = 0; i < n; i++) {
                const y = up ? n - 1 - i : i;
                for (const x of [right, right - 1]) {
                    if (fixed[y][x] === "")
                        bits += (rows[y][x] === "1") !== testCase.flipped(mask, y, x) ? "1" : "0";
                }
            }
            up = !up;
        }
        const words = [];
        for (let i = 0; i + 8 <= bits.length; i += 8)
            words.push(parseInt(bits.slice(i, i + 8), 2));
        if (words.length !== 100)
            return `!words ${words.length}`;
        // The twenty check words: the whole block is zero at each of the generator's roots (GF(256), 0x11d).
        const times = (a, b) => {
            let out = 0;
            for (; b > 0; b >>= 1) {
                if (b & 1)
                    out ^= a;
                a = a & 128 ? (a << 1) ^ 0x11d : a << 1;
            }
            return out;
        };
        for (let i = 0, root = 1; i < 20; i++, root = times(root, 2)) {
            if (words.reduce((sum, w) => times(sum, root) ^ w, 0) !== 0)
                return "!check";
        }
        const said = words.slice(0, 80).map(w => w.toString(2).padStart(8, "0")).join("");
        if (said.slice(0, 4) !== "0100")
            return "!mode";
        const length = parseInt(said.slice(4, 12), 2);
        let out = "";
        for (let i = 0; i < length; i++)
            out += String.fromCharCode(parseInt(said.slice(12 + 8 * i, 20 + 8 * i), 2));
        return out;
    }

    function test_everyCodeLeadsToItsStore_data(): var {
        return [
            {tag: "play", name: "Google Play", address: "https://play.google.com/store/apps/details?id=org.kde.kdeconnect_tp"},
            {tag: "fdroid", name: "F-Droid", address: "https://f-droid.org/packages/org.kde.kdeconnect_tp/"},
            {tag: "appstore", name: "App Store", address: "https://apps.apple.com/app/id1580245991"}
        ];
    }

    function test_everyCodeLeadsToItsStore(data: var): void {
        const s = ConnectApp.store(data.tag);
        compare([s.id, s.name, s.address], [data.tag, data.name, data.address]);
        compare(testCase.read(s.rows), data.address);
        // One wrong module anywhere is found.
        const y = 20, x = 14;
        const spoilt = s.rows.slice();
        spoilt[y] = spoilt[y].slice(0, x) + (spoilt[y][x] === "1" ? "0" : "1") + spoilt[y].slice(x + 1);
        verify(testCase.read(spoilt) !== data.address);
    }

    function test_theStores(): void {
        compare(ConnectApp.STORES.map(s => s.id), ["play", "fdroid", "appstore"]);
        compare(ConnectApp.store("").id, "play", "an unknown store is the first one");
    }

    function test_theQuietZone(): void {
        const code = ConnectApp.code("play");
        compare(code.size, 41);
        compare(code.rows.length, 41);
        verify(code.rows.every(r => r.length === 41 && r.startsWith("0000") && r.endsWith("0000")));
        for (const y of [0, 1, 2, 3, 37, 38, 39, 40])
            compare(code.rows[y], "0".repeat(41));
        compare(code.rows[4], "0000" + ConnectApp.store("play").rows[0] + "0000");
    }

    // ---- the card ----

    // The dark modules as drawn, put back into rows.
    function drawn(card: Item): var {
        const cells = Array.from({length: card.size}, () => Array(card.size).fill("0"));
        for (const c of card.children) {
            if (c.modelData === undefined)
                continue;
            const y = Math.round(c.y / card.module), from = Math.round(c.x / card.module), count = Math.round(c.width / card.module);
            for (let i = 0; i < count; i++)
                cells[y][from + i] = "1";
        }
        return cells.map(r => r.join(""));
    }

    function test_theCardDrawsTheCode_data(): var {
        return [
            {tag: "roomy", room: 600, ratio: 1, module: Tokens.qrModule},
            {tag: "narrow", room: 130, ratio: 1, module: 3},
            {tag: "narrow at 1.25", room: 130, ratio: 1.25, module: 2.4},
            {tag: "at 1.25", room: 600, ratio: 1.25, module: Tokens.qrModule}
        ];
    }

    function test_theCardDrawsTheCode(data: var): void {
        const code = ConnectApp.code("fdroid");
        const card = createTemporaryObject(qrComp, testCase, {code: code, room: data.room, pixelRatio: data.ratio, accessibleName: "QR code"});
        compare(card.module, data.module);
        compare(card.width, 41 * data.module);
        compare(card.height, card.width);
        compare(testCase.drawn(card), code.rows);
        compare([String(card.color), String(card.children.find(c => c.modelData !== undefined).color)], [String(Tokens.qrLight), String(Tokens.qrDark)]);
        card.code = null;
        verify(!card.visible);
        compare(card.width, 0);
    }

    // ---- the pictures ----

    function test_everyPictureIsDrawnFromTheSharedSymbols(): void {
        for (const kind of Object.keys(ConnectApp.PICTURES)) {
            const shows = ConnectApp.picture(kind);
            verify(shows.rows.length >= 2 && shows.rows.length <= 3, kind);
            for (const name of shows.rows.map(r => r.glyph).concat(shows.head !== "" ? [shows.head] : [])) {
                const request = new XMLHttpRequest();
                request.open("GET", Qt.resolvedUrl(`../../branding/icons/symbolic/${name}.svg`), false);
                request.send();
                verify(request.responseText.indexOf("<svg") >= 0, `${kind}: ${name}`);
            }
        }
        compare(ConnectApp.picture("no such"), null);
        compare(ConnectApp.picture(""), null);
    }

    function test_aPictureUsesTheBrandPaletteOnly(): void {
        const brand = Object.values(Tokens.colorBrand).map(c => String(c));
        for (const dark of [false, true]) {
            for (const contrast of [false, true]) {
                const colours = ConnectApp.palette(Tokens.colorBrand, dark, contrast);
                compare(Object.keys(colours).sort(), ["body", "face", "ink", "line", "mark", "onMark"]);
                for (const role of Object.keys(colours))
                    verify(brand.indexOf(String(colours[role])) >= 0, `${role} ${dark} ${contrast}`);
            }
        }
    }

    function test_aPictureIsDecorative(): void {
        const picture = createTemporaryObject(pictureComp, testCase, {kind: "choose"});
        verify(picture.Accessible.ignored);
        verify(waitForRendering(picture));
        picture.kind = "";
        compare(picture.shows, null);
    }

    function test_theStepsShareTheirRoom(): void {
        const steps = createTemporaryObject(stepsComp, testCase, {width: 524, steps: [{code: ConnectApp.code("play"), codeName: "QR", text: "One"}, {picture: "choose", text: "Two"}, {picture: "allow", text: "Three"}]});
        compare(steps.stepWidth, 164, "a version 4 code at the module's own size");
        const columns = Array.from(steps.children).filter(c => c.shows !== undefined);
        compare(columns.map(c => c.width), [164, 164, 164]);
        compare(columns.map(c => c.x), [0, 180, 360]);
        // Another store: the steps stay where they are and say something else.
        steps.steps = [{code: ConnectApp.code("appstore"), codeName: "QR", text: "One"}, {picture: "choose", text: "Two"}, {picture: "open", text: "Else"}];
        const after = Array.from(steps.children).filter(c => c.shows !== undefined);
        verify(after.every((c, i) => c === columns[i]));
        compare(after[2].shows.text, "Else");
    }
}
