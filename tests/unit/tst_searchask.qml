import QtQuick
import QtTest
import "../../shell/search/Ask.js" as Ask

// Ask.js (ADR-0094, docs/specs/command-palette.md A2): the text a query asks and how an answer is shown.
TestCase {
    name: "SearchAsk"

    function test_question() {
        compare(Ask.question("  what is a lake  "), "what is a lake");
        compare(Ask.question("a  b"), "a  b", "nothing inside is changed");
        compare(Ask.question("ça va ?"), "ça va ?");
        compare(Ask.question("a"), "", "one letter is not a question");
        compare(Ask.question("   "), "");
        compare(Ask.question(""), "");
        // What does not show is not sent either.
        compare(Ask.question("re\u202Ename\u0007 it"), "rename it");
    }

    function test_marksTakenOff() {
        compare(Ask.shown("## Lakes\n\nA **lake** is **still water**.\n* one\n- two\n  + three"),
            "Lakes\n\nA lake is still water.\n• one\n• two\n  • three");
        compare(Ask.shown("Run:\n```sh\n# not a title\n- not a bullet\n**x**\n```\nDone"), "Run:\n# not a title\n- not a bullet\n**x**\nDone");
        compare(Ask.shown("\n\n  Hello\n\n"), "Hello");
        // Left alone: arithmetic, a lone pair, a dash in a line, a number sign.
        compare(Ask.shown("2 ** 3 ** 4"), "2 ** 3 ** 4");
        compare(Ask.shown("a - b, #1, 3 * 4"), "a - b, #1, 3 * 4");
        compare(Ask.shown("**not closed"), "**not closed");
        compare(Ask.shown(""), "");
        compare(Ask.shown("<b>x</b>"), "<b>x</b>", "a tag stays text");
    }

    function test_marksBegun() {
        // While the answer is written, a mark appears with the words it is for.
        compare(Ask.shown("A lake.\n\n**In Ca", true), "A lake.\n\nIn Ca");
        compare(Ask.shown("A lake.\n**", true), "A lake.\n");
        compare(Ask.shown("A **lake** is **st", true), "A lake is st");
        compare(Ask.shown("A **lake*", true), "A lake");
        compare(Ask.shown("One\n-", true), "One\n");
        compare(Ask.shown("One\n##", true), "One\n");
        compare(Ask.shown("One\n``", true), "One\n");
        compare(Ask.shown("```\n**x", true), "**x", "a code line stays as it is");
        compare(Ask.shown("2 ** 3", true), "2 ** 3");
        compare(Ask.shown("", true), "");
    }

    function test_reasoningLeftOut() {
        compare(Ask.shown("<th"), "");
        compare(Ask.shown("<think>I wonder"), "");
        compare(Ask.shown("<think>I wonder</think>\n\nIt is a lake"), "It is a lake");
        compare(Ask.shown("Say <think> twice"), "Say <think> twice");
        compare(Ask.shown("<this is not it"), "<this is not it");
    }
}
