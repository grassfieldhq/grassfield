#pragma once

// Local compatibility: Hyprland after 0.57 turned its logger and its cursor override controller into accessors
// (compat/post057/GfPost057.hpp). GF_CURSOR_OVERRIDE needs pointer/cursor/CursorShapeOverrideController.hpp.
#ifdef GF_HYPRLAND_POST057
#define GF_HYPR_LOGGER (::Log::logger())
#define GF_CURSOR_OVERRIDE (::Pointer::Cursor::overrideController())
#else
#define GF_HYPR_LOGGER (::Log::logger)
#define GF_CURSOR_OVERRIDE (::Pointer::Cursor::overrideController)
#endif

// Shared plugin state and safety helpers (R13: no exception may escape into Hyprland).

#include "HyprCompat.hpp"
#include "core/EventThrottle.hpp"
#include "core/Protocol.hpp"
#include "core/Quiet.hpp"
#include "core/Theme.hpp"
#include "core/TitlebarLayout.hpp"
#include "core/Tiling.hpp"
#include "core/Typing.hpp"

#include <hyprland/src/debug/log/Logger.hpp>
#include <hyprland/src/helpers/memory/Memory.hpp>
#include <hyprland/src/helpers/signal/Signal.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>

#include <chrono>
#include <exception>
#include <format>
#include <utility>
#include <string>
#include <string_view>
#include <unordered_map>
#include <vector>

class CGrassfieldRim;
class CGrassfieldShadow;
class CGrassfieldTitlebar;
class IHyprWindowDecoration;

#ifndef GRASSFIELD_VERSION
#define GRASSFIELD_VERSION "unknown" // only a build without the VERSION file's definition
#endif

namespace gf {

    inline constexpr const char* kPluginName    = "grassfield-compositor";
    // From the VERSION file (cmake/GrassfieldVersion.cmake, build-direct.sh); "unknown" only when built without it.
    inline constexpr const char* kPluginVersion = GRASSFIELD_VERSION;

    struct SPluginState {
        HANDLE                             handle = nullptr;
        bool                               active = false; // true once hooks are registered (not on a hash mismatch)

        std::vector<CHyprSignalListener>   listeners;
        SP<compat::CtlCommand>             hyprctlCommand;
        SP<compat::CtlCommand>             hyprctlFramesCommand; // `hyprctl grassfield-frames` (FrameProbe, feature frame-times)
        SP<compat::CtlCommand>             hyprctlFramesStartCommand; // `hyprctl grassfield-frames-start` (records for 60 s)
        SP<compat::CtlCommand>             hyprctlStagesCommand; // `hyprctl grassfield-stages` (the Stages state; stages-available needs it)
        SP<compat::CtlCommand>             hyprctlTilingCommand; // `hyprctl grassfield-tiling` (the tiling state; tiling-arrange needs it)
        SP<compat::CtlCommand>             hyprctlPresentedCommand; // `hyprctl grassfield-presented` (MonitorPresented, feature monitor-presented)
        bool                               luaHelloRegistered    = false;
        bool                               luaMinimizeRegistered = false;
        bool                               luaRestoreRegistered  = false;
        bool                               luaConfigRegistered   = false;
        bool                               luaAppmenuRegistered  = false;
        bool                               luaOverviewRegistered = false;
        bool                               luaStagesRegistered   = false;
        bool                               luaCursorRefreshRegistered = false;
        bool                               luaOverviewFocusRegistered = false;
        bool                               luaTileRegistered          = false;
        bool                               luaArrangeRegistered       = false;
        bool                               luaLayoutsRegistered       = false;
        bool                               luaActiveLayoutsRegistered = false;
        bool                               luaLayoutStripRegistered   = false;
        bool                               luaKeepRegistered          = false;
        bool                               luaTilesFollowRegistered   = false;
        bool                               luaTilePopoverRegistered   = false;
        bool                               luaMoveToRegistered        = false;
        bool                               luaGroupFrontRegistered    = false;
        bool                               luaGroupMoveRegistered     = false;
        bool                               luaGroupFormRegistered     = false;
        bool                               luaGroupJoinRegistered     = false;
        bool                               luaSplitRegistered         = false;
        bool                               luaUnsplitRegistered       = false;
        bool                               luaWindowSizeRegistered    = false;
        bool                               luaKeyboardHolderRegistered = false;
        bool                               luaTypingRegistered         = false;
        bool                               luaFileIdentityRegistered   = false;
        bool                               luaReadFileRegistered       = false;
        bool                               luaListFilesRegistered      = false;
        bool                               luaSettleRegistered         = false;
        bool                               luaMonitorsReapplyRegistered = false;
        bool                               luaCapturePointerRegistered  = false;
        bool                               luaHomesRegistered           = false;
        bool                               luaSproutRegistered          = false;

        // Settings pushed by the shell (hl.plugin.grassfield.config).
        gfc::DoubleClickAction doubleClickAction = gfc::DoubleClickAction::Zoom;
        // Window tiling (core/Tiling.hpp, Settings windows.tilingEdges / tilingMenuBar / tilingOptionDrag / tilingMargins): the
        // defaults, all on.
        tiling::DragOptions tilingDrag;
        bool                tilingMargins = true;
        // "Show layouts when hovering over the green button" (tilingLayouts): off, the hover tracker posts no "enter";
        // "Suggest windows to fill the rest of a layout" (tilingSuggestions): off, an arrangement keeps no suggestion and the
        // pending one ends (TL32).
        bool tilingLayouts     = true;
        bool tilingSuggestions = true;
        // The appearance the chrome follows (config "appearance", audit UX-06); dark until the shell says otherwise, and
        // whether the shell has pushed it since this load (the dark rim waits for it, WindowRim.hpp). Reset by teardown().
        theme::PushedAppearance appearance;
        // The capsule (config "controlsSide", "accentColors"; feature "capsule"): the side of the titlebar it sits on, and the
        // accent of the appearance shown for its hover tint, its discs and the horizon line. Reset by teardown().
        bool                       controlsRight = false;
        gf::titlebar::AccentColors accent;

        // Live titlebars. Owned by their windows; each removes itself in its destructor.
        std::vector<CGrassfieldTitlebar*> titlebars;
        // The same titlebars by their window (CIO-07, the WindowRim note): one lookup per window instead of a walk of the list
        // on every pointer motion and every rim drawn. Keyed by the window's address at the titlebar's construction (one
        // titlebar per window); CGrassfieldTitlebar::of checks that the entry's window is still that window.
        std::unordered_map<const void*, CGrassfieldTitlebar*> titlebarByWindow;
        // Live window rims (WindowRim.hpp, the dark appearance's inner rim), one per window next to its titlebar. Owned by
        // their windows; each removes itself in its destructor.
        std::vector<CGrassfieldRim*> rims;
        // Live window shadows (WindowShadow.hpp, ADR-0076: the key window's and the reduced shadow), one per window next to its
        // titlebar. Owned by their windows; each removes itself in its destructor.
        std::vector<CGrassfieldShadow*> shadows;

        // Whether the person is typing (main.cpp's key and press listeners; hl.plugin.grassfield.typing).
        typing::CTyping typing;

        // Log lines that requests trigger (see logRequest).
        events::CLogLimiter requestLog{20, std::chrono::seconds(1)};
    };

    SPluginState& state();

    inline uint64_t monotonicMs() {
        return static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now().time_since_epoch()).count());
    }

    // Removes a decoration that is being destroyed from this plugin's CPlugin::m_registeredDecorations.
    // Hyprland 0.56.2 never prunes that list, and after PLUGIN_EXIT CPluginSystem::unloadPlugin calls
    // removeWindowDecoration() on every pointer still in it: a stale pointer whose address was reused by
    // another window's decoration would remove that decoration.
    void forgetRegisteredDecoration(IHyprWindowDecoration* deco) noexcept;

    // Nothing is written from a key path (core/Quiet.hpp): not a line, not a count.
    template <typename... Args>
    void log(Hyprutils::CLI::eLogLevel level, std::format_string<Args...> fmt, Args&&... args) {
        if (quiet::inKeyPath())
            return;
        try {
            GF_HYPR_LOGGER->log(level, std::string{"[grassfield] "} + std::format(fmt, std::forward<Args>(args)...));
        } catch (...) { // NOLINT(bugprone-empty-catch): nothing to report to, and nothing may escape
            // logging must never throw into Hyprland
        }
    }

    // For log lines that requests can trigger at will (Wayland clients, Lua verbs over the hyprctl socket): at most 20
    // at once, then one per second, one budget for all of them (spec FR24). The next written line says how many were
    // held back.
    template <typename... Args>
    void logRequest(Hyprutils::CLI::eLogLevel level, std::format_string<Args...> fmt, Args&&... args) {
        if (quiet::inKeyPath())
            return; // before the budget: a dropped line would be counted in the next "held back" (a count of keys)
        try {
            const auto held = state().requestLog.admit(events::Clock::now());
            if (!held)
                return;
            std::string line = std::string{"[grassfield] "} + std::format(fmt, std::forward<Args>(args)...);
            if (*held > 0)
                line += std::format(" ({} similar line(s) held back)", *held);
            GF_HYPR_LOGGER->log(level, line);
        } catch (...) { // NOLINT(bugprone-empty-catch): nothing to report to, and nothing may escape
            // logging must never throw into Hyprland
        }
    }

    // Runs fn and swallows any exception (logged). Returns false when fn threw.
    template <typename Fn>
    bool guarded(std::string_view where, Fn&& fn) noexcept {
        try {
            fn();
            return true;
        } catch (const std::exception& e) {
            log(Log::ERR, "exception in {}: {}", where, e.what());
        } catch (...) {
            log(Log::ERR, "unknown exception in {}", where);
        }
        return false;
    }

    // The union of Hyprland flag enumerators, unsigned all the way: two enumerators of a small or unfixed underlying type are
    // promoted to int before `|`, and a chain of them is a signed operand (bugprone-signed-bitwise, clang-tidy 23).
    template <typename... Flags>
    constexpr unsigned flagsOf(Flags... flags) noexcept {
        return (0U | ... | static_cast<unsigned>(flags));
    }

    // A key listener's body (Event::bus()->m_events.input.keyboard.key): guarded, and with every log line off while it runs,
    // whatever it calls (core/Quiet.hpp; compositor/tests/QuietTest.cpp fails on a key listener without it).
    template <typename Fn, typename Event, typename Info>
    void keyPath(std::string_view /*where*/, Fn&& fn, const Event& event, Info& info) noexcept {
        quiet::runKeyPath(std::forward<Fn>(fn), event, info);
    }

} // namespace gf
