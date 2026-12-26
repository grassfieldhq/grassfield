// Unit tests of lot C6's pure parts (bridges/connect): what another device types turned into this computer's keys, a phone's contacts, its
// folders, and the numbers that can be written to. The service with them is in tst_connect.cpp; the real engine and the real portal in
// tests/integration/connect_input.sh.

#include "Folders.h"
#include "People.h"
#include "Texts.h"
#include "Typist.h"

#include <gtest/gtest.h>

#include <linux/input-event-codes.h>
#include <xkbcommon/xkbcommon.h>

#include <memory>

using namespace gf::connect;

namespace {
    struct Free {
        void operator()(xkb_context* p) const { xkb_context_unref(p); }
        void operator()(xkb_keymap* p) const { xkb_keymap_unref(p); }
        void operator()(xkb_state* p) const { xkb_state_unref(p); }
        void operator()(char* p) const { free(p); }
    };

    QByteArray layout(const char* name) {
        const std::unique_ptr<xkb_context, Free> context(xkb_context_new(XKB_CONTEXT_NO_FLAGS));
        const xkb_rule_names                     names{"evdev", "pc105", name, "", ""};
        const std::unique_ptr<xkb_keymap, Free>  keymap(xkb_keymap_new_from_names(context.get(), &names, XKB_KEYMAP_COMPILE_NO_FLAGS));
        const std::unique_ptr<char, Free>        text(keymap ? xkb_keymap_get_as_string(keymap.get(), XKB_KEYMAP_FORMAT_TEXT_V1) : nullptr);
        return QByteArray(text.get());
    }

    // What an app would read from the two keyboards: the characters, and "<Ctrl+C>" for a shortcut.
    class App : public KeySink {
      public:
        void keymap(Board board, const QByteArray& text) override {
            Side& side = m_sides[int(board)];
            side.state.reset();
            side.map.reset(xkb_keymap_new_from_string(m_context.get(), text.constData(), XKB_KEYMAP_FORMAT_TEXT_V1, XKB_KEYMAP_COMPILE_NO_FLAGS));
            ASSERT_TRUE(side.map) << text.toStdString();
            side.state.reset(xkb_state_new(side.map.get()));
            ++keymaps;
        }
        void modifiers(Board board, uint32_t depressed, uint32_t group) override { xkb_state_update_mask(m_sides[int(board)].state.get(), depressed, 0, 0, 0, 0, group); }
        void key(Board board, uint32_t code, bool down) override {
            (down ? held : released).append(int(code));
            if (!down)
                return;
            EXPECT_LT(code, 128u); // an X11 program sees it, and no app takes it for a key of its own
            char name[64] = {};
            const xkb_keysym_t sym = xkb_state_key_get_one_sym(m_sides[int(board)].state.get(), code + 8);
            xkb_keysym_get_name(sym, name, sizeof(name));
            QString mods;
            for (const auto& [mod, label] : {std::pair(XKB_MOD_NAME_CTRL, "Ctrl+"), std::pair(XKB_MOD_NAME_ALT, "Alt+"), std::pair(XKB_MOD_NAME_LOGO, "Super+")}) {
                if (xkb_state_mod_name_is_active(m_sides[int(board)].state.get(), mod, XKB_STATE_MODS_EFFECTIVE) > 0)
                    mods += QLatin1String(label);
            }
            const char32_t c = xkb_keysym_to_utf32(sym);
            if (!mods.isEmpty() || c < 0x20)
                typed += QLatin1Char('<') + mods + QLatin1String(name) + QLatin1Char('>');
            else
                typed += QString::fromUcs4(&c, 1);
        }
        QString take() { return std::exchange(typed, QString()); }

        QString    typed;
        QList<int> held, released;
        int        keymaps = 0;

      private:
        struct Side {
            std::unique_ptr<xkb_keymap, Free> map;
            std::unique_ptr<xkb_state, Free>  state;
        };
        std::unique_ptr<xkb_context, Free> m_context{xkb_context_new(XKB_CONTEXT_NO_FLAGS)};
        Side                               m_sides[2];
    };

    // As the engine does it: the first key of the keymap it was given that has the character, pressed and let go.
    uint32_t engineKey(char32_t character) {
        for (uint32_t code = 0; code < KEY_CNT; ++code) {
            if (characterOf(code) == character)
                return code;
        }
        return 0;
    }
    void presses(Typist& typist, char32_t character, std::initializer_list<uint32_t> with = {}) {
        for (const uint32_t mod : with)
            typist.key(mod, true);
        const uint32_t code = engineKey(character);
        ASSERT_NE(code, 0u) << uint32_t(character);
        typist.key(code, true);
        typist.key(code, false);
        for (const uint32_t mod : with)
            typist.key(mod, false);
    }

    TEST(Typist, TheEnginesKeyboardFitsWhatItMaySend) {
        const std::unique_ptr<xkb_context, Free> context(xkb_context_new(XKB_CONTEXT_NO_FLAGS));
        const std::unique_ptr<xkb_keymap, Free>  keymap(xkb_keymap_new_from_string(context.get(), enginesKeymap().constData(), XKB_KEYMAP_FORMAT_TEXT_V1, XKB_KEYMAP_COMPILE_NO_FLAGS));
        ASSERT_TRUE(keymap);
        // It looks below the last key only, and libeis ends the connection of a key past KEY_CNT.
        EXPECT_LT(xkb_keymap_max_keycode(keymap.get()), uint32_t(KEY_CNT) + 8);
        for (const char32_t c : {U'a', U'Z', U'1', U'é', U'€', U'ж', U'ש'}) {
            const uint32_t      code = engineKey(c);
            const xkb_keysym_t* syms = nullptr;
            ASSERT_EQ(xkb_keymap_key_get_syms_by_level(keymap.get(), code + 8, 0, 0, &syms), 1);
            EXPECT_EQ(xkb_keysym_to_utf32(syms[0]), uint32_t(c));
            EXPECT_LT(code + 8, xkb_keymap_max_keycode(keymap.get()));
        }
        EXPECT_FALSE(characterOf(KEY_LEFTMETA));
        EXPECT_FALSE(characterOf(KEY_CNT));
    }

    TEST(Typist, WhatIsTypedThereComesOutHereWhateverTheLayouts) {
        for (const char* name : {"us", "fr", "de", "ru"}) {
            App    app;
            Typist typist(app);
            ASSERT_TRUE(typist.setLayout(layout(name))) << name;
            const QString said = QStringLiteral("Hello, 100 % «é» ça œ € № 日本 😀 Привет @{}[]~^`\\|");
            typist.text(said);
            EXPECT_EQ(app.take(), said) << name;
            presses(typist, U'A', {KEY_LEFTSHIFT});
            presses(typist, U'1', {KEY_LEFTSHIFT});
            presses(typist, U'!', {KEY_LEFTSHIFT});
            EXPECT_EQ(app.take().remove(QStringLiteral("<Shift_L>")), QStringLiteral("A1!")) << name;
            typist.text(QStringLiteral("a\tb\n"));
            EXPECT_EQ(app.take(), QStringLiteral("a<Tab>b<Return>")) << name;
        }
    }

    // The second keyboard is made again when it is full: with everything that is about to be typed, what it had already too.
    TEST(Typist, NothingIsLostWhenTheSecondKeyboardIsFull) {
        App    app;
        Typist typist(app);
        ASSERT_TRUE(typist.setLayout(layout("us")));
        QString first, second;
        for (char16_t c = 0x3041; c < 0x3041 + 40; ++c)
            first += QChar(c);
        second = first.right(8);
        for (char16_t c = 0x30a1; c < 0x30a1 + 20; ++c)
            second += QChar(c);
        typist.text(first);
        EXPECT_EQ(app.take(), first);
        typist.text(second);
        EXPECT_EQ(app.take(), second);
        // One after the other, as keys come.
        for (int round = 0; round < 3; ++round) {
            for (const QChar c : first + second)
                typist.text(QString(c));
            EXPECT_EQ(app.take(), first + second);
        }
    }

    TEST(Typist, AShortcutIsTheKeyWithWhatIsHeld) {
        App    app;
        Typist typist(app);
        ASSERT_TRUE(typist.setLayout(layout("fr")));
        presses(typist, U'c', {KEY_LEFTCTRL});
        // Without Shift, which nobody pressed: "1" needs it on this keyboard.
        presses(typist, U'1', {KEY_LEFTMETA});
        EXPECT_EQ(app.take(), QStringLiteral("<Control_L><Ctrl+c><Super_L><Super+ampersand>"));
        EXPECT_EQ(app.held.size(), app.released.size());
        // A character that this keyboard has not is no shortcut.
        presses(typist, U'ж', {KEY_LEFTCTRL});
        EXPECT_EQ(app.take(), QStringLiteral("<Control_L>"));
    }

    TEST(Typist, NothingStaysPressed) {
        App    app;
        Typist typist(app);
        typist.key(KEY_LEFTCTRL, true); // no layout yet: nothing
        EXPECT_TRUE(app.held.isEmpty());
        ASSERT_TRUE(typist.setLayout(layout("us")));
        const int before = app.keymaps;
        EXPECT_TRUE(typist.setLayout(layout("us"))); // the compositor says it again
        EXPECT_EQ(app.keymaps, before);
        EXPECT_FALSE(typist.setLayout(enginesKeymap())); // one of ours, come back
        EXPECT_FALSE(typist.setLayout("no keymap"));
        typist.key(KEY_LEFTCTRL, true);
        typist.key(KEY_LEFT, true);
        typist.key(KEY_LEFT, true);
        typist.releaseAll();
        EXPECT_EQ(app.held.size(), 2);
        EXPECT_EQ(QSet<int>(app.released.cbegin(), app.released.cend()), (QSet<int>{KEY_LEFTCTRL, KEY_LEFT}));
        app.take();
        typist.text(QStringLiteral("c"));
        EXPECT_EQ(app.take(), QStringLiteral("c"));
    }

    TEST(People, ReadsACard) {
        const Person plain = personOf("BEGIN:VCARD\r\nVERSION:3.0\r\nN:Mensah;Kofi;;;\r\nFN:Kofi \r\n Mensah\r\nitem1.TEL;TYPE=CELL:+237 699 12 34 56\r\nTEL;TYPE=HOME:tel:+33-1-02\r\nPHOTO;ENCODING=b:QUJD\r\n REVG\r\nEND:VCARD\r\n");
        EXPECT_EQ(plain.name, QStringLiteral("Kofi Mensah"));
        EXPECT_EQ(plain.numbers, (QStringList{QStringLiteral("+237 699 12 34 56"), QStringLiteral("+33-1-02")}));
        // Android writes 2.1.
        const Person old = personOf("BEGIN:VCARD\nVERSION:2.1\nN;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:=C3=89=\nlise;;;;\nTEL;CELL:112\nEND:VCARD\n");
        EXPECT_EQ(old.name, QStringLiteral("Élise"));
        EXPECT_EQ(personOf("FN:a\\, b\u202E\nTEL:1").name, QStringLiteral("a, b"));
        EXPECT_TRUE(personOf("").name.isEmpty());
    }

    TEST(Texts, ANumberThatCanBeWrittenTo) {
        EXPECT_EQ(writable(QStringLiteral("+237 (6) 99-12.34/56")), QStringLiteral("+237699123456"));
        EXPECT_EQ(writable(QStringLiteral("36 00")), QStringLiteral("3600"));
        for (const char* bad : {"", "Bank", "1", "12+3", "0123456789012345678901", "12;3"})
            EXPECT_EQ(writable(QLatin1String(bad)), QString()) << bad;
        EXPECT_FALSE(textOf(QVariant()));
        EXPECT_FALSE(textOf(QStringLiteral("a message")));
    }

    TEST(Folders, OnlyWhatIsInsideTheMount) {
        const QString mount = QStringLiteral("/run/user/1000/abc");
        const auto    all   = Folders::foldersOf({{mount, QStringLiteral("All files")}, {mount + QStringLiteral("/DCIM/Camera"), QStringLiteral("Camera")}, {mount + QStringLiteral("/../x"), QStringLiteral("no")},
                                                  {mount + QStringLiteral("d"), QStringLiteral("no")}}, mount);
        ASSERT_EQ(all.size(), 2);
        EXPECT_EQ(all.first().path, mount);
        EXPECT_EQ(Folders::foldersOf({}, mount).first().path, mount);
        const QByteArray table = "36 35 98:0 / /mnt rw - ext4 /dev/sda rw\n40 35 0:60 / /run/user/1000/abc rw,nosuid shared:3 - fuse.sshfs u@h:/ rw\n";
        EXPECT_TRUE(Folders::mountedAt(table, mount));
        EXPECT_FALSE(Folders::mountedAt(table, QStringLiteral("/mnt")));
        EXPECT_FALSE(Folders::mountedAt(table, mount + QLatin1Char('d')));
    }
} // namespace
