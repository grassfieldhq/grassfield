// The view of a pane (docs/specs/terminal.md TM7 to TM16, TM31): what reaches the window's pixels, and what the keyboard, the pointer
// and the wheel do to the program and to the screen. The pictures are taken twice: with Qt's software renderer, then on a GPU scene
// graph (OpenGL on Mesa under Xvfb), where this binary runs again.
#include "links.h"
#include "print.h"
#include "terminalaccessible.h"
#include "terminalview.h"

#include <QClipboard>
#include <QElapsedTimer>
#include <QGuiApplication>
#include <QProcess>
#include <QQuickWindow>
#include <QSGRendererInterface>
#include <QStandardPaths>
#include <QStyleHints>

#include <gtest/gtest.h>

using namespace terminal;

namespace {

bool gpuChild()
{
    return qEnvironmentVariableIsSet("GRASSFIELD_TEST_XCB");
}

template <typename F>
bool waitFor(F ready, int ms = 5000)
{
    QElapsedTimer t;
    t.start();
    while (!ready()) {
        if (t.elapsed() > ms)
            return false;
        QCoreApplication::processEvents(QEventLoop::AllEvents | QEventLoop::WaitForMoreEvents, 10);
    }
    return true;
}

void pass(int ms)
{
    QElapsedTimer t;
    t.start();
    while (t.elapsed() < ms)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 5);
}

Session::Request request(const QList<QByteArray> &command)
{
    Session::Request r;
    r.command = command;
    r.directory = "/";
    r.environment = processEnvironment();
    return r;
}

constexpr QRgb kGround = 0xff102030, kInk = 0xffe0e0e0, kCursor = 0xff40c060;

// A window with one pane of 40 columns and 8 rows, 6 from the edges.
struct Pane {
    explicit Pane(const QList<QByteArray> &command = {"sleep", "100"}, int columns = 40, int rows = 8)
        : session(request(command))
        , view(window.contentItem())
    {
        SessionColors c;
        c.foreground = QColor::fromRgb(kInk);
        c.background = QColor::fromRgb(kGround);
        c.cursor = QColor::fromRgb(kCursor);
        for (int i = 0; i < 16; ++i)
            c.ansi << QColor(i * 16, 255 - i * 16, i % 2 * 255);
        session.setColors(c);
        FontChoice font;
        font.families = {QStringLiteral("monospace")};
        font.pixelSize = 16;
        font.lineHeight = 1.1;
        const auto glyphs = Glyphs::shared(font);
        view.setFamilies(font.families);
        view.setFontSize(font.pixelSize);
        view.setLineHeight(font.lineHeight);
        view.setPadding(6);
        view.setMotion(false);
        view.setSession(&session);
        const QSize size(columns * glyphs->cellWidth + 12, rows * glyphs->cellHeight + 12);
        view.setSize(size);
        window.resize(size);
        window.show();
        window.requestActivate();
        view.forceActiveFocus();
        waitFor([this] { return window.isExposed() && view.hasActiveFocus() && view.columns() > 0; });
        cw = glyphs->cellWidth;
        ch = glyphs->cellHeight;
    }
    void feed(const QByteArray &bytes)
    {
        session.feed(bytes);
        frame();
    }
    void frame()
    {
        QCoreApplication::processEvents();
        window.grabWindow();
        QCoreApplication::processEvents();
    }
    QImage grab() { return window.grabWindow().convertToFormat(QImage::Format_RGB32); }
    QPointF at(double column, double row) const { return QPointF(6 + column * cw, 6 + row * ch); }
    void mouse(QEvent::Type type, QPointF where, Qt::MouseButton button = Qt::LeftButton, Qt::KeyboardModifiers m = {}, quint64 time = 0)
    {
        const Qt::MouseButtons held = type == QEvent::MouseButtonRelease ? Qt::NoButton : Qt::MouseButtons(button);
        QMouseEvent e(type, where, where, where, type == QEvent::MouseMove ? Qt::NoButton : button, held, m);
        e.setTimestamp(time ? time : (clock += 1000));
        QCoreApplication::sendEvent(&window, &e);
    }
    void click(QPointF where, Qt::MouseButton button = Qt::LeftButton, Qt::KeyboardModifiers m = {}, quint64 time = 0)
    {
        mouse(QEvent::MouseButtonPress, where, button, m, time);
        mouse(QEvent::MouseButtonRelease, where, button, m, time);
    }
    void drag(QPointF from, QPointF to, Qt::KeyboardModifiers m = {})
    {
        mouse(QEvent::MouseButtonPress, from, Qt::LeftButton, m);
        mouse(QEvent::MouseMove, (from + to) / 2, Qt::LeftButton, m);
        mouse(QEvent::MouseMove, to, Qt::LeftButton, m);
        mouse(QEvent::MouseButtonRelease, to, Qt::LeftButton, m);
    }
    void hover(QPointF where, Qt::KeyboardModifiers m = {})
    {
        QHoverEvent e(QEvent::HoverMove, where, where, where, m);
        QCoreApplication::sendEvent(&view, &e);
    }
    void wheel(QPoint pixels, QPoint angle, QPointF where, Qt::KeyboardModifiers m = {}, Qt::ScrollPhase phase = Qt::NoScrollPhase)
    {
        QWheelEvent e(where, where, pixels, angle, Qt::NoButton, m, phase, false);
        QCoreApplication::sendEvent(&view, &e);
        QCoreApplication::processEvents();
    }
    void key(int key, Qt::KeyboardModifiers m = {}, const QString &text = QString(), QEvent::Type type = QEvent::KeyPress)
    {
        QKeyEvent e(type, key, m, text);
        QCoreApplication::sendEvent(&window, &e);
    }
    std::string text() const { return session.plainText().trimmed().toStdString(); }
    QString selected() const { return session.selectedText(); }

    QQuickWindow window;
    Session session;
    TerminalView view;
    int cw = 0, ch = 0;
    quint64 clock = 1000;
};

// Where two pictures differ by more than `far` in a channel.
int differences(const QImage &a, const QImage &b, int far)
{
    if (a.size() != b.size())
        return -1;
    int n = 0;
    for (int y = 0; y < a.height(); ++y) {
        for (int x = 0; x < a.width(); ++x) {
            const QRgb p = a.pixel(x, y), q = b.pixel(x, y);
            n += qAbs(qRed(p) - qRed(q)) > far || qAbs(qGreen(p) - qGreen(q)) > far || qAbs(qBlue(p) - qBlue(q)) > far;
        }
    }
    return n;
}

// The same screen, painted by the processor from the same rows.
QImage reference(Pane &pane)
{
    FontChoice font;
    font.families = {QStringLiteral("monospace")};
    font.pixelSize = 16;
    font.lineHeight = 1.1;
    const auto glyphs = Glyphs::shared(font);
    Session::Frame frame(&pane.session);
    frame.ready();
    GhosttyRenderStateCursor c = GHOSTTY_INIT_SIZED(GhosttyRenderStateCursor);
    ghostty_render_state_get(frame.state(), GHOSTTY_RENDER_STATE_DATA_CURSOR, &c);
    GridColors colors;
    colors.cursor = kCursor;
    colors.cursorText = 0xff000000;
    colors.selection = QColor(Qt::gray).rgb();
    GridCursor cursor;
    cursor.shown = c.visible && c.viewport_has_value;
    cursor.full = true;
    cursor.x = c.viewport_x;
    cursor.y = c.viewport_y;
    cursor.shape = c.visual_style;
    std::vector<Row> rows;
    GridBuilder builder;
    builder.begin(frame.state(), glyphs, colors, cursor, {});
    while (builder.nextRow()) {
        rows.emplace_back();
        builder.build(&rows.back());
    }
    QImage grid(pane.view.columns() * glyphs->cellWidth, pane.view.rows() * glyphs->cellHeight, QImage::Format_ARGB32_Premultiplied);
    grid.fill(kGround);
    composeGrid(&grid, rows, 0, *glyphs);
    QImage out(pane.window.size(), QImage::Format_RGB32);
    out.fill(kGround);
    for (int y = 0; y < grid.height(); ++y) {
        for (int x = 0; x < grid.width(); ++x)
            out.setPixel(x + 6, y + 6, grid.pixel(x, y) | 0xff000000);
    }
    return out;
}

} // namespace

TEST(View, DrawsTheScreen)
{
    Pane pane;
    ASSERT_EQ(pane.window.rendererInterface()->graphicsApi(), gpuChild() ? QSGRendererInterface::OpenGL : QSGRendererInterface::Software);
    pane.feed("Plain \x1b[1mbold\x1b[0m \x1b[3mitalic\x1b[0m \x1b[31;44m named \x1b[0m\r\n"
              "\x1b[38;2;10;200;100mtrue\x1b[0m \x1b[4:3mcurly\x1b[0m \x1b[9mstruck\x1b[0m \x1b[2mfaint\x1b[0m\r\n"
              "\u250C\u2500\u2500\u2510 \u2588\u2593 \u28FF -> != \u65E5\u672C e\u0301 \U0001F600\r\n");
    const QImage seen = pane.grab(), wanted = reference(pane);
    ASSERT_EQ(seen.size(), wanted.size());
    EXPECT_LE(differences(seen, wanted, 2), 0);
    EXPECT_GT(differences(seen, QImage(seen.size(), QImage::Format_RGB32), 3), 1000);
    // And again after a change, a scroll and a clear: the rows that did not change are still there.
    pane.feed("\x1b[2;1Hsecond line\r\n");
    EXPECT_LE(differences(pane.grab(), reference(pane), 2), 0);
    pane.feed("\x1b[8;1H\n\n\nthree lines higher");
    EXPECT_LE(differences(pane.grab(), reference(pane), 2), 0);
    pane.feed("\x1b[2J\x1b[Hempty");
    EXPECT_LE(differences(pane.grab(), reference(pane), 2), 0);
}

TEST(View, TheCursorIsHollowWithoutTheKeyboard)
{
    Pane pane;
    pane.feed("\x1b[2 q\x1b[?25h"); // a steady block at the first cell
    const QPoint middle = pane.at(0.5, 0.5).toPoint();
    EXPECT_EQ(pane.grab().pixel(middle), kCursor);
    pane.view.setFocus(false);
    pane.frame();
    const QImage hollow = pane.grab();
    EXPECT_EQ(hollow.pixel(middle), kGround);
    EXPECT_EQ(hollow.pixel(pane.at(0, 0.5).toPoint()), kCursor);
}

TEST(View, StartsOnWholePixels)
{
    Pane pane;
    pane.feed("\u2588\u2588\u2588"); // three full cells
    pane.view.setPosition(QPointF(0.3, 0.4));
    pane.frame();
    const QImage image = pane.grab();
    for (int x = 6; x < 6 + pane.cw * 2; ++x)
        ASSERT_EQ(image.pixel(x, 6), kInk) << x;
    EXPECT_EQ(image.pixel(5, 6), kGround);
}

TEST(View, SizesTheProgram)
{
    Pane pane({"sh", "-c", "stty size; exec cat"});
    ASSERT_TRUE(waitFor([&] { return pane.text() == "8 40"; })) << pane.text();
    pane.view.setSize(QSizeF(20 * pane.cw + 12, 5 * pane.ch + 12 + 3)); // the pixels left over stay at the bottom
    pane.frame();
    EXPECT_EQ(pane.view.columns(), 20);
    EXPECT_EQ(pane.view.rows(), 5);
    EXPECT_EQ(pane.session.columns(), 20);
    pane.view.setSize(QSizeF()); // a pane that is not laid out keeps its program's size
    pane.frame();
    EXPECT_EQ(pane.session.columns(), 20);
}

TEST(View, KeysReachTheProgram)
{
    Pane pane({"cat"});
    ASSERT_TRUE(waitFor([&] { return pane.session.running(); }));
    pane.key(Qt::Key_H, Qt::ShiftModifier, QStringLiteral("H"));
    pane.key(Qt::Key_I, {}, QStringLiteral("i"));
    pane.key(Qt::Key_Up); // the terminal's own echo shows it
    EXPECT_TRUE(waitFor([&] { return pane.text() == "Hi^[[A"; })) << pane.text();
    QInputMethodEvent typed;
    typed.setCommitString(QStringLiteral("\u6F22"));
    QCoreApplication::sendEvent(&pane.view, &typed);
    EXPECT_TRUE(waitFor([&] { return pane.text() == "Hi^[[A\u6F22"; })) << pane.text();
}

TEST(View, TypingEndsTheSelectionAndGoesDown)
{
    Pane pane({"cat"});
    for (int i = 0; i < 30; ++i)
        pane.session.feed("line " + QByteArray::number(i) + "\r\n");
    pane.frame();
    EXPECT_TRUE(pane.view.following());
    pane.view.scrollToTop();
    pane.frame();
    EXPECT_FALSE(pane.view.following());
    EXPECT_DOUBLE_EQ(pane.view.scrollPosition(), 0);
    pane.drag(pane.at(0, 0), pane.at(4, 0));
    EXPECT_TRUE(pane.session.hasSelection());
    pane.key(Qt::Key_Control, {}); // a modifier alone changes nothing
    pane.frame();
    EXPECT_TRUE(pane.session.hasSelection());
    EXPECT_FALSE(pane.view.following());
    pane.key(Qt::Key_A, {}, QStringLiteral("a"));
    pane.frame();
    EXPECT_FALSE(pane.session.hasSelection());
    EXPECT_TRUE(pane.view.following());
}

TEST(View, SelectsWithThePointer)
{
    Pane pane;
    pane.feed("alpha beta-gamma\r\nsecond line\r\nthird");
    pane.drag(pane.at(0.1, 0.5), pane.at(4.9, 0.5));
    EXPECT_EQ(pane.selected(), QStringLiteral("alpha"));
    pane.drag(pane.at(6.1, 0.5), pane.at(5.9, 1.5));
    EXPECT_EQ(pane.selected(), QStringLiteral("beta-gamma\nsecond"));
    pane.click(pane.at(1, 2.5)); // a click elsewhere ends it
    EXPECT_FALSE(pane.session.hasSelection());
    pane.drag(pane.at(1.1, 0.5), pane.at(3.9, 1.5), Qt::AltModifier); // a rectangle
    EXPECT_EQ(pane.selected(), QStringLiteral("lph\neco"));

    const int apart = QGuiApplication::styleHints()->mouseDoubleClickInterval() / 4;
    pane.click(pane.at(1.5, 0.5), Qt::LeftButton, {}, 100000);
    pane.click(pane.at(1.5, 0.5), Qt::LeftButton, {}, 100000 + quint64(apart));
    EXPECT_EQ(pane.selected(), QStringLiteral("alpha")) << "the word";
    pane.click(pane.at(1.5, 0.5), Qt::LeftButton, {}, 100000 + quint64(2 * apart));
    EXPECT_EQ(pane.selected(), QStringLiteral("alpha beta-gamma")) << "the line";

    pane.drag(pane.at(0.1, 0.5), pane.at(1.9, 0.5));
    EXPECT_EQ(pane.selected(), QStringLiteral("al"));
    pane.click(pane.at(9.9, 0.5), Qt::LeftButton, Qt::ShiftModifier);
    EXPECT_EQ(pane.selected(), QStringLiteral("alpha beta")) << "Shift moves its end";
    pane.key(Qt::Key_Left, Qt::ShiftModifier);
    EXPECT_EQ(pane.selected(), QStringLiteral("alpha bet")) << "and so do Shift and the arrows";
    pane.key(Qt::Key_Down, Qt::ShiftModifier);
    EXPECT_EQ(pane.selected(), QStringLiteral("alpha beta-gamma\nsecond li"));
}

TEST(View, ADragScrollsAtTheEdge)
{
    Pane pane;
    for (int i = 0; i < 60; ++i)
        pane.session.feed("line " + QByteArray::number(i) + "\r\n");
    pane.frame();
    pane.mouse(QEvent::MouseButtonPress, pane.at(5.1, 6.5));
    pane.mouse(QEvent::MouseMove, QPointF(40, -20));
    EXPECT_TRUE(waitFor([&] { return pane.view.scrollPosition() == 0; }));
    pane.mouse(QEvent::MouseButtonRelease, QPointF(40, -20));
    EXPECT_TRUE(pane.selected().contains(QStringLiteral("line 30"))) << pane.selected().size();
    pane.frame();
    const double stays = pane.view.scrollPosition();
    pass(60);
    EXPECT_DOUBLE_EQ(pane.view.scrollPosition(), stays);
}

TEST(View, ReportsThePointerToProgramsThatAsk)
{
    Pane pane({"cat"});
    pane.feed("\x1b[?1003h\x1b[?1006h");
    int menus = 0;
    QObject::connect(&pane.view, &TerminalView::menuAsked, [&] { ++menus; });
    pane.click(pane.at(2.5, 1.5), Qt::RightButton);
    pane.hover(pane.at(4.5, 1.5));
    EXPECT_TRUE(waitFor([&] { return pane.text() == "^[[<2;3;2M^[[<2;3;2m^[[<35;5;2M"; })) << pane.text();
    EXPECT_EQ(menus, 0);
    pane.click(pane.at(2.5, 1.5), Qt::RightButton, Qt::ShiftModifier); // Shift takes it back
    EXPECT_EQ(menus, 1);
    pane.wheel({}, {0, 120}, pane.at(0.5, 0.5));
    pane.wheel({}, {0, 60}, pane.at(0.5, 0.5));
    pane.wheel({}, {0, 60}, pane.at(0.5, 0.5));
    EXPECT_TRUE(waitFor([&] { return QString::fromStdString(pane.text()).count(QStringLiteral("^[[<64;1;1M")) == 2; })) << pane.text();
}

TEST(View, TheWheelMovesTheHistory)
{
    Pane pane;
    for (int i = 0; i < 100; ++i)
        pane.session.feed("line " + QByteArray::number(i) + "\r\n");
    pane.frame();
    const double rows = 101, bottom = pane.view.scrollPosition();
    EXPECT_NEAR(bottom, (rows - 8) / rows, 1e-9);
    pane.wheel({}, {0, 120}, pane.at(1, 1));
    pane.frame();
    EXPECT_NEAR(pane.view.scrollPosition(), (rows - 8 - 3) / rows, 1e-9) << "three lines a notch";
    pane.wheel({0, pane.ch / 2}, {0, 30}, pane.at(1, 1), {}, Qt::ScrollUpdate); // two fingers: half a row
    pane.frame();
    EXPECT_NEAR(pane.view.scrollPosition(), (rows - 8 - 3 - double(pane.ch / 2) / pane.ch) / rows, 1e-9);
    // Half of the row above shows at the top, half of the last one at the bottom, and nothing beyond the grid.
    const QImage between = pane.grab();
    for (int x = 0; x < between.width(); ++x) {
        ASSERT_EQ(between.pixel(x, 3), kGround) << x;
        ASSERT_EQ(between.pixel(x, between.height() - 3), kGround) << x;
    }
    EXPECT_TRUE(waitFor([&] { // at rest it stands on a row again
        pane.frame();
        const double row = pane.view.scrollPosition() * rows;
        return qAbs(row - qRound(row)) < 1e-6;
    }));
    pane.wheel({}, {0, -1200}, pane.at(1, 1));
    pane.frame();
    EXPECT_TRUE(pane.view.following());
    pane.view.scrollTo(0.5);
    pane.frame();
    EXPECT_NEAR(pane.view.scrollPosition(), 0.5, 0.01);
}

TEST(View, TheWheelIsArrowsInAFullScreenProgram)
{
    Pane pane({"cat"});
    pane.feed("\x1b[?1049h\x1b[?1007h");
    pane.wheel({}, {0, 120}, pane.at(1, 1));
    EXPECT_TRUE(waitFor([&] { return pane.text() == "^[[A^[[A^[[A"; })) << pane.text();
}

TEST(View, LinksShowAndOpenWithCtrl)
{
    Pane pane;
    pane.feed("see https://example.org/a-long/path/that/goes/on/and/on?x=1 there\r\n"
              "\x1b]8;;https://hidden.example/\x1b\\the text\x1b]8;;\x1b\\ end");
    QStringList opened;
    QObject::connect(&pane.view, &TerminalView::linkActivated, [&](const QString &address) { opened << address; });
    pane.hover(pane.at(6, 0.5));
    EXPECT_EQ(pane.view.link(), QString());
    pane.click(pane.at(6, 0.5));
    EXPECT_EQ(opened.size(), 0) << "not without Ctrl";
    const QImage before = pane.grab();
    pane.hover(pane.at(6, 0.5), Qt::ControlModifier);
    EXPECT_EQ(pane.view.link(), QStringLiteral("https://example.org/a-long/path/that/goes/on/and/on?x=1")) << "whole, over two rows";
    EXPECT_EQ(pane.view.cursor().shape(), Qt::PointingHandCursor);
    pane.frame();
    EXPECT_GT(differences(before, pane.grab(), 8), 30 * pane.cw) << "underlined";
    pane.click(pane.at(3, 1.5), Qt::LeftButton, Qt::ControlModifier); // on its second row
    ASSERT_EQ(opened.size(), 1);
    EXPECT_EQ(opened.at(0), QStringLiteral("https://example.org/a-long/path/that/goes/on/and/on?x=1"));
    pane.hover(pane.at(2, 2.5), Qt::ControlModifier);
    EXPECT_EQ(pane.view.link(), QStringLiteral("https://hidden.example/")) << "the address, not the text";
    EXPECT_EQ(pane.view.linkAt(pane.at(2, 2.5).x(), pane.at(2, 2.5).y()), QStringLiteral("https://hidden.example/"));
    pane.hover(pane.at(10, 2.5), Qt::ControlModifier);
    EXPECT_EQ(pane.view.link(), QString());
    EXPECT_EQ(pane.view.cursor().shape(), Qt::IBeamCursor);
    // The key pressed over an address, without a move.
    pane.hover(pane.at(6, 0.5));
    pane.key(Qt::Key_Control);
    EXPECT_FALSE(pane.view.link().isEmpty());
    pane.key(Qt::Key_Control, Qt::ControlModifier, {}, QEvent::KeyRelease);
    EXPECT_TRUE(pane.view.link().isEmpty());
}

TEST(View, ImagesOfTheKittyProtocol)
{
    Pane pane;
    const QByteArray pixel("\xff\x20\x10\xff", 4);
    pane.feed("\x1b[2;3H\x1b_Ga=T,f=32,s=2,v=2,c=4,r=2,C=1;" + pixel.repeated(4).toBase64() + "\x1b\\");
    pane.frame();
    const QImage image = pane.grab();
    EXPECT_EQ(image.pixel(pane.at(4, 2).toPoint()), qRgb(0xff, 0x20, 0x10)) << "four cells by two, from the third cell of the second row";
    EXPECT_EQ(image.pixel(pane.at(1.5, 2).toPoint()), kGround);
    EXPECT_EQ(image.pixel(pane.at(6.5, 2).toPoint()), kGround);
    pane.feed("\x1b_Ga=d\x1b\\");
    EXPECT_EQ(pane.grab().pixel(pane.at(4, 2).toPoint()), kGround) << "taken away";
}

TEST(View, AHiddenPaneChangesWindowWithoutItsOldGlyphs)
{
    Pane pane;
    pane.feed("some text of its own");
    pane.view.setVisible(false);
    pane.view.setFontSize(23); // another atlas, with nothing in it yet
    QCoreApplication::processEvents();
    pane.frame();
    QQuickWindow other;
    other.resize(pane.window.size());
    other.show();
    ASSERT_TRUE(waitFor([&] { return other.isExposed(); })); // a window that is not shown yet is drawn another way
    pane.view.setParentItem(other.contentItem());
    other.grabWindow();
    pane.view.setVisible(true);
    QCoreApplication::processEvents();
    const QImage shown = other.grabWindow().convertToFormat(QImage::Format_RGB32);
    int ink = 0;
    for (int y = 0; y < shown.height(); ++y) {
        for (int x = 0; x < shown.width(); ++x)
            ink += shown.pixel(x, y) == kInk;
    }
    EXPECT_GT(ink, 0);
    pane.view.setParentItem(pane.window.contentItem());
}

TEST(View, AnEndedPaneClosesWithAKey)
{
    Pane pane({"sh", "-c", "echo gone; exit 3"});
    ASSERT_TRUE(waitFor([&] { return pane.session.lingers(); }));
    int closes = 0;
    QObject::connect(&pane.view, &TerminalView::closeAsked, [&] { ++closes; });
    pane.key(Qt::Key_Shift);
    EXPECT_EQ(closes, 0);
    pane.key(Qt::Key_Return, {}, QStringLiteral("\r"));
    EXPECT_EQ(closes, 1);
}

TEST(View, AShortcutsReleaseIsNotTheProgramsKey)
{
    Pane pane({"cat"});
    pane.feed("\x1b[>31u"); // the program asked for releases too
    pane.key(Qt::Key_T, Qt::ControlModifier, {}, QEvent::KeyRelease);
    pane.key(Qt::Key_A, {}, QStringLiteral("a"));
    pane.key(Qt::Key_A, {}, {}, QEvent::KeyRelease);
    EXPECT_TRUE(waitFor([&] { return pane.text() == "^[[97;;97u^[[97;1:3u"; })) << pane.text();
}

TEST(View, AWindowChangeKeepsThePicture)
{
    Pane pane;
    const QByteArray pixel("\x10\xe0\x20\xff", 4);
    pane.feed("moved\x1b_Ga=T,f=32,s=1,v=1,c=2,r=1,C=1;" + pixel.toBase64() + "\x1b\\");
    const QImage before = pane.grab();
    QQuickWindow other;
    other.resize(pane.window.size());
    other.show();
    pane.view.setParentItem(other.contentItem());
    pane.view.forceActiveFocus();
    other.requestActivate();
    waitFor([&] { return other.isExposed() && pane.view.hasActiveFocus(); });
    for (int i = 0; i < 3; ++i) {
        QCoreApplication::processEvents();
        other.grabWindow();
    }
    EXPECT_LE(differences(before, other.grabWindow().convertToFormat(QImage::Format_RGB32), 3), 0);
    pane.view.setParentItem(pane.window.contentItem());
}

TEST(View, OnAGpuSceneGraphUnderXvfb)
{
    if (gpuChild())
        GTEST_SKIP() << "this is the GPU run";
    const QString xvfb = QStandardPaths::findExecutable(QStringLiteral("xvfb-run"));
    if (xvfb.isEmpty())
        GTEST_SKIP() << "xvfb-run is not installed: the GPU comparison needs Xvfb and Mesa";
    QProcess p;
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("GRASSFIELD_TEST_XCB"), QStringLiteral("1"));
    env.insert(QStringLiteral("QSG_RHI_BACKEND"), QStringLiteral("opengl"));
    env.insert(QStringLiteral("LIBGL_ALWAYS_SOFTWARE"), QStringLiteral("1"));
    p.setProcessEnvironment(env);
    p.setProcessChannelMode(QProcess::MergedChannels);
    p.start(xvfb, {QStringLiteral("-a"), QStringLiteral("-s"), QStringLiteral("-screen 0 1024x768x24"), QCoreApplication::applicationFilePath(),
                   QStringLiteral("--gtest_filter=View.DrawsTheScreen:View.TheCursor*:View.StartsOnWholePixels:View.TheWheelMovesTheHistory:View.ImagesOfTheKittyProtocol:View.AWindowChange*:View.AHiddenPane*")});
    ASSERT_TRUE(p.waitForFinished(120000));
    const QString out = QString::fromUtf8(p.readAll());
    EXPECT_EQ(p.exitCode(), 0) << out.toStdString();
    EXPECT_TRUE(out.contains(QStringLiteral("[  PASSED  ] 7 tests"))) << out.toStdString();
}

TEST(Speech, WhatChangedOnTheScreen)
{
    const auto told = [](const char *before, const char *now) {
        std::string out;
        for (const TextChange &c : textChanges(QString::fromUtf8(before), QString::fromUtf8(now)))
            out += std::to_string(c.at) + "-" + c.removed.toStdString() + "+" + c.inserted.toStdString() + ";";
        return out;
    };
    EXPECT_EQ(told("a\nb", "a\nb"), "");
    EXPECT_EQ(told("$ l", "$ ls"), "3-+s;");
    EXPECT_EQ(told("$ ls", "$ ls\nfile\n$ "), "4-+\nfile\n$ ;");
    EXPECT_EQ(told("one\ntwo\nthree", "two\nthree\nfour"), "0-one\n+;9-+\nfour;") << "a scroll: a line left, a line came";
    EXPECT_EQ(told("menu\n> a\n  b", "menu\n  a\n> b"), "5-> a\n +  a\n>;") << "one stretch";
    EXPECT_EQ(told("", "hello"), "0-+hello;");
    EXPECT_EQ(told("hello", ""), "0-hello+;");
}

TEST(Speech, APaneIsATerminalWithItsText)
{
    TerminalView::registerType();
    Pane pane;
    pane.feed("first\r\nsecond");
    QAccessibleInterface *a = QAccessible::queryAccessibleInterface(&pane.view);
    ASSERT_NE(a, nullptr);
    EXPECT_EQ(a->role(), QAccessible::Terminal);
    EXPECT_TRUE(a->state().focused);
    ASSERT_NE(a->textInterface(), nullptr);
    int caret = 0;
    EXPECT_EQ(pane.session.screenText(&caret), QStringLiteral("first\nsecond"));
    EXPECT_EQ(caret, 12);
    pane.feed("\x1b[1;3H");
    pane.session.screenText(&caret);
    EXPECT_EQ(caret, 2);
    pane.feed("\x1b[2J\x1b[H\u65E5\u672C x");
    pane.session.screenText(&caret);
    EXPECT_EQ(caret, 4) << "characters, not cells";
}
