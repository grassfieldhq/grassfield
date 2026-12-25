// What a key types in one keyboard layout (docs/specs/settings.md "Shortcuts"). Hyprland finds a letter's shortcut through the first
// layout of kb_layout, whichever is in use, while a key event says what the layout in use types: with French first and U.S. in use, the
// key that types Q would be recorded as the one of A. Asked for one key when ChordField.qml records it; no key is read here.
//
// libxkbcommon compiles the layout as the compositor does. Nothing new is installed for it: hyprland and qt6-base need it (ADR-0079 § 6).
#pragma once

#include <QRegularExpression>
#include <QString>

#include <memory>
#include <xkbcommon/xkbcommon.h>

namespace grassfield::settings {

class KeyLabels
{
public:
    // The character of `keycode` (as wl_keyboard counts, plus 8: the event's nativeScanCode) without a modifier, xkb's name of the key when it
    // types none ("Return", "dead_circumflex"), "" when the layout is not known. Names as input.lua takes them: none leads to a file elsewhere.
    QString at(const QString &layout, const QString &variant, int keycode)
    {
        static const QRegularExpression layoutName(QStringLiteral("\\A[a-z][a-z0-9_-]{0,31}\\z"));
        static const QRegularExpression variantName(QStringLiteral("\\A(?:[a-z0-9][a-z0-9_-]{0,63})?\\z"));
        if (keycode < 8 || keycode > 255 || !layoutName.match(layout).hasMatch() || !variantName.match(variant).hasMatch())
            return {};
        if (!m_state || m_layout != layout || m_variant != variant) {
            m_state = compile(layout.toLatin1(), variant.toLatin1());
            m_layout = layout;
            m_variant = variant;
        }
        if (!m_state)
            return {};
        const xkb_keysym_t sym = xkb_state_key_get_one_sym(m_state.get(), static_cast<xkb_keycode_t>(keycode));
        const char32_t point = xkb_keysym_to_utf32(sym);
        if (point > 0x20 && point != 0x7F)
            return QString::fromUcs4(&point, 1);
        char name[64] = {};
        xkb_keysym_get_name(sym, name, sizeof name);
        return QString::fromLatin1(name);
    }

private:
    struct Unref
    {
        void operator()(xkb_state *state) const { xkb_state_unref(state); }
    };
    using State = std::unique_ptr<xkb_state, Unref>;

    static State compile(const QByteArray &layout, const QByteArray &variant)
    {
        xkb_context *context = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
        if (!context)
            return nullptr;
        // A layout that does not compile is the answer "", not a line in the log.
        xkb_context_set_log_level(context, XKB_LOG_LEVEL_CRITICAL);
        const xkb_rule_names names{nullptr, nullptr, layout.constData(), variant.constData(), nullptr};
        xkb_keymap *keymap = xkb_keymap_new_from_names(context, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
        xkb_context_unref(context);
        if (!keymap)
            return nullptr;
        State state(xkb_state_new(keymap));
        xkb_keymap_unref(keymap);
        return state;
    }

    State m_state;
    QString m_layout;
    QString m_variant;
};

} // namespace grassfield::settings
