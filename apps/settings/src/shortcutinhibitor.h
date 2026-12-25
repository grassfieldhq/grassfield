// The recording field of Keyboard > Keyboard Shortcuts… (cahier des charges R-6.14.11, R-6.14.12; ADR-0079 section 6): keys the
// session has a shortcut for never reach an application, so the field could not say what already uses them. While it records, this
// asks the compositor to leave its shortcuts aside for the one window that has the keyboard (keyboard-shortcuts-inhibit-unstable-v1,
// what remote desktops and virtual machines use). Nothing is observed: the window receives its own keys, as any focused window
// does, and the compositor drops the request itself when the window loses the keyboard. ChordField.qml holds it for one chord, ten seconds at
// most, and lets go when the field loses the focus.
//
// Written by hand as windowchrome.h's tag is, for the same reasons (Qt has no client for it): two requests.
#pragma once

#include "windowchrome.h"

#include <QGuiApplication>
#include <QWindow>

namespace grassfield::settings {

namespace detail {

// zwp_keyboard_shortcuts_inhibitor_v1 version 1: destroy(); events active(), inactive() (declared so that libwayland knows them; without a
// listener it drops them).
inline const wl_message kInhibitorRequests[1] = {{"destroy", "", nullptr}};
inline const wl_message kInhibitorEvents[2] = {{"active", "", nullptr}, {"inactive", "", nullptr}};
inline const wl_interface kInhibitorInterface = {"zwp_keyboard_shortcuts_inhibitor_v1", 1, 1, kInhibitorRequests, 2, kInhibitorEvents};
// zwp_keyboard_shortcuts_inhibit_manager_v1 version 1: destroy(), inhibit_shortcuts(new inhibitor, surface, seat).
inline const wl_interface *kInhibitTypes[3] = {&kInhibitorInterface, nullptr, nullptr};
inline const wl_message kInhibitRequests[2] = {{"destroy", "", nullptr}, {"inhibit_shortcuts", "noo", kInhibitTypes}};
inline const wl_interface kInhibitInterface = {"zwp_keyboard_shortcuts_inhibit_manager_v1", 1, 2, kInhibitRequests, 0, nullptr};
constexpr uint32_t kOpInhibitShortcuts = 1;
constexpr uint32_t kOpDestroyInhibitor = 0;

} // namespace detail

class ShortcutInhibitor
{
public:
    ShortcutInhibitor() = default;
    ShortcutInhibitor(const ShortcutInhibitor &) = delete;
    ShortcutInhibitor &operator=(const ShortcutInhibitor &) = delete;
    ~ShortcutInhibitor() { hold(false); }

    // Whether the session's shortcuts wait for the focused window now.
    bool hold(bool on)
    {
        if (!on) {
            if (m_inhibitor)
                wl_proxy_marshal_flags(m_inhibitor, detail::kOpDestroyInhibitor, nullptr, wl_proxy_get_version(m_inhibitor), WL_MARSHAL_FLAG_DESTROY);
            m_inhibitor = nullptr;
            return false;
        }
        if (m_inhibitor)
            return true;
        auto *wayland = qGuiApp ? qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>() : nullptr;
        QWindow *window = QGuiApplication::focusWindow();
        auto *native = window ? window->nativeInterface<QNativeInterface::Private::QWaylandWindow>() : nullptr;
        if (!wayland || !native || !native->surface() || !wayland->seat())
            return false;
        if (!m_manager)
            m_manager = grassfield::apps::detail::bindGlobal(wayland->display(), &detail::kInhibitInterface);
        if (!m_manager)
            return false;
        m_inhibitor = wl_proxy_marshal_flags(m_manager, detail::kOpInhibitShortcuts, &detail::kInhibitorInterface, wl_proxy_get_version(m_manager), 0,
                                             nullptr, native->surface(), wayland->seat());
        return m_inhibitor != nullptr;
    }

private:
    wl_proxy *m_manager = nullptr;
    wl_proxy *m_inhibitor = nullptr;
};

} // namespace grassfield::settings
