// Search's Paste As › (ADR-0079 section 3.3, docs/specs/clipboard.md CB-16): One Line, Upper Case, Lower Case, Markdown from the
// HTML part, Indented JSON. Pure functions of the helper (apps/clipboard-helper/src/pasteas.cpp).
#include "pasteas.h"

#include <gtest/gtest.h>

using namespace ClipLogic;

namespace
{
QString markdown(const char *html)
{
    QString out;
    return htmlToMarkdown(html, &out) == FormResult::Ok ? out : QStringLiteral("(refused)");
}

QString json(const QString &text)
{
    QString out;
    switch (indentJson(text, &out)) {
    case FormResult::Ok:
        return out;
    case FormResult::NotJson:
        return QStringLiteral("(not JSON)");
    case FormResult::Unavailable:
        break;
    }
    return QStringLiteral("(refused)");
}

// gtest prints a QString as bytes: the failures of these tests are read as text.
#define EXPECT_TEXT(got, want) EXPECT_EQ((got).toStdString(), std::string(want))
} // namespace

TEST(PasteAs, Names)
{
    Form form = Form::OneLine;
    EXPECT_TRUE(formFromName("json", &form));
    EXPECT_EQ(form, Form::Json);
    // The protocol's older answers (the whole item, its plain text) are no form.
    for (const char *name : {"0", "1", "", "JSON", "html"})
        EXPECT_FALSE(formFromName(name, &form)) << name;
}

TEST(PasteAs, OneLine)
{
    EXPECT_TEXT(oneLine(QStringLiteral("  first \n\n   second\r\nthird\tkept  as is\n")), "first second third\tkept  as is");
    EXPECT_TEXT(oneLine(QString::fromUcs4(U"a\u2028b\u0085c\vd\fe")), "a b c d e");
    EXPECT_TEXT(oneLine(QStringLiteral("already one")), "already one");
}

TEST(PasteAs, Case)
{
    Item it;
    it.kind = Kind::Text;
    it.plain = QStringLiteral("Été à la Straße 1");
    QString out;
    EXPECT_EQ(toForm(it, Form::UpperCase, &out), FormResult::Ok);
    EXPECT_TEXT(out, "ÉTÉ À LA STRASSE 1");
    EXPECT_EQ(toForm(it, Form::LowerCase, &out), FormResult::Ok);
    EXPECT_TEXT(out, "été à la straße 1");
}

TEST(PasteAs, OnlyText)
{
    Item it;
    it.kind = Kind::Files;
    it.plain = QStringLiteral("/home/me/a");
    QString out;
    for (const Form form : {Form::OneLine, Form::UpperCase, Form::LowerCase, Form::Markdown, Form::Json})
        EXPECT_EQ(toForm(it, form, &out), FormResult::Unavailable);
    // Markdown is made from the HTML part: a plain text, or one that has only RTF, has no such form.
    it.kind = Kind::Text;
    it.parts = {{"text/rtf", "{\\rtf1 a}"}};
    EXPECT_EQ(toForm(it, Form::Markdown, &out), FormResult::Unavailable);
    it.parts << Part{"text/html", "<b>a</b>"};
    EXPECT_EQ(toForm(it, Form::Markdown, &out), FormResult::Ok);
    EXPECT_TEXT(out, "**a**");
}

TEST(IndentJson, Shape)
{
    EXPECT_TEXT(json(QStringLiteral(R"( {"b":[1,-2.50e+3,{"x":null}],"a":"é \"q\" é, {","e":[],"o":{ }} )")),
                R"({
  "b": [
    1,
    -2.50e+3,
    {
      "x": null
    }
  ],
  "a": "é \"q\" é, {",
  "e": [],
  "o": {}
})");
    // The digits and the keys' order stay as copied (a double would round the first; a sorted object would move the second).
    EXPECT_TEXT(json(QStringLiteral("[12345678901234567890,0.1000]")), "[\n  12345678901234567890,\n  0.1000\n]");
    EXPECT_TEXT(json(QStringLiteral("\"alone\"")), "\"alone\"");
    EXPECT_TEXT(json(QString(QChar(0xFEFF)) + QStringLiteral("[true,false]")), "[\n  true,\n  false\n]");
}

TEST(IndentJson, Refused)
{
    for (const char *bad : {"", "  ", "{", "[1,]", "{\"a\":}", "{\"a\" 1}", "{a:1}", "{'a':1}", "[1 2]", "1 2", "01", "1.", ".5", "+1", "-", "1e",
                            "[1}", "{\"a\":1]", "]", "{,}", "{\"a\":1,}", "nul", "truefalse", "\"a", "\"\\x\"", "\"\\u12g4\"", "\"\\", "[\"a\nb\"]",
                            "{\"a\":1}{\"b\":2}", "Hello", "// no\n1", "NaN"})
        EXPECT_TEXT(json(QString::fromUtf8(bad)), "(not JSON)") << bad;
}

TEST(IndentJson, Bounded)
{
    const auto nested = [](int depth) { return QString(depth, QLatin1Char('[')) + QString(depth, QLatin1Char(']')); };
    QString out;
    EXPECT_EQ(indentJson(nested(kJsonDepth), &out), FormResult::Ok);
    EXPECT_EQ(indentJson(nested(kJsonDepth + 1), &out), FormResult::Unavailable);
    // 256 KiB of short values at the deepest level: the indentation would take 60 MB.
    const QString wide = QString(kJsonDepth, QLatin1Char('[')) + QStringLiteral("0,").repeated(int(kPlainCap / 2)) + QLatin1Char('0');
    EXPECT_EQ(indentJson(wide, &out), FormResult::Unavailable);
}

TEST(Markdown, Blocks)
{
    EXPECT_TEXT(markdown("<html><head><title>No</title><style>p{}</style></head><body><!--StartFragment--><h2>A  title</h2>"
                         "<p>One\n line.</p><div>Two<br>lines</div><hr><p>&nbsp;</p><p>End</p><!--EndFragment--></body></html>"),
                "## A title\n\nOne line.\n\nTwo  \nlines\n\n---\n\nEnd");
    EXPECT_TEXT(markdown("a<br><br>b"), "a\n\nb");
    EXPECT_TEXT(markdown("<p>a</p><blockquote><p>q1</p><p>q2</p></blockquote><p>b</p>"), "a\n\n> q1\n>\n> q2\n\nb");
}

TEST(Markdown, Marks)
{
    EXPECT_TEXT(markdown("x<b> bold </b>y <em>it</em><strong><i> both</i></strong> <del>out</del>"), "x **bold** y *it* ***both*** ~~out~~");
    EXPECT_TEXT(markdown("<b>a<b>b</b>c</b>d"), "**abc**d");
    EXPECT_TEXT(markdown("<b></b>x<i> </i>y"), "x y");
    // A mark never spans two blocks, and ends before a line break.
    EXPECT_TEXT(markdown("<b><p>a</p><p>b</p></b>"), "**a**\n\n**b**");
    EXPECT_TEXT(markdown("<b>a</b><br>b"), "**a**  \nb");
    // Google Docs' wrapper is not bold, what it holds may be.
    EXPECT_TEXT(markdown("<b style=\"font-weight: normal;\"><p>a <b>b</b> c</p></b>"), "a **b** c");
}

TEST(Markdown, Links)
{
    EXPECT_TEXT(markdown("see <a href=\"https://x.example/a(b)?q=1&amp;r=2\"> the <b>page</b></a>."), "see [the **page**](https://x.example/a%28b%29?q=1&r=2).");
    EXPECT_TEXT(markdown("<a href='mailto:a@b.example'>a</a><a href=http://c.example/>b</a>"), "[a](mailto:a@b.example)[b](http://c.example/)");
    // Only web and mail addresses are kept; the text always is.
    EXPECT_TEXT(markdown("<a href=\"javascript:alert(1)\">x</a> <a href=\"/rel\">y</a> <a>z</a>"), "x y z");
    EXPECT_TEXT(markdown("<img src=\"https://x.example/p.png\" alt=\"a [b]\"> <img src=\"data:image/png;base64,AAAA\" alt=\"inline\"> <img src=\"cid:1\">"),
                "![a \\[b\\]](https://x.example/p.png) inline");
}

TEST(Markdown, Lists)
{
    EXPECT_TEXT(markdown("<p>a</p><ul><li>one</li><li><p>two</p><p>more</p><ul><li>in</li></ul></li><li></li><li>three</ul><p>b</p>"),
                "a\n\n- one\n- two\n\n  more\n\n  - in\n- three\n\nb");
    EXPECT_TEXT(markdown("<ol start=\"9\"><li>nine<li>ten<ul><li>x</ul></ol>"), "9. nine\n10. ten\n    - x");
    EXPECT_TEXT(markdown("<ul><li><blockquote>q</blockquote></li></ul>"), "- > q");
    EXPECT_TEXT(markdown("<li>alone</li>after"), "- alone\nafter");
}

TEST(Markdown, Code)
{
    EXPECT_TEXT(markdown("run <code>a *b* `c`</code>, then"), "run `` a *b* `c` ``, then");
    EXPECT_TEXT(markdown("a <code>x_y</code> b"), "a `x_y` b");
    EXPECT_TEXT(markdown("<p>a</p><pre><code>if (a &lt; b)\n\t*x = 1;\n\n</code></pre><p>b</p>"), "a\n\n```\nif (a < b)\n\t*x = 1;\n```\n\nb");
    EXPECT_TEXT(markdown("<ul><li>a<pre>```\nb</pre></li></ul>"), "- a\n\n  ````\n  ```\n  b\n  ````");
}

TEST(Markdown, Table)
{
    EXPECT_TEXT(markdown("<table><thead><tr><th>A</th><th><b>B</b></th></tr></thead><tbody><tr><td>1</td><td>x|y</td></tr>"
                         "<tr><td><p>2</p><p>3</p></td><td><br></td><td>c</td></tr></tbody></table>after"),
                "| A | **B** |  |\n| --- | --- | --- |\n| 1 | x\\|y |\n| 2 3 |  | c |\n\nafter");
    // A quote in a cell ends no quote around the table; a heading left open in a cell makes no heading of the rows.
    EXPECT_TEXT(markdown("<blockquote><table><tr><td><blockquote>a</blockquote></td></tr></table></blockquote>"), "> | a |\n> | --- |");
    EXPECT_TEXT(markdown("<table><tr><td><h2>a</td></tr></table>"), "| a |\n| --- |");
}

TEST(Markdown, EscapesItsOwnSigns)
{
    EXPECT_TEXT(markdown("<p>2 * 3, a_name _x_ [1] \\ `t` &lt;b&gt; a &lt; b &amp;amp; ~~no~~</p>"),
                "2 \\* 3, a_name \\_x\\_ \\[1\\] \\\\ \\`t\\` \\<b> a < b \\&amp; \\~\\~no\\~\\~");
    EXPECT_TEXT(markdown("<p># no</p><p>1. no</p><p>1.5 is</p><p>- no</p><p>-5</p><p>&gt; no</p><p>#tag</p><p>---</p>"),
                "\\# no\n\n1\\. no\n\n1.5 is\n\n\\- no\n\n-5\n\n\\> no\n\n#tag\n\n\\---");
    // A number alone starts a list too; an '&' that starts no entity stays as it is.
    EXPECT_TEXT(markdown("<p>1.</p><p>2)<b> x</b></p>"), "1\\.\n\n2\\) **x**");
    EXPECT_TEXT(markdown("<p>R&amp;D, a&amp;b;, &amp;#65;, ?a=1&amp;b=2</p>"), "R&D, a\\&b;, \\&#65;, ?a=1&b=2");
}

TEST(Markdown, Refused)
{
    EXPECT_TEXT(markdown("<p> <br></p>"), "(refused)");
    EXPECT_TEXT(markdown("\xc3\x28"), "(refused)");
    // Broken HTML gives what can be read of it, never more.
    EXPECT_TEXT(markdown("a <b"), "a");
    EXPECT_TEXT(markdown("a </b></ul></li></table></pre></blockquote> 5 < 6 <"), "a\n\n5 < 6 <");
    EXPECT_TEXT(markdown("<a href=\"x>lost"), "(refused)");
}

TEST(Markdown, Bounded)
{
    // What each of these would write grows with the square of its input: refused, or cut to a bounded depth.
    QString out;
    // Past the cap nothing is given, not even what comes before.
    EXPECT_EQ(htmlToMarkdown("a<pre>b" + QByteArray(kFormCap + 1, '\n') + "</pre>c", &out), FormResult::Unavailable);
    const QByteArray target(400 * 1024, 'x');
    EXPECT_EQ(htmlToMarkdown("<a href=\"https://" + target + "\">" + QByteArray("<p>x").repeated(100000) + "</a>", &out), FormResult::Unavailable);
    EXPECT_EQ(htmlToMarkdown(QByteArray("<blockquote>").repeated(20000) + QByteArray("<p>x").repeated(1000), &out), FormResult::Ok);
    EXPECT_LE(out.size(), 1000 * 5 * (kMarkdownDepth + 1));
    EXPECT_EQ(htmlToMarkdown(QByteArray("<ul><li>").repeated(20000) + "x", &out), FormResult::Ok);
    EXPECT_EQ(htmlToMarkdown(QByteArray("<b><i><a href='https://x'>").repeated(20000) + "x", &out), FormResult::Ok);
    EXPECT_TEXT(out, "***[x](https://x)***");
    EXPECT_EQ(htmlToMarkdown(QByteArray("<table><tr><td>").repeated(20000) + "x", &out), FormResult::Ok);
}
