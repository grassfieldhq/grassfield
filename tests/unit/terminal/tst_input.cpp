// Keys, pointer events and addresses (docs/specs/terminal.md TM12, TM13, TM16, TM24): what a program receives for a Qt event in each of
// the modes it can ask for, and what is taken for an address in its output.
#include "input.h"
#include "links.h"
#include "print.h"

#include <gtest/gtest.h>

using namespace terminal;

namespace {

struct Engine {
    explicit Engine(const char *modes = "")
    {
        ghostty_terminal_new(nullptr, &terminal, 80, 24);
        ghostty_terminal_vt_write(terminal, reinterpret_cast<const uint8_t *>(modes), strlen(modes));
    }
    ~Engine() { ghostty_terminal_free(terminal); }
    // A key as the Wayland plugin tells it: its place on the keyboard (the kernel's code), its X symbol, and the locks.
    std::string key(int key, Qt::KeyboardModifiers m, const char *text, uint place = 0, uint symbol = 0, uint native = 0, bool press = true, bool repeat = false)
    {
        const QKeyEvent e(press ? QEvent::KeyPress : QEvent::KeyRelease, key, m, place ? place + 8 : 0, symbol, native, QString::fromUtf8(text), repeat);
        return input.key(terminal, e, press).toStdString();
    }
    std::string pointer(GhosttyMouseAction action, GhosttyMouseButton button, QPointF at, Qt::KeyboardModifiers m = {}, bool held = false)
    {
        GhosttyMouseEncoderSize size{};
        size.size = sizeof size;
        size.screen_width = 800;
        size.screen_height = 480;
        size.cell_width = 10;
        size.cell_height = 20;
        return input.pointer(terminal, action, button, m, at, held, size).toStdString();
    }
    GhosttyTerminal terminal = nullptr;
    Input input;
};

const Qt::KeyboardModifiers kCtrl = Qt::ControlModifier, kShift = Qt::ShiftModifier, kAlt = Qt::AltModifier, kSuper = Qt::MetaModifier;

} // namespace

TEST(Input, TextAsTyped)
{
    Engine e;
    EXPECT_EQ(e.key(Qt::Key_A, {}, "a", 30), "a");
    EXPECT_EQ(e.key(Qt::Key_A, kShift, "A", 30), "A");
    EXPECT_EQ(e.key(Qt::Key_Exclam, kShift, "!", 2), "!");
    EXPECT_EQ(e.key(Qt::Key_Eacute, {}, "é", 3), "é") << "a French keyboard";
    EXPECT_EQ(e.key(Qt::Key_At, Qt::GroupSwitchModifier, "@", 11), "@") << "AltGr";
    EXPECT_EQ(e.key(Qt::Key_Space, {}, " ", 57), " ");
    EXPECT_EQ(e.key(Qt::Key_A, {}, "a", 30, 0, 0, true, true), "a") << "held";
    EXPECT_EQ(e.key(Qt::Key_A, {}, "a", 30, 0, 0, false), "") << "a release says nothing by default";
    EXPECT_EQ(e.key(Qt::Key_Dead_Circumflex, {}, "", 26), "") << "a dead key waits for its letter";
    EXPECT_EQ(e.key(Qt::Key_Shift, kShift, "", 42, 0xffe1), "");
}

TEST(Input, ControlAndAlt)
{
    Engine e;
    EXPECT_EQ(e.key(Qt::Key_C, kCtrl, "\x03", 46), "\x03");
    EXPECT_EQ(e.key(Qt::Key_Space, kCtrl, "", 57), std::string(1, '\0'));
    EXPECT_EQ(e.key(Qt::Key_BracketLeft, kCtrl, "\x1b", 26), "\x1b");
    EXPECT_EQ(e.key(Qt::Key_I, kCtrl, "\t", 23), "\t") << "nothing was asked: what this key has always been";
    EXPECT_EQ(e.key(Qt::Key_M, kCtrl | kAlt, "\r", 50), "\x1b\r");
    EXPECT_EQ(e.key(Qt::Key_Backslash, kCtrl, "\x1c", 43), "\x1c");
    EXPECT_EQ(e.key(Qt::Key_B, kAlt, "b", 48), "\x1b" "b");
    EXPECT_EQ(e.key(Qt::Key_B, kAlt | kShift, "B", 48), "\x1b" "B");
    EXPECT_EQ(e.key(Qt::Key_C, kCtrl | kAlt, "\x03", 46), "\x1b\x03");
    EXPECT_EQ(e.key(Qt::Key_C, kCtrl, "\x03", 31), "\x03") << "another layout: the letter, not the place";
}

TEST(Input, KeysThatTypeNothing)
{
    Engine e;
    EXPECT_EQ(e.key(Qt::Key_Return, {}, "\r", 28, 0xff0d), "\r");
    EXPECT_EQ(e.key(Qt::Key_Tab, {}, "\t", 15, 0xff09), "\t");
    EXPECT_EQ(e.key(Qt::Key_Backtab, kShift, "", 15, 0xfe20), "\x1b[Z");
    EXPECT_EQ(e.key(Qt::Key_Backspace, {}, "\b", 14, 0xff08), "\x7f");
    EXPECT_EQ(e.key(Qt::Key_Backspace, kCtrl, "\b", 14, 0xff08), "\b");
    EXPECT_EQ(e.key(Qt::Key_Escape, {}, "\x1b", 1, 0xff1b), "\x1b");
    EXPECT_EQ(e.key(Qt::Key_Up, {}, "", 103, 0xff52), "\x1b[A");
    EXPECT_EQ(e.key(Qt::Key_Up, kCtrl, "", 103, 0xff52), "\x1b[1;5A");
    EXPECT_EQ(e.key(Qt::Key_Delete, {}, "\x7f", 111, 0xffff), "\x1b[3~");
    EXPECT_EQ(e.key(Qt::Key_F5, {}, "", 63, 0xffc2), "\x1b[15~");
    EXPECT_EQ(e.key(Qt::Key_F5, kShift, "", 63, 0xffc2), "\x1b[15;2~");
    EXPECT_EQ(e.key(Qt::Key_Home, {}, ""), "\x1b[H") << "without the native part, by Qt's name";
    EXPECT_EQ(e.key(Qt::Key_Control, kCtrl, "", 58, 0xffe3), "") << "Caps Lock made Ctrl: the key it became";
    EXPECT_EQ(Input::physicalKey(QKeyEvent(QEvent::KeyPress, Qt::Key_Control, kCtrl, 58 + 8, 0xffe3, 0)), GHOSTTY_KEY_CONTROL_LEFT);
}

TEST(Input, TheCursorKeysFollowTheProgram)
{
    Engine e("\x1b[?1h");
    EXPECT_EQ(e.key(Qt::Key_Up, {}, "", 103, 0xff52), "\x1bOA");
    EXPECT_EQ(e.input.arrow(e.terminal, GHOSTTY_KEY_ARROW_DOWN).toStdString(), "\x1bOB");
    Engine plain;
    EXPECT_EQ(plain.input.arrow(plain.terminal, GHOSTTY_KEY_ARROW_DOWN).toStdString(), "\x1b[B");
}

TEST(Input, TheKeypad)
{
    Engine e;
    const uint numLock = 0x10;
    EXPECT_EQ(e.key(Qt::Key_7, Qt::KeypadModifier, "7", 71, 0xffb7, numLock), "7");
    EXPECT_EQ(e.key(Qt::Key_Home, Qt::KeypadModifier, "", 71, 0xff95), "\x1b[H") << "Num Lock off";
    EXPECT_EQ(e.key(Qt::Key_Enter, Qt::KeypadModifier, "\r", 96, 0xff8d), "\r");
    EXPECT_EQ(e.key(Qt::Key_Plus, Qt::KeypadModifier, "+", 78, 0xffab, numLock), "+");
}

TEST(Input, KittysProtocol)
{
    Engine e("\x1b[>1u"); // disambiguate
    EXPECT_EQ(e.key(Qt::Key_A, {}, "a", 30), "a");
    EXPECT_EQ(e.key(Qt::Key_I, kCtrl, "\t", 23), "\x1b[105;5u") << "no longer a tab";
    EXPECT_EQ(e.key(Qt::Key_A, kCtrl | kShift, "\x01", 30), "\x1b[97;6u");
    EXPECT_EQ(e.key(Qt::Key_Escape, {}, "\x1b", 1, 0xff1b), "\x1b[27u");
    EXPECT_EQ(e.key(Qt::Key_D, kSuper, "d", 32), "\x1b[100;9u");
    Engine all("\x1b[>31u"); // every key, with releases, alternates and text
    EXPECT_EQ(all.key(Qt::Key_A, {}, "a", 30), "\x1b[97;;97u");
    EXPECT_EQ(all.key(Qt::Key_A, {}, "a", 30, 0, 0, false), "\x1b[97;1:3u");
    EXPECT_EQ(all.key(Qt::Key_A, {}, "a", 30, 0, 0, false, true), "") << "a held key is up once";
    EXPECT_EQ(all.key(Qt::Key_A, kShift, "A", 30), "\x1b[97:65;2;65u");
    EXPECT_EQ(all.key(Qt::Key_Shift, {}, "", 42, 0xffe1), "\x1b[57441;2u") << "its own press says it is down";
    EXPECT_EQ(all.key(Qt::Key_Shift, kShift, "", 42, 0xffe1, 0, false), "\x1b[57441;1:3u");
}

TEST(Input, SuperTypesNothing)
{
    Engine e;
    EXPECT_EQ(e.key(Qt::Key_D, kSuper, "d", 32), "") << "a shortcut that nothing took is not text";
}

TEST(Input, PointerReports)
{
    Engine none;
    EXPECT_EQ(none.pointer(GHOSTTY_MOUSE_ACTION_PRESS, GHOSTTY_MOUSE_BUTTON_LEFT, {15, 25}), "");
    Engine e("\x1b[?1002h\x1b[?1006h");
    EXPECT_EQ(e.pointer(GHOSTTY_MOUSE_ACTION_PRESS, GHOSTTY_MOUSE_BUTTON_LEFT, {15, 25}), "\x1b[<0;2;2M");
    EXPECT_EQ(e.pointer(GHOSTTY_MOUSE_ACTION_MOTION, GHOSTTY_MOUSE_BUTTON_LEFT, {17, 25}, {}, true), "") << "still in its cell";
    EXPECT_EQ(e.pointer(GHOSTTY_MOUSE_ACTION_MOTION, GHOSTTY_MOUSE_BUTTON_LEFT, {25, 25}, {}, true), "\x1b[<32;3;2M");
    EXPECT_EQ(e.pointer(GHOSTTY_MOUSE_ACTION_RELEASE, GHOSTTY_MOUSE_BUTTON_LEFT, {25, 25}), "\x1b[<0;3;2m");
    EXPECT_EQ(e.pointer(GHOSTTY_MOUSE_ACTION_PRESS, GHOSTTY_MOUSE_BUTTON_FOUR, {5, 5}), "\x1b[<64;1;1M") << "the wheel, up";
    EXPECT_EQ(e.pointer(GHOSTTY_MOUSE_ACTION_PRESS, GHOSTTY_MOUSE_BUTTON_FIVE, {5, 5}, kCtrl), "\x1b[<81;1;1M");
    EXPECT_EQ(e.pointer(GHOSTTY_MOUSE_ACTION_PRESS, GHOSTTY_MOUSE_BUTTON_SIX, {5, 5}), "\x1b[<66;1;1M") << "and to the left";
    EXPECT_EQ(e.pointer(GHOSTTY_MOUSE_ACTION_MOTION, GHOSTTY_MOUSE_BUTTON_UNKNOWN, {55, 25}), "") << "only with a button held";
    Engine any("\x1b[?1003h\x1b[?1006h");
    EXPECT_EQ(any.pointer(GHOSTTY_MOUSE_ACTION_MOTION, GHOSTTY_MOUSE_BUTTON_UNKNOWN, {55, 25}), "\x1b[<35;6;2M");
}

TEST(Links, InALine)
{
    const auto at = [](const QString &line, const QString &where) { return linkAt(line, line.indexOf(where)).address; };
    const QString line = QStringLiteral("See https://example.org/a_(b)?q=1#c, or (http://x.net/y). Mail: mailto:a@b.org!");
    EXPECT_EQ(at(line, QStringLiteral("example")), QStringLiteral("https://example.org/a_(b)?q=1#c"));
    EXPECT_EQ(at(line, QStringLiteral("x.net")), QStringLiteral("http://x.net/y"));
    EXPECT_EQ(at(line, QStringLiteral("b.org")), QStringLiteral("mailto:a@b.org"));
    EXPECT_TRUE(linkAt(line, 0).isNull());
    EXPECT_TRUE(linkAt(line, line.indexOf(QLatin1Char(',')))
                    .isNull());
    EXPECT_TRUE(linkAt(line, -1).isNull());
    EXPECT_TRUE(linkAt(line, line.size()).isNull());
    EXPECT_EQ(at(QStringLiteral("url=\"https://a.b/c\"><"), QStringLiteral("a.b")), QStringLiteral("https://a.b/c"));
    EXPECT_EQ(at(QStringLiteral("│https://a.b/c│"), QStringLiteral("a.b")), QStringLiteral("https://a.b/c"));
    EXPECT_EQ(at(QStringLiteral("https://a.b/https://c.d/e"), QStringLiteral("a.b")), QStringLiteral("https://a.b/https://c.d/e"));
    EXPECT_TRUE(linkAt(QStringLiteral("https://"), 3).isNull());
    EXPECT_TRUE(linkAt(QStringLiteral("xhttps://a.b"), 5).isNull());
    EXPECT_TRUE(linkAt(QStringLiteral("javascript:alert(1)"), 3).isNull());
}

TEST(Links, WhatMayBeDoneWithOne)
{
    EXPECT_EQ(linkUse(QStringLiteral("https://example.org/")), LinkUse::Open);
    EXPECT_EQ(linkUse(QStringLiteral("HTTP://example.org")), LinkUse::Open);
    EXPECT_EQ(linkUse(QStringLiteral("mailto:a@b.org")), LinkUse::Open);
    EXPECT_EQ(linkUse(QStringLiteral("file:///etc/passwd")), LinkUse::Show) << "shown in Files, never opened";
    for (const char *other : {"ssh://host", "javascript:alert(1)", "https://", "x-scheme:run", "vscode://file/x", "", "file:relative", "ftp://a.b", "mailto:"})
        EXPECT_EQ(linkUse(QString::fromLatin1(other)), LinkUse::Copy) << other;
}

TEST(Links, ShownAsTheyAre)
{
    // A Cyrillic letter in a Latin name, and a character that turns the text round.
    EXPECT_TRUE(linkText(QStringLiteral("https://ex\u0430mple.org/")).contains(QStringLiteral("xn--")));
    EXPECT_FALSE(linkText(QStringLiteral("https://a.b/\u202Egpj.exe")).contains(QChar(0x202E)));
    EXPECT_EQ(linkText(QStringLiteral("mailto:a@b.org")), QStringLiteral("mailto:a@b.org"));
    // Whose address it is stays in sight: no name put before the host, no host whose end is cut, no path that pushes it out.
    EXPECT_EQ(linkText(QStringLiteral("https://bank.example:443@a.b/x")), QStringLiteral("https://a.b/x"));
    const QString deep = linkText(QStringLiteral("https://bank.example.%1evil.example/%2").arg(QString(30, QLatin1Char('a')) + QStringLiteral(".") + QString(30, QLatin1Char('b')) + QLatin1Char('.'), QString(500, QLatin1Char('c'))));
    EXPECT_TRUE(deep.startsWith(QStringLiteral("https://…")) && deep.contains(QStringLiteral(".evil.example/c"))) << qPrintable(deep);
    EXPECT_LT(deep.size(), 130);
}
