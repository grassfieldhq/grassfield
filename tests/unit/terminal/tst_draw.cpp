// What a pane draws (docs/specs/terminal.md TM7 to TM11): characters drawn on the cell's pixels, words shaped on their cells, and the
// rows built from the engine's frame, painted on a picture by the same quads the scene graph gets.
#include "boxdrawing.h"
#include "gridbuilder.h"
#include "print.h"
#include "themefile.h"

#include <QFontDatabase>
#include <QFontMetricsF>
#include <QRawFont>

#include <gtest/gtest.h>

using namespace terminal;

namespace {

bool inked(const QImage &image, int x, int y)
{
    return qAlpha(image.pixel(x, y)) > 127;
}

// How much of a picture is inked, 0 to 1.
double cover(const QImage &image)
{
    double sum = 0;
    for (int y = 0; y < image.height(); ++y) {
        for (int x = 0; x < image.width(); ++x)
            sum += qAlpha(image.pixel(x, y)) / 255.0;
    }
    return sum / (image.width() * image.height());
}

FontChoice plain(int size = 20)
{
    FontChoice c;
    c.families = {QStringLiteral("monospace")};
    c.pixelSize = size;
    return c;
}

constexpr QRgb kGround = 0xff102030, kInk = 0xffe0e0e0, kCursor = 0xff40c060, kCursorText = 0xff000000, kSelection = 0xff505050, kMatch = 0xffa0a000, kCurrent = 0xffffff00;

// A screen of the engine, fed with bytes, drawn on a picture.
struct Screen {
    explicit Screen(const char *bytes, int columns = 20, int rows = 4, const FontChoice &font = plain())
        : glyphs(std::make_shared<Glyphs>(font))
        , session(request())
    {
        session.resize(columns, rows, glyphs->cellWidth, glyphs->cellHeight);
        SessionColors c;
        c.foreground = QColor::fromRgb(kInk);
        c.background = QColor::fromRgb(kGround);
        c.cursor = QColor::fromRgb(kCursor);
        for (int i = 0; i < 16; ++i)
            c.ansi << QColor(i * 16, 255 - i * 16, i % 2 * 255);
        ansi = c.ansi;
        session.setColors(c);
        session.feed(bytes);
        colors.cursor = kCursor;
        colors.cursorText = kCursorText;
        colors.selection = kSelection;
        colors.match = kMatch;
        colors.currentMatch = kCurrent;
        colors.matchText = kCursorText;
    }
    static Session::Request request()
    {
        Session::Request r;
        r.command = {"sleep", "100"};
        r.directory = "/";
        r.environment = processEnvironment();
        return r;
    }
    std::vector<Row> rows()
    {
        Session::Frame frame(&session);
        frame.ready();
        std::vector<Row> out;
        GridBuilder builder;
        builder.begin(frame.state(), glyphs, colors, cursor, overlay);
        while (builder.nextRow()) {
            out.emplace_back();
            builder.build(&out.back());
        }
        return out;
    }
    QImage draw()
    {
        QImage image(session.columns() * glyphs->cellWidth, session.rows() * glyphs->cellHeight, QImage::Format_ARGB32_Premultiplied);
        image.fill(kGround);
        composeGrid(&image, rows(), 0, *glyphs);
        return image;
    }
    QImage cell(const QImage &image, int x, int y, int cells = 1) const { return image.copy(x * glyphs->cellWidth, y * glyphs->cellHeight, cells * glyphs->cellWidth, glyphs->cellHeight); }
    std::shared_ptr<Glyphs> glyphs;
    Session session;
    GridColors colors;
    GridCursor cursor;
    GridOverlay overlay;
    QList<QColor> ansi;
};

bool uses(const QImage &image, QRgb color)
{
    for (int y = 0; y < image.height(); ++y) {
        for (int x = 0; x < image.width(); ++x) {
            if (image.pixel(x, y) == color)
                return true;
        }
    }
    return false;
}

} // namespace

TEST(Drawn, LinesMeetTheirNeighbours)
{
    // Every line character inks the middle of each side it has an arm to, and no other side: whatever the size of the cell.
    for (const QSize size : {QSize(8, 16), QSize(9, 19), QSize(13, 29), QSize(24, 51)}) {
        const int w = size.width(), h = size.height(), line = qMax(1, w / 8);
        const int mx = (w - line) / 2, my = (h - line) / 2;
        const QImage cross = drawnCharacter(U'┼', w, h, line), corner = drawnCharacter(U'┌', w, h, line), heavy = drawnCharacter(U'┃', w, h, line);
        EXPECT_TRUE(inked(cross, 0, my) && inked(cross, w - 1, my) && inked(cross, mx, 0) && inked(cross, mx, h - 1));
        EXPECT_TRUE(inked(corner, w - 1, my) && inked(corner, mx, h - 1));
        EXPECT_FALSE(inked(corner, 0, my) || inked(corner, mx, 0));
        EXPECT_TRUE(inked(heavy, mx, 0) && inked(heavy, mx, h - 1));
        EXPECT_GT(cover(heavy), cover(drawnCharacter(U'│', w, h, line)) * 1.5);
        // An arc ends where a straight line begins.
        const QImage arc = drawnCharacter(U'╭', w, h, line);
        for (int i = 0; i < h; ++i)
            EXPECT_EQ(inked(arc, w - 1, i), inked(drawnCharacter(U'─', w, h, line), w - 1, i)) << w << "x" << h << " row " << i;
        for (int i = 0; i < w; ++i)
            EXPECT_EQ(inked(arc, i, h - 1), inked(drawnCharacter(U'│', w, h, line), i, h - 1)) << w << "x" << h << " column " << i;
    }
}

TEST(Drawn, DoubleLinesKeepTheirChannel)
{
    const int w = 16, h = 32, line = 2, mx = 8, my = 16;
    for (const char32_t c : std::u32string(U"═╔╗╚╝╠╣╦╩╬"))
        EXPECT_FALSE(inked(drawnCharacter(c, w, h, line), mx, my)) << "the middle of a double line is open: " << std::hex << uint(c);
    const QImage level = drawnCharacter(U'═', w, h, line);
    EXPECT_TRUE(inked(level, 0, my - 3) && inked(level, 0, my + 2) && !inked(level, 0, my));
    // A single line through a double one crosses it; one that ends on it stops at its near rail.
    EXPECT_TRUE(inked(drawnCharacter(U'╪', w, h, line), mx, my));
    EXPECT_FALSE(inked(drawnCharacter(U'╤', w, h, line), mx, my - 1));
    EXPECT_TRUE(inked(drawnCharacter(U'╤', w, h, line), mx, h - 1));
    EXPECT_FALSE(inked(drawnCharacter(U'╤', w, h, line), mx, 0));
}

TEST(Drawn, BlocksFillTheirPart)
{
    const auto part = [](char32_t c) { return cover(drawnCharacter(c, 16, 32, 1)); };
    EXPECT_DOUBLE_EQ(part(U'█'), 1);
    EXPECT_DOUBLE_EQ(part(U'▀'), 0.5);
    EXPECT_DOUBLE_EQ(part(U'▁'), 0.125);
    EXPECT_DOUBLE_EQ(part(U'▌'), 0.5);
    EXPECT_DOUBLE_EQ(part(U'▏'), 0.125);
    EXPECT_NEAR(part(U'▒'), 0.5, 0.01);
    EXPECT_DOUBLE_EQ(part(U'▟'), 0.75);
    EXPECT_FALSE(inked(drawnCharacter(U'▟', 16, 32, 1), 0, 0));
    EXPECT_TRUE(inked(drawnCharacter(U'▘', 16, 32, 1), 0, 0));
    EXPECT_EQ(cover(drawnCharacter(U'⠀', 16, 32, 1)), 0);
    EXPECT_GT(part(U'⣿'), part(U'⡇') * 1.9);
    // Sextants: the block skips the patterns that are characters of their own (nothing, the left half, the right half, all).
    EXPECT_TRUE(inked(drawnCharacter(0x1FB00, 16, 30, 1), 0, 0));
    EXPECT_NEAR(cover(drawnCharacter(0x1FB00, 16, 30, 1)), 1 / 6.0, 0.001);
    EXPECT_NEAR(cover(drawnCharacter(0x1FB3B, 16, 30, 1)), 5 / 6.0, 0.001);
    EXPECT_FALSE(inked(drawnCharacter(0x1FB3B, 16, 30, 1), 0, 0));
    // The left half (rows 1, 3 and 5 of the pattern) would be at 0x1FB14 if it were not left out.
    EXPECT_NEAR(cover(drawnCharacter(0x1FB14, 16, 30, 1)), 4 / 6.0, 0.17);
    for (char32_t c = 0x1FB00; c <= 0x1FB3B; ++c)
        EXPECT_FALSE(drawnCharacter(c, 16, 30, 1) == drawnCharacter(U'▌', 16, 30, 1)) << std::hex << uint(c);
}

TEST(Drawn, EveryCharacterItClaimsHasInk)
{
    for (char32_t c = 0x2500; c < 0x1FB90; ++c) {
        if (isDrawn(c) && c != 0x2800) {
            EXPECT_GT(cover(drawnCharacter(c, 9, 19, 1)), 0) << std::hex << uint(c);
        }
    }
    EXPECT_FALSE(isDrawn(U'a'));
    EXPECT_FALSE(isDrawn(0xE0A0)) << "the branch symbol comes from the font";
}

TEST(Drawn, UnderlinesJoinTheNextCell)
{
    for (const int w : {8, 9, 13, 24}) {
        const QImage curl = drawnUnderline(Underline::Curly, w, 2);
        int first = 0, last = 0;
        for (int y = 0; y < curl.height(); ++y) {
            first += qAlpha(curl.pixel(0, y)) * y;
            last += qAlpha(curl.pixel(w - 1, y)) * (curl.height() - 1 - y);
        }
        EXPECT_NEAR(first, last, 200) << "the wave leaves where it came in, mirrored: width " << w;
        EXPECT_EQ(drawnUnderline(Underline::Dotted, w, 2).width(), w);
        EXPECT_LT(cover(drawnUnderline(Underline::Dashed, w, 2)), 0.8);
    }
}

TEST(Glyphs, WordsKeepTheirCells)
{
    Glyphs g(plain());
    const QRawFont raw = QRawFont::fromFont(QFont(QStringList{QStringLiteral("monospace")}));
    EXPECT_GT(g.cellWidth, 5);
    EXPECT_GT(g.cellHeight, g.cellWidth);
    EXPECT_GT(g.baseline, g.cellHeight / 2);
    EXPECT_LT(g.underline, g.cellHeight);
    EXPECT_LT(g.strike, g.baseline);
    const QList<Placed> word = g.shape(QStringLiteral("abc"), {0, 1, 2}, 3, Glyphs::Regular);
    ASSERT_EQ(word.size(), 3);
    for (int i = 0; i < 3; ++i) {
        EXPECT_EQ(word.at(i).cell, i);
        EXPECT_LE(std::abs(word.at(i).dx), 1);
        const Glyph &glyph = g.glyph(word.at(i).glyph);
        EXPECT_FALSE(glyph.color);
        EXPECT_LE(glyph.source.width(), g.cellWidth + 4);
    }
    // The same word again costs nothing; another face is another picture.
    const qsizetype known = g.added(false).size();
    g.shape(QStringLiteral("cab"), {0, 1, 2}, 3, Glyphs::Regular);
    EXPECT_EQ(g.added(false).size(), known);
    g.shape(QStringLiteral("abc"), {0, 1, 2}, 3, Glyphs::Bold);
    EXPECT_EQ(g.added(false).size(), known + 3);
}

TEST(Glyphs, AMarkStaysWithItsLetter)
{
    Glyphs g(plain());
    // e, a combining acute with no composed form in the text, then x: three characters on two cells.
    const QList<Placed> word = g.shape(QStringLiteral("q\u0301x"), {0, 0, 1}, 2, Glyphs::Regular);
    ASSERT_GE(word.size(), 3);
    EXPECT_EQ(word.at(0).cell, 0);
    EXPECT_EQ(word.at(1).cell, 0);
    EXPECT_EQ(word.last().cell, 1);
    EXPECT_LE(std::abs(word.at(1).dx), g.cellWidth);
}

TEST(Glyphs, AFullAtlasStartsAgain)
{
    FontChoice big = plain(300);
    Glyphs g(big);
    int cells = 0;
    for (char16_t c = u'!'; c < 0x500 && !g.full(); ++c, ++cells)
        g.shape(QString(QChar(c)), {0}, 1, Glyphs::Regular);
    ASSERT_TRUE(g.full()) << cells;
    EXPECT_LE(g.masks().height(), Glyphs::kMaxHeight);
    int told = 0;
    QObject::connect(&g, &Glyphs::evicted, [&] { ++told; });
    EXPECT_TRUE(g.evict());
    EXPECT_FALSE(g.full());
    EXPECT_EQ(g.evictions(), 1);
    EXPECT_EQ(told, 1);
    EXPECT_EQ(g.shape(QStringLiteral("a"), {0}, 1, Glyphs::Regular).size(), 1);
    EXPECT_FALSE(g.evict()) << "not twice in a second: a screen too rich for the atlas is not built for ever";
    EXPECT_EQ(told, 1);
}

TEST(Glyphs, OneForEveryPaneThatLooksTheSame)
{
    const std::shared_ptr<Glyphs> a = Glyphs::shared(plain()), b = Glyphs::shared(plain()), c = Glyphs::shared(plain(21));
    EXPECT_EQ(a, b);
    EXPECT_NE(a, c);
}

TEST(Grid, ColoursAndStyles)
{
    Screen s("\033[31mAB\033[0m \033[42mC\033[0m \033[7mD\033[0m \033[8mE\033[0m \033[2mF\033[0m \033[1;34mG");
    const QImage image = s.draw();
    EXPECT_TRUE(uses(s.cell(image, 0, 0), s.ansi.at(1).rgb())) << "red text";
    EXPECT_EQ(s.cell(image, 3, 0).pixel(0, 0), s.ansi.at(2).rgb()) << "green ground";
    EXPECT_EQ(s.cell(image, 5, 0).pixel(0, 0), kInk) << "inverse: the ground is the ink";
    EXPECT_FALSE(uses(s.cell(image, 7, 0), kInk)) << "hidden text";
    EXPECT_FALSE(uses(s.cell(image, 9, 0), kInk)) << "faint text is mixed with the ground";
    EXPECT_GT(cover(s.cell(image, 9, 0)), 0);
    EXPECT_TRUE(uses(s.cell(image, 11, 0), s.ansi.at(4).rgb()));
    EXPECT_EQ(s.cell(image, 15, 2).pixel(0, 0), kGround);
}

TEST(Grid, LinesOverAndUnderTheText)
{
    Screen s("\033[4mA\033[0m \033[21mB\033[0m \033[4:3mC\033[0m \033[9m \033[0m \033[53m \033[0m \033[4;58;2;250;10;20m \033[0m");
    const QImage image = s.draw();
    const auto at = [&](int cell, int y) { return image.pixel(cell * s.glyphs->cellWidth, y); };
    EXPECT_EQ(at(0, s.glyphs->underline), kInk);
    EXPECT_NE(at(1, s.glyphs->underline), kInk);
    int lines = 0;
    for (int y = s.glyphs->baseline; y < s.glyphs->cellHeight; ++y)
        lines += at(2, y) == kInk;
    EXPECT_GE(lines, 2 * s.glyphs->line);
    EXPECT_EQ(at(6, s.glyphs->strike), kInk);
    EXPECT_EQ(at(8, 0), kInk);
    EXPECT_EQ(at(10, s.glyphs->underline), qRgb(250, 10, 20));
}

TEST(Grid, NeighboursShareARectangle)
{
    Screen s("\033[44mhello world");
    const std::vector<Row> rows = s.rows();
    ASSERT_EQ(rows.size(), 4u);
    ASSERT_EQ(rows[0].grounds.size(), 1u);
    EXPECT_EQ(rows[0].grounds[0].w, float(11 * s.glyphs->cellWidth));
    EXPECT_EQ(rows[0].marks.size(), 10u) << "a blank takes nothing";
}

TEST(Grid, TheCursor)
{
    Screen s("ab");
    s.cursor.x = 1;
    s.cursor.y = 0;
    s.cursor.shown = true;
    s.cursor.full = true;
    QImage image = s.draw();
    EXPECT_EQ(s.cell(image, 1, 0).pixel(0, 0), kCursor);
    EXPECT_TRUE(uses(s.cell(image, 1, 0), kCursorText)) << "the letter under a block takes its own ink";
    EXPECT_FALSE(uses(s.cell(image, 0, 0), kCursor));
    s.cursor.shape = GHOSTTY_CURSOR_STYLE_BAR;
    image = s.draw();
    EXPECT_EQ(s.cell(image, 1, 0).pixel(0, s.glyphs->cellHeight - 1), kCursor);
    EXPECT_NE(s.cell(image, 1, 0).pixel(s.glyphs->cellWidth - 1, 0), kCursor);
    s.cursor.shape = GHOSTTY_CURSOR_STYLE_UNDERLINE;
    image = s.draw();
    EXPECT_EQ(s.cell(image, 1, 0).pixel(s.glyphs->cellWidth - 1, s.glyphs->cellHeight - 1), kCursor);
    EXPECT_NE(s.cell(image, 1, 0).pixel(0, 0), kCursor);
    // Without the keyboard: an outline, whatever the shape.
    s.cursor.full = false;
    image = s.draw();
    EXPECT_EQ(s.cell(image, 1, 0).pixel(0, 0), kCursor);
    EXPECT_EQ(s.cell(image, 1, 0).pixel(s.glyphs->cellWidth - 1, s.glyphs->cellHeight - 1), kCursor);
    EXPECT_TRUE(uses(s.cell(image, 1, 0), kInk));
    s.cursor.shown = false;
    EXPECT_FALSE(uses(s.draw(), kCursor));
}

TEST(Grid, TheCursorCoversAWideCharacter)
{
    Screen s("\u6F22x");
    s.cursor.x = 0;
    s.cursor.y = 0;
    s.cursor.shown = s.cursor.full = true;
    const QImage image = s.draw();
    EXPECT_EQ(s.cell(image, 1, 0).pixel(s.glyphs->cellWidth - 1, 0), kCursor);
    EXPECT_NE(s.cell(image, 2, 0).pixel(0, 0), kCursor);
}

TEST(Grid, SelectionMatchesAndLinks)
{
    Screen s("one two one");
    s.session.selectAll();
    QImage image = s.draw();
    EXPECT_EQ(s.cell(image, 0, 0).pixel(0, 0), kSelection);
    EXPECT_EQ(s.cell(image, 3, 0).pixel(0, 0), kSelection);
    s.session.clearSelection();
    s.overlay.matches = {{0, 0, 2, false}, {0, 8, 10, true}};
    s.overlay.links = {{0, 4, 6, false}};
    image = s.draw();
    EXPECT_EQ(s.cell(image, 0, 0).pixel(0, 0), kMatch);
    EXPECT_EQ(s.cell(image, 8, 0).pixel(0, 0), kCurrent);
    EXPECT_EQ(s.cell(image, 4, 0).pixel(0, 0), kGround);
    EXPECT_EQ(image.pixel(4 * s.glyphs->cellWidth, s.glyphs->underline), kInk);
    EXPECT_NE(image.pixel(7 * s.glyphs->cellWidth, s.glyphs->underline), kInk);
    // A place that is not in the row is ignored.
    s.overlay.matches = {{0, 18, 40, false}, {9, 0, 3, false}};
    s.draw();
}

TEST(Grid, BlinkingText)
{
    Screen s("\033[5mX\033[0m\r\nY");
    std::vector<Row> rows = s.rows();
    EXPECT_TRUE(rows[0].blinks);
    EXPECT_FALSE(rows[1].blinks);
    EXPECT_EQ(rows[0].marks.size(), 1u);
    s.overlay.blinkOff = true;
    EXPECT_EQ(s.rows()[0].marks.size(), 0u);
}

TEST(Grid, TextOfTheInputMethod)
{
    Screen s("ab");
    s.cursor.x = 2;
    s.cursor.y = 0;
    s.cursor.shown = s.cursor.full = true;
    s.cursor.shape = GHOSTTY_CURSOR_STYLE_BAR;
    s.overlay.preedit = QStringLiteral("\u306B\u307B");
    const QImage image = s.draw();
    EXPECT_EQ(image.pixel(2 * s.glyphs->cellWidth, s.glyphs->underline), kInk) << "underlined";
    EXPECT_EQ(image.pixel(5 * s.glyphs->cellWidth, s.glyphs->underline), kInk) << "two cells a character";
    EXPECT_EQ(s.cell(image, 6, 0).pixel(0, 0), kCursor) << "the cursor stands after it";
}

TEST(Grid, SymbolsOfAPromptFont)
{
    // A symbol takes two cells when the next one is empty, and stays in its own cell otherwise.
    Screen s("\uF015 \uF015x");
    const QImage image = s.draw();
    if (QFontDatabase::families().filter(QStringLiteral("Nerd")).isEmpty())
        GTEST_SKIP() << "no font with these symbols";
    EXPECT_TRUE(uses(s.cell(image, 0, 0), kInk));
    const std::vector<Row> rows = s.rows();
    ASSERT_EQ(rows[0].marks.size(), 3u);
    EXPECT_GT(rows[0].marks[0].w, rows[0].marks[1].w);
    EXPECT_LE(rows[0].marks[1].w, float(s.glyphs->cellWidth + 2));
}

TEST(Grid, ReadableTextWhenAsked)
{
    const QRgb dark = qRgb(0x20, 0x20, 0x20), ground = qRgb(0x10, 0x20, 0x30);
    EXPECT_EQ(readable(dark, ground, 1), dark);
    const QRgb better = readable(dark, ground, 4.5);
    EXPECT_GT(qRed(better), 0x60);
    EXPECT_EQ(readable(qRgb(255, 255, 255), ground, 4.5), qRgb(255, 255, 255));
    const QRgb onWhite = readable(qRgb(0xF0, 0xF0, 0x20), qRgb(255, 255, 255), 4.5);
    EXPECT_LT(qGreen(onWhite), 0x90);
    Screen s("\033[38;2;20;34;50mA");
    EXPECT_LT(qRed(s.rows()[0].marks[0].color), 0x20);
    s.colors.contrast = 4.5;
    EXPECT_GT(qRed(s.rows()[0].marks[0].color), 0x60);
}

TEST(Grid, ColoursByNameReadOnEachOther)
{
    // Black on black's neighbour in the test's palette: a named pair is made readable, the same pair by number is not, nor a
    // border that continues a ground, nor a text hidden on purpose.
    Screen s("\033[30;40mA\033[31;40mB\033[38;2;16;239;255;48;2;0;255;0mC\033[0m\033[31;40m█\033[0m\033[32;43mD");
    const std::vector<Row> rows = s.rows();
    ASSERT_EQ(rows[0].marks.size(), 5u);
    EXPECT_EQ(rows[0].marks[0].color, s.ansi.at(0).rgb()) << "hidden on purpose";
    EXPECT_NE(rows[0].marks[1].color, s.ansi.at(1).rgb());
    EXPECT_EQ(rows[0].marks[2].color, qRgb(16, 239, 255)) << "the program chose these two colours itself";
    EXPECT_EQ(rows[0].marks[3].color, s.ansi.at(1).rgb());
    s.colors.namedContrast = 1;
    EXPECT_EQ(s.rows()[0].marks[1].color, s.ansi.at(1).rgb());
}

TEST(Grid, ALigatureOpensUnderTheCursor)
{
    if (!QFontDatabase::families().contains(QStringLiteral("JetBrains Mono")))
        GTEST_SKIP() << "no font with ligatures";
    FontChoice font = plain();
    font.families = {QStringLiteral("JetBrains Mono")};
    Screen s("a => b", 20, 2, font);
    const auto arrow = [&] {
        const QImage image = s.draw();
        return s.cell(image, 2, 0, 2);
    };
    const QImage joined = arrow();
    font.ligatures = false;
    Screen apart("a => b", 20, 2, font);
    const QImage image = apart.draw();
    EXPECT_NE(joined, apart.cell(image, 2, 0, 2));
    // The cursor on "=": drawn alone, as without ligatures.
    s.cursor.x = 2;
    s.cursor.y = 0;
    s.cursor.shown = s.cursor.full = true;
    EXPECT_EQ(arrow().copy(s.glyphs->cellWidth, 0, s.glyphs->cellWidth, s.glyphs->cellHeight), apart.cell(image, 3, 0));
}

TEST(Grid, AFamilyIsOneCharacter)
{
    Screen s("\U0001F469\u200D\U0001F680x");
    s.cursor.x = 0;
    s.cursor.y = 0;
    s.cursor.shown = s.cursor.full = true;
    const QImage image = s.draw();
    EXPECT_EQ(s.cell(image, 1, 0).pixel(s.glyphs->cellWidth - 1, 0), kCursor);
    EXPECT_NE(s.cell(image, 2, 0).pixel(0, 0), kCursor);
    EXPECT_TRUE(uses(s.cell(image, 2, 0), kInk)) << "the x comes after two cells";
}

TEST(Grid, EmojiKeepTheirColours)
{
    Screen s("\U0001F600 x");
    const QImage image = s.draw();
    bool coloured = false;
    for (int y = 0; y < s.glyphs->cellHeight; ++y) {
        for (int x = 0; x < 2 * s.glyphs->cellWidth; ++x) {
            const QColor c = QColor::fromRgb(image.pixel(x, y));
            coloured |= c.saturation() > 120 && c.value() > 150;
        }
    }
    if (QFontDatabase::families().filter(QStringLiteral("Emoji")).isEmpty())
        GTEST_SKIP() << "no font with colours";
    EXPECT_TRUE(coloured);
    EXPECT_FALSE(s.glyphs->colors().isNull());
}

TEST(ThemeFile, ReadsColoursAndNothingElse)
{
    const ThemeFile t = readTheme("# a theme\n"
                                  "background = #1e1e2e\r\n"
                                  "foreground=cdd6f4\n"
                                  "  cursor-color = f5e0dc  \n"
                                  "cursor-text = \"1e1e2e\"\n"
                                  "selection-background = 585b70\n"
                                  "selection-foreground = cell-foreground\n"
                                  "palette = 0=#45475a\n"
                                  "palette = 15=white\n"
                                  "palette = 256=#000000\n"
                                  "palette = nothing\n"
                                  "command = rm\n"
                                  "font-family = Other\n");
    EXPECT_EQ(t.background, QColor(0x1e, 0x1e, 0x2e));
    EXPECT_EQ(t.foreground, QColor(0xcd, 0xd6, 0xf4));
    EXPECT_EQ(t.cursor, QColor(0xf5, 0xe0, 0xdc));
    EXPECT_EQ(t.cursorText, QColor(0x1e, 0x1e, 0x2e));
    EXPECT_EQ(t.selection, QColor(0x58, 0x5b, 0x70));
    EXPECT_FALSE(t.selectionText.isValid());
    EXPECT_EQ(t.palette.keys(), (QList<int>{0, 15}));
    EXPECT_EQ(t.palette.value(15), QColor(255, 255, 255));
    EXPECT_FALSE(t.isEmpty());
    EXPECT_TRUE(readTheme("{\"json\": true}").isEmpty());
    EXPECT_TRUE(readTheme("").isEmpty());
}
