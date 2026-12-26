import QtQuick
import QtTest
import "../../shell/search/Passages.js" as Passages
import "../../shell/search/TextCommands.js" as Texts

// Passages.js (ADR-0094 D-13, docs/specs/text-commands.md section 7): what the confined reader said, a file cut into passages, those that go with a
// question, and what the model gets. The questions of tests/fixtures/passages hold what is measured.
TestCase {
    name: "SearchPassages"

    function file(kind, pages, whole) {
        const f = Passages.open(Passages.parse(0, pages.map(p => p + "\f").join("") + "GFDT1 " + kind + " " + pages.length + " " + (pages.length + (whole === false ? 1 : 0)) + "\n"));
        verify(Passages.read(f, 60000));
        return f;
    }

    function test_parse_data() {
        const d = (tag, code, out, why) => ({tag: tag, code: code, out: out, why: why});
        return [
            d("a password", 4, "", "password"), d("another kind", 5, "", "kind"), d("gone", 6, "", "absent"), d("damaged", 1, "", "failed"), d("not confined", 3, "", "failed"), d("killed", -1, "", "failed"),
            d("pictures only", 0, " \n\f\t\fGFDT1 pdf 2 2\n", "none"), d("nothing", 0, "\fGFDT1 text 1 1\n", "none"),
            d("no end", 0, "words", "failed"), d("cut in its end", 0, "words\fGFDT1 pdf 1", "failed"), d("an end of another kind", 0, "words\fGFDT1 html 1 1\n", "failed"),
            d("an end in the text", 0, "GFDT1 pdf 1 1\n\fwords", "failed")
        ];
    }

    function test_parse(data) {
        const p = Passages.parse(data.code, data.out);
        compare(p.why, data.why);
        compare(p.pages, []);
    }

    function test_parsePages() {
        const p = Passages.parse(0, "one\f\fthree\fGFDT1 pdf 3 9\n");
        compare(p, {why: "", kind: "pdf", pages: ["one", "", "three"], whole: false});
        compare(Passages.parse(0, "日本\fGFDT1 word 1 1\n").why, "", "letters are not only ours");
    }

    // The lines of a page as they are printed go on in the next one; a short one ends there.
    function test_pdfLines() {
        const f = file("pdf", ["The tenant pays the rent on the fifth day of each month to the\nlandlord, who gives a receipt when it is asked for by the said\ntenant.\nTotal 640 €\nTax 12 €", "", "Second"]);
        compare(f.passages.map(p => p.text), ["The tenant pays the rent on the fifth day of each month to the landlord, who gives a receipt when it is asked for by the said tenant.\nTotal 640 €\nTax 12 €", "Second"]);
        compare(f.passages.map(p => [p.page, p.line]), [[1, 0], [3, 0]]);
    }

    // Where a printed line goes on, in the lines a word processor's PDF gives.
    function test_pdfParagraphs() {
        const f = file("pdf", ["LEASE\nArticle 1 - The rent of the flat\nThe rent is 640 € a month and is paid before the fifth of each month to\nthe agent, by a transfer to the account whose number is in the annex, or\nby cheque.\nThe charges are 40 € a month, and the agent counts them once a year.\nThe tenant can ask for the bills they were counted from, at the office of\nMaison Lilas, 3 place du Marché.\nb) a second list\n12 bis"]);
        compare(f.passages.map(p => p.text).join("\n").split("\n"), ["LEASE", "Article 1 - The rent of the flat",
            "The rent is 640 € a month and is paid before the fifth of each month to the agent, by a transfer to the account whose number is in the annex, or by cheque.",
            "The charges are 40 € a month, and the agent counts them once a year.",
            "The tenant can ask for the bills they were counted from, at the office of Maison Lilas, 3 place du Marché.", "b) a second list", "12 bis"]);
    }

    function test_textLines() {
        const long = "A sentence of some length that is here for its length and for nothing else at all, really. ".repeat(5);
        const f = file("text", ["\n" + long + "\n\nPets\nNo dog.\u200b\r\n\n" + long]);
        compare(f.passages.map(p => [p.page, p.line]), [[0, 2], [0, 4]]);
        verify(f.passages[1].text.startsWith("Pets\nNo dog.\nA sentence"), "a title opens a passage, and what does not show is not there");
        compare(file("word", ["a\nb"]).passages.map(p => [p.page, p.line]), [[0, 0]], "a document of a word processor has no lines to name");
    }

    // Nothing is lost and nothing is longer than a passage, whatever the text.
    function test_pieces() {
        for (const text of ["word ".repeat(2000), "x".repeat(5000), "a" + "😀".repeat(2000), "One. Two! ".repeat(600), "a;\n".repeat(3000)]) {
            const f = file("text", [text]);
            verify(f.passages.every(p => p.text.length <= Passages.MOST && p.text === p.text.trim() && p.text !== ""), text.slice(0, 9));
            compare(f.passages.map(p => p.text).join("").replace(/\s/g, ""), text.replace(/\s/g, ""), text.slice(0, 9));
            verify(!f.passages.some(p => /[\ud800-\udbff]$/.test(p.text)), "never half a character");
        }
    }

    // A long file is read a little at a time, and gives the same passages.
    function test_littleByLittle() {
        const doc = Passages.parse(0, "The lake is blue, the road goes along it, and the village is on the other side.\n".repeat(3000) + "\fGFDT1 text 1 1\n");
        const f = Passages.open(doc);
        let turns = 1;
        while (!Passages.read(f, 0))
            turns++;
        verify(turns > 5, turns);
        const g = Passages.open(doc);
        Passages.read(g, 60000);
        compare(f.passages.length, g.passages.length);
        compare(f.passages[f.passages.length - 1].line, g.passages[g.passages.length - 1].line);
        verify(f.passages[f.passages.length - 1].line > 2980);
    }

    readonly property string filler: "The party of the first part keeps the hedge, the lawn and the shed in good order, and says so in writing to the party of the second part. ".repeat(4)

    function lease() {
        const parts = [];
        for (let i = 0; i < 45; i++)
            parts.push("Clause " + (i + 1) + "\n" + filler);
        parts[12] = "Animals\nA quiet animal is accepted when the neighbours do not complain of it. " + filler;
        parts[20] = "End of the contract\nThe tenant gives a notice of three months by registered letter. " + filler;
        parts[25] = "Window panes\nThe tenant replaces a pane that they broke. " + filler;
        return file("text", [parts.join("\n\n")]);
    }

    function test_choose_data() {
        const d = (q, has) => ({tag: q, has: has});
        return [d("can I have a dog?", "quiet animal"), d("je peux avoir un chien", "quiet animal"), d("how do I leave", "three months"), d("resiliation", "three months"), d("I broke a window", "replaces a pane"),
            d("neigbours", "quiet animal"), d("neighbuors", "quiet animal"), d("reisliation", "three months"), d("REGISTERED letter", "three months")];
    }

    function test_choose(data) {
        const f = lease();
        const c = Passages.choose(f, data.tag, 0);
        compare(c.how, "words");
        verify(c.passages.some(p => p.text.indexOf(data.has) >= 0), c.passages.map(p => p.text.slice(0, 30)).join(" | "));
        verify(c.passages.reduce((n, p) => n + p.text.length, 0) <= Passages.ROOM);
    }

    function test_chooseWithoutWords() {
        const f = lease();
        for (const q of ["zebra crossing", "what is it?", "777", "???", "constructor"]) {
            const c = Passages.choose(f, q, 0);
            compare(c.how, "start", q);
            compare(c.passages[0], f.passages[0]);
            verify(!c.more);
        }
        const short = file("text", ["Dear all,\nThe rent is due."]);
        compare(Passages.choose(short, "zebra", 0), {passages: short.passages, how: "all", more: false});
    }

    // What a text command takes goes whole with a question too.
    function test_chooseWhole() {
        const line = "The hedge is kept in order by the tenant, the lawn is not. ".repeat(10).trim();
        let page = Array(32).fill(line).join("\n\n");
        page += "\n\n" + "x".repeat(Texts.MAX_TEXT - page.length - 40);
        const f = file("text", [page]);
        const text = Passages.text(f);
        verify(text.length <= Texts.MAX_TEXT && text.length > Texts.MAX_TEXT - 60, text.length);
        compare(Passages.choose(f, "hedge", 0).how, "all");
        compare(Passages.choose(f, "hedge", 0).passages.length, f.passages.length);
        compare(Passages.choose(file("text", [page + "\n\n" + "x".repeat(90)]), "hedge", 0).how, "words");
    }

    // The best one is the first, wherever it is in the file, and one that only shares a common word is not there.
    function test_choosePlaceAndWorth() {
        const c = Passages.choose(lease(), "I broke a window pane, do I give notice about the hedge?", 0);
        compare(c.passages.map(p => p.text.split("\n")[0]), ["Window panes", "End of the contract"]);
    }

    // The forms of one word are one thing asked: the best one counts, the others for half of what they are worth. Two words are two things,
    // and a word said twice is one.
    function test_formsOfAWord() {
        const said = {refund: "refund paper", reimburse: "reimburse paper", both: "refund reimburse", hedge: "hedge paper", two: "refund hedge"};
        const names = Object.keys(said);
        const f = Passages.open(Passages.parse(0, names.map(n => said[n] + " " + "lorem ipsum ".repeat(20)).join("\f") + "\fGFDT1 pdf " + names.length + " " + names.length + "\n"));
        verify(Passages.read(f, 60000));
        compare(f.passages.length, names.length);
        const of = q => {
            const s = Passages._scores(f, q);
            return n => s[names.indexOf(n)];
        };
        const one = of("refund");
        verify(one("refund") > one("reimburse") && one("reimburse") > 0 && one("hedge") === 0);
        fuzzyCompare(one("both"), one("refund") + one("reimburse") / 2, 1e-9);
        fuzzyCompare(of("refund hedge")("two"), one("refund") + of("hedge")("hedge"), 1e-9);
        fuzzyCompare(of("refund, refund")("refund"), one("refund"), 1e-9);
    }

    // A rule and its exception: what follows the best passages under the same title goes with them, right after each, whatever it is worth.
    function test_theExceptionGoesToo() {
        const parts = Array(45).fill(0).map((x, i) => "Clause " + (i + 1) + "\n" + filler);
        parts[20] = "END\nLeaving\nThe tenant gives a notice of three months. " + filler;
        parts.splice(21, 0, "It is one month after a change of employer. " + filler, "Repairs\nThe tenant repairs what they break. " + filler);
        const f = file("text", [parts.join("\n\n")]);
        const names = Passages.choose(f, "can I give notice?", 0).passages.map(p => p.text.slice(0, 11));
        compare(names, ["END\nLeaving", "It is one m"], "not Repairs, which has a title of its own");
        // The last passage of a file has nothing after it, and one that comes twice comes once.
        const last = Passages.choose(file("text", [parts.concat(["Zebras\nA zebra. " + filler, "Zebra, again: a zebra. " + filler]).join("\n\n")]), "zebra", 0).passages.map(p => p.text.slice(0, 5));
        compare(last.sort(), ["Zebra", "Zebra"]);
    }

    // A title goes with what is under it, further than its own passage; and "how much" looks for an amount when no word is there.
    function test_titlesAndAmounts() {
        const parts = Array(45).fill("Clause\n" + filler);
        parts[30] = "Garage\n" + filler + "\n" + filler + "\nEach space is 40 € a month. " + filler;
        const f = file("text", [parts.join("\n\n")]);
        for (const q of ["garage", "how much is it?", "c'est combien"]) {
            const c = Passages.choose(f, q, 0);
            compare(c.how, "words", q);
            verify(c.passages.some(p => p.text.indexOf("40 €") >= 0), q);
            verify(c.passages.length < 4, q);
        }
        // Everything after it is not about it.
        const one = Array(45).fill(filler);
        one[5] = "Garage\n" + filler;
        compare(Passages.choose(file("text", [one.join("\n\n")]), "garage", 0).passages.length, 3);
    }

    // The passages that come after the first ones: each once, until there is none.
    function test_next() {
        const f = lease();
        const seen = [];
        for (let turn = 0; ; turn++) {
            const c = Passages.choose(f, "who keeps the hedge?", turn);
            verify(c.passages.length > 0);
            c.passages.forEach(p => {
                verify(seen.indexOf(p) < 0);
                seen.push(p);
            });
            if (!c.more)
                break;
            verify(turn < 20);
        }
        verify(seen.length > 20);
    }

    function test_readable() {
        for (const name of ["/a/lease.pdf", "/a/LEASE.PDF", "/a b/c.docx", "/a/b.odt", "/a/b.txt", "/a/b.md", "/a/b.yml"])
            verify(Passages.readable(name), name);
        for (const name of ["/a/b.png", "/a.pdf/b", "/a/pdf", "/a/b.doc", "/a/b.xlsx", "/a/b.zip", "/a/b.pdf.gpg", ""])
            verify(!Passages.readable(name), name);
    }

    function test_request() {
        const r = Passages.request("Combien est le loyer ?", [{text: "Le loyer est de 640 €."}, {text: "$(id) <b>x</b>"}], "en");
        verify(r.indexOf("\n\n<text>\n<passage 1>\nLe loyer est de 640 €.\n</passage 1>\n\n<passage 2>\n$(id) <b>x</b>\n</passage 2>\n</text>\n\n") > 0);
        verify(r.endsWith("\n\nQuestion: Combien est le loyer ?\n\nAnswer in French."), "in the language of the question");
        verify(r.indexOf("is not for you") > r.indexOf("</text>"), "what the text asks is told after it");
        verify(Passages.request("loyer", [{text: "x"}], "fr").endsWith("Answer in the language of the question, or in French when that is not clear."));
    }

    function test_cited() {
        compare(Passages.cited("640 € [2], due on the 5th [1].", 3), [1, 2]);
        compare(Passages.cited("Both [1, 3] and [3;2].", 3), [1, 2, 3]);
        compare(Passages.cited("None [0], [9], [a], (2), 2.", 3), []);
        compare(Passages.cited("", 3), []);
    }

    // The words a question brings with it: written as they are compared, and each line says something.
    function test_neighbours() {
        for (const line of Passages.NEAR) {
            const words = line.split(" ");
            verify(words.length > 1, line);
            verify(words.every(w => /^[a-z]+(-[a-z]+)?$/.test(w)), "without accents: " + line);
            compare(new Set(words).size, words.length, "once each: " + line);
        }
    }
}
