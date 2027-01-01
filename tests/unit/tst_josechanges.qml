import QtQuick
import QtTest
import "../../shell/jose/Changes.js" as Changes

// What a correction changes in a text, word by word (shell/jose/Changes.js; docs/specs/jose.md section 13).
TestCase {
    name: "JoseChanges"

    function said(before: string, after: string): string {
        return Changes.shown(Changes.between(before, after).parts).map(x => x.word ?? (x.line ? "/" : x.gap ? "…" : "[" + x.before + ">" + x.after + "]")).join(" ");
    }

    function test_eachChangeIsToldApart_data(): var {
        return [
            {tag: "spelling", before: "slt jarive en retar", after: "Salut, j’arrive en retard", shown: "[slt>Salut,] [jarive>j’arrive] en [retar>retard]"},
            {tag: "nothing", before: "All is well.", after: "All is well.", shown: "All is well."},
            {tag: "a word added leans on the one before", before: "I am home", after: "I am at home", shown: "I [am>am at] home"},
            {tag: "the first one on the one after", before: "am home now", after: "I am home now", shown: "[am>I am] home now"},
            {tag: "a word taken away", before: "I am am home", after: "I am home", shown: "I [am am>am] home"},
            {tag: "at the end", before: "see you then", after: "see you", shown: "see [you then>you]"},
            {tag: "two lines", before: "Helo Ana\nI am late", after: "Hello Ana\nI am late", shown: "[Helo>Hello] Ana / I am late"}
        ];
    }
    function test_eachChangeIsToldApart(row): void {
        compare(said(row.before, row.after), row.shown);
    }

    function test_putBackGivesThePersonsOwnWords(): void {
        const before = "slt  jarive en retar,\n  pardon", after = "Salut, j’arrive en retard,\n  pardon.";
        const c = Changes.between(before, after);
        compare(Changes.count(c.parts), 4);
        compare(Changes.text(c.parts, []), after);
        compare(Changes.text(c.parts, [0, 1, 2, 3]), before);
        compare(Changes.text(c.parts, [0]), "slt j’arrive en retard,\n  pardon.");
        compare(Changes.text(c.parts, [3]), "Salut, j’arrive en retard,\n  pardon");
    }

    // A selection takes the space after its last word; the text put in its place keeps it.
    function test_theSpaceAroundStays(): void {
        compare(Changes.within("slt ", "Salut"), "Salut ");
        compare(Changes.within("\n  slt\n", " Salut\n"), "\n  Salut\n");
        const c = Changes.between("je suis la ", "je suis là");
        compare(Changes.text(c.parts, []), "je suis là ");
        compare(Changes.text(c.parts, [0]), "je suis la ");
    }

    function test_writtenAgainIsNotTold(): void {
        const c = Changes.between("give me the file now", "Could you please send it when you have a moment?");
        verify(c.whole);
        compare(c.parts.length, 0);
        verify(Changes.between("ok", "I agree with you").whole);
    }

    function test_aLongTextShowsItsChanges(): void {
        const words = n => Array.from({length: n}, (x, i) => "w" + i);
        const before = words(600), after = words(600);
        after[300] = "other";
        compare(said(before.join(" "), after.join(" ")), "… w296 w297 w298 w299 [w300>other] w301 w302 w303 w304 …");
        const c = Changes.between(before.join(" "), after.join(" "));
        compare(Changes.text(c.parts, []), after.join(" "));
        // Too long to be compared: shown whole.
        verify(Changes.between(words(3000).join(" "), words(3000).reverse().join(" ")).whole);
        // Words without an end are compared whole.
        const long = c => Array.from({length: 20}, (x, i) => String(c + i).repeat(400).slice(0, 980)).join(" ");
        const from = Date.now();
        Changes.between("a " + long("a") + " b", "a " + long("b") + " b");
        verify(Date.now() - from < 1000, (Date.now() - from) + " ms");
    }

    // Nor do many spaces, in the text or at its end, hold up the shell; each of them stays.
    function test_manySpaces_data(): var {
        return [{tag: "inside", text: "a" + " ".repeat(19000) + "b"}, {tag: "at the end", text: "a b" + " ".repeat(19000)}, {tag: "lines at the end", text: "a b" + "\n".repeat(1000) + " ".repeat(18000)}];
    }
    function test_manySpaces(d): void {
        const from = Date.now(), c = Changes.between(d.text, d.text.replace("b", "c"));
        compare(Changes.text(c.parts, []), d.text.replace("b", "c"));
        verify(Date.now() - from < 300, (Date.now() - from) + " ms");
    }
}
