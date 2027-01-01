import QtQuick
import QtTest
import Grassfield.Ui
import "../../ui/Grassfield/Ui/JoseGestures.js" as Gestures

// José's portrait (ADR-0128, docs/design-system.md section 12.30; Q-192): the ground for the place, what she does, and that she is still the rest of the time.
Item {
    id: scene
    width: 300
    height: 200

    Component {
        id: portraitComponent
        JosePortrait {}
    }

    TestCase {
        id: testCase
        name: "JosePortrait"
        when: windowShown

        function init() {
            Appearance.reduceMotion = false;
            Appearance.dark = false;
        }

        function cleanup() {
            Appearance.reduceMotion = false;
            Appearance.dark = false;
            Appearance.textScale = 1;
        }

        // What she says follows Text Size, as the small texts under it do: it stays the larger of the two.
        function test_herWordsFollowTextSize() {
            for (const scale of [1, 1.15, 1.3]) {
                Appearance.textScale = scale;
                compare(Tokens.joseTextSize, Math.round(14 * scale));
                verify(Tokens.joseTextSize > Tokens.typographyCalloutSize && Tokens.joseLeadSize > Tokens.typographyTitleSize, scale);
                verify(Tokens.joseTextLineHeight > Tokens.typographyCalloutLineHeight && Tokens.joseLeadLineHeight > Tokens.joseLeadSize, scale);
            }
        }

        function make(properties) {
            const face = createTemporaryObject(portraitComponent, scene, Object.assign({pixelRatio: 1}, properties ?? {}));
            tryVerify(() => face.ready, 5000);
            return face;
        }

        function layers(item, into) {
            const found = into ?? [];
            for (const c of item.children) {
                if (c.name !== undefined && c.sourceSize !== undefined)
                    found.push(c);
                layers(c, found);
            }
            return found;
        }

        function part(face, name) {
            return layers(face).find(l => l.name === name) ?? null;
        }

        // A file brought to her: her eyes and her head go to it, by quarters; nothing under Reduce Motion.
        function test_offered() {
            const face = make({x: 100, y: 100});
            face.greet();
            tryVerify(() => face.once === "", 5000);
            const from = Qt.point(face.x + face.width / 2, face.y + face.height / 2);
            compare(face.towards(scene, Qt.point(from.x + scene.width, from.y)).x, 1, "no further than a turn");
            compare(face.towards(scene, Qt.point(from.x - scene.width / 4, from.y)).x, -0.5);
            face.toward = Qt.point(-1, 1);
            face.doing = "offered";
            verify(face.pose.gazeX < 0 && face.pose.gazeY > 0 && face.pose.lean < 0, JSON.stringify(face.pose));
            Appearance.reduceMotion = true;
            compare(face.pose.lean, 0);
        }

        function test_ground() {
            const small = make();
            verify(small.cloth && part(small, "cloth"), "on the cloth among controls");
            compare(small.width, small.height);
            const large = make({size: Tokens.josePortraitLargeSize});
            verify(!large.cloth && part(large, "bare"), "nothing behind her on a page of her own");
            verify(large.width < large.height, "it measures her, not a tile");
            Appearance.dark = true;
            verify(part(small, "cloth"), "the cloth is the same in the dark");
            tryVerify(() => large.ready && part(large, "bare-dark") !== null, 5000);
        }

        // The hoops, the scarf and the face fall into place only when every layer has the same frame.
        function test_oneFrame() {
            const face = make({size: Tokens.josePortraitLargeSize});
            const all = layers(face);
            compare(all.length, 13);
            all.forEach(l => {
                compare(l.width, face.side, l.name);
                compare(l.height, face.side, l.name);
                compare(l.sourceSize.width, face.devicePixels, l.name);
            });
        }

        // Her headscarf has the colour asked for, its turns and its knot; anything else is the pink one.
        function test_scarf() {
            const face = make({size: Tokens.josePortraitLargeSize, scarf: "green"});
            verify(part(face, "scarf-green") && part(face, "knot-green"));
            for (const n of Scarves.NAMES.concat(["orange"])) {
                face.scarf = n;
                const worn = n === "orange" ? "pink" : n;
                verify(part(face, "scarf-" + worn) && part(face, "knot-" + worn), n);
                tryVerify(() => face.ready, 5000, n);
            }
        }

        function test_greetsThenRests() {
            const face = make();
            compare(face.gesture, "greeting");
            tryVerify(() => face.pose.smile, 3000);
            tryCompare(face, "gesture", "", 5000);
            tryVerify(() => face.lean === 0 && face.lift === 0 && face.swing === 0, 3000);
            compare(face.pose.ms, 0, "no timer runs at rest");
            compare(part(face, "smile").opacity, 0);
            tryCompare(part(face, "lids"), "opacity", 0);
        }

        function test_whatGoesOn() {
            const face = make();
            tryCompare(face, "gesture", "", 5000);
            face.doing = "listening";
            compare(face.gesture, "listening");
            tryCompare(face, "lean", -Tokens.joseListenAngle, 3000);
            compare(face.pose.ms, 0, "she holds it: nothing is drawn while she listens");
            face.doing = "waiting";
            compare(face.gesture, "waiting");
            tryVerify(() => face.step === 1, 5000, "she looks to the other side");
            face.nod();
            compare(face.gesture, "nodding", "the answer goes before the wait");
            face.doing = "";
            tryCompare(face, "gesture", "", 5000);
            tryCompare(face, "lean", 0, 3000);
        }

        function test_hiddenIsStill() {
            const face = make({doing: "waiting"});
            face.visible = false;
            compare(face.gesture, "");
            compare(face.pose.ms, 0);
            face.visible = true;
            compare(face.gesture, "greeting", "she greets each time she comes into view");
        }

        function test_reduceMotion() {
            Appearance.reduceMotion = true;
            const face = make({doing: "waiting"});
            compare(face.gesture, "");
            face.nod();
            face.greet();
            compare(face.gesture, "");
            compare(face.lean, 0);
            compare(face.pose.ms, 0);
            Appearance.reduceMotion = false;
            tryVerify(() => face.lean !== 0, 3000);
            Appearance.reduceMotion = true;
            tryCompare(face, "lean", 0, 2000);
            compare(face.gesture, "", "asked for on her way: she goes back to rest and stays there");
        }

        function test_poses() {
            ["greeting", "nodding"].forEach(g => verify(Gestures.poses(g, Tokens).every(p => p.ms > 0), g + " ends"));
            const wait = Gestures.poses("waiting", Tokens);
            verify(wait.every(p => p.ms > 0), "the wait goes round");
            const moves = wait.filter(p => p.lean !== 0).reduce((n, p) => n + p.ms, 0);
            verify(wait[wait.length - 1].lean === 0 && wait[wait.length - 1].ms > moves, "still for longer than she moves");
            compare(Gestures.poses("", Tokens).length, 0);
            compare(Gestures.poses("dance", Tokens).length, 0);
        }
    }
}
