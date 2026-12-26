#include "Typist.h"

#include <linux/input-event-codes.h>
#include <xkbcommon/xkbcommon.h>

#include <algorithm>
#include <array>
#include <cstdlib>
#include <iterator>

namespace gf::connect {

    namespace {
        constexpr uint32_t kOffset = 8;    // xkb counts its keys from there (evdev + 8)
        // Above every real key the engine sends (KEY_LEFTMETA, 125, is its last), and below KEY_CNT: libeis ends the connection of a program
        // that presses a key past it.
        constexpr uint32_t kFirst = 130;
        // The keys of a keyboard's main block. The layouts of Linux name symbols on keys above, that no keyboard has ("€" alone, a telephone's
        // digits): X11 programs see none past 247.
        constexpr uint32_t kLastKey = 127;
        // The key names of the keyboards made here: how one of them is known when the compositor gives it back.
        constexpr const char* kMark = "<GFK";

        struct Range {
            char32_t from, to;
        };
        // Latin with its accents, Greek, Cyrillic, Hebrew, Arabic, then the signs of text. Only what comes with a modifier passes here (Shift,
        // or a shortcut); plain text comes whole (EIS text), whatever its script.
        constexpr std::array kRanges{Range{0x20, 0x7e},   Range{0xa0, 0x17f},     Range{0x386, 0x3ce},   Range{0x400, 0x45f},   Range{0x490, 0x491},  Range{0x5d0, 0x5ea},
                                     Range{0x621, 0x64a}, Range{0x2010, 0x2022}, Range{0x2026, 0x2026}, Range{0x2039, 0x203a}, Range{0x20ac, 0x20bf}, Range{0x2122, 0x2122}};
        constexpr uint32_t   kCharacters = [] {
            uint32_t all = 0;
            for (const Range& range : kRanges)
                all += range.to - range.from + 1;
            return all;
        }();
        static_assert(kFirst + kCharacters < KEY_CNT - 1);

        constexpr std::array<uint32_t, Typist::kSpare> kSpareKeys{
            KEY_A, KEY_B, KEY_C, KEY_D, KEY_E, KEY_F, KEY_G, KEY_H, KEY_I, KEY_J, KEY_K, KEY_L, KEY_M, KEY_N, KEY_O, KEY_P, KEY_Q, KEY_R, KEY_S, KEY_T, KEY_U, KEY_V, KEY_W, KEY_X, KEY_Y, KEY_Z,
            KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL, KEY_LEFTBRACE, KEY_RIGHTBRACE, KEY_SEMICOLON, KEY_APOSTROPHE, KEY_BACKSLASH, KEY_COMMA, KEY_DOT, KEY_SLASH};

        struct Entry {
            uint32_t code;
            char32_t character;
        };

        QByteArray keymapOf(const QList<Entry>& keys) {
            QByteArray codes, symbols;
            uint32_t   last = kOffset;
            for (const Entry& key : keys) {
                char         name[64] = {};
                const auto   sym  = xkb_utf32_to_keysym(key.character);
                if (sym == XKB_KEY_NoSymbol || xkb_keysym_get_name(sym, name, sizeof(name)) <= 0)
                    continue;
                const QByteArray label = kMark + QByteArray::number(key.code) + '>';
                codes += label + '=' + QByteArray::number(key.code + kOffset) + ";\n";
                symbols += "key " + label + "{[" + name + "]};\n";
                last = std::max(last, key.code + kOffset);
            }
            // One more than the last: the engine stops one key before the maximum.
            const QByteArray end = QByteArray::number(last + 1);
            codes += QByteArray(kMark) + "0>=" + end + ";\n";
            return "xkb_keymap {\nxkb_keycodes \"grassfield\" {\nminimum=8;\nmaximum=" + end + ";\n" + codes
                + "};\nxkb_types \"grassfield\" {\ntype \"ONE_LEVEL\" { modifiers=none; level_name[1]=\"Any\"; };\n};\nxkb_compatibility \"grassfield\" {\n};\nxkb_symbols \"grassfield\" {\n" + symbols + "};\n};\n";
        }

        bool isModifier(uint32_t code) {
            switch (code) {
                case KEY_LEFTCTRL:
                case KEY_RIGHTCTRL:
                case KEY_LEFTALT:
                case KEY_RIGHTALT:
                case KEY_LEFTSHIFT:
                case KEY_RIGHTSHIFT:
                case KEY_LEFTMETA:
                case KEY_RIGHTMETA: return true;
                default: return false;
            }
        }
    }

    QByteArray enginesKeymap() {
        QList<Entry> keys;
        uint32_t     code = kFirst;
        for (const Range& range : kRanges) {
            for (char32_t c = range.from; c <= range.to; ++c)
                keys.append({code++, c});
        }
        return keymapOf(keys);
    }

    std::optional<char32_t> characterOf(uint32_t code) {
        if (code < kFirst)
            return {};
        uint32_t left = code - kFirst;
        for (const Range& range : kRanges) {
            const uint32_t size = range.to - range.from + 1;
            if (left < size)
                return range.from + left;
            left -= size;
        }
        return {};
    }

    void Typist::Free::operator()(xkb_context* p) const { xkb_context_unref(p); }
    void Typist::Free::operator()(xkb_keymap* p) const { xkb_keymap_unref(p); }
    void Typist::Free::operator()(xkb_state* p) const { xkb_state_unref(p); }

    Typist::Typist(KeySink& sink) : m_sink(sink), m_context(xkb_context_new(XKB_CONTEXT_NO_FLAGS)) {
        xkb_context_set_log_level(m_context.get(), XKB_LOG_LEVEL_CRITICAL);
    }

    Typist::~Typist() = default;

    bool Typist::setLayout(const QByteArray& text) {
        if (text.contains(kMark))
            return false;
        return take(xkb_keymap_new_from_buffer(m_context.get(), text.constData(), size_t(text.size()), XKB_KEYMAP_FORMAT_TEXT_V1, XKB_KEYMAP_COMPILE_NO_FLAGS));
    }

    void Typist::setDefaultLayout() { take(xkb_keymap_new_from_names(m_context.get(), nullptr, XKB_KEYMAP_COMPILE_NO_FLAGS)); }

    bool Typist::take(xkb_keymap* keymap) {
        std::unique_ptr<xkb_keymap, Free> next(keymap);
        if (!next)
            return false;
        char*            written = xkb_keymap_get_as_string(next.get(), XKB_KEYMAP_FORMAT_TEXT_V1);
        const QByteArray text(written);
        std::free(written);
        // The one we have, come back.
        if (text == m_text)
            return true;
        releaseAll();
        m_layout = std::move(next);
        m_text   = text;
        m_now[0] = {};
        m_sink.keymap(Board::Session, text);
        return true;
    }

    std::optional<Typist::Place> Typist::find(char32_t c, bool anyLevel) const {
        if (!m_layout)
            return {};
        // What a person can hold while typing one character; Caps Lock and Num Lock are not.
        uint32_t locks = 0;
        for (const char* name : {XKB_MOD_NAME_CAPS, XKB_MOD_NAME_NUM}) {
            if (const auto index = xkb_keymap_mod_get_index(m_layout.get(), name); index != XKB_MOD_INVALID)
                locks |= 1u << index;
        }
        std::optional<Place> best;
        uint32_t             bestLevel = 0;
        const auto           groups    = xkb_keymap_num_layouts(m_layout.get());
        for (xkb_layout_index_t group = 0; group < groups && !best; ++group) {
            for (xkb_keycode_t code = std::max(kOffset, xkb_keymap_min_keycode(m_layout.get())); code <= std::min(kLastKey + kOffset, xkb_keymap_max_keycode(m_layout.get())); ++code) {
                if (group >= xkb_keymap_num_layouts_for_key(m_layout.get(), code))
                    continue;
                const auto levels = xkb_keymap_num_levels_for_key(m_layout.get(), code, group);
                for (xkb_level_index_t level = 0; level < levels; ++level) {
                    const xkb_keysym_t* syms  = nullptr;
                    const int           count = xkb_keymap_key_get_syms_by_level(m_layout.get(), code, group, level, &syms);
                    // The keypad's own symbols are left out: Num Lock decides what they are.
                    if (count != 1 || xkb_keysym_to_utf32(syms[0]) != c || (syms[0] >= XKB_KEY_KP_Space && syms[0] <= XKB_KEY_KP_9) || (best && level >= bestLevel))
                        continue;
                    xkb_mod_mask_t masks[16] = {};
                    const size_t   found     = xkb_keymap_key_get_mods_for_level(m_layout.get(), code, group, level, masks, std::size(masks));
                    const auto     mask      = std::find_if(masks, masks + found, [locks](xkb_mod_mask_t m) { return !(m & locks); });
                    if (mask == masks + found && !anyLevel)
                        continue;
                    best      = Place{code - kOffset, mask == masks + found ? 0 : *mask, group};
                    bestLevel = level;
                }
            }
        }
        return best;
    }

    uint32_t Typist::heldMods() const {
        if (!m_layout || m_held.isEmpty())
            return 0;
        const std::unique_ptr<xkb_state, Free> state(xkb_state_new(m_layout.get()));
        for (const uint32_t code : m_held)
            xkb_state_update_key(state.get(), code + kOffset, XKB_KEY_DOWN);
        return xkb_state_serialize_mods(state.get(), XKB_STATE_MODS_DEPRESSED);
    }

    bool Typist::inShortcut() const {
        return std::any_of(m_held.cbegin(), m_held.cend(), [](uint32_t code) { return isModifier(code) && code != KEY_LEFTSHIFT && code != KEY_RIGHTSHIFT; });
    }

    void Typist::set(Board board, uint32_t depressed, uint32_t group) {
        Now& now = m_now[int(board)];
        if (now.mods == depressed && now.group == group)
            return;
        now = {depressed, group};
        m_sink.modifiers(board, depressed, group);
    }

    void Typist::tap(Board board, uint32_t code) {
        m_sink.key(board, code, true);
        m_sink.key(board, code, false);
    }

    void Typist::key(uint32_t code, bool down) {
        if (const auto character = characterOf(code)) {
            // The engine presses and lets go at once.
            if (!down)
                return;
            if (inShortcut())
                return shortcut(*character);
            prepare({*character});
            return type(*character);
        }
        // Only what a device can ask for is a key here: the engine's table ends far below.
        if (code == KEY_RESERVED || code >= kFirst || m_held.contains(code) == down || !m_layout)
            return;
        if (down)
            m_held.insert(code);
        else
            m_held.remove(code);
        m_sink.key(Board::Session, code, down);
        if (isModifier(code))
            set(Board::Session, heldMods(), 0);
    }

    // The key, with what is held: Shift is not added for a layout that needs it there, or Ctrl+1 would be Ctrl+Shift+1 on a French keyboard.
    void Typist::shortcut(char32_t c) {
        const auto place = find(c, true);
        if (!place)
            return;
        set(Board::Session, heldMods(), place->group);
        tap(Board::Session, place->code);
        set(Board::Session, heldMods(), 0);
    }

    void Typist::type(char32_t c) {
        if (c == U'\n' || c == U'\t')
            return m_layout ? tap(Board::Session, c == U'\n' ? KEY_ENTER : KEY_TAB) : void();
        if (const auto place = find(c, false)) {
            // Shift, when the character came with it there, is not what gives it here.
            set(Board::Session, place->mods, place->group);
            tap(Board::Session, place->code);
            return set(Board::Session, heldMods(), 0);
        }
        if (const auto at = m_spare.indexOf(c); at >= 0)
            tap(Board::Spare, kSpareKeys[size_t(at)]);
    }

    void Typist::prepare(const QList<char32_t>& characters) {
        // Those that the person's keyboard has not, and of these those that the second one has not either.
        QList<char32_t> wanted, missing;
        for (const char32_t c : characters) {
            if (c < 0x20 || c == 0x7f || wanted.contains(c) || find(c, false) || xkb_utf32_to_keysym(c) == XKB_KEY_NoSymbol)
                continue;
            wanted.append(c);
            if (!m_spare.contains(c))
                missing.append(c);
        }
        if (missing.isEmpty())
            return;
        if (m_spare.size() + missing.size() > kSpare)
            m_spare = wanted.first(std::min<qsizetype>(wanted.size(), kSpare));
        else
            m_spare += missing;
        QList<Entry> keys;
        for (qsizetype i = 0; i < m_spare.size(); ++i)
            keys.append({kSpareKeys[size_t(i)], m_spare.at(i)});
        m_now[int(Board::Spare)] = {};
        m_sink.keymap(Board::Spare, keymapOf(keys));
    }

    void Typist::text(const QString& text) {
        const QList<uint> all = text.left(kMaxText).toUcs4();
        QList<char32_t>   characters(all.cbegin(), all.cend());
        // A few at a time: the second keyboard is made again when it is full.
        for (qsizetype at = 0; at < characters.size(); at += kSpare) {
            const QList<char32_t> some = characters.mid(at, kSpare);
            prepare(some);
            for (const char32_t c : some)
                type(c);
        }
    }

    void Typist::releaseAll() {
        const QSet<uint32_t> held = std::exchange(m_held, {});
        for (const uint32_t code : held)
            m_sink.key(Board::Session, code, false);
        set(Board::Session, 0, 0);
    }

} // namespace gf::connect
