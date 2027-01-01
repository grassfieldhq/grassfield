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
            {tag: "my card is 4242 4242 4242 4242 12/27", secret: true},
            {tag: "ma carte 4242.4242.4242.4242", secret: true},
            {tag: "visa 4242-4242-4242-4242 exp 12 27", secret: true},
            {tag: "4242424242424242", secret: true},
            {tag: "amex 3782 822463 10005", secret: true},
            {tag: "my PIN 4521", secret: true},
            {tag: "my pin number is 4521", secret: true},
            {tag: "the pin of my card is in the blue book", secret: true},
            {tag: "mon pin est 4521", secret: true},
            {tag: "mon mot-de-passe est lune42", secret: true},
            {tag: "my pass word is moon42", secret: true},
            {tag: "my pwd is moon42", secret: true},
            {tag: "mon pass est lune42", secret: true},
            {tag: "my pass: moon42", secret: true},
            {tag: "my wifi key is moon42", secret: true},
            {tag: "la clé du wifi est lune42", secret: true},
            {tag: "la clé du Wi-Fi est lune42", secret: true},
            {tag: "le code wifi est lune42", secret: true},
            {tag: "mon code de sécurité est 123", secret: true},
            {tag: "mon code bancaire est 1234", secret: true},
            {tag: "le code de mon téléphone est 1234", secret: true},
            {tag: "the code of my card is 1234", secret: true},
            {tag: "my recovery codes are in the drawer", secret: true},
            {tag: "my token ghp_16C7e42F292c6912E7710c838347Ae178B4a", secret: true},
            {tag: "my API token is sk-ant-abcdefgh1234", secret: true},
            {tag: "the key is 9f86d081884c7d659a2feaa0c55ad015", secret: true},
            {tag: "my code is 4521", secret: true},
            {tag: "my code's 4521", secret: true},
            {tag: "My bank\u2019s code\u2019s 4521", secret: true},
            {tag: "the gate's code's 4521", secret: false},
            {tag: "my code's fine", secret: false},
            {tag: "my phone code is 4521", secret: true},
            {tag: "my login code is 4521", secret: true},
            {tag: "my gmail pass is lune42", secret: true},
            {tag: "my pw is lune42", secret: true},
            {tag: "my PUK is 12345678", secret: true},
            {tag: "pin 45 21", secret: true},
            {tag: "mon code est 4521", secret: true},
            {tag: "code CB 4521", secret: true},
            {tag: "le code de ma CB est 4521", secret: true},
            {tag: "mon pass c'est lune42", secret: true},
            {tag: "le wifi c'est lune42", secret: true},
            {tag: "my recovery phrase is apple banana", secret: true},
            {tag: "ma phrase de r\u00e9cup\u00e9ration est pomme", secret: true},
            {tag: "card 4242/4242/4242/4242", secret: true},
            {tag: "card 4242, 4242, 4242, 4242", secret: true},
            {tag: "card 4242_4242_4242_4242", secret: true},
            {tag: "card 4242 \u2013 4242 \u2013 4242 \u2013 4242", secret: true},
            {tag: "my code is now 4521", secret: true},
            {tag: "mon code, c'est 4521", secret: true},
            {tag: "4521 is my code", secret: true},
            {tag: "her code is 4521", secret: true},
            {tag: "my flight code is AF1234", secret: false},
            {tag: "my booking code is X7K9Q2", secret: false},
            {tag: "my office code is 237", secret: false},
            {tag: "mon code fait 4521 lignes", secret: false},
            {tag: "my pass costs 45000 francs", secret: false},
            {tag: "my 12 words of French", secret: false},
            {tag: "the wifi is 802.11ax", secret: false},
            {tag: "The code of the gate is 4512", secret: false},
            {tag: "my pin board has 300 cards", secret: false},
            {tag: "the bank code of conduct", secret: false},
            {tag: "my pass is valid until June", secret: false},
            {tag: "my promo code is AUTUMN20", secret: false},
            {tag: "mon code postal est 75001", secret: false},
            {tag: "invoice INV2027000123456789AB", secret: false},
            {tag: "Ana 06 12 34 56 78, Jules 06 98 76 54 32", secret: false},
            {tag: "my name is Pass", secret: false},
            {tag: "mon pass Navigo est dans le tiroir", secret: false},
            {tag: "the door code is 4512", secret: false},
            {tag: "the key is under the mat", secret: false},
            {tag: "the wifi is slow upstairs", secret: false},
            {tag: "my shop is at https://example.org/2027/orders/1234567890", secret: false},
            {tag: "Awa 699001122, Kofi 677001133", secret: false},
            {tag: "my flight is AF1234 on 12.05.2027", secret: false},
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
