#pragma once

// gfc/1: the versioned shell <-> grassfield-compositor protocol (master-prompt §5.3, ADR-0007 input).
// Plain C++ with no Hyprland includes, so it is unit-testable (compositor/tests/).
//
// Transport measured in spike S2:
//   plugin -> shell: Hyprland's socket2 event stream. Hyprland formats each event as
//                    "<name>>><data>\n"; the plugin posts name "grassfield" with compact JSON as data.
//   shell -> plugin: Lua functions under hl.plugin.grassfield.*, reached with
//                    `hyprctl dispatch 'hl.plugin.grassfield.<verb>()'` / Hyprland.dispatch(...) in
//                    Quickshell (Hyprland evaluates `return hl.dispatch(<arg>)` under the Lua config).
//   query:           `hyprctl grassfield` returns the capabilities JSON.

#include "Theme.hpp"

#include <cstddef>
#include <cstdint>
#include <optional>
#include <span>
#include <string>
#include <string_view>
#include <vector>

namespace gf::gfc {

    inline constexpr std::string_view kVersion        = "gfc/1";
    inline constexpr std::string_view kEventName      = "grassfield"; // socket2 event name
    inline constexpr std::string_view kHyprctlCommand = "grassfield"; // `hyprctl grassfield`
    // `hyprctl grassfield-stages`: the full Stages state (the `stages` event is only a change notice, ADR-0007 amendment
    // 2026-10-24).
    inline constexpr std::string_view kHyprctlStagesCommand = "grassfield-stages";
    // Hyprland 0.56.2 cuts the data of a socket2 event at 1024 bytes (CEventManager::formatEvent: the payload view is
    // min(size, 0x400), then "{}>>{}\n"; read from the binary), so every gfc/1 event must stay below it whatever the number
    // of windows or monitors. The request socket (`hyprctl`) has no such limit.
    inline constexpr size_t kMaxEventBytes = 1024;
    inline constexpr std::string_view kLuaNamespace   = "grassfield"; // hl.plugin.grassfield
    inline constexpr std::string_view kLuaHello       = "hello";      // hl.plugin.grassfield.hello(): re-posts capabilities
    inline constexpr std::string_view kLuaMinimize    = "minimize";   // hl.plugin.grassfield.minimize(address, x, y, w, h)
    inline constexpr std::string_view kLuaRestore     = "restore";    // hl.plugin.grassfield.restore(address, x, y, w, h)
    inline constexpr std::string_view kLuaConfig      = "config";     // hl.plugin.grassfield.config(key, value)
    inline constexpr std::string_view kLuaAppmenu     = "appmenu";    // hl.plugin.grassfield.appmenu(address): re-posts its appmenu event
    inline constexpr std::string_view kLuaOverview    = "overview";   // hl.plugin.grassfield.overview(json): live window transforms
    inline constexpr std::string_view kLuaStages      = "stages";     // hl.plugin.grassfield.stages(json): Stages (behind config stagesEnabled)
    inline constexpr std::string_view kLuaCursorRefresh = "cursor_refresh"; // hl.plugin.grassfield.cursor_refresh(): redraw the pointer at its size
    inline constexpr std::string_view kLuaOverviewFocus = "overview_focus"; // hl.plugin.grassfield.overview_focus(json): focus after the Overview closes
    inline constexpr std::string_view kLuaTile = "tile"; // hl.plugin.grassfield.tile(address, place): Window > Move & Resize (core/Tiling.hpp)
    inline constexpr std::string_view kLuaArrange = "arrange"; // hl.plugin.grassfield.arrange(json): a layout of several windows (core/Tiling.hpp)
    // hl.plugin.grassfield.layouts(json): the person's own layouts, the whole set (core/Tiling.hpp parseLayouts; tiling.md TL36)
    inline constexpr std::string_view kLuaLayouts = "layouts";
    // hl.plugin.grassfield.active_layouts(json) and layout_strip(json): the active layout of the Desktop each output shows, and where
    // the shell drew the Layout Strip (core/DragLayouts.hpp; tiling.md TL38-TL40)
    inline constexpr std::string_view kLuaActiveLayouts = "active_layouts";
    inline constexpr std::string_view kLuaLayoutStrip   = "layout_strip";
    // hl.plugin.grassfield.keep(address, "on" | "off" | "toggle" | "state"): Keep on Top (core/KeepOnTop.hpp)
    inline constexpr std::string_view kLuaKeep = "keep";
    // hl.plugin.grassfield.tiles_follow(): the person changed the Dock's or the menu bar's place, the tiled windows follow (tiling.md TL42)
    inline constexpr std::string_view kLuaTilesFollow = "tiles_follow";
    // hl.plugin.grassfield.tile_popover(address): the tiling popover with the keyboard (a tile-hover "open" event, tiling.md TL26)
    inline constexpr std::string_view kLuaTilePopover = "tile_popover";
    // hl.plugin.grassfield.move_to(address, output): the window onto another output (Move to <display>, tiling.md TL23, TL26)
    inline constexpr std::string_view kLuaMoveTo = "move_to";
    // hl.plugin.grassfield.group_front(address): the window's tile group comes forward with it (tiling.md TL29)
    inline constexpr std::string_view kLuaGroupFront = "group_front";
    // hl.plugin.grassfield.group_move(address), group_form(address, form) and group_join(text): a joined group moved, set out again, or
    // made of windows with their frames (tiling.md TL44)
    inline constexpr std::string_view kLuaGroupMove = "group_move";
    inline constexpr std::string_view kLuaGroupForm = "group_form";
    inline constexpr std::string_view kLuaGroupJoin = "group_join";
    // hl.plugin.grassfield.split(address, side): Full Screen › Left or Right of Screen, a Split View Desktop (tiling.md TL33)
    inline constexpr std::string_view kLuaSplit = "split";
    // hl.plugin.grassfield.unsplit(address): Exit Full Screen of a window of a Split View Desktop (tiling.md TL33)
    inline constexpr std::string_view kLuaUnsplit = "unsplit";
    // hl.plugin.grassfield.window_size(mode): the Full Screen and Zoom keys ("fullscreen" | "maximized", bindings.lua): returns
    // Hyprland's own fullscreen dispatcher, or a no-op for a window of fixed size (ADR-0040 step 1b's review)
    inline constexpr std::string_view kLuaWindowSize = "window_size";
    // hl.plugin.grassfield.keyboard_holder(): who holds the keyboard, for forwarding.lua (CIO-08): "window:<class>" (the
    // window's class, at most kMaxHolderClass bytes), "layer:<namespace>" (a layer surface or one of its popups: a shell
    // panel such as Search, or the desktop's icons, "layer:grassfield-desktop-icons"), "none" (nothing, the lock screen, a surface of no window or layer)
    inline constexpr std::string_view kLuaKeyboardHolder = "keyboard_holder";
    inline constexpr size_t           kMaxHolderClass    = 128;
    // hl.plugin.grassfield.typing(): true while the person types (core/Typing.hpp), for attention.lua: an application that asks for the
    // front meanwhile is marked in the Dock instead (A11-09)
    inline constexpr std::string_view kLuaTyping = "typing";
    // File probes for the session's Lua configuration, without a fork on Hyprland's main thread (CIO-03, CIO-10;
    // core/FileProbe.hpp): file_identity(path) -> string|nil (lstat), read_file(path, max) -> string|nil (a regular file only,
    // never blocking, bounded), list_files(dir, suffix) -> {names} (plain regular files, sorted).
    inline constexpr std::string_view kLuaFileIdentity = "file_identity";
    inline constexpr std::string_view kLuaReadFile     = "read_file";
    inline constexpr std::string_view kLuaListFiles    = "list_files";
    // hl.plugin.grassfield.settle(address) (CIO-17): a window placement.lua just resized or moved in its window.open hook takes
    // its new box at once, not through the 300 ms windowsMove animation over its opening (the window is not seen growing or
    // sliding out from under the menu bar)
    inline constexpr std::string_view kLuaSettle = "settle";
    // hl.plugin.grassfield.monitors_reapply(name) (feature monitor-reapply; audit 2026-11-30, 2.1-2.3): the monitor's rule
    // applied again from scratch and its output really turned on again, as at Hyprland's return from another VT; name nil or
    // "" = every monitor; an unknown name changes nothing. Returns true when it scheduled a reapply; a `monitor-reapplied`
    // event per monitor (monitorReappliedJson) follows (core/MonitorReapply.hpp, docs/specs/compositor.md "Monitor reapply").
    inline constexpr std::string_view kLuaMonitorsReapply = "monitors_reapply";
    // hl.plugin.grassfield.capture_pointer(on): the camera pointer of the capture toolbar's window pick (core/CapturePointer.hpp)
    inline constexpr std::string_view kLuaCapturePointer = "capture_pointer";
    // hl.plugin.grassfield.sprout(appIds, x, y, w, h) (feature sprout, ADR-0078): the shell launched an app from its Dock tile
    // (x, y, w, h: the tile, layout coordinates); the app's first window that opens within core/Sprout.hpp kLaunchWindowMs grows
    // from that tile. `appIds`: up to kSproutMaxIds ids the window's class may have (the desktop entry's id, its StartupWMClass),
    // separated by one space. Never sent under Reduce Motion.
    inline constexpr std::string_view kLuaSprout = "sprout";
    inline constexpr std::size_t      kSproutMaxIds = 4;
    // hl.plugin.grassfield.homes(text): where each window goes when it closes, the icon of its app in the Dock (ADR-0126; core/Drop.hpp
    // parseHomes). Replaces the list; "" empties it. Sent when it changes, only with the feature "drop" and the effect "drop".
    inline constexpr std::string_view kLuaHomes = "homes";
    // `hyprctl grassfield-tiling`: the tiling state (the `tiling` event is only a change notice, ADR-0036).
    inline constexpr std::string_view kHyprctlTilingCommand = "grassfield-tiling";

    // What a shell sends through Hyprland.dispatch() to call a plugin verb.
    std::string luaDispatchRequest(std::string_view verb);

    // Features. Only advertise what really works (R11): decorations whenever the plugin is active, the others
    // only when their entry points (and, for minimize, its render hooks) registered at load.
    inline constexpr std::string_view kFeatureDecorations = "decorations";
    inline constexpr std::string_view kFeatureMinimize    = "minimize";
    inline constexpr std::string_view kFeatureConfig      = "config";
    inline constexpr std::string_view kFeatureAppmenu     = "appmenu"; // org_kde_kwin_appmenu_manager global + appmenu events
    inline constexpr std::string_view kFeatureOverview    = "overview"; // hl.plugin.grassfield.overview + window transformers + overview events
    inline constexpr std::string_view kFeatureDesktopFocus = "desktop-focus"; // click-to-focus policy for the desktop surface (ADR-0012)
    // Same policy, with the press target taken from under the cursor when the pointer focus is stale (a click without
    // motion after a popup closed) and late grants dropped on any other focus change. Always advertised together with
    // desktop-focus; the shell enables its file-changing desktop keys only with this one (shell main 23caeab).
    inline constexpr std::string_view kFeatureDesktopFocusV2 = "desktop-focus-v2";
    // Stages (ADR-0013): "stages-available" when the hooks and hl.plugin.grassfield.stages registered (the shell pushes its
    // setting windows.stages as config stagesEnabled; its Stages toggle and strip are D-4 work); "stages" only while the
    // feature flag config stagesEnabled is true (the shell's strip then sends op:on).
    inline constexpr std::string_view kFeatureStagesAvailable = "stages-available";
    inline constexpr std::string_view kFeatureStages          = "stages";
    // hl.plugin.grassfield.cursor_refresh(): the pointer on screen is drawn again at the size Hyprland holds (after the
    // shell's `setcursor <theme> <size>`), same shape, same place (Settings > Accessibility > Pointer, ADR-0014).
    inline constexpr std::string_view kFeatureCursorRefresh = "cursor-refresh";
    // hl.plugin.grassfield.overview_focus(json): the shell names what gets the keyboard when the Overview closes; the plugin
    // focuses it once no Exclusive layer surface is left (docs/specs/overview.md "Close focus", owner decision batch 5).
    inline constexpr std::string_view kFeatureOverviewFocus = "overview-focus";
    // hl.plugin.grassfield.config("minimizeEffect", "drop" | "fold" | "shrink" | "fade") is accepted ("drop": see kFeatureDrop): the minimize animation follows
    // Settings windows.dockEffect ("Minimize animation"), "fade" while Reduce Motion is on (the retired "funnel" is read
    // as "fold" for one release, core/Minimize.hpp parseEffect). Advertised with minimize and config; a shell pushes the
    // key only when it sees this feature (older plugins reject the key).
    inline constexpr std::string_view kFeatureMinimizeEffect = "minimize-effect";
    // Window tiling (core/Tiling.hpp, FR47-FR50): titlebar drags tile at the free side edges, their corners and the menu
    // bar; hl.plugin.grassfield.tile(address, place) and the config keys tilingEdges / tilingMenuBar / tilingMargins.
    inline constexpr std::string_view kFeatureWindowTiling = "window-tiling";
    // ADR-0036 D78 (tiling.md TL35): Zoom is Fill. tile(address, "zoom") is Grassfield's zoom toggle (Fill, back to the box
    // from before; a window in Hyprland's maximized mode leaves it into Fill, client chrome's own zoom honoured), and the
    // titlebar's zoom light, its double-click and window_size("maximized") (Super+Alt+F) do the same. Always right after
    // window-tiling: the shell's Window > Zoom sends "zoom" only with it (an older plugin rejects the place), Hyprland's
    // maximized mode otherwise.
    inline constexpr std::string_view kFeatureZoomFill = "zoom-fill";
    // No verb: when a layer surface of the shell ("grassfield-*") maps or takes the keyboard, the plugin re-runs Hyprland's
    // pointer focus at the cursor, so a click without motion reaches what is under the pointer (spec FR51-FR52,
    // core/LayerPointer.hpp).
    inline constexpr std::string_view kFeatureLayerPointer = "layer-pointer";
    // hl.plugin.grassfield.config("appearance", "dark" | "light") is accepted: the compositor-drawn chrome (titlebars, the
    // tiling preview) follows the appearance (audit UX-06). Advertised with config; a shell pushes the key only when it sees
    // this feature (older plugins reject the key).
    inline constexpr std::string_view kFeatureAppearance = "appearance";
    // ADR-0015 P2: the plugin steps aside for windows that draw their own chrome (no titlebar on a window tagged
    // grassfield-client-chrome, band 0 in Stages, their minimize light and zoomed drag bridged). The shell's Overview
    // reserves no titlebar band above such a window only while this feature is advertised (shell/overview/ClientChrome.js).
    inline constexpr std::string_view kFeatureClientChrome = "client-chrome";
    // ADR-0006 P3: per-monitor presented-frame timestamps, read with `hyprctl grassfield-frames` (core/FrameLog.hpp).
    inline constexpr std::string_view kFeatureFrameTimes = "frame-times";
    // No verb: `keyboard-focus` events (keyboardFocusJson) each time the seat's keyboard focus enters a mapped window. The
    // menu bar sends a chosen item's action once the window it belongs to has the keyboard back (an Electron click handler
    // runs for its focused window only; docs/specs/menu-bridge.md MB12). Advertised with appmenu.
    inline constexpr std::string_view kFeatureKeyboardFocus = "keyboard-focus";
    // ADR-0036 step 1: hl.plugin.grassfield.arrange(json) (a layout of the catalogue filled with several windows), the
    // `tiling` notice and `hyprctl grassfield-tiling` (the tile records), the thirds as tile() places and
    // config("titlebarDoubleClick", "fill"). Advertised when the verb, the command and the listeners registered.
    inline constexpr std::string_view kFeatureTilingArrange = "tiling-arrange";
    // ADR-0036 step 4a (tiling.md TL27, TL28): arrange takes "with" (a pick of the suggestions joins the group of the window
    // that asked) and the grassfield-tiling reply carries the pending "suggestion". Advertised together with tiling-arrange
    // (the same verb, command and listeners).
    inline constexpr std::string_view kFeatureTilingLayouts = "tiling-layouts";
    // tile-hover events, hl.plugin.grassfield.tile_popover and hl.plugin.grassfield.move_to (tiling.md TL22-TL26): the tiling
    // popover. Only together with window-tiling.
    inline constexpr std::string_view kFeatureTileHover = "tile-hover";
    // ADR-0036 step 4b (tiling.md TL29): hl.plugin.grassfield.group_front, the tile groups the shell brings forward and lists
    // (from the grassfield-tiling reply). Only together with window-tiling and tiling-arrange.
    inline constexpr std::string_view kFeatureTilingGroups = "tiling-groups";
    // ADR-0036 step 4c (tiling.md TL30): the shared edge's handle between windows of a tile group (the plugin's own drag; no
    // verb, no event: the tiling notice says "resized" at its end). Only together with window-tiling and tiling-arrange.
    inline constexpr std::string_view kFeatureTilingSharedEdge = "tiling-shared-edge";
    // ADR-0036 step 6a (tiling.md TL33): hl.plugin.grassfield.split and unsplit, the Split View Desktops (the grassfield-tiling
    // reply lists them in "splits"). Only together with window-tiling and tiling-arrange.
    inline constexpr std::string_view kFeatureTilingSplit = "tiling-split";
    // ADR-0036 step 6d (tiling.md TL33, D71): unsplit's second argument (Make Window Full Screen, Replace Tiled Window). Always
    // right after tiling-split: a plugin before 6d ignores the argument, so the shell offers the rows only with this.
    inline constexpr std::string_view kFeatureTilingSplitRows = "tiling-split-rows";
    // ADR-0036 step 6e (tiling.md TL33, D73): a Split View member's titlebar is away (revealed at the top edge of its half) and
    // no band is kept above it. Always right after tiling-split-rows: the shell's Overview lays a member out without a strip.
    inline constexpr std::string_view kFeatureTilingSplitTitles = "tiling-split-titles";
    // ADR-0079 lot 8a (tiling.md TL36): hl.plugin.grassfield.layouts, the person's own layouts beside the catalogue (arrange, the
    // suggestions, the groups and the shared edge take them, up to 8 zones). Only together with tiling-arrange.
    inline constexpr std::string_view kFeatureTilingCustomLayouts = "tiling-custom-layouts";
    // ADR-0079 lot 8c (tiling.md TL39, TL40): hl.plugin.grassfield.active_layouts and layout_strip, the layout-strip event, the config
    // keys tilingShiftDrag and tilingStrip. Only together with tiling-custom-layouts.
    inline constexpr std::string_view kFeatureTilingDragLayouts = "tiling-drag-layouts";
    // ADR-0079 lot 10: hl.plugin.grassfield.keep and the kept event (the windows the plugin keeps above the ordinary ones).
    inline constexpr std::string_view kFeatureKeepOnTop = "keep-on-top";
    // No verb (ADR-0036 amendment 2026-11-08, URR-030): the plugin serves xdg_toplevel_drag_manager_v1, so a browser tab torn
    // off moves with the pointer, drops back into a tab strip and tiles like any dragged window. Informational: the shell needs
    // nothing; advertised while the global is up.
    inline constexpr std::string_view kFeatureToplevelDrag = "toplevel-drag";
    // hl.plugin.grassfield.monitors_reapply(name) and its monitor-reapplied events (audit 2026-11-30, 2.1-2.3): the shell's
    // recovery of an output left black after a wake, a DPMS on or a hotplug. Advertised while the verb is registered.
    inline constexpr std::string_view kFeatureMonitorReapply = "monitor-reapply";
    // `hyprctl grassfield-presented` (audit 2026-11-30, 2.1; core/MonitorPresented.hpp): per monitor, whether its output
    // presented a frame since its last DPMS change, mode change, connection or reapply; answered while the session is locked
    // too (a boolean per monitor, nothing else). The security process's display check tells a monitor listed on but black.
    // Advertised while the command is registered and its listeners are up.
    inline constexpr std::string_view kFeatureMonitorPresented = "monitor-presented";
    // The titlebar draws the capsule (cahier des charges R-4.1.3, R-4.1.5, R-4.1.8): config("controlsSide", "left" | "right")
    // and config("accentColors", "#accent,#accentText,#accentLine") are accepted (the line colour is kept for the protocol; no
    // titlebar draws a line since owner decision Q-44). Advertised with config; a shell pushes the keys only when it sees it.
    inline constexpr std::string_view kFeatureCapsule = "capsule";
    // A window launched from its Dock tile grows from it (verb sprout, ADR-0078): advertised while the verb is registered and the
    // plugin's open listener and frame hook are up.
    inline constexpr std::string_view kFeatureSprout = "sprout";
    // The plugin draws the drop (ADR-0126): config("minimizeEffect", "drop") is accepted, and a window whose launch was announced (sprout)
    // comes out of its tile as one. So are config("dropNeck", "true" | "false") ("false" in Low Power Mode) and config("dropPlain",
    // "true" | "false") ("true" under Reduce Transparency). Advertised with minimize-effect.
    inline constexpr std::string_view kFeatureDrop = "drop";
    // Tiled windows follow the work area when the person changes the Dock's or the menu bar's place (hl.plugin.grassfield.tiles_follow, TL42).
    inline constexpr std::string_view kFeatureTilingFollow = "tiling-follow";
    // Windows brought together are joined (the config key tilingJoin, "joined" in the grassfield-tiling reply) and their group is moved and
    // set out with hl.plugin.grassfield.group_move, group_form and group_join (TL43, TL44; owner decision Q-190).
    inline constexpr std::string_view kFeatureTilingJoin = "tiling-join";
    // config("pointerClicks", "true" | "false") is accepted: while on, a `pointer-click` event (pointerClickJson) says where the
    // pointer was at each press, for the shell's Show Clicks (ADR-0066 slice D1, ADR-0079 section 5; core/PointerClicks.hpp).
    // Places only, never a key, nothing while locked. Advertised with config.
    inline constexpr std::string_view kFeaturePointerClicks = "pointer-clicks";
    // config("pointerShake", "true" | "false") is accepted: while on, a `pointer-shake` event (pointerShakeJson) says that the pointer
    // is being shaken, and where, for the shell's Find Pointer (ADR-0079 section 5; core/PointerShake.hpp). Together with pointer-clicks.
    inline constexpr std::string_view kFeaturePointerShake = "pointer-shake";
    inline constexpr std::string_view kFeatures[]         = {kFeatureDecorations}; // always on

    // The advertised list, in a stable order: decorations, then minimize, config, appmenu, overview, desktop-focus and
    // desktop-focus-v2 (together), stages-available, stages (stages only together with stages-available), cursor-refresh,
    // overview-focus, minimize-effect, window-tiling with zoom-fill, layer-pointer, appearance, client-chrome, frame-times, keyboard-focus,
    // tiling-arrange with tiling-layouts, tile-hover (each only together with window-tiling), tiling-groups,
    // tiling-shared-edge and tiling-split (each only together with tiling-arrange; tiling-split with tiling-split-rows and
    // tiling-split-titles), toplevel-drag, monitor-reapply, monitor-presented, capsule, tiling-custom-layouts (only together
    // with tiling-arrange), tiling-drag-layouts (only together with tiling-custom-layouts), keep-on-top, pointer-clicks
    // and pointer-shake (together), sprout, tiling-follow and tiling-join (each only together with tiling-arrange).
    std::vector<std::string_view> features(bool minimize, bool config, bool appmenu, bool overview = false, bool desktopFocus = false, bool stagesAvailable = false,
                                           bool stagesEnabled = false, bool cursorRefresh = false, bool overviewFocus = false, bool minimizeEffect = false,
                                           bool windowTiling = false, bool layerPointer = false, bool appearance = false, bool clientChrome = false,
                                           bool frameTimes = false, bool keyboardFocus = false, bool tilingArrange = false, bool tileHover = false,
                                           bool tilingGroups = false, bool sharedEdge = false, bool split = false, bool toplevelDrag = false,
                                           bool monitorReapply = false, bool monitorPresented = false, bool capsule = false, bool customLayouts = false,
                                           bool dragLayouts = false, bool keepOnTop = false, bool pointerReports = false, bool sprout = false,
                                           bool tilingFollow = false, bool tilingJoin = false);

    // Settings the shell pushes with hl.plugin.grassfield.config(key, value). Allowlist: this key, appearance (below),
    // stagesEnabled (core/Stages.hpp), minimizeEffect (core/Minimize.hpp), the tiling keys (core/Tiling.hpp), pointerClicks
    // (core/PointerClicks.hpp) and pointerShake (core/PointerShake.hpp).
    inline constexpr std::string_view kConfigTitlebarDoubleClick = "titlebarDoubleClick";

    // The appearance the chrome follows (Settings appearance, the effective light/dark the shell shows).
    inline constexpr std::string_view kConfigAppearance = "appearance";

    // nullopt unless key is kConfigAppearance and value is exactly "dark" or "light".
    std::optional<theme::Appearance> parseAppearance(std::string_view key, std::string_view value);

    // The side of the titlebar's capsule (Settings windows.controlsSide, R-4.1.5) and the accent the capsule and the horizon
    // line take (core/TitlebarLayout.hpp parseAccentColors). Feature "capsule".
    inline constexpr std::string_view kConfigControlsSide  = "controlsSide";
    inline constexpr std::string_view kConfigAccentColors  = "accentColors";
    // The longest value config() takes, the three colours of kConfigAccentColors ("#rrggbb,#rrggbb,#rrggbb"): src/Ipc.cpp reads the
    // value into a buffer of this size. It read 15 characters until 26 December 2026, so the person's accent was refused and
    // the capsule kept the tokens' default one (nested tests/compositor/chrome.sh).
    inline constexpr size_t kMaxConfigValueBytes = 23;

    // true for "right", false for "left"; nullopt unless key is kConfigControlsSide and value is exactly one of them.
    std::optional<bool> parseControlsRight(std::string_view key, std::string_view value);

    // What a double-click on a titlebar's drag area does (Settings windows.titlebarDoubleClick).
    enum class DoubleClickAction : uint8_t {
        Zoom,     // the zoom button's toggle (default)
        Minimize, // the minimize button's path (minimize-request)
        None,     // nothing: the second press is handled like a single press
        Fill,     // the window fills the work area as a tile (Window > Fill; feature tiling-arrange)
    };

    // nullopt unless key is kConfigTitlebarDoubleClick and value is exactly "zoom", "minimize", "none" or "fill".
    std::optional<DoubleClickAction> parseDoubleClickAction(std::string_view key, std::string_view value);

    // JSON string escaping (RFC 8259): quotes, backslash and control characters.
    std::string jsonEscape(std::string_view in);

    // {"v":"gfc/1","type":"capabilities","features":[...]}. At unload the plugin posts it with an empty list: no feature
    // is available any more (the shell goes back to its fallbacks, as without the plugin).
    std::string capabilitiesJson(std::span<const std::string_view> features = kFeatures);

    // The minimize button (or a double-click set to minimize) asks the shell, which owns the Dock tile
    // rectangle, to minimize; the shell answers with hl.plugin.grassfield.minimize(address, x, y, w, h).
    // {"v":"gfc/1","type":"minimize-request","address":"<hex address, no 0x, as in socket2 events>"}
    std::string minimizeRequestJson(std::string_view windowAddress);

    // Posted when a minimize / restore has completed (end of its animation, or at once without one).
    // {"v":"gfc/1","type":"minimized","address":"<hex>"} / {"v":"gfc/1","type":"restored","address":"<hex>"}
    std::string minimizedJson(std::string_view windowAddress);
    std::string restoredJson(std::string_view windowAddress);

    // A window's DBusMenu address, from org_kde_kwin_appmenu.set_address (validated by core/Appmenu); empty
    // service and path when the window has no (more) registration. `pid`: process id of the Wayland client that
    // registered it (additive gfc/1 field; 0 when unknown or cleared; negative values are written as 0).
    // `x11`: the window's X11 id (0 for a Wayland window: the key is left out), which an X11 application registers its menu with.
    // {"v":"gfc/1","type":"appmenu","address":"<hex>","service":"<bus name>","path":"<object path>","pid":N,"x11":N}
    std::string appmenuJson(std::string_view windowAddress, std::string_view service, std::string_view path, int pid, uint32_t x11 = 0);

    // The seat's keyboard focus entered the mapped window `windowAddress` (feature keyboard-focus).
    // {"v":"gfc/1","type":"keyboard-focus","address":"<hex>"}
    std::string keyboardFocusJson(std::string_view windowAddress);

    // The titlebar the plugin draws over a full-screen window on the output `output` was revealed at the top edge or went away
    // (ADR-0015 P6; tiling.md TL33 step 6c, ADR-0036 D65: the menu bar reveals and hides with it). No feature: an older plugin
    // never sends it and the menu bar keeps its own auto-hide.
    // {"v":"gfc/1","type":"titlebar-reveal","output":"<name>","revealed":true}
    std::string titlebarRevealJson(std::string_view output, bool revealed);

    // The other button was pressed on the titlebar of the mapped window `windowAddress`, at this place of the compositor's layout
    // (whole pixels): the shell opens its Window menu there. No feature: an older plugin never sends it, and the press does nothing.
    // {"v":"gfc/1","type":"titlebar-menu","address":"<hex>","x":640,"y":72}
    std::string titlebarMenuJson(std::string_view windowAddress, int x, int y);

    // monitors_reapply applied the monitor's rule again (feature monitor-reapply), one event per monitor (no event grows with
    // the number of monitors, ADR-0007): `monitor` its name (at most 64 characters of [A-Za-z0-9._-]), `dpms` true when its
    // output also got a forced DPMS-on commit (Hyprland believed it on). Posted once Hyprland ran the reapply; a request that
    // names no monitor posts none.
    // {"v":"gfc/1","type":"monitor-reapplied","monitor":"DP-3","dpms":true}
    std::string monitorReappliedJson(std::string_view monitor, bool dpms);

    // A pointer button was pressed with the pointer at (x, y), layout coordinates (feature pointer-clicks, only while the shell
    // asked for it).
    // {"v":"gfc/1","type":"pointer-click","x":N,"y":N}
    std::string pointerClickJson(int x, int y);

    // The pointer is being shaken, at (x, y), layout coordinates (feature pointer-shake, only while the shell asked for it).
    // {"v":"gfc/1","type":"pointer-shake","x":N,"y":N}
    std::string pointerShakeJson(int x, int y);

    // The line a socket2 subscriber receives for a given payload (without the trailing newline).
    std::string socket2Line(std::string_view json);

} // namespace gf::gfc
