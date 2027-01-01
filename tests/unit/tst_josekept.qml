import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/jose/Kept.js" as Kept
import "../../shell/search/LocalModel.js" as LocalModel

// What José keeps because the person told her to (shell/jose/Kept.js, ADR-0127 D-5): their own sentences, no secret, a list with an end, and what of it goes with a question.
TestCase {
    name: "JoseKept"

    function keep(texts: var): var {
        return texts.reduce((items, t, i) => Kept.added(items, t, i + 1), []);
    }

    function test_added(): void {
        const items = keep(["Ma sœur s’appelle Awa", "  I am   allergic to peanuts\n", "Ma soeur s'appelle Awa"]);
        compare(items.map(i => i.text), ["Ma soeur s'appelle Awa", "I am allergic to peanuts"]);
        const again = Kept.added(items, "i am allergic to peanuts", 9);
        compare(again.length, 2);
        compare(again[0].text, "i am allergic to peanuts");
        compare(again[0].id, 4);
        compare(Kept.added(items, " \u202e ", 9), null);
        verify(items[0].text.length <= Kept.TEXT_MAX);
        compare(Kept.added([], "a".repeat(900), 1)[0].text.length, Kept.TEXT_MAX);
    }

    function test_full(): void {
        let items = [];
        for (let i = 0; i < Kept.MAX_ITEMS; i++)
            items = Kept.added(items, "line " + i, i);
        compare(items.length, Kept.MAX_ITEMS);
        compare(Kept.added(items, "one more", 1), null);
    }

    function test_secret_data(): var {
        return [
            {tag: "mon mot de passe est lune42", secret: true},
            {tag: "my password is moon42", secret: true},
            {tag: "mon code PIN est 1234", secret: true},
            {tag: "my card is 4242 4242 4242 4242", secret: true},
            {tag: "le code du portail est 4512", secret: false},
            {tag: "my sister's number is +237 6 99 00 11 22", secret: false},
            {tag: "I pin photos on the wall", secret: false},
            {tag: "mon numéro de client est 1234567890123", secret: false}
        ];
    }
    function test_secret(d): void {
        compare(Kept.secret(d.tag), d.secret);
        compare(Kept.added([], d.tag, 1) === null, d.secret);
    }

    function test_holding(): void {
        const items = keep(["Ma sœur s’appelle Awa", "Le code du portail est 4512", "Les fleurs préférées de Maman sont les lys"]);
        compare(Kept.holding(items, "comment s’appelle ma sœur").map(i => i.text), ["Ma sœur s’appelle Awa"]);
        compare(Kept.holding(items, "le code du portail").length, 1);
        compare(Kept.holding(items, "la fleur préférée de maman").length, 1);
        compare(Kept.holding(items, "quel âge a ma sœur").length, 0);
        compare(Kept.holding(items, "qui est-ce").length, 0);
    }

    // The ones that share the words of the question first, never the whole of a long list.
    function test_along(): void {
        const many = keep(["Ma sœur s’appelle Awa"].concat(Array.from({length: 40}, (x, i) => "Rien à voir, numéro " + i)));
        const along = Kept.along(many, "une idée de cadeau pour ma sœur");
        compare(along.length, Kept.ALONG_ITEMS);
        compare(along[0], "Ma sœur s’appelle Awa");
        compare(along[1], "Rien à voir, numéro 39");
        const long = keep(Array.from({length: 12}, (x, i) => i + "b".repeat(290)));
        verify(Kept.along(long, "b").join("").length <= Kept.ALONG_CHARS);
        compare(Kept.along([], "b"), []);
    }

    function test_file(): void {
        const items = keep(["Ma sœur s’appelle Awa", "I am allergic to peanuts"]);
        const read = Kept.parse(Kept.serialize(items));
        verify(read.ok);
        compare(read.items, items);
        verify(Kept.parse("").ok);
        verify(!Kept.parse("[]").ok);
        verify(!Kept.parse("{").ok);
        compare(Kept.parse(JSON.stringify({v: 1, items: [{id: 1, text: "a", at: 1}, {id: 1, text: "b", at: 1}, {id: 2, text: "c\u202e", at: 1}, {id: "3", text: "d", at: 1}, null]})).items.length, 1);
    }

    // They go in the instruction of a question of the person's, and in no other request.
    function test_sent(): void {
        const bare = LocalModel.brief({brief: true});
        compare(LocalModel.brief({brief: true, kept: []}), bare);
        const with_ = LocalModel.brief({brief: true, kept: ["Ma sœur s’appelle Awa"]});
        verify(with_.startsWith(bare) && with_.endsWith("\n- Ma sœur s’appelle Awa"));
        compare(LocalModel.brief({brief: false, kept: ["a"]}), "");
    }

    function test_scarves(): void {
        compare(Scarves.worn("violet"), "violet");
        compare(Scarves.worn("orange"), "pink");
        for (const n of Scarves.NAMES)
            verify(String(Scarves.color(n, Tokens)).startsWith("#") && Scarves.title(n) !== "", n);
        compare(new Set(Scarves.NAMES.map(n => String(Scarves.color(n, Tokens)))).size, 6);
        compare(SettingsContract.ALL_DEFAULTS["jose.scarf"], Scarves.NAMES[0]);
    }
}
