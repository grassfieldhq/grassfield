#include "input.h"

#include <private/qkeymapper_p.h>

namespace terminal {

namespace {

struct Pair {
    uint from;
    GhosttyKey to;
};

template <size_t N>
GhosttyKey find(const Pair (&table)[N], uint from)
{
    for (const Pair &p : table) {
        if (p.from == from)
            return p.to;
    }
    return GHOSTTY_KEY_UNIDENTIFIED;
}

// By X keysym (nativeVirtualKey): the keys that type nothing.
constexpr Pair kSymbols[] = {
    {0xff08, GHOSTTY_KEY_BACKSPACE}, {0xff09, GHOSTTY_KEY_TAB}, {0xfe20, GHOSTTY_KEY_TAB}, {0xff0d, GHOSTTY_KEY_ENTER}, {0xff13, GHOSTTY_KEY_PAUSE},
    {0xff14, GHOSTTY_KEY_SCROLL_LOCK}, {0xff1b, GHOSTTY_KEY_ESCAPE}, {0xff22, GHOSTTY_KEY_NON_CONVERT}, {0xff23, GHOSTTY_KEY_CONVERT}, {0xff27, GHOSTTY_KEY_KANA_MODE},
    {0xff50, GHOSTTY_KEY_HOME}, {0xff51, GHOSTTY_KEY_ARROW_LEFT}, {0xff52, GHOSTTY_KEY_ARROW_UP}, {0xff53, GHOSTTY_KEY_ARROW_RIGHT}, {0xff54, GHOSTTY_KEY_ARROW_DOWN},
    {0xff55, GHOSTTY_KEY_PAGE_UP}, {0xff56, GHOSTTY_KEY_PAGE_DOWN}, {0xff57, GHOSTTY_KEY_END}, {0xff61, GHOSTTY_KEY_PRINT_SCREEN}, {0xff63, GHOSTTY_KEY_INSERT},
    {0xff67, GHOSTTY_KEY_CONTEXT_MENU}, {0xff6a, GHOSTTY_KEY_HELP}, {0xff7f, GHOSTTY_KEY_NUM_LOCK}, {0xffff, GHOSTTY_KEY_DELETE},
    {0xff8d, GHOSTTY_KEY_NUMPAD_ENTER}, {0xff95, GHOSTTY_KEY_NUMPAD_HOME}, {0xff96, GHOSTTY_KEY_NUMPAD_LEFT}, {0xff97, GHOSTTY_KEY_NUMPAD_UP},
    {0xff98, GHOSTTY_KEY_NUMPAD_RIGHT}, {0xff99, GHOSTTY_KEY_NUMPAD_DOWN}, {0xff9a, GHOSTTY_KEY_NUMPAD_PAGE_UP}, {0xff9b, GHOSTTY_KEY_NUMPAD_PAGE_DOWN},
    {0xff9c, GHOSTTY_KEY_NUMPAD_END}, {0xff9d, GHOSTTY_KEY_NUMPAD_BEGIN}, {0xff9e, GHOSTTY_KEY_NUMPAD_INSERT}, {0xff9f, GHOSTTY_KEY_NUMPAD_DELETE},
    {0xffaa, GHOSTTY_KEY_NUMPAD_MULTIPLY}, {0xffab, GHOSTTY_KEY_NUMPAD_ADD}, {0xffac, GHOSTTY_KEY_NUMPAD_SEPARATOR}, {0xffad, GHOSTTY_KEY_NUMPAD_SUBTRACT},
    {0xffae, GHOSTTY_KEY_NUMPAD_DECIMAL}, {0xffaf, GHOSTTY_KEY_NUMPAD_DIVIDE}, {0xffbd, GHOSTTY_KEY_NUMPAD_EQUAL},
    {0xffe1, GHOSTTY_KEY_SHIFT_LEFT}, {0xffe2, GHOSTTY_KEY_SHIFT_RIGHT}, {0xffe3, GHOSTTY_KEY_CONTROL_LEFT}, {0xffe4, GHOSTTY_KEY_CONTROL_RIGHT},
    {0xffe5, GHOSTTY_KEY_CAPS_LOCK}, {0xffe7, GHOSTTY_KEY_META_LEFT}, {0xffe8, GHOSTTY_KEY_META_RIGHT}, {0xffe9, GHOSTTY_KEY_ALT_LEFT},
    {0xffea, GHOSTTY_KEY_ALT_RIGHT}, {0xffeb, GHOSTTY_KEY_META_LEFT}, {0xffec, GHOSTTY_KEY_META_RIGHT}, {0xfe03, GHOSTTY_KEY_ALT_RIGHT}};

// The same keys as Qt names them, for an event without its native part.
constexpr Pair kQtKeys[] = {
    {Qt::Key_Backspace, GHOSTTY_KEY_BACKSPACE}, {Qt::Key_Tab, GHOSTTY_KEY_TAB}, {Qt::Key_Backtab, GHOSTTY_KEY_TAB}, {Qt::Key_Return, GHOSTTY_KEY_ENTER},
    {Qt::Key_Enter, GHOSTTY_KEY_NUMPAD_ENTER}, {Qt::Key_Escape, GHOSTTY_KEY_ESCAPE}, {Qt::Key_Home, GHOSTTY_KEY_HOME}, {Qt::Key_End, GHOSTTY_KEY_END},
    {Qt::Key_Left, GHOSTTY_KEY_ARROW_LEFT}, {Qt::Key_Up, GHOSTTY_KEY_ARROW_UP}, {Qt::Key_Right, GHOSTTY_KEY_ARROW_RIGHT}, {Qt::Key_Down, GHOSTTY_KEY_ARROW_DOWN},
    {Qt::Key_PageUp, GHOSTTY_KEY_PAGE_UP}, {Qt::Key_PageDown, GHOSTTY_KEY_PAGE_DOWN}, {Qt::Key_Insert, GHOSTTY_KEY_INSERT}, {Qt::Key_Delete, GHOSTTY_KEY_DELETE},
    {Qt::Key_Menu, GHOSTTY_KEY_CONTEXT_MENU}, {Qt::Key_Pause, GHOSTTY_KEY_PAUSE}, {Qt::Key_Print, GHOSTTY_KEY_PRINT_SCREEN}, {Qt::Key_Shift, GHOSTTY_KEY_SHIFT_LEFT},
    {Qt::Key_Control, GHOSTTY_KEY_CONTROL_LEFT}, {Qt::Key_Alt, GHOSTTY_KEY_ALT_LEFT}, {Qt::Key_AltGr, GHOSTTY_KEY_ALT_RIGHT}, {Qt::Key_Meta, GHOSTTY_KEY_META_LEFT},
    {Qt::Key_Super_L, GHOSTTY_KEY_META_LEFT}, {Qt::Key_Super_R, GHOSTTY_KEY_META_RIGHT}, {Qt::Key_CapsLock, GHOSTTY_KEY_CAPS_LOCK}, {Qt::Key_NumLock, GHOSTTY_KEY_NUM_LOCK},
    {Qt::Key_ScrollLock, GHOSTTY_KEY_SCROLL_LOCK}};

// The keys that type, by their place on the keyboard (the kernel's code), named by what they type on a US layout.
constexpr Pair kPlaces[] = {
    {2, GHOSTTY_KEY_DIGIT_1}, {3, GHOSTTY_KEY_DIGIT_2}, {4, GHOSTTY_KEY_DIGIT_3}, {5, GHOSTTY_KEY_DIGIT_4}, {6, GHOSTTY_KEY_DIGIT_5}, {7, GHOSTTY_KEY_DIGIT_6},
    {8, GHOSTTY_KEY_DIGIT_7}, {9, GHOSTTY_KEY_DIGIT_8}, {10, GHOSTTY_KEY_DIGIT_9}, {11, GHOSTTY_KEY_DIGIT_0}, {12, GHOSTTY_KEY_MINUS}, {13, GHOSTTY_KEY_EQUAL},
    {16, GHOSTTY_KEY_Q}, {17, GHOSTTY_KEY_W}, {18, GHOSTTY_KEY_E}, {19, GHOSTTY_KEY_R}, {20, GHOSTTY_KEY_T}, {21, GHOSTTY_KEY_Y}, {22, GHOSTTY_KEY_U},
    {23, GHOSTTY_KEY_I}, {24, GHOSTTY_KEY_O}, {25, GHOSTTY_KEY_P}, {26, GHOSTTY_KEY_BRACKET_LEFT}, {27, GHOSTTY_KEY_BRACKET_RIGHT},
    {30, GHOSTTY_KEY_A}, {31, GHOSTTY_KEY_S}, {32, GHOSTTY_KEY_D}, {33, GHOSTTY_KEY_F}, {34, GHOSTTY_KEY_G}, {35, GHOSTTY_KEY_H}, {36, GHOSTTY_KEY_J},
    {37, GHOSTTY_KEY_K}, {38, GHOSTTY_KEY_L}, {39, GHOSTTY_KEY_SEMICOLON}, {40, GHOSTTY_KEY_QUOTE}, {41, GHOSTTY_KEY_BACKQUOTE}, {43, GHOSTTY_KEY_BACKSLASH},
    {44, GHOSTTY_KEY_Z}, {45, GHOSTTY_KEY_X}, {46, GHOSTTY_KEY_C}, {47, GHOSTTY_KEY_V}, {48, GHOSTTY_KEY_B}, {49, GHOSTTY_KEY_N}, {50, GHOSTTY_KEY_M},
    {51, GHOSTTY_KEY_COMMA}, {52, GHOSTTY_KEY_PERIOD}, {53, GHOSTTY_KEY_SLASH}, {57, GHOSTTY_KEY_SPACE}, {86, GHOSTTY_KEY_INTL_BACKSLASH},
    {89, GHOSTTY_KEY_INTL_RO}, {124, GHOSTTY_KEY_INTL_YEN}};

// The same, by the character of a US layout.
constexpr Pair kCharacters[] = {
    {'-', GHOSTTY_KEY_MINUS}, {'_', GHOSTTY_KEY_MINUS}, {'=', GHOSTTY_KEY_EQUAL}, {'+', GHOSTTY_KEY_EQUAL}, {'[', GHOSTTY_KEY_BRACKET_LEFT}, {'{', GHOSTTY_KEY_BRACKET_LEFT},
    {']', GHOSTTY_KEY_BRACKET_RIGHT}, {'}', GHOSTTY_KEY_BRACKET_RIGHT}, {'\\', GHOSTTY_KEY_BACKSLASH}, {'|', GHOSTTY_KEY_BACKSLASH}, {';', GHOSTTY_KEY_SEMICOLON},
    {':', GHOSTTY_KEY_SEMICOLON}, {'\'', GHOSTTY_KEY_QUOTE}, {'"', GHOSTTY_KEY_QUOTE}, {',', GHOSTTY_KEY_COMMA}, {'<', GHOSTTY_KEY_COMMA}, {'.', GHOSTTY_KEY_PERIOD},
    {'>', GHOSTTY_KEY_PERIOD}, {'/', GHOSTTY_KEY_SLASH}, {'?', GHOSTTY_KEY_SLASH}, {'`', GHOSTTY_KEY_BACKQUOTE}, {'~', GHOSTTY_KEY_BACKQUOTE}, {' ', GHOSTTY_KEY_SPACE}};

GhosttyKey offset(GhosttyKey first, uint by)
{
    return GhosttyKey(int(first) + int(by));
}

// What the key types with no modifier in the layout in use, in lower case; 0 for a key that types nothing.
char32_t unshifted(const QKeyEvent &event)
{
    int key = event.key();
    if (event.nativeScanCode()) {
        const QList<QKeyCombination> possible = QKeyMapper::possibleKeys(&event);
        if (!possible.isEmpty())
            key = possible.constFirst().key();
    }
    return key >= 0x20 && key < 0x110000 ? char32_t(QChar::toLower(char32_t(key))) : 0;
}

// The modifier a key is, so that its own press says it is down and its release that it is up.
GhosttyMods ownModifier(GhosttyKey key)
{
    switch (key) {
    case GHOSTTY_KEY_SHIFT_LEFT: case GHOSTTY_KEY_SHIFT_RIGHT: return GHOSTTY_MODS_SHIFT;
    case GHOSTTY_KEY_CONTROL_LEFT: case GHOSTTY_KEY_CONTROL_RIGHT: return GHOSTTY_MODS_CTRL;
    case GHOSTTY_KEY_ALT_LEFT: case GHOSTTY_KEY_ALT_RIGHT: return GHOSTTY_MODS_ALT;
    case GHOSTTY_KEY_META_LEFT: case GHOSTTY_KEY_META_RIGHT: return GHOSTTY_MODS_SUPER;
    default: return 0;
    }
}

} // namespace

Input::Input()
{
    ghostty_key_encoder_new(nullptr, &m_keys);
    ghostty_key_event_new(nullptr, &m_key);
    ghostty_mouse_encoder_new(nullptr, &m_mouse);
    ghostty_mouse_event_new(nullptr, &m_pointer);
    const bool yes = true; // a move is told once a cell
    ghostty_mouse_encoder_set(m_mouse, GHOSTTY_MOUSE_ENCODER_OPT_TRACK_LAST_CELL, &yes);
}

Input::~Input()
{
    ghostty_mouse_event_free(m_pointer);
    ghostty_mouse_encoder_free(m_mouse);
    ghostty_key_event_free(m_key);
    ghostty_key_encoder_free(m_keys);
}

GhosttyMods Input::modifiers(Qt::KeyboardModifiers m)
{
    GhosttyMods out = 0;
    if (m & Qt::ShiftModifier)
        out |= GHOSTTY_MODS_SHIFT;
    if (m & Qt::ControlModifier)
        out |= GHOSTTY_MODS_CTRL;
    if (m & Qt::AltModifier)
        out |= GHOSTTY_MODS_ALT;
    if (m & Qt::MetaModifier)
        out |= GHOSTTY_MODS_SUPER;
    return out;
}

GhosttyKey Input::physicalKey(const QKeyEvent &e)
{
    const uint symbol = e.nativeVirtualKey();
    if (symbol >= 0xffb0 && symbol <= 0xffb9)
        return offset(GHOSTTY_KEY_NUMPAD_0, symbol - 0xffb0);
    if (symbol >= 0xffbe && symbol <= 0xffd6)
        return offset(GHOSTTY_KEY_F1, symbol - 0xffbe);
    if (const GhosttyKey k = find(kSymbols, symbol); k != GHOSTTY_KEY_UNIDENTIFIED)
        return k;
    const int key = e.key();
    if (key >= Qt::Key_F1 && key <= Qt::Key_F25)
        return offset(GHOSTTY_KEY_F1, uint(key - Qt::Key_F1));
    if (const GhosttyKey k = find(kQtKeys, uint(key)); k != GHOSTTY_KEY_UNIDENTIFIED)
        return k;
    if (e.nativeScanCode() > 8) {
        if (const GhosttyKey k = find(kPlaces, e.nativeScanCode() - 8); k != GHOSTTY_KEY_UNIDENTIFIED)
            return k;
    }
    if (key >= Qt::Key_0 && key <= Qt::Key_9)
        return offset(e.modifiers() & Qt::KeypadModifier ? GHOSTTY_KEY_NUMPAD_0 : GHOSTTY_KEY_DIGIT_0, uint(key - Qt::Key_0));
    if (key >= Qt::Key_A && key <= Qt::Key_Z)
        return offset(GHOSTTY_KEY_A, uint(key - Qt::Key_A));
    return find(kCharacters, uint(key));
}

QByteArray Input::encode(GhosttyTerminal engine)
{
    ghostty_key_encoder_set_from_terminal(m_keys, engine);
    QByteArray out(128, Qt::Uninitialized);
    size_t written = 0;
    GhosttyResult r = ghostty_key_encoder_encode(m_keys, m_key, reinterpret_cast<uint8_t *>(out.data()), size_t(out.size()), &written);
    if (r == GHOSTTY_OUT_OF_SPACE) {
        out.resize(qsizetype(written));
        r = ghostty_key_encoder_encode(m_keys, m_key, reinterpret_cast<uint8_t *>(out.data()), size_t(out.size()), &written);
    }
    out.resize(r == GHOSTTY_SUCCESS ? qsizetype(written) : 0);
    return out;
}

QByteArray Input::key(GhosttyTerminal engine, const QKeyEvent &e, bool press)
{
    if (!press && e.isAutoRepeat())
        return {}; // Qt tells a held key as presses and releases; it is up only once
    const GhosttyKey key = physicalKey(e);
    const bool shift = e.modifiers() & Qt::ShiftModifier;
    const char32_t plain = unshifted(e);
    QString text = e.text();
    if (text.isEmpty() || text.at(0).unicode() < 0x20 || text.at(0).unicode() == 0x7f) {
        // Ctrl made a control character of it: the encoder wants what the key types without Ctrl.
        const int k = e.key();
        const bool types = k >= 0x20 && k < 0x110000;
        const char32_t c = !types ? 0 : shift ? char32_t(k) : QChar::toLower(char32_t(k));
        text = c ? QString::fromUcs4(&c, 1) : QString();
    }
    GhosttyMods mods = modifiers(e.modifiers());
    if (e.nativeModifiers() & 0x02)
        mods |= GHOSTTY_MODS_CAPS_LOCK;
    if (e.nativeModifiers() & 0x10)
        mods |= GHOSTTY_MODS_NUM_LOCK;
    if (const GhosttyMods own = ownModifier(key))
        mods = press ? GhosttyMods(mods | own) : GhosttyMods(mods & ~own);
    const QByteArray utf8 = text.toUtf8();
    const bool dead = e.key() == Qt::Key_Multi_key || (e.key() >= Qt::Key_Dead_Grave && e.key() <= Qt::Key_Dead_Longsolidusoverlay);

    ghostty_key_event_set_action(m_key, !press ? GHOSTTY_KEY_ACTION_RELEASE : e.isAutoRepeat() ? GHOSTTY_KEY_ACTION_REPEAT : GHOSTTY_KEY_ACTION_PRESS);
    ghostty_key_event_set_key(m_key, key);
    ghostty_key_event_set_mods(m_key, mods);
    ghostty_key_event_set_unshifted_codepoint(m_key, plain);
    ghostty_key_event_set_composing(m_key, dead);
    ghostty_key_event_set_utf8(m_key, {reinterpret_cast<const uint8_t *>(utf8.constData()), size_t(utf8.size())});
    // Shift is spent when it changed what the key types.
    ghostty_key_event_set_consumed_mods(m_key, shift && !text.isEmpty() && text.toUcs4().constFirst() != plain ? GHOSTTY_MODS_SHIFT : 0);
    const QByteArray out = encode(engine);
    ghostty_key_event_set_utf8(m_key, {nullptr, 0}); // borrowed: gone with this call

    GhosttyKittyKeyFlags asked = 0;
    ghostty_terminal_get(engine, GHOSTTY_TERMINAL_DATA_KITTY_KEYBOARD_FLAGS, &asked);
    if (asked == 0) {
        // The engine tells Ctrl+I, Ctrl+M and Ctrl+[ from Tab, Return and Esc even to a program that did not ask for it, and that may
        // print what it does not know: such a program gets the control character that these keys have always been.
        for (const auto &[character, control] : {std::pair{'i', '\t'}, {'m', '\r'}, {'[', '\x1b'}}) {
            const QByteArray extended = "\x1b[" + QByteArray::number(int(character));
            if (out == extended + ";5u")
                return QByteArray(1, control);
            if (out == extended + ";7u")
                return QByteArray("\x1b") + control;
        }
        // Super is the desktop's: a shortcut that nothing took is not text.
        if ((mods & GHOSTTY_MODS_SUPER) && out == utf8)
            return {};
    }
    return out;
}

QByteArray Input::arrow(GhosttyTerminal engine, GhosttyKey key)
{
    ghostty_key_event_set_action(m_key, GHOSTTY_KEY_ACTION_PRESS);
    ghostty_key_event_set_key(m_key, key);
    ghostty_key_event_set_mods(m_key, 0);
    ghostty_key_event_set_consumed_mods(m_key, 0);
    ghostty_key_event_set_unshifted_codepoint(m_key, 0);
    ghostty_key_event_set_composing(m_key, false);
    return encode(engine);
}

QByteArray Input::pointer(GhosttyTerminal engine, GhosttyMouseAction action, GhosttyMouseButton button, Qt::KeyboardModifiers mods, QPointF position, bool held,
                          const GhosttyMouseEncoderSize &size)
{
    ghostty_mouse_encoder_set_from_terminal(m_mouse, engine);
    ghostty_mouse_encoder_set(m_mouse, GHOSTTY_MOUSE_ENCODER_OPT_SIZE, &size);
    ghostty_mouse_encoder_set(m_mouse, GHOSTTY_MOUSE_ENCODER_OPT_ANY_BUTTON_PRESSED, &held);
    ghostty_mouse_event_set_action(m_pointer, action);
    if (button == GHOSTTY_MOUSE_BUTTON_UNKNOWN)
        ghostty_mouse_event_clear_button(m_pointer);
    else
        ghostty_mouse_event_set_button(m_pointer, button);
    ghostty_mouse_event_set_mods(m_pointer, modifiers(mods));
    ghostty_mouse_event_set_position(m_pointer, {float(position.x()), float(position.y())});
    uint8_t buffer[64];
    size_t written = 0;
    if (ghostty_mouse_encoder_encode(m_mouse, m_pointer, buffer, sizeof buffer, &written) != GHOSTTY_SUCCESS)
        return {};
    return QByteArray(reinterpret_cast<const char *>(buffer), qsizetype(written));
}

} // namespace terminal
