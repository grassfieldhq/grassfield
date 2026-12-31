#include "Ipc.hpp"

#include "AppmenuServer.hpp"
#include "ClientChrome.hpp"
#include "CapturePointer.hpp"
#include "CursorRefresh.hpp"
#include "DesktopFocus.hpp"
#include "DropDraw.hpp"
#include "FrameProbe.hpp"
#include "LayerPointer.hpp"
#include "Minimize.hpp"
#include "MonitorPresented.hpp"
#include "MonitorReapply.hpp"
#include "KeepOnTop.hpp"
#include "Overview.hpp"
#include "OverviewFocus.hpp"
#include "Plugin.hpp"
#include "Sprout.hpp"
#include "PresentationPointer.hpp"
#include "Surfaces.hpp"
#include "Stages.hpp"
#include "Tiling.hpp"
#include "Titlebar.hpp"
#include "ToplevelDrag.hpp"
#include "WindowRim.hpp"
#include "core/Drop.hpp"
#include "core/Minimize.hpp"
#include "core/Overview.hpp"
#include "core/OverviewFocus.hpp"
#include "core/Protocol.hpp"
#include "core/FileProbe.hpp"
#include "core/FrameLog.hpp"
#include "core/MonitorPresented.hpp"
#include "core/Stages.hpp"

#include <hyprland/src/desktop/state/WindowState.hpp>
#include "HyprCompat.hpp"
#include <hyprland/src/layout/target/Target.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopTimer.hpp>

#include <lua.hpp>

#include <algorithm>
#include <array>
#include <chrono>
#include <span>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <optional>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

namespace gf::ipc {

    namespace {
        struct SEvents {
            events::CEventThrottle           throttle;
            SP<CEventLoopTimer>              timer;    // shared: CEventLoopManager holds a strong reference too (stopEvents removes it before dlclose)
            std::optional<events::TimePoint> armedFor; // when the timer fires, if armed
            bool                             running       = false;
            uint64_t                         seenCoalesced = 0;
        };

        // Constructed on first use inside a guarded call (R13); stopEvents() removes the timer before dlclose.
        SEvents& evs() {
            static SEvents s;
            return s;
        }

        void postNow(const std::string& json) {
            compat::postIpcEvent(std::string{gfc::kEventName}, json); // nothing while shutting down: nobody listens
        }

        void postAll(const std::vector<std::string>& payloads) {
            for (const auto& p : payloads)
                postNow(p);
        }

        // One line per power of ten (1, 10, 100, ...): a flood shows in the log without flooding it.
        void noteCoalesced() {
            auto&          s = evs();
            const uint64_t c = s.throttle.coalesced();
            if (c == s.seenCoalesced)
                return;
            s.seenCoalesced = c;
            if (events::isLogMilestone(c))
                log(Log::INFO, "events: {} superseded by a newer event of the same window before posting (coalesced, at most one per window per 100 ms)", c);
        }

        void schedule(events::TimePoint now);

        void onTimer() {
            guarded("event throttle timer", [] {
                auto& s = evs();
                s.armedFor.reset(); // CEventLoopTimer::call() disarms the timer before calling back
                if (!s.running)
                    return;
                const auto now = events::Clock::now();
                postAll(s.throttle.due(now));
                schedule(now);
            });
        }

        // Arms the timer for the next waiting event (only when that is earlier than what it is armed for).
        void schedule(events::TimePoint now) {
            auto&      s    = evs();
            const auto next = s.throttle.nextDue(now);
            if (!next || (s.armedFor && *s.armedFor <= *next))
                return;
            if (!g_pEventLoopManager) {
                postAll(s.throttle.drain()); // no event loop (should not happen): no coalescing, nothing lost
                return;
            }
            if (!s.timer) {
                s.timer = makeShared<CEventLoopTimer>(std::nullopt, [](const SP<CEventLoopTimer>& /*self*/, void* /*data*/) { onTimer(); }, nullptr);
                g_pEventLoopManager->addTimer(s.timer);
            }
            s.timer->updateTimeout(std::max<events::Duration>(*next - now, std::chrono::milliseconds(1)));
            s.armedFor = *next;
        }
    } // namespace

    void postEvent(events::Key key, std::string json) {
        auto& s = evs();
        if (!s.running) {
            postNow(json); // before startEvents() or while unloading: no timer may be created
            return;
        }
        const auto now = events::Clock::now();
        postAll(s.throttle.submit(key, std::move(json), now));
        noteCoalesced();
        schedule(now);
    }

    void startEvents() {
        evs().running = true;
    }

    void stopEvents() {
        auto& s   = evs();
        s.running = false;
        if (s.timer) {
            if (g_pEventLoopManager)
                g_pEventLoopManager->removeTimer(s.timer);
            s.timer.reset();
        }
        s.armedFor.reset();
        postAll(s.throttle.drain()); // the final state of every key still reaches the shell
    }

    bool minimizeAvailable() {
        const auto& s = state();
        return s.luaMinimizeRegistered && s.luaRestoreRegistered && minimizer::ready();
    }

    bool minimizeEffectAvailable() {
        return minimizeAvailable() && state().luaConfigRegistered;
    }

    bool appmenuAvailable() {
        return state().luaAppmenuRegistered && appmenuServer::ready();
    }

    bool overviewAvailable() {
        return state().luaOverviewRegistered && overviewer::ready();
    }

    bool stagesAvailable() {
        return state().luaStagesRegistered && state().luaConfigRegistered && state().hyprctlStagesCommand != nullptr && stager::ready();
    }

    bool cursorRefreshAvailable() {
        return state().luaCursorRefreshRegistered && cursorRefresh::ready();
    }

    bool overviewFocusAvailable() {
        return state().luaOverviewFocusRegistered && overviewFocus::ready();
    }

    bool tilingAvailable() {
        return state().luaTileRegistered && state().luaConfigRegistered;
    }

    bool tilingArrangeAvailable() {
        return tilingAvailable() && state().luaArrangeRegistered && state().hyprctlTilingCommand != nullptr && tiler::ready();
    }

    bool tileHoverAvailable() {
        return tilingAvailable() && state().luaTilePopoverRegistered && state().luaMoveToRegistered;
    }

    bool tilingGroupsAvailable() {
        return tilingArrangeAvailable() && state().luaGroupFrontRegistered;
    }

    bool tilingSplitAvailable() {
        return tilingArrangeAvailable() && state().luaSplitRegistered && state().luaUnsplitRegistered;
    }

    bool sharedEdgeAvailable() {
        return tilingArrangeAvailable(); // the pointer listeners are the plugin's own (main.cpp), the drag the tile records'
    }

    bool customLayoutsAvailable() {
        return tilingArrangeAvailable() && state().luaLayoutsRegistered;
    }

    bool dragLayoutsAvailable() {
        return customLayoutsAvailable() && state().luaActiveLayoutsRegistered && state().luaLayoutStripRegistered;
    }

    bool keepOnTopAvailable() {
        return state().luaKeepRegistered && keepOnTop::ready();
    }

    bool monitorReapplyAvailable() {
        return state().luaMonitorsReapplyRegistered && monitorReapply::ready();
    }

    bool sproutAvailable() {
        return state().luaSproutRegistered && sprouter::ready();
    }

    bool monitorPresentedAvailable() {
        return state().hyprctlPresentedCommand != nullptr && monitorPresented::ready();
    }

    namespace {
        std::string currentCapabilities() {
            const auto features = gfc::features(minimizeAvailable(), state().luaConfigRegistered, appmenuAvailable(), overviewAvailable(), desktopFocus::ready(),
                                                stagesAvailable(), stager::enabled(), cursorRefreshAvailable(), overviewFocusAvailable(), minimizeEffectAvailable(),
                                                tilingAvailable(), layerPointer::ready(), state().luaConfigRegistered, chrome::ready(),
                                                frameProbe::ready() && state().hyprctlFramesCommand != nullptr && state().hyprctlFramesStartCommand != nullptr,
                                                appmenuAvailable(), tilingArrangeAvailable(), tileHoverAvailable(), tilingGroupsAvailable(),
                                                sharedEdgeAvailable(), tilingSplitAvailable(), toplevelDrag::ready(), monitorReapplyAvailable(),
                                                monitorPresentedAvailable(), state().luaConfigRegistered, customLayoutsAvailable(), dragLayoutsAvailable(), keepOnTopAvailable(),
                                                state().luaConfigRegistered, sproutAvailable(), state().luaTilesFollowRegistered,
                                                state().luaGroupMoveRegistered && state().luaGroupFormRegistered && state().luaGroupJoinRegistered);
            return gfc::capabilitiesJson(features);
        }
    } // namespace

    void postCapabilities() {
        postEvent(events::Key{.channel = events::Channel::Capabilities, .id = 0}, currentCapabilities());
    }

    void postMinimizeRequest(uint64_t address) {
        postEvent(events::Key{.channel = events::Channel::MinimizeRequest, .id = address}, gfc::minimizeRequestJson(std::format("{:x}", address)));
    }

    void postWithdrawn() {
        postNow(gfc::capabilitiesJson({}));
    }

    namespace {
        // Lua C functions report errors with longjmp, so their own frames hold only trivially destructible
        // values: the arguments are copied into these plain structs with non-raising Lua calls (lua_type,
        // lua_tolstring on strings, lua_tonumberx), and all C++ work runs in separate noexcept functions that
        // have returned before any further Lua call.
        template <size_t N>
        struct SLuaString {
            std::array<char, N> text{};
            size_t              size = 0;
            bool                ok   = false;

            std::string_view    view() const {
                return {text.data(), size};
            }
        };

        template <size_t N>
        SLuaString<N> readString(lua_State* L, int idx) {
            SLuaString<N> out;
            if (lua_type(L, idx) != LUA_TSTRING)
                return out;
            size_t      len = 0;
            const char* s   = lua_tolstring(L, idx, &len);
            if (!s || len >= N)
                return out;
            std::memcpy(out.text.data(), s, len);
            out.size = len;
            out.ok   = true;
            return out;
        }

        struct SWindowCall {
            SLuaString<24>        address;     // "0x" + 16 hex digits fits
            std::array<double, 4> rect{};      // x, y, w, h (layout coordinates)
            bool                  rectOk = false;
        };

        SWindowCall readWindowCall(lua_State* L) {
            SWindowCall call;
            call.address = readString<24>(L, 1);
            call.rectOk  = true;
            for (int i = 0; i < 4; ++i) {
                int isNumber = 0;
                if (lua_type(L, 2 + i) != LUA_TNUMBER) {
                    call.rectOk = false;
                    break;
                }
                call.rect[static_cast<size_t>(i)] = lua_tonumberx(L, 2 + i, &isNumber);
                if (!isNumber) {
                    call.rectOk = false;
                    break;
                }
            }
            return call;
        }

        void windowCallNoThrow(const SWindowCall& call, bool isMinimize) noexcept {
            guarded(isMinimize ? "hl.plugin.grassfield.minimize" : "hl.plugin.grassfield.restore", [&] {
                const auto address = call.address.ok ? minimize::parseAddress(call.address.view()) : std::nullopt;
                if (!address) {
                    logRequest(Log::WARN, "{}: rejected: invalid window address", isMinimize ? "minimize" : "restore");
                    return;
                }
                std::optional<minimize::Box> target;
                if (call.rectOk)
                    target = minimizer::validTarget(minimize::Box{call.rect[0], call.rect[1], call.rect[2], call.rect[3]});
                if (!target)
                    logRequest(Log::INFO, "{} {:x}: no valid Dock rectangle, no animation", isMinimize ? "minimize" : "restore", *address);
                if (isMinimize)
                    minimizer::minimize(*address, target);
                else
                    minimizer::restore(*address, target);
            });
        }

        using SConfigValue = SLuaString<gfc::kMaxConfigValueBytes + 1>;

        void configNoThrow(const SLuaString<64>& key, const SConfigValue& value) noexcept {
            guarded("hl.plugin.grassfield.config", [&] {
                if (key.ok && value.ok && key.view() == gf::stages::kConfigStagesEnabled) {
                    const auto on = gf::stages::parseStagesEnabled(key.view(), value.view());
                    if (!on || !stagesAvailable()) {
                        logRequest(Log::WARN, "config: rejected ({} = true|false, and only while Stages is available)", gf::stages::kConfigStagesEnabled);
                        return;
                    }
                    const bool changed = stager::enabled() != *on;
                    stager::setEnabled(*on);
                    logRequest(Log::INFO, "config: {} = {}", gf::stages::kConfigStagesEnabled, value.view());
                    if (changed)
                        postCapabilities(); // "stages" appears or goes away
                    return;
                }
                if (key.ok && value.ok && key.view() == minimize::kConfigMinimizeEffect) {
                    const auto effect = minimize::parseEffect(key.view(), value.view());
                    if (!effect || !minimizeEffectAvailable()) {
                        logRequest(Log::WARN, "config: rejected ({} = drop|fold|shrink|fade, and only while minimize is available)", minimize::kConfigMinimizeEffect);
                        return;
                    }
                    minimizer::setEffect(*effect);
                    logRequest(Log::INFO, "config: {} = {}", minimize::kConfigMinimizeEffect, value.view());
                    return;
                }
                // The drop's two switches (core/Drop.hpp, ADR-0126): the next drop takes them.
                if (key.ok && value.ok && (key.view() == drop::kConfigNeck || key.view() == drop::kConfigPlain)) {
                    const auto style = drop::styleWith(dropper::style(), key.view(), value.view());
                    if (!style || !minimizeEffectAvailable()) {
                        logRequest(Log::WARN, "config: rejected ({} = true|false, and only while minimize is available)", key.view());
                        return;
                    }
                    dropper::setStyle(*style);
                    logRequest(Log::INFO, "config: {} = {}", key.view(), value.view());
                    return;
                }
                // The appearance the chrome follows (audit UX-06): every titlebar is drawn again in its palette, every rim comes
                // (dark) or goes (light).
                if (key.ok && value.ok && key.view() == gfc::kConfigAppearance) {
                    const auto appearance = gfc::parseAppearance(key.view(), value.view());
                    if (!appearance) {
                        logRequest(Log::WARN, "config: rejected ({} = dark|light)", gfc::kConfigAppearance);
                        return;
                    }
                    const bool changed = state().appearance.push(*appearance);
                    logRequest(Log::INFO, "config: {} = {}", gfc::kConfigAppearance, value.view());
                    if (changed) {
                        CGrassfieldTitlebar::onAppearanceChanged();
                        CGrassfieldRim::onAppearanceChanged(); // the dark appearance's inner rim comes or goes
                    }
                    return;
                }
                // The capsule (feature "capsule"; R-4.1.5, R-4.1.3, R-4.1.8): its side, and the accent it and the horizon line take.
                if (key.ok && value.ok && key.view() == gfc::kConfigControlsSide) {
                    const auto right = gfc::parseControlsRight(key.view(), value.view());
                    if (!right) {
                        logRequest(Log::WARN, "config: rejected ({} = left|right)", gfc::kConfigControlsSide);
                        return;
                    }
                    const bool changed     = state().controlsRight != *right;
                    state().controlsRight  = *right;
                    logRequest(Log::INFO, "config: {} = {}", gfc::kConfigControlsSide, value.view());
                    if (changed)
                        CGrassfieldTitlebar::onAppearanceChanged();
                    return;
                }
                if (key.ok && value.ok && key.view() == gfc::kConfigAccentColors) {
                    const auto colours = titlebar::parseAccentColors(value.view());
                    if (!colours) {
                        logRequest(Log::WARN, "config: rejected ({} = three lower-case #rrggbb joined by commas)", gfc::kConfigAccentColors);
                        return;
                    }
                    const bool changed = !(state().accent == *colours);
                    state().accent     = *colours;
                    logRequest(Log::INFO, "config: {} = {}", gfc::kConfigAccentColors, value.view());
                    if (changed)
                        CGrassfieldTitlebar::onAppearanceChanged();
                    return;
                }
                if (key.ok && value.ok && presentation::config(key.view(), value.view()))
                    return;
                // Window tiling (core/Tiling.hpp): the switches of Desktop & Dock > Windows (tiling.md TL32).
                if (const auto sw = key.ok && value.ok ? tiling::switchOf(key.view()) : std::nullopt) {
                    const auto on = tiling::parseBool(value.view());
                    if (!on) {
                        logRequest(Log::WARN, "config: rejected ({} = true|false)", key.view());
                        return;
                    }
                    logRequest(Log::INFO, "config: {} = {}", key.view(), value.view());
                    switch (*sw) {
                        case tiling::Switch::Edges: state().tilingDrag.edges = *on; break;
                        case tiling::Switch::MenuBar: state().tilingDrag.menuBar = *on; break;
                        case tiling::Switch::AltDrag: state().tilingDrag.altDrag = *on; break;
                        case tiling::Switch::Join: state().tilingDrag.join = *on; break;
                        case tiling::Switch::ShiftDrag: state().tilingDrag.shiftDrag = *on; break;
                        case tiling::Switch::Strip: state().tilingDrag.strip = *on; break;
                        case tiling::Switch::Margins:
                            if (state().tilingMargins != *on) {
                                state().tilingMargins = *on;
                                tiler::marginsChanged(); // every tiled window placed again (tiling.md TL2)
                            }
                            break;
                        case tiling::Switch::Layouts: state().tilingLayouts = *on; break;
                        case tiling::Switch::Suggestions:
                            state().tilingSuggestions = *on;
                            if (!*on)
                                tiler::suggestionsOff(); // the pending one ends with the switch (TL32)
                            break;
                    }
                    return;
                }
                const auto action = key.ok && value.ok ? gfc::parseDoubleClickAction(key.view(), value.view()) : std::nullopt;
                if (!action) {
                    logRequest(Log::WARN, "config: rejected (only {} = zoom|minimize|none|fill, {} = dark|light, {} = true|false, {} = fold|shrink|fade and the tiling keys are accepted)",
                               gfc::kConfigTitlebarDoubleClick, gfc::kConfigAppearance, gf::stages::kConfigStagesEnabled, minimize::kConfigMinimizeEffect);
                    return;
                }
                state().doubleClickAction = *action;
                logRequest(Log::INFO, "config: {} = {}", gfc::kConfigTitlebarDoubleClick, value.view());
            });
        }

        void helloNoThrow() noexcept {
            guarded("hl.plugin.grassfield.hello", [] { postCapabilities(); });
        }

        void appmenuNoThrow(const SLuaString<24>& address) noexcept {
            guarded("hl.plugin.grassfield.appmenu", [&] {
                const auto window = address.ok ? minimize::parseAddress(address.view()) : std::nullopt;
                if (!window) {
                    logRequest(Log::WARN, "appmenu: rejected: invalid window address");
                    return;
                }
                if (!appmenuServer::announce(*window))
                    logRequest(Log::WARN, "appmenu: no mapped window {:x} (or appmenu inactive)", *window);
            });
        }

        // The payload is copied out of Lua like every argument (fixed-size, trivially destructible); one byte more than
        // the limit so that an oversized payload is recognized as such.
        using SOverviewPayload = SLuaString<gf::overview::kMaxPayloadBytes + 1>;

        void overviewNoThrow(const SOverviewPayload& payload) noexcept {
            guarded("hl.plugin.grassfield.overview", [&] {
                if (!payload.ok) {
                    logRequest(Log::WARN, "overview: rejected: the argument must be a JSON string of at most {} bytes", gf::overview::kMaxPayloadBytes);
                    overviewer::refuse(gf::overview::Reason::Invalid);
                    return;
                }
                const auto request = gf::overview::parseRequest(payload.view());
                if (!request) {
                    logRequest(Log::WARN, "overview: rejected: {}", request.error());
                    overviewer::refuse(gf::overview::Reason::Invalid);
                    return;
                }
                overviewer::request(*request);
            });
        }

        // Copied out of Lua like the overview payload (fixed-size, trivially destructible), one byte over the limit.
        using SStagesPayload = SLuaString<gf::stages::kMaxPayloadBytes + 1>;

        void stagesNoThrow(const SStagesPayload& payload) noexcept {
            guarded("hl.plugin.grassfield.stages", [&] {
                if (!payload.ok) {
                    logRequest(Log::WARN, "stages: rejected: the argument must be a JSON string of at most {} bytes", gf::stages::kMaxPayloadBytes);
                    stager::refuse(gf::stages::Reason::Invalid);
                    return;
                }
                const auto request = gf::stages::parseRequest(payload.view());
                if (!request) {
                    logRequest(Log::WARN, "stages: rejected: {}", request.error());
                    stager::refuse(gf::stages::Reason::Invalid);
                    return;
                }
                stager::request(*request);
            });
        }

        // Copied out of Lua like the overview payload (fixed-size, trivially destructible), one byte over the limit.
        using SOverviewFocusPayload = SLuaString<gf::overviewfocus::kMaxPayloadBytes + 1>;

        void overviewFocusNoThrow(const SOverviewFocusPayload& payload) noexcept {
            guarded("hl.plugin.grassfield.overview_focus", [&] {
                if (!payload.ok) {
                    logRequest(Log::WARN, "overview focus: rejected: the argument must be a JSON string of at most {} bytes", gf::overviewfocus::kMaxPayloadBytes);
                    overviewFocus::refuse();
                    return;
                }
                const auto request = gf::overviewfocus::parseRequest(payload.view());
                if (!request) {
                    logRequest(Log::WARN, "overview focus: rejected: {}", request.error());
                    overviewFocus::refuse();
                    return;
                }
                overviewFocus::request(*request);
            });
        }

        void cursorRefreshNoThrow() noexcept {
            guarded("hl.plugin.grassfield.cursor_refresh", [] { cursorRefresh::request(); });
        }

        // Pushes the result of hl.dsp.no_op() so that `hl.dispatch(hl.plugin.grassfield.hello())` (what
        // `hyprctl dispatch` / Quickshell's Hyprland.dispatch() evaluate under the Lua config) succeeds.
        // Pushes nothing if the dispatcher can't be obtained. Only trivially destructible values live in
        // this frame, because Lua reports errors with longjmp.
        int pushNoOpDispatcher(lua_State* L) {
            const int top = lua_gettop(L);

            const int hlType = lua_getglobal(L, "hl");
            if (hlType != LUA_TTABLE && hlType != LUA_TUSERDATA) {
                lua_settop(L, top);
                return 0;
            }
            const int dspType = lua_getfield(L, -1, "dsp");
            if (dspType != LUA_TTABLE && dspType != LUA_TUSERDATA) {
                lua_settop(L, top);
                return 0;
            }
            if (lua_getfield(L, -1, "no_op") != LUA_TFUNCTION) {
                lua_settop(L, top);
                return 0;
            }
            if (lua_pcall(L, 0, 1, 0) != LUA_OK) {
                lua_settop(L, top);
                return 0;
            }

            lua_replace(L, top + 1); // result replaces `hl`
            lua_settop(L, top + 1);
            return 1;
        }

        // Pushes the result of hl.dsp.window.fullscreen({ mode = <mode> }): Hyprland's own dispatcher, the one the Full Screen and
        // Zoom keys of bindings.lua dispatched before window_size. Pushes nothing if it can't be obtained (bindings.lua then falls
        // back to that dispatcher itself). Only trivially destructible values live in this frame (Lua reports errors with
        // longjmp).
        int pushFullscreenDispatcher(lua_State* L, const char* mode) {
            const int top = lua_gettop(L);

            const int hlType = lua_getglobal(L, "hl");
            if (hlType != LUA_TTABLE && hlType != LUA_TUSERDATA) {
                lua_settop(L, top);
                return 0;
            }
            const int dspType = lua_getfield(L, -1, "dsp");
            if (dspType != LUA_TTABLE && dspType != LUA_TUSERDATA) {
                lua_settop(L, top);
                return 0;
            }
            const int windowType = lua_getfield(L, -1, "window");
            if (windowType != LUA_TTABLE && windowType != LUA_TUSERDATA) {
                lua_settop(L, top);
                return 0;
            }
            if (lua_getfield(L, -1, "fullscreen") != LUA_TFUNCTION) {
                lua_settop(L, top);
                return 0;
            }
            lua_createtable(L, 0, 1);
            lua_pushstring(L, mode);
            lua_setfield(L, -2, "mode");
            if (lua_pcall(L, 1, 1, 0) != LUA_OK) {
                lua_settop(L, top);
                return 0;
            }

            lua_replace(L, top + 1); // result replaces `hl`
            lua_settop(L, top + 1);
            return 1;
        }

        int luaHello(lua_State* L) {
            helloNoThrow();
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.minimize(address, x, y, w, h): address "0x<hex>" of a mapped window; the rect is
        // the Dock tile (layout coordinates) the window shrinks into. Untrusted: validated, never interpolated.
        int luaMinimize(lua_State* L) {
            const SWindowCall call = readWindowCall(L);
            windowCallNoThrow(call, true);
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.restore(address, x, y, w, h): the rect is the Dock tile it grows from.
        int luaRestore(lua_State* L) {
            const SWindowCall call = readWindowCall(L);
            windowCallNoThrow(call, false);
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.sprout(appIds, x, y, w, h) (feature sprout, ADR-0078): a launch from the Dock tile (x, y, w, h,
        // layout coordinates); `appIds` up to gfc::kSproutMaxIds ids separated by one space. Untrusted: copied out of Lua with
        // a fixed limit, each id and the tile validated in core/Sprout (announce), never interpolated. Only trivially
        // destructible values live in this frame (Lua reports errors with longjmp).
        struct SSproutCall {
            SLuaString<gfc::kSproutMaxIds * 256> ids;
            std::array<double, 4>                rect{};
            bool                                 rectOk = false;
        };

        void sproutNoThrow(const SSproutCall& call) noexcept {
            guarded("hl.plugin.grassfield.sprout", [&] {
                std::array<std::string_view, gfc::kSproutMaxIds> ids{};
                std::size_t                                      count = 0;
                bool                                             ok    = call.ids.ok && call.rectOk && call.ids.size > 0;
                for (std::string_view rest = call.ids.view(); ok && !rest.empty();) {
                    const auto space = rest.find(' ');
                    if (count == ids.size()) {
                        ok = false;
                        break;
                    }
                    ids[count++] = rest.substr(0, space);
                    rest         = space == std::string_view::npos ? std::string_view{} : rest.substr(space + 1);
                }
                if (!ok || !sprouter::announce(std::span{ids.data(), count}, minimize::Box{call.rect[0], call.rect[1], call.rect[2], call.rect[3]}))
                    logRequest(Log::WARN, "sprout: rejected (up to {} app ids separated by one space, and a tile on a monitor)", gfc::kSproutMaxIds);
            });
        }

        void homesNoThrow(const SLuaString<drop::kMaxHomesBytes>& text) noexcept {
            guarded("hl.plugin.grassfield.homes", [&] {
                if (!text.ok) {
                    logRequest(Log::WARN, "homes: rejected: not a text, or too long");
                    return;
                }
                minimizer::setHomes(drop::parseHomes(text.view()));
            });
        }

        // hl.plugin.grassfield.homes(text): where the windows go when they close (ADR-0126).
        int luaHomes(lua_State* L) {
            homesNoThrow(readString<drop::kMaxHomesBytes>(L, 1));
            return pushNoOpDispatcher(L);
        }

        int luaSprout(lua_State* L) {
            SSproutCall call;
            call.ids    = readString<gfc::kSproutMaxIds * 256>(L, 1);
            call.rectOk = true;
            for (int i = 0; i < 4; ++i) {
                int isNumber = 0;
                if (lua_type(L, 2 + i) != LUA_TNUMBER) {
                    call.rectOk = false;
                    break;
                }
                call.rect[static_cast<size_t>(i)] = lua_tonumberx(L, 2 + i, &isNumber);
                if (!isNumber) {
                    call.rectOk = false;
                    break;
                }
            }
            sproutNoThrow(call);
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.config(key, value): allowlisted settings only.
        int luaConfig(lua_State* L) {
            const auto key   = readString<64>(L, 1);
            const auto value = readString<gfc::kMaxConfigValueBytes + 1>(L, 2);
            configNoThrow(key, value);
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.tile(address, place): Window > Move & Resize (core/Tiling.hpp names, or "previous").
        // Untrusted: both strings are copied out of Lua with fixed limits; the address is compared with the live windows.
        int luaTile(lua_State* L) {
            const auto address = readString<24>(L, 1);
            const auto place   = readString<24>(L, 2); // "right-two-thirds" is 16 characters
            guarded("hl.plugin.grassfield.tile", [&] {
                if (!address.ok || !place.ok) {
                    logRequest(Log::WARN, "tile: rejected: invalid arguments");
                    return;
                }
                tiler::tileRequest(address.view(), place.view());
            });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.window_size(mode): the Full Screen and Zoom keys (bindings.lua; ADR-0040 step 1b's review: they
        // zoomed About This Computer, whose Window menu greys Zoom and Enter Full Screen). Returns Hyprland's own
        // hl.dsp.window.fullscreen({ mode = mode }), or a no-op when the focused window is of fixed size and not in that mode
        // (tiler::sizeKeyActs). Zoom is Fill (ADR-0036 D78): for "maximized" the plugin zooms the focused window itself
        // (tiler::zoomFocused: Fill, its box from before, out of Hyprland's maximized mode into Fill) and returns the no-op;
        // Hyprland's dispatcher only when the zoom stays Hyprland's (no window-tiling, client chrome's own zoom, full
        // screen). Untrusted: the mode is copied with a fixed limit and parsed strictly; anything else is a no-op.
        int luaWindowSize(lua_State* L) {
            const auto mode = readString<16>(L, 1);
            bool       act  = false;
            bool       zoom = false;
            guarded("hl.plugin.grassfield.window_size", [&] {
                const auto parsed = mode.ok ? tiling::parseSizeMode(mode.view()) : std::nullopt;
                if (!parsed) {
                    logRequest(Log::WARN, "window_size: rejected: the mode must be \"fullscreen\" or \"maximized\"");
                    return;
                }
                zoom = *parsed == tiling::SizeMode::Maximized;
                act  = tiler::sizeKeyActs(*parsed);
                if (act && zoom)
                    act = tiler::zoomFocused() == tiling::ZoomStep::Hyprland;
            });
            return act ? pushFullscreenDispatcher(L, zoom ? "maximized" : "fullscreen") : pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.keyboard_holder() (CIO-08): forwarding.lua decides a forwarded chord by the surface that
        // receives it, the keyboard's holder, not by the active window (Hyprland keeps that while a shell panel such as Search
        // holds the keys). Read only. Only trivially destructible values live in this frame (Lua reports errors with longjmp).
        int luaKeyboardHolder(lua_State* L) {
            std::array<char, 7 + gfc::kMaxHolderClass> out{};
            size_t                                     size = 0;
            guarded("hl.plugin.grassfield.keyboard_holder", [&] {
                const auto put = [&](std::string_view text) {
                    const auto n = std::min(text.size(), out.size() - size);
                    std::memcpy(out.data() + size, text.data(), n);
                    size += n;
                };
                const auto owner = surfaces::ownerOf(surfaces::keyboardFocus());
                if (owner.layer) {
                    // With the layer's namespace: the desktop and Search want another meaning of one chord (Super+Backspace).
                    put("layer:");
                    put(std::string_view{owner.layer->m_namespace}.substr(0, gfc::kMaxHolderClass));
                } else if (owner.window) {
                    put("window:");
                    put(std::string_view{gf::compat::appClass(owner.window)}.substr(0, gfc::kMaxHolderClass));
                } else {
                    put("none");
                }
            });
            if (size == 0) {
                std::memcpy(out.data(), "none", 4);
                size = 4;
            }
            lua_pushlstring(L, out.data(), size);
            return 1;
        }

        // hl.plugin.grassfield.typing(): read only.
        int luaTyping(lua_State* L) {
            bool typing = false;
            guarded("hl.plugin.grassfield.typing", [&] { typing = state().typing.active(monotonicMs()); });
            lua_pushboolean(L, typing ? 1 : 0);
            return 1;
        }

        // The file probes (CIO-03, CIO-10): the config's Lua asks them instead of forking a shell on Hyprland's main thread.
        // Arguments are copied out of Lua with fixed limits; the result is built into a static scratch (no non-trivial value
        // in the frame of a function that pushes onto the Lua stack, which reports errors with longjmp), then pushed.
        std::string& probeScratch() {
            static std::string scratch;
            return scratch;
        }

        std::vector<std::string>& probeList() {
            static std::vector<std::string> list;
            return list;
        }

        int luaFileIdentity(lua_State* L) {
            const auto path = readString<fileprobe::kMaxPath>(L, 1);
            bool       found = false;
            guarded("hl.plugin.grassfield.file_identity", [&] {
                const auto id = path.ok ? fileprobe::identity(path.view()) : std::nullopt;
                found         = id.has_value();
                probeScratch() = id.value_or(std::string{});
            });
            if (!found) {
                lua_pushnil(L);
                return 1;
            }
            lua_pushlstring(L, probeScratch().data(), probeScratch().size());
            return 1;
        }

        int luaReadFile(lua_State* L) {
            const auto path  = readString<fileprobe::kMaxPath>(L, 1);
            const auto limit = lua_type(L, 2) == LUA_TNUMBER ? lua_tointeger(L, 2) : static_cast<lua_Integer>(fileprobe::kMaxRead);
            bool       found = false;
            guarded("hl.plugin.grassfield.read_file", [&] {
                const auto max  = static_cast<size_t>(std::clamp<lua_Integer>(limit, 0, static_cast<lua_Integer>(fileprobe::kMaxRead)));
                const auto text = path.ok ? fileprobe::readRegular(path.view(), max) : std::nullopt;
                found           = text.has_value();
                probeScratch()  = text.value_or(std::string{});
            });
            if (!found) {
                lua_pushnil(L);
                return 1;
            }
            lua_pushlstring(L, probeScratch().data(), probeScratch().size());
            return 1;
        }

        int luaListFiles(lua_State* L) {
            const auto dir    = readString<fileprobe::kMaxPath>(L, 1);
            const auto suffix = readString<16>(L, 2);
            guarded("hl.plugin.grassfield.list_files", [&] {
                probeList() = dir.ok && suffix.ok ? fileprobe::listPlainFiles(dir.view(), suffix.view()) : std::vector<std::string>{};
            });
            const auto& names = probeList();
            lua_createtable(L, static_cast<int>(names.size()), 0);
            for (size_t i = 0; i < names.size(); ++i) {
                lua_pushlstring(L, names[i].data(), names[i].size());
                lua_rawseti(L, -2, static_cast<lua_Integer>(i) + 1);
            }
            return 1;
        }

        // hl.plugin.grassfield.settle(address) (CIO-17): the window's layout target takes its goal box now (warpPositionSize,
        // as a drag step does). Untrusted: the address is compared with the live windows; a window that is not mapped and
        // floating is left alone.
        int luaSettle(lua_State* L) {
            const auto address = readString<24>(L, 1);
            guarded("hl.plugin.grassfield.settle", [&] {
                const auto id = address.ok ? minimize::parseAddress(address.view()) : std::nullopt;
                if (!id || !Desktop::windowState())
                    return;
                for (const auto& w : Desktop::windowState()->windows()) {
                    if (!w || reinterpret_cast<uintptr_t>(w.get()) != *id)
                        continue;
                    if (gf::compat::mapped(w) && gf::compat::isFloating(w)) {
                        if (const auto target = w->layoutTarget())
                            target->warpPositionSize();
                    }
                    return;
                }
            });
            return 0;
        }

        // hl.plugin.grassfield.capture_pointer(on) (core/CapturePointer.hpp): the camera pointer while `on` is true and a capture
        // toolbar is mapped. Untrusted: only Lua's truth of the first argument is read (nil and false are off).
        int luaCapturePointer(lua_State* L) {
            const bool on = lua_toboolean(L, 1) != 0;
            guarded("hl.plugin.grassfield.capture_pointer", [&] { capturePointer::arm(on); });
            return 0;
        }

        // hl.plugin.grassfield.monitors_reapply(name) (feature monitor-reapply; audit 2026-11-30, 2.1-2.3): the monitor's rule
        // applied again in full and its output really turned on again, on the event loop (MonitorReapply.hpp). `name` nil or
        // "": every monitor; a string: exactly that monitor (an unknown name does nothing). Returns a boolean: true when a
        // reapply was scheduled. Untrusted: copied out of Lua with a fixed limit, validated in core/MonitorReapply. Only
        // trivially destructible values live in this frame (Lua reports errors with longjmp).
        int luaMonitorsReapply(lua_State* L) {
            const bool none = lua_isnoneornil(L, 1);
            const auto name = readString<tiling::kMaxOutputName + 1>(L, 1);
            bool       done = false;
            guarded("hl.plugin.grassfield.monitors_reapply", [&] {
                if (!none && !name.ok) {
                    logRequest(Log::WARN, "monitors_reapply: rejected: the argument must be nil or a monitor name of at most {} characters", tiling::kMaxOutputName);
                    return;
                }
                done = monitorReapply::request(none ? std::string_view{} : name.view());
            });
            lua_pushboolean(L, done ? 1 : 0);
            return 1;
        }

        // hl.plugin.grassfield.arrange(json): a layout of the catalogue filled with windows (docs/specs/tiling.md TL6).
        // Untrusted: copied out of Lua with a fixed limit, parsed strictly (core/Tiling.hpp parseArrange), the windows and
        // the output compared with the live ones.
        int luaArrange(lua_State* L) {
            const auto payload = readString<tiling::kMaxArrangeBytes + 1>(L, 1);
            guarded("hl.plugin.grassfield.arrange", [&] {
                if (!payload.ok) {
                    logRequest(Log::WARN, "arrange: rejected: not a string of at most {} bytes", tiling::kMaxArrangeBytes);
                    tiler::arrangeRequest(""); // posts the refusal (reason invalid)
                    return;
                }
                tiler::arrangeRequest(payload.view());
            });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.layouts(json): the person's own layouts, the whole set (docs/specs/tiling.md TL36). Untrusted:
        // copied out of Lua with a fixed limit, parsed strictly (core/Tiling.hpp parseLayouts).
        int luaLayouts(lua_State* L) {
            const auto payload = readString<tiling::kMaxLayoutsBytes + 1>(L, 1);
            guarded("hl.plugin.grassfield.layouts", [&] {
                if (!payload.ok) {
                    logRequest(Log::WARN, "layouts: rejected: not a string of at most {} bytes", tiling::kMaxLayoutsBytes);
                    tiler::layoutsRequest(""); // posts the refusal (reason invalid)
                    return;
                }
                tiler::layoutsRequest(payload.view());
            });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.active_layouts(json): the active layout of the Desktop each output shows (docs/specs/tiling.md TL38,
        // TL39). Untrusted: copied out of Lua with a fixed limit, parsed strictly (core/DragLayouts.hpp parseActiveLayouts).
        int luaActiveLayouts(lua_State* L) {
            const auto payload = readString<tiling::kMaxActiveBytes + 1>(L, 1);
            guarded("hl.plugin.grassfield.active_layouts", [&] {
                if (!payload.ok) {
                    logRequest(Log::WARN, "active_layouts: rejected: not a string of at most {} bytes", tiling::kMaxActiveBytes);
                    return;
                }
                tiler::activeLayoutsRequest(payload.view());
            });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.layout_strip(json): where the shell drew the Layout Strip (TL40). Untrusted likewise (parseStrip).
        int luaLayoutStrip(lua_State* L) {
            const auto payload = readString<tiling::kMaxStripBytes + 1>(L, 1);
            guarded("hl.plugin.grassfield.layout_strip", [&] {
                if (!payload.ok) {
                    logRequest(Log::WARN, "layout_strip: rejected: not a string of at most {} bytes", tiling::kMaxStripBytes);
                    return;
                }
                tiler::layoutStripRequest(payload.view());
            });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.tile_popover(address): the tiling popover of that window, opened from the keyboard (TL26).
        // Untrusted: copied out of Lua with a fixed limit; the address is compared with the live windows.
        int luaTilePopover(lua_State* L) {
            const auto address = readString<24>(L, 1);
            guarded("hl.plugin.grassfield.tile_popover", [&] {
                if (!address.ok) {
                    logRequest(Log::WARN, "tile_popover: rejected: invalid arguments");
                    return;
                }
                CGrassfieldTitlebar::popoverRequest(address.view());
            });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.move_to(address, output): Window > Move to <display> and the next-display keys (TL23, TL26).
        // Untrusted: both strings are copied out of Lua with fixed limits; the output name is checked (core outputNameOk) and
        // compared with the live outputs, the address with the live windows.
        int luaMoveTo(lua_State* L) {
            const auto address = readString<24>(L, 1);
            const auto output  = readString<tiling::kMaxOutputName + 1>(L, 2);
            guarded("hl.plugin.grassfield.move_to", [&] {
                if (!address.ok || !output.ok) {
                    logRequest(Log::WARN, "move_to: rejected: invalid arguments");
                    tiler::moveToRequest("", ""); // posts the refusal (reason invalid, or locked)
                    return;
                }
                tiler::moveToRequest(address.view(), output.view());
            });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.group_front(address): the window's tile group comes forward with it (TL29: a window brought
        // forward from the Dock, the app switcher or the Overview). Untrusted: the address is compared with the live windows.
        int luaGroupFront(lua_State* L) {
            const auto address = readString<24>(L, 1);
            guarded("hl.plugin.grassfield.group_front", [&] {
                if (!address.ok) {
                    logRequest(Log::WARN, "group_front: rejected: invalid arguments");
                    tiler::groupFrontRequest(""); // posts the refusal (reason invalid, or locked)
                    return;
                }
                tiler::groupFrontRequest(address.view());
            });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.group_move(address): the joined group of that window follows the pointer until the button goes up (TL44).
        // Untrusted: the address is compared with the live windows.
        int luaGroupMove(lua_State* L) {
            const auto address = readString<24>(L, 1);
            guarded("hl.plugin.grassfield.group_move", [&] { tiler::groupMoveRequest(address.ok ? address.view() : std::string_view{}); });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.group_form(address, form): that group set out as columns, main or grid (TL44). Untrusted: as above, the form
        // one of three words.
        int luaGroupForm(lua_State* L) {
            const auto address = readString<24>(L, 1);
            const auto form    = readString<12>(L, 2);
            guarded("hl.plugin.grassfield.group_form", [&] {
                tiler::groupFormRequest(address.ok ? address.view() : std::string_view{}, form.ok ? form.view() : std::string_view{});
            });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.group_join(text): windows at their frames, in one joined group (TL44: a kept one opened again). Untrusted:
        // read whole or refused (core parseJoinPlaces), the addresses compared with the live windows.
        int luaGroupJoin(lua_State* L) {
            const auto text = readString<tiling::kMaxJoinBytes + 1>(L, 1);
            guarded("hl.plugin.grassfield.group_join", [&] { tiler::groupJoinRequest(text.ok ? text.view() : std::string_view{}); });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.keep(address, request): Keep on Top, "on", "off", "toggle", or "state" (the set is said again, the
        // address unread). Untrusted: the address is compared with the live windows.
        int luaKeep(lua_State* L) {
            const auto address = readString<24>(L, 1);
            const auto what    = readString<8>(L, 2);
            guarded("hl.plugin.grassfield.keep", [&] {
                if (!address.ok || !what.ok) {
                    logRequest(Log::WARN, "keep: rejected: invalid arguments");
                    return;
                }
                keepOnTop::request(address.view(), what.view());
            });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.tiles_follow(): the tiled windows follow the work area the person is changing (tiling.md TL42).
        int luaTilesFollow(lua_State* L) {
            guarded("hl.plugin.grassfield.tiles_follow", [] { tiler::followArea(); });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.split(address, side): Full Screen › Left or Right of Screen, a Split View Desktop (tiling.md TL33).
        // Untrusted: the address is compared with the live windows, the side with "left" and "right".
        int luaSplit(lua_State* L) {
            const auto address = readString<24>(L, 1);
            const auto side    = readString<8>(L, 2);
            guarded("hl.plugin.grassfield.split", [&] {
                if (!address.ok || !side.ok) {
                    logRequest(Log::WARN, "split: rejected: invalid arguments");
                    tiler::splitRequest("", ""); // posts the refusal (reason invalid, or locked)
                    return;
                }
                tiler::splitRequest(address.view(), side.view());
            });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.unsplit(address[, how]): a window leaves its Split View Desktop (TL33): Move Window to Desktop
        // ("desktop", or no second argument: Exit Full Screen, D44), Make Window Full Screen ("fullscreen") or Replace Tiled
        // Window ("replace"; step 6d, ADR-0036 D71). Untrusted: the address is compared with the live windows, `how` with
        // those three words.
        int luaUnsplit(lua_State* L) {
            const auto address = readString<24>(L, 1);
            const bool hasHow  = !lua_isnoneornil(L, 2);
            const auto how     = readString<16>(L, 2);
            guarded("hl.plugin.grassfield.unsplit", [&] {
                if (!address.ok || (hasHow && !how.ok)) {
                    logRequest(Log::WARN, "unsplit: rejected: invalid arguments");
                    tiler::unsplitRequest(""); // no window: posts the refusal (reason invalid, or locked)
                    return;
                }
                tiler::unsplitRequest(address.view(), hasHow ? how.view() : std::string_view{});
            });
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.appmenu(address): re-posts the appmenu event of a mapped window (the shell calls it
        // after a restart). Untrusted: the address is parsed and compared with the live windows.
        int luaAppmenu(lua_State* L) {
            const auto address = readString<24>(L, 1);
            appmenuNoThrow(address);
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.overview(json): live window transforms (docs/specs/overview.md "v2"). Untrusted: parsed
        // and validated strictly (core/Overview.*), windows compared with the live ones, rects checked against monitors.
        int luaOverview(lua_State* L) {
            const auto payload = readString<gf::overview::kMaxPayloadBytes + 1>(L, 1);
            overviewNoThrow(payload);
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.stages(json): Stages (docs/specs/stages.md "Shell contract"), only while the feature flag is
        // on. Untrusted: parsed and validated strictly (core/Stages.*), monitors, windows and stages compared with the live
        // ones, tiles checked against the shell's strip surface.
        int luaStages(lua_State* L) {
            const auto payload = readString<gf::stages::kMaxPayloadBytes + 1>(L, 1);
            stagesNoThrow(payload);
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.cursor_refresh(): the pointer on screen is drawn again at the size Hyprland holds now (the
        // shell calls it after its `setcursor <theme> <size>` was answered "ok"); same shape, same place. No argument
        // (any is ignored, nothing is read from Lua); rate-limited in core/CursorRefresh (FR39-FR40).
        int luaCursorRefresh(lua_State* L) {
            cursorRefreshNoThrow();
            return pushNoOpDispatcher(L);
        }

        // hl.plugin.grassfield.overview_focus(json): what gets the keyboard when the Overview closes (docs/specs/overview.md
        // "Close focus"). Untrusted: parsed and validated strictly (core/OverviewFocus.*), the window and the Desktop
        // compared with the live ones when the focus is made.
        int luaOverviewFocus(lua_State* L) {
            const auto payload = readString<gf::overviewfocus::kMaxPayloadBytes + 1>(L, 1);
            overviewFocusNoThrow(payload);
            return pushNoOpDispatcher(L);
        }

        std::string hyprctlGrassfield() noexcept {
            // Same JSON for both output formats: the payload is already machine-readable.
            std::string out;
            // The reply (not the event) also names the plugin version, so About, pacman -Qi, the plugin and the bridge compare (GF-013).
            if (!guarded("hyprctl grassfield", [&] { out = currentCapabilities(); out.insert(out.size() - 1, std::string{R"(,"version":")"} + kPluginVersion + '"'); }))
                out = R"({"v":"gfc/1","type":"error"})";
            return out;
        }

        // `hyprctl grassfield-frames`: the presented-frame timestamps of every monitor (ADR-0006 P3, core/FrameLog.hpp).
        // Read-only, no argument; the same JSON for both output formats.
        std::string hyprctlFrames() noexcept {
            std::string out;
            if (!guarded("hyprctl grassfield-frames", [&] { out = frameProbe::json(); }))
                out = R"({"v":"gfc/1","type":"error"})";
            return out;
        }

        // `hyprctl grassfield-frames-start`: the frames of the next 60 s are recorded (nothing is otherwise, never while the
        // session is locked); the measurement tools send it (tests/visual/presented-frames.sh).
        std::string hyprctlFramesStart() noexcept {
            std::string out;
            if (!guarded("hyprctl grassfield-frames-start", [&] { out = frameProbe::startRecording(); }))
                out = R"({"v":"gfc/1","type":"error"})";
            return out;
        }

        // `hyprctl grassfield-presented`: per monitor, whether its output presented a frame since its last DPMS change, mode
        // change, connection or reapply (core/MonitorPresented.hpp). Read-only, no argument, the same JSON for both output formats;
        // answered while the session is locked too (a boolean per monitor: no time, no count, no content).
        std::string hyprctlPresented() noexcept {
            std::string out;
            if (!guarded("hyprctl grassfield-presented", [&] { out = monitorPresented::json(); }))
                out = R"({"v":"gfc/1","type":"error"})";
            return out;
        }

        // `hyprctl grassfield-stages`: the Stages state of the latest `stages` notice (the event carries no state: Hyprland
        // cuts socket2 events at 1024 bytes). Read-only, no argument; the same JSON for both output formats.
        std::string hyprctlStages() noexcept {
            std::string out;
            if (!guarded("hyprctl grassfield-stages", [&] { out = stager::stateReply(); }))
                out = R"({"v":"gfc/1","type":"error"})";
            return out;
        }

        // `hyprctl grassfield-tiling`: the tiled windows per output (the `tiling` event is a change notice only). Read-only,
        // no argument; the same JSON for both output formats.
        std::string hyprctlTiling() noexcept {
            std::string out;
            if (!guarded("hyprctl grassfield-tiling", [&] { out = tiler::stateReply(); }))
                out = R"({"v":"gfc/1","type":"error"})";
            return out;
        }

        bool addLua(std::string_view name, PLUGIN_LUA_FN fn) {
            const bool ok = HyprlandAPI::addLuaFunction(state().handle, std::string{gfc::kLuaNamespace}, std::string{name}, fn);
            if (!ok)
                log(Log::ERR, "addLuaFunction({}.{}) failed", gfc::kLuaNamespace, name);
            return ok;
        }

        void removeLua(bool& registered, std::string_view name) {
            if (!registered)
                return;
            HyprlandAPI::removeLuaFunction(state().handle, std::string{gfc::kLuaNamespace}, std::string{name});
            registered = false;
        }

    } // namespace

    bool registerAll() {
        auto& s = state();

        // No HyprlandAPI::addDispatcherV2: with Hyprland's Lua config, `hyprctl dispatch X` (and
        // Quickshell's Hyprland.dispatch) evaluate `return hl.dispatch(X)`, so a legacy plugin
        // dispatcher name such as "grassfield:hello" is a Lua syntax error and can never be reached
        // (measured in spike S2, see docs/specs/compositor.md). Lua functions are the entry points.
        s.luaHelloRegistered    = addLua(gfc::kLuaHello, luaHello);
        s.luaMinimizeRegistered = addLua(gfc::kLuaMinimize, luaMinimize);
        s.luaRestoreRegistered  = addLua(gfc::kLuaRestore, luaRestore);
        s.luaConfigRegistered   = addLua(gfc::kLuaConfig, luaConfig);
        s.luaAppmenuRegistered  = appmenuServer::ready() && addLua(gfc::kLuaAppmenu, luaAppmenu); // only with the global
        s.luaOverviewRegistered = overviewer::ready() && addLua(gfc::kLuaOverview, luaOverview);  // only with the render hooks
        s.luaStagesRegistered   = stager::ready() && addLua(gfc::kLuaStages, luaStages);          // only with its listeners
        s.luaCursorRefreshRegistered = cursorRefresh::ready() && addLua(gfc::kLuaCursorRefresh, luaCursorRefresh); // only with a renderer
        s.luaOverviewFocusRegistered = overviewFocus::ready() && addLua(gfc::kLuaOverviewFocus, luaOverviewFocus);   // only with its listeners
        s.luaTileRegistered          = addLua(gfc::kLuaTile, luaTile);
        s.luaArrangeRegistered       = tiler::ready() && addLua(gfc::kLuaArrange, luaArrange); // only with its listeners
        s.luaLayoutsRegistered       = tiler::ready() && addLua(gfc::kLuaLayouts, luaLayouts);
        s.luaActiveLayoutsRegistered = tiler::ready() && addLua(gfc::kLuaActiveLayouts, luaActiveLayouts);
        s.luaLayoutStripRegistered   = tiler::ready() && addLua(gfc::kLuaLayoutStrip, luaLayoutStrip);
        s.luaKeepRegistered          = keepOnTop::ready() && addLua(gfc::kLuaKeep, luaKeep); // only with the frames
        s.luaTilesFollowRegistered   = tiler::ready() && addLua(gfc::kLuaTilesFollow, luaTilesFollow); // only with the tile records
        s.luaTilePopoverRegistered   = addLua(gfc::kLuaTilePopover, luaTilePopover);
        s.luaMoveToRegistered        = addLua(gfc::kLuaMoveTo, luaMoveTo);
        s.luaGroupFrontRegistered    = tiler::ready() && addLua(gfc::kLuaGroupFront, luaGroupFront); // only with the tile records
        s.luaGroupMoveRegistered     = tiler::ready() && addLua(gfc::kLuaGroupMove, luaGroupMove);
        s.luaGroupFormRegistered     = tiler::ready() && addLua(gfc::kLuaGroupForm, luaGroupForm);
        s.luaGroupJoinRegistered     = tiler::ready() && addLua(gfc::kLuaGroupJoin, luaGroupJoin);
        s.luaSplitRegistered         = tiler::ready() && addLua(gfc::kLuaSplit, luaSplit);           // only with the tile records
        s.luaUnsplitRegistered       = tiler::ready() && addLua(gfc::kLuaUnsplit, luaUnsplit);
        s.luaWindowSizeRegistered    = addLua(gfc::kLuaWindowSize, luaWindowSize); // without it bindings.lua uses Hyprland's own
        s.luaKeyboardHolderRegistered = addLua(gfc::kLuaKeyboardHolder, luaKeyboardHolder); // without it forwarding.lua guesses from the layers
        s.luaTypingRegistered         = addLua(gfc::kLuaTyping, luaTyping); // without it every request takes the front, as before
        // Without them the config's Lua forks a shell as before (the first parse of a login always does: no plugin yet).
        s.luaFileIdentityRegistered = addLua(gfc::kLuaFileIdentity, luaFileIdentity);
        s.luaReadFileRegistered     = addLua(gfc::kLuaReadFile, luaReadFile);
        s.luaListFilesRegistered    = addLua(gfc::kLuaListFiles, luaListFiles);
        s.luaSettleRegistered       = addLua(gfc::kLuaSettle, luaSettle); // without it placement.lua's fit animates, as before
        // Without it the shell recovers a black output with Hyprland's own commands (dpms off and on, a reload).
        s.luaMonitorsReapplyRegistered = monitorReapply::ready() && addLua(gfc::kLuaMonitorsReapply, luaMonitorsReapply);
        s.luaCapturePointerRegistered  = capturePointer::ready() && addLua(gfc::kLuaCapturePointer, luaCapturePointer); // only with its listener
        s.luaHomesRegistered           = minimizer::ready() && addLua(gfc::kLuaHomes, luaHomes);
        s.luaSproutRegistered          = sprouter::ready() && addLua(gfc::kLuaSprout, luaSprout); // only with its listeners
        bool ok                = s.luaHelloRegistered && s.luaMinimizeRegistered && s.luaRestoreRegistered && s.luaConfigRegistered;

        s.hyprctlCommand = HyprlandAPI::registerHyprCtlCommand(s.handle, compat::ctlCommand(std::string{gfc::kHyprctlCommand}, hyprctlGrassfield));
        if (!s.hyprctlCommand) {
            log(Log::ERR, "registerHyprCtlCommand({}) failed", gfc::kHyprctlCommand);
            ok = false;
        }
        // Stages needs its state command: without it neither stages-available nor stages is advertised.
        if (stager::ready()) {
            s.hyprctlStagesCommand = HyprlandAPI::registerHyprCtlCommand(s.handle, compat::ctlCommand(std::string{gfc::kHyprctlStagesCommand}, hyprctlStages));
            if (!s.hyprctlStagesCommand)
                log(Log::WARN, "registerHyprCtlCommand({}) failed; Stages not advertised", gfc::kHyprctlStagesCommand);
        }
        // Tiling arrangements need the state command: without it tiling-arrange is not advertised (tile still works).
        if (tiler::ready()) {
            s.hyprctlTilingCommand = HyprlandAPI::registerHyprCtlCommand(s.handle, compat::ctlCommand(std::string{gfc::kHyprctlTilingCommand}, hyprctlTiling));
            if (!s.hyprctlTilingCommand)
                log(Log::WARN, "registerHyprCtlCommand({}) failed; tiling-arrange not advertised", gfc::kHyprctlTilingCommand);
        }
        // Optional: without it frame-times is not advertised, nothing else changes.
        if (frameProbe::ready()) {
            s.hyprctlFramesCommand = HyprlandAPI::registerHyprCtlCommand(s.handle, compat::ctlCommand(std::string{frames::kHyprctlCommand}, hyprctlFrames));
            if (!s.hyprctlFramesCommand)
                log(Log::WARN, "registerHyprCtlCommand({}) failed; frame-times not advertised", frames::kHyprctlCommand);
            s.hyprctlFramesStartCommand =
                HyprlandAPI::registerHyprCtlCommand(s.handle, compat::ctlCommand(std::string{frames::kHyprctlStartCommand}, hyprctlFramesStart));
            if (!s.hyprctlFramesStartCommand)
                log(Log::WARN, "registerHyprCtlCommand({}) failed; frame-times not advertised", frames::kHyprctlStartCommand);
        }
        // Optional: without it monitor-presented is not advertised and the security process's display check judges a display
        // by Hyprland's monitor list alone, as before.
        if (monitorPresented::ready()) {
            s.hyprctlPresentedCommand =
                HyprlandAPI::registerHyprCtlCommand(s.handle, compat::ctlCommand(std::string{monitorPresented::kHyprctlCommand}, hyprctlPresented));
            if (!s.hyprctlPresentedCommand)
                log(Log::WARN, "registerHyprCtlCommand({}) failed; monitor-presented not advertised", monitorPresented::kHyprctlCommand);
        }

        return ok;
    }

    void unregisterAll() {
        auto& s = state();
        removeLua(s.luaHelloRegistered, gfc::kLuaHello);
        removeLua(s.luaMinimizeRegistered, gfc::kLuaMinimize);
        removeLua(s.luaRestoreRegistered, gfc::kLuaRestore);
        removeLua(s.luaConfigRegistered, gfc::kLuaConfig);
        removeLua(s.luaAppmenuRegistered, gfc::kLuaAppmenu);
        removeLua(s.luaOverviewRegistered, gfc::kLuaOverview);
        removeLua(s.luaStagesRegistered, gfc::kLuaStages);
        removeLua(s.luaCursorRefreshRegistered, gfc::kLuaCursorRefresh);
        removeLua(s.luaOverviewFocusRegistered, gfc::kLuaOverviewFocus);
        removeLua(s.luaTileRegistered, gfc::kLuaTile);
        removeLua(s.luaArrangeRegistered, gfc::kLuaArrange);
        removeLua(s.luaLayoutsRegistered, gfc::kLuaLayouts);
        removeLua(s.luaActiveLayoutsRegistered, gfc::kLuaActiveLayouts);
        removeLua(s.luaLayoutStripRegistered, gfc::kLuaLayoutStrip);
        removeLua(s.luaKeepRegistered, gfc::kLuaKeep);
        removeLua(s.luaTilesFollowRegistered, gfc::kLuaTilesFollow);
        removeLua(s.luaTilePopoverRegistered, gfc::kLuaTilePopover);
        removeLua(s.luaMoveToRegistered, gfc::kLuaMoveTo);
        removeLua(s.luaGroupFrontRegistered, gfc::kLuaGroupFront);
        removeLua(s.luaGroupMoveRegistered, gfc::kLuaGroupMove);
        removeLua(s.luaGroupFormRegistered, gfc::kLuaGroupForm);
        removeLua(s.luaGroupJoinRegistered, gfc::kLuaGroupJoin);
        removeLua(s.luaSplitRegistered, gfc::kLuaSplit);
        removeLua(s.luaUnsplitRegistered, gfc::kLuaUnsplit);
        removeLua(s.luaWindowSizeRegistered, gfc::kLuaWindowSize);
        removeLua(s.luaKeyboardHolderRegistered, gfc::kLuaKeyboardHolder);
        removeLua(s.luaTypingRegistered, gfc::kLuaTyping);
        removeLua(s.luaFileIdentityRegistered, gfc::kLuaFileIdentity);
        removeLua(s.luaReadFileRegistered, gfc::kLuaReadFile);
        removeLua(s.luaListFilesRegistered, gfc::kLuaListFiles);
        removeLua(s.luaSettleRegistered, gfc::kLuaSettle);
        removeLua(s.luaMonitorsReapplyRegistered, gfc::kLuaMonitorsReapply);
        removeLua(s.luaCapturePointerRegistered, gfc::kLuaCapturePointer);
        removeLua(s.luaHomesRegistered, gfc::kLuaHomes);
        removeLua(s.luaSproutRegistered, gfc::kLuaSprout);
        if (s.hyprctlCommand) {
            HyprlandAPI::unregisterHyprCtlCommand(s.handle, s.hyprctlCommand);
            s.hyprctlCommand.reset();
        }
        if (s.hyprctlStagesCommand) {
            HyprlandAPI::unregisterHyprCtlCommand(s.handle, s.hyprctlStagesCommand);
            s.hyprctlStagesCommand.reset();
        }
        if (s.hyprctlTilingCommand) {
            HyprlandAPI::unregisterHyprCtlCommand(s.handle, s.hyprctlTilingCommand);
            s.hyprctlTilingCommand.reset();
        }
        if (s.hyprctlFramesStartCommand) {
            HyprlandAPI::unregisterHyprCtlCommand(s.handle, s.hyprctlFramesStartCommand);
            s.hyprctlFramesStartCommand.reset();
        }
        if (s.hyprctlFramesCommand) {
            HyprlandAPI::unregisterHyprCtlCommand(s.handle, s.hyprctlFramesCommand);
            s.hyprctlFramesCommand.reset();
        }
        if (s.hyprctlPresentedCommand) {
            HyprlandAPI::unregisterHyprCtlCommand(s.handle, s.hyprctlPresentedCommand);
            s.hyprctlPresentedCommand.reset();
        }
    }

} // namespace gf::ipc
