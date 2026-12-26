import QtQuick
import QtTest
import "../../shell/search/Calc.js" as Calc

TestCase {
    name: "SearchCalc"

    function ev(s) {
        const r = Calc.evaluate(s);
        return r.ok ? r.value : null;
    }

    function test_arithmetic() {
        compare(ev("2*(3+4)^2"), 98);
        compare(ev("1+2*3"), 7);
        compare(ev("10/4"), 2.5);
        compare(ev("10 % 4"), 2);
        compare(ev("2^3^2"), 512);
        compare(ev("-2^2"), -4);
        compare(ev("(1+2)*(3+4)"), 21);
        compare(ev("1.5+.5"), 2);
        compare(ev("--3"), 3);
        compare(ev("1e3+1"), 1001);
    }

    function test_percentAndConstants() {
        compare(ev("50%"), 0.5);
        compare(ev("200*(10%)"), 20);
        fuzzyCompare(ev("pi"), Math.PI, 1e-12);
        fuzzyCompare(ev("2*pi"), 2 * Math.PI, 1e-12);
        fuzzyCompare(ev("e"), Math.E, 1e-12);
    }

    function test_functions() {
        compare(ev("sqrt(16)"), 4);
        compare(ev("sin(0)"), 0);
        compare(ev("cos(0)"), 1);
        compare(ev("tan(0)"), 0);
        compare(ev("ln(e)"), 1);
        compare(ev("log(1000)"), 3);
        compare(ev("SQRT(9)+1"), 4);
    }

    function test_invalid() {
        compare(ev(""), null);
        compare(ev("1+"), null);
        compare(ev("(1+2"), null);
        compare(ev("1+2)"), null);
        compare(ev("1/0"), null);
        compare(ev("sqrt(-1)"), null);
        compare(ev("sqrt 4"), null);
        compare(ev("2 3"), null);
        compare(ev("*3"), null);
    }

    // As people write a calculation (audit S1-11): a final "=", an "x", a power as "**", a root sign, no sign before a parenthesis.
    function test_writtenByHand() {
        const fr = Qt.locale("fr_FR");
        const said = {"2+2=": 4, "12*3 =": 36, "5x3": 15, "5 x 3": 15, "5 X 3": 15, "2x3x4": 24, "10x3": 30, "(1+2)x(3+4)": 21, "5 x -3": -15, "√16": 4,
            "√16+9": 13, "2√9": 6, "√(9+16)": 5, "2(3+4)": 14, "2 (3+4)": 14, "(1+2)(3+4)": 21, "(1+2)3": 9, "2pi": 2 * Math.PI, "2sqrt(9)": 6, "2**8": 256,
            "2,5x2=": 5, "20% de 5x10": 10};
        for (const q in said) {
            const r = Calc.answer(q, fr);
            verify(r !== null, q);
            fuzzyCompare(r.value, said[q], 1e-9, q);
        }
        // Not a calculation: a number alone, a number of base 16, an ordinal, a word around an "x".
        for (const q of ["16", "16=", "=", "0x10", "2e", "x", "5x", "x3", "xbox", "mp3 x", "2 3"])
            compare(Calc.answer(q, fr), null, q);
    }

    // Numbers written the Swiss way are read (A12-11): the answer writes them so.
    function test_swissThousands() {
        const ch = Qt.locale("fr_CH");
        for (const q of ["1’234*2", "1'234*2", "1234*2"])
            compare(Calc.answer(q, ch).value, 2468, q);
        fuzzyCompare(Calc.answer("1'234,5*2", ch).value, 2469, 1e-9);
        fuzzyCompare(Calc.answer("1’234’567+1", ch).value, 1234568, 1e-9);
        // The answer itself is read again.
        fuzzyCompare(Calc.answer(Calc.answer("1234,5*2", ch).text + "*2", ch).value, 4938, 1e-9);
        compare(Calc.answer("1'23*2", ch), null, "an apostrophe elsewhere is no separator");
    }

    function test_maliciousInputNeverEvaluates() {
        const bad = ["constructor", "alert(1)", "__proto__", "constructor.constructor('return 1')()",
            "this", "process.exit()", "toString", "hasOwnProperty", "Math.PI", "1;2", "a=1", "`1`", "[1]",
            "{}", "'x'", "globalThis", "eval('1')", "sqrt(constructor)", "valueOf()"];
        for (const s of bad)
            compare(ev(s), null, s);
        compare(Calc.answer("constructor"), null);
        compare(Calc.answer("alert(1)"), null);
    }

    function test_deepNestingIsRejectedWithoutCrash() {
        compare(ev("(".repeat(60) + "1" + ")".repeat(60)), null);
        compare(ev("-".repeat(190) + "1"), 1);
        compare(ev("sqrt(".repeat(35) + "1" + ")".repeat(35)), null);
        compare(ev("(".repeat(10) + "1" + ")".repeat(10)), 1);
        compare(ev("1+".repeat(90) + "1"), 91);
        compare(ev("9".repeat(500)), null);
    }

    function test_answerAndFormat() {
        compare(Calc.answer("42"), null);
        compare(Calc.answer("hello"), null);
        compare(Calc.answer("0.1+0.2").text, "0.3");
        compare(Calc.answer("2*(3+4)^2").text, "98");
        compare(Calc.answer("1/3").text, "0.333333333333");
        compare(Calc.answer("pi*1").text, "3.14159265359");
        // A constant's name alone is a word on the way to an app, not a calculation (audit B-16).
        compare(Calc.answer("pi"), null);
        compare(Calc.answer(" e "), null);
        compare(Calc.answer("(pi)").text, "3.14159265359");
    }

    // Capture defect 5: the decimal comma is read and the answer is written the way the language does (grouping included).
    readonly property var fr: Qt.locale("fr_FR")
    readonly property var en: Qt.locale("en_US")

    function test_frenchAnswersAreGroupedWithADecimalComma() {
        const g = fr.groupSeparator;
        compare(Calc.answer("120*163", fr).text, "19" + g + "560");
        compare(Calc.answer("1/3", fr).text, "0,333333333333");
        compare(Calc.answer("pi*1", fr).text, "3,14159265359");
        compare(Calc.answer("1000000*3", fr).text, "3" + g + "000" + g + "000");
        compare(Calc.answer("0,1+0,2", fr).text, "0,3");
        compare(Calc.answer("1,5*2", fr).text, "3");
        compare(Calc.answer("12345,678*10", fr).text, "123" + g + "456,78");
        compare(Calc.answer("-2000*3", fr).text, "-6" + g + "000");
        compare(Calc.answer("1 000 + 5", fr).text, "1" + g + "005");
    }

    function test_englishAnswersAreGroupedWithAPoint() {
        compare(Calc.answer("120*163", en).text, "19,560");
        compare(Calc.answer("1/3", en).text, "0.333333333333");
        compare(Calc.answer("1,000+5", en).text, "1,005");
        compare(Calc.answer("1e20", en), null, "a bare number is not an expression");
        compare(Calc.answer("10^20", en).text, "1e+20");
    }

    function test_smallAndLargeKeepTheirExponent() {
        compare(Calc.answer("10^-12", fr).text, "1e-12");
        compare(Calc.answer("10^16/3", fr).text.indexOf("e") > 0, true);
    }

    function test_withoutALocaleTheAnswerIsPlain() {
        compare(Calc.answer("120*163").text, "19560");
        compare(Calc.format(19560), "19560");
    }

    // Palette slice C1: percentage phrasings, in English and in French.
    function pc(s, loc) {
        const r = Calc.answer(s, loc);
        return r ? r.text : null;
    }

    function test_percentOf() {
        compare(pc("15% of 85"), "12.75");
        compare(pc("15 % of 85"), "12.75");
        compare(pc("15 percent of 85"), "12.75");
        compare(pc("12.5% of (40+40)"), "10");
        compare(pc("15% de 85", fr), "12,75");
        compare(pc("15 % de 85", fr), "12,75");
        compare(pc("15 pour cent de 85", fr), "12,75");
        compare(pc("12,5% de 80", fr), "10");
        compare(pc("15% de 85"), null, "French connectors need the French locale");
        compare(pc("15% of"), null);
        compare(pc("15% of banana"), null);
    }

    function test_percentAddedAndRemoved() {
        compare(pc("200 + 10%"), "220");
        compare(pc("200+10%"), "220");
        compare(pc("200 - 10%"), "180");
        compare(pc("100 + 5 - 10%"), "94.5");
        compare(pc("2*3+50%"), "9");
        compare(pc("200+10%+10%"), "242", "each percentage applies to the running value");
        compare(pc("200 + 10% - 10%"), "198");
        compare(pc("100 - 50% - 50%"), "25");
        compare(pc("1 200 + 10 %", fr), "1" + fr.groupSeparator + "320");
        compare(pc("19,99 - 15%", fr), "16,9915");
        // A percentage that is no phrasing keeps the grammar's meaning.
        compare(pc("200*10%"), "20");
        compare(pc("2+3*10%"), "2.3");
        compare(pc("50%"), "0.5");
    }

    function test_percentOff() {
        compare(pc("20% off 50"), "40");
        compare(pc("20 % off 50"), "40");
        compare(pc("20% off (30+20)"), "40");
        compare(pc("20% de remise sur 50", fr), "40");
        compare(pc("20 % de réduction sur 50", fr), "40");
        compare(pc("20% de rabais sur 49,90", fr), "39,92");
        compare(pc("20% off 50", fr), "40", "off stays valid in French");
        compare(pc("20% de remise sur 50"), null);
    }
}
