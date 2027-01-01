#include "Titlebar.hpp"

#include "CapturePrivacy.hpp"
#include "ClientChrome.hpp"
#include "DeferredFocus.hpp"
#include "DropDraw.hpp"
#include "Ipc.hpp"
#include "Plugin.hpp"
#include "Stages.hpp"
#include "Tiling.hpp"
#include "TopClamp.hpp"
#include "core/ClientChrome.hpp"
#include "core/Minimize.hpp"
#include "core/PointerGesture.hpp"
#include "core/Protocol.hpp"
#include "core/Theme.hpp"
#include "core/Tiling.hpp"
#include "core/WindowRim.hpp"

#include <hyprland/src/config/ConfigValue.hpp>
#include <hyprland/src/config/shared/actions/ConfigActions.hpp>
#include "HyprCompat.hpp"
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/ViewHitTester.hpp>
#include <hyprland/src/desktop/state/ViewState.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/devices/IKeyboard.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/layout/supplementary/DragController.hpp>
#include <hyprland/src/layout/target/Target.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/render/pass/BorderPassElement.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopTimer.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/protocols/LayerShell.hpp>
#include <hyprland/src/protocols/XDGShell.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/protocols/core/DataDevice.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/decorations/DecorationPositioner.hpp>
#include <hyprland/src/render/pass/RectPassElement.hpp>
#include <hyprland/src/render/pass/TexPassElement.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include <drm_fourcc.h>
#include <linux/input-event-codes.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <format>
#include <functional>
#include <optional>
#include <set>
#include <string>
#include <string_view>
#include <type_traits>
#include <utility>
#include <vector>

namespace tb    = gf::titlebar;
namespace theme = gf::theme;

namespace {
    // Higher priority = evaluated first by the positioner = closer to the window. Above the border's
    // priority so the border (and its rounded corners) wraps titlebar + content as one window.
    // Measured in S2: at 10000 the bar was placed outside the border.
    constexpr uint32_t DECORATION_PRIORITY = 10005;

    // The single pointer gesture started on a titlebar (there is one seat pointer). Its lifetime and
    // the ownership of pressed buttons are decided by the press tracker (core/PointerGesture.*).
    struct SPointerGrab {
        CGrassfieldTitlebar*      deco = nullptr; // checked against state().titlebars before use
        std::optional<tb::Button> button;         // pressed button, activated on release over the same button
        bool                      dragging = false;
        bool                      moved    = false; // the pointer passed kDragThreshold: the window follows it
        bool                      unzoom   = false; // pressed on a maximized window: un-zoom it when the move starts
        CBox                      zoomedSurface;    // surface box of that maximized window at the press
        bool                      untile   = false; // pressed on a tiled window: its size from before comes back when the move starts
        PHLWINDOWREF              window;   // window being moved (its tiling preview: gf::tiler::previewOf)
        Vector2D                  pressPos; // pointer at press (global logical)
        CBox                      startBox; // window layout box at press
        CBox                      pressBox; // the same, never changed by an un-zoom or un-tile (a drop on the Stages strip gives it back)
        bool                      refloat = false; // pressed on a window in Hyprland's own layout: it floats again when the move starts (A3-10)
        bool                      plainPress = false; // pressed on a window that was neither zoomed nor tiled
        bool                      unmovable  = false; // the window closed or unmapped during the drag (logged once, gate C1)
        bool                      member     = false; // a Split View member (TL33, step 6b): swapped or back in its half at the end
        bool                      revealed   = false; // that member's drag started on its revealed bar (step 6e, D75): its press and
                                                      // release are cancelled on the bus (revealPresses), not tracked by `presses`
        double                    barOffset  = 0.0;   // the revealed bar's top relative to the surface's top once it moves (above it)
        std::vector<WP<IPointer>> devices;  // pointer devices present at the press
    };

    struct SPointerInput {
        SPointerGrab                      grab;
        gf::input::CPointerGestureTracker presses;
        CGrassfieldTitlebar*              hovered = nullptr; // capsule under the pointer (the accent tint); checked with isLive
        std::optional<tb::Button>         hoverButton;       // the button under the pointer in `hovered` (its disc)
        bool                              zoomHolding = false; // a press that began on a zoom button goes on (the long press)
        PHLWINDOWREF                      activeWindow;      // last window reported active (its lights are coloured)
        gf::chrome::CRevealPresses        revealPresses;     // presses on a revealed full-screen titlebar (P6)
        gf::chrome::CHeldButtons          heldButtons;       // the buttons Hyprland holds, as the bus shows them (P6)
        CGrassfieldTitlebar*              revealArmed = nullptr; // its light pressed, activated on release over it
        std::optional<tb::Button>         revealLight;
        gf::tiling::CHoverDwell           zoomHover; // TL22: the zoom light under the pointer, a hover after tiling.hoverDelay
        bool zoomLightTracked = false; // zoomHover holds a light (its last update named one): only then can no light change it
        // CIO-06: one finger's gesture on a titlebar (a light tapped, the bar dragged), apart from the pointer's: Hyprland offers
        // touches to no decoration, so the plugin takes a touch down on a bar from the bus, and that touch's motion and up.
        std::optional<int32_t> touchId;      // the finger that pressed a bar (its events are the titlebar's until its up)
        PHLMONITORREF          touchMonitor; // the output the touch device maps to, at the down (its motion's coordinates)
        Vector2D               touchPos;     // the finger's last position, global layout coordinates
        SPointerGrab           touchGrab;
        SP<CEventLoopTimer>               zoomTimer; // posts the hover once the delay passed (code of this library: removed at unload)
    };

    bool sessionLocked() {
        return !g_pSessionLockManager || g_pSessionLockManager->isSessionLocked(); // undecidable: locked (failures stay locked)
    }

    // The shell's menu bar (a layer of that namespace on the monitor): a revealed full-screen titlebar starts below it.
    constexpr std::string_view kMenubarNamespace = "grassfield-menubar";
    constexpr double           kMaxMenubarInset  = 64.0; // a larger layer of that name is not a menu bar: the bar stays at the top

    double menubarInset(const PHLMONITOR& mon) {
        if (!mon)
            return 0.0;
        for (const auto& level : mon->m_layerSurfaceLayers) {
            for (const auto& ref : level) {
                const auto ls = ref.lock();
                if (ls && gf::compat::layerMapped(ls) && ls->m_namespace == kMenubarNamespace)
                    return ls->m_geometry.h > 0.0 && ls->m_geometry.h <= kMaxMenubarInset ? ls->m_geometry.h : 0.0;
            }
        }
        return 0.0;
    }

    // A surface drawn over a revealed full-screen titlebar takes its own presses: a layer popup (the menu bar's menus) or
    // an Overlay layer (a dialog, the menu bar itself), as Hyprland orders pointer focus (CInputManager::mouseMoveUnified).
    bool overlaySurfaceAt(const Vector2D& pos, const PHLMONITOR& mon) {
        if (!mon || !Desktop::viewState())
            return false;
        Vector2D local;
        PHLLS    layer;
        if (Desktop::viewState()->hitTest().layerPopupSurfaceAt(pos, mon, &local, &layer))
            return true;
        return Desktop::viewState()->hitTest().layerSurfaceAt(pos, &mon->m_layerSurfaceLayers[ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY], &local, &layer) != nullptr;
    }

    // Constructed on first use, inside a guarded call, so a throwing constructor cannot escape (R13).
    SPointerInput& pointerInput() {
        static SPointerInput input;
        return input;
    }

    // ADR-0036 D65: the outputs the shell was last told have a revealed full-screen titlebar (its menu bar comes and goes
    // with it there). Posted on each change, from the decorations' own state.
    std::set<std::string>& postedReveals() {
        static std::set<std::string> outputs;
        return outputs;
    }

    void postReveals() {
        std::set<std::string> now;
        for (auto* deco : gf::state().titlebars) {
            const auto w   = deco->revealed() ? deco->window() : nullptr;
            const auto mon = w ? w->m_monitor.lock() : nullptr;
            if (mon)
                now.insert(mon->m_name);
        }
        auto&      last = postedReveals();
        const auto post = [](const std::string& output, bool revealed) {
            gf::ipc::postEvent(gf::events::Key{.channel = gf::events::Channel::TitlebarReveal, .id = std::hash<std::string>{}(output)},
                               gf::gfc::titlebarRevealJson(output, revealed));
        };
        for (const auto& output : last) {
            if (!now.contains(output))
                post(output, false);
        }
        for (const auto& output : now) {
            if (!last.contains(output))
                post(output, true);
        }
        last = std::move(now);
    }

    bool isLive(const CGrassfieldTitlebar* deco) {
        const auto& all = gf::state().titlebars;
        return deco && std::ranges::find(all, deco) != all.end();
    }

    CHyprColor toColor(const theme::Rgba& c, float alpha = 1.F) {
        return CHyprColor{c.r, c.g, c.b, c.a * alpha};
    }

    tb::Rect toRect(const CBox& b) {
        return tb::Rect{.x = b.x, .y = b.y, .w = b.w, .h = b.h};
    }

    // A rect or a texture drawn clipped (Element: CRectPassElement or CTexPassElement), its clip box placed where the renderer
    // draws its box, when the pass renders (GF-RQ-300, core clipWhereDrawn): in a window's pass drawn into a transformed
    // window's canvas (the overview, Stages), Hyprland moves the box into the canvas and not the clip box, so the bar's
    // background and the content's corners were clipped away there. In a monitor's pass the clip is the one given, unless that
    // pass has render modifiers (Hyprland's renderWorkspace with a translation or a scale): it then moves with the box too.
    // The pass's simplification gets what Hyprland's own rect would report, without its mix of logical and device units
    // (core clippedBounds, clippedOpaque): where it draws, and for an opaque rect the band it surely covers.
    template <typename Element>
    class CClippedPass final : public gf::compat::CCustomPassElement {
      public:
        using Data = decltype(Element::m_data);
        explicit CClippedPass(Data data) : m_data(std::move(data)) {}

        void drawGf() override {}

        std::vector<UP<IPassElement>> elementsGf() override {
            std::vector<UP<IPassElement>> out;
            gf::guarded("titlebar clipped element", [&] {
                Data       data  = m_data;
                const auto clip  = tb::clipWhereDrawn(toRect(m_data.clipBox), toRect(m_data.box), toRect(gf::compat::drawnBox(m_data.box)));
                data.clipBox     = CBox{clip.x, clip.y, clip.w, clip.h};
                out.emplace_back(makeUnique<Element>(data));
            });
            return out;
        }

        std::optional<CBox> boundingBoxGf() override {
            std::optional<CBox> out;
            gf::guarded("titlebar clipped bounds", [&] {
                const auto mon = gf::compat::renderMonitor();
                if (!mon)
                    return;
                const auto b = tb::clippedBounds(toRect(m_data.box), toRect(m_data.clipBox), mon->m_scale);
                if (b.w > 0 && b.h > 0)
                    out = CBox{b.x, b.y, b.w, b.h};
            });
            return out;
        }

        CRegion opaqueRegionGf() override {
            CRegion out;
            if constexpr (std::is_same_v<Element, CRectPassElement>) {
                gf::guarded("titlebar clipped opaque", [&] {
                    const auto mon = gf::compat::renderMonitor();
                    if (!mon || m_data.color.a < 1.F || m_data.blur)
                        return;
#ifdef GF_HYPRLAND_CORNER_RADII
                    const double roundPx = m_data.round.max();
#else
                    const double roundPx = m_data.round;
#endif
                    for (const auto& o : tb::clippedOpaque(toRect(m_data.box), toRect(m_data.clipBox), mon->m_scale, roundPx)) {
                        if (o.w > 0 && o.h > 0)
                            out.add(CBox{o.x, o.y, o.w, o.h});
                    }
                });
            }
            return out; // a texture may have transparent pixels: it covers nothing
        }

        const char* passName() override {
            return "CGrassfieldClippedPass";
        }

      private:
        Data m_data;
    };

    void addRect(const CBox& box, const CHyprColor& color, int round, float roundingPower, const CBox& clip = {}) {
        CRectPassElement::SRectData data;
        data.box           = box;
        data.color         = color;
        data.round         = round;
        data.roundingPower = roundingPower;
        if (clip.empty()) {
            gf::compat::addPassElement(makeUnique<CRectPassElement>(data));
            return;
        }
        data.clipBox = clip; // where the renderer draws it, when the pass renders (CClippedPass)
        gf::compat::addPassElement(makeUnique<CClippedPass<CRectPassElement>>(std::move(data)));
    }

    // A rect over Hyprland's blur of what is already drawn behind it (live blur, not xray: the windows behind count), under
    // `tint`: the blurred material (owner decision D-8). Hyprland's own path (CRectPassElement with blur, as its group bars
    // and other decorations use it); with Hyprland's blur disabled in the config it is drawn as the plain tint.
    void addBlurredRect(const CBox& box, const CHyprColor& tint, int round, float roundingPower, float blurAlpha) {
        CRectPassElement::SRectData data;
        data.box           = box;
        data.color         = tint;
        data.round         = round;
        data.roundingPower = roundingPower;
        data.blur          = true;
        data.xray          = false;
        data.blurA         = blurAlpha;
        gf::compat::addPassElement(makeUnique<CRectPassElement>(data));
    }

    const char* hitName(tb::HitTarget hit) {
        switch (hit) {
            case tb::HitTarget::None: return "none";
            case tb::HitTarget::Close: return "close";
            case tb::HitTarget::Minimize: return "minimize";
            case tb::HitTarget::Zoom: return "zoom";
            case tb::HitTarget::DragArea: return "drag-area";
        }
        return "?";
    }

    void logIfFailed(std::string_view action, const Config::Actions::ActionResult& result) {
        if (!result)
            gf::logRequest(Log::WARN, "titlebar {} failed: {}", action, result.error().message);
    }

    // The minimize path, shared by the minimize button and a double-click set to "minimize": the shell owns
    // the Dock tile rectangle, so it is asked to minimize (it answers with hl.plugin.grassfield.minimize, or
    // parks the window on special:minimized itself when the plugin lacks the feature). Clicks can come from a
    // virtual pointer at any rate: the request is coalesced per window (spec FR24). A member of a Split View Desktop is not
    // minimized: its minimize light is grey, as in full screen (ADR-0036 D56).
    void requestMinimize(const PHLWINDOW& w) {
        if (gf::tiler::inSplit(w)) {
            gf::logRequest(Log::DEBUG, "titlebar minimize: refused for a Split View member (D56)");
            return;
        }
        gf::ipc::postMinimizeRequest(reinterpret_cast<uintptr_t>(w.get()));
    }

    // The one zoom toggle, shared by the zoom button (without Alt) and the double-click on the drag area (Zoom or Fill).
    // Zoom is Fill (ADR-0036 D78, gf::tiler::zoom): the window fills the work area as a tile, with the margins, and a second
    // zoom brings back its box from before; Hyprland's maximized mode without window-tiling (gate C2). A window of fixed
    // size is not zoomed (its zoom light is disabled, core lightAvailable; ADR-0040 step 1b's review); a zoomed one still
    // unzooms.
    void toggleZoom(const PHLWINDOW& w) {
        if (gf::tiler::zoom(w, true) == gf::tiling::ZoomStep::Refused && gf::tiler::fixedSize(w))
            gf::logRequest(Log::DEBUG, "titlebar zoom: refused for a window of fixed size");
    }

    // Out of Hyprland's maximized mode only (a drag that starts on a zoomed window), never into Fill.
    void leaveMaximized(const PHLWINDOW& w) {
        auto& fs = Fullscreen::controller();
        if (fs && fs->getFullscreenModes(w).internal == Fullscreen::FSMODE_MAXIMIZED)
            fs->setFullscreenMode(w, Fullscreen::FSMODE_NONE, Fullscreen::FSMODE_NONE, false);
    }

    Fullscreen::eFullscreenMode fullscreenMode(const PHLWINDOW& w) {
        const auto& fs = Fullscreen::controller();
        return fs ? fs->getFullscreenModes(w).internal : Fullscreen::FSMODE_NONE;
    }

    // Alt (Option) held on any keyboard.
    bool altHeld() {
        return (gf::compat::heldModifiers() & gf::compat::kModAlt) != 0;
    }

    // The zoom light (ADR-0015 P6, REQ-ADR0002-6): zoom (maximized) and back; with Alt held, true full screen (the shell
    // hides the menu bar as in any full screen); a window in full screen leaves it.
    void zoomLight(const PHLWINDOW& w) {
        // A window of a Split View Desktop leaves it, with or without Alt (its zoom light exits full screen; tiling.md
        // TL33, ADR-0036 D49): back on its Desktop as an ordinary window, the other filling the Split View Desktop.
        if (gf::tiler::leaveSplit(w)) {
            gf::logRequest(Log::DEBUG, "titlebar zoom of a Split View window -> back to its Desktop");
            return;
        }
        auto& fs = Fullscreen::controller();
        if (!fs)
            return;
        const auto mode = fullscreenMode(w);
        // A window of fixed size: the light is drawn disabled and its click does nothing, Alt included (ADR-0040 step
        // 1b's review), unless the window is zoomed or in full screen already: then it brings it back.
        if (!gf::chrome::lightAvailable(tb::Button::Zoom, false, gf::tiler::fixedSize(w), mode != Fullscreen::FSMODE_NONE)) {
            gf::logRequest(Log::DEBUG, "titlebar zoom: refused for a window of fixed size");
            return;
        }
        switch (gf::chrome::zoomAction(mode == Fullscreen::FSMODE_MAXIMIZED, mode == Fullscreen::FSMODE_FULLSCREEN, altHeld())) {
            case gf::chrome::ZoomAction::EnterFullscreen:
                gf::logRequest(Log::DEBUG, "titlebar zoom with Alt -> full screen");
                fs->setFullscreenMode(w, Fullscreen::FSMODE_FULLSCREEN, Fullscreen::FSMODE_FULLSCREEN, false);
                break;
            case gf::chrome::ZoomAction::LeaveFullscreen: fs->setFullscreenMode(w, Fullscreen::FSMODE_NONE, Fullscreen::FSMODE_NONE, false); break;
            case gf::chrome::ZoomAction::Zoom:
            case gf::chrome::ZoomAction::Unzoom: toggleZoom(w); break;
        }
    }

    // A move that starts on a maximized window: leave the maximized mode first (the layout gives the window
    // back its floating size), then place that size under the pointer. Moving the maximized box
    // itself would write it into the floating geometry the zoom toggle restores (FR8 regression, 2026-10-17).
    // Measured in 0.56.2: a floating window's layout box is its surface box, a maximized one's is the work
    // area (decorations included), hence the surface box recorded at the press as the reference.
    void unzoomUnderPointer(SPointerGrab& grab, const PHLWINDOW& w, const SP<Layout::ITarget>& target, const Vector2D& pointer) {
        gf::tiler::leave(w); // a tile kept while zoomed (tiling.md TL12) ends: the window leaves under the pointer
        leaveMaximized(w);
        const CBox  restored = target->position();
        const CBox& zoomed   = grab.zoomedSurface;
        const auto  box      = tb::unzoomedDragBox(tb::Rect{zoomed.x, zoomed.y, zoomed.w, zoomed.h}, restored.w, restored.h, grab.pressPos.x, grab.pressPos.y, pointer.x, pointer.y);
        gf::logRequest(Log::DEBUG, "titlebar drag un-zooms: restored {:.0f}x{:.0f} at {:.0f},{:.0f}", box.w, box.h, box.x, box.y);
        grab.startBox = CBox{box.x, box.y, box.w, box.h};
        grab.pressPos = pointer;
        grab.unzoom   = false;
    }

    // A move that starts on a tiled window gives it back its size from before tiling, under the pointer at the same
    // relative place on the titlebar, like the un-zoom above. Its tile record is Moving until the release
    // (docs/specs/tiling.md TL10): a release in a drag zone tiles it again with the same box from before, elsewhere it is Free.
    void untileUnderPointer(SPointerGrab& grab, const PHLWINDOW& w, const SP<Layout::ITarget>& target, const Vector2D& pointer) {
        grab.untile        = false;
        const auto before = gf::tiler::beginMove(w);
        if (!before)
            return;
        const CBox tiled = target->position();
        const auto box   = tb::unzoomedDragBox(tb::Rect{tiled.x, tiled.y, tiled.w, tiled.h}, before->w, before->h, grab.pressPos.x, grab.pressPos.y, pointer.x, pointer.y);
        gf::logRequest(Log::DEBUG, "titlebar drag leaves the tile: {:.0f}x{:.0f} at {:.0f},{:.0f}", box.w, box.h, box.x, box.y);
        grab.startBox = CBox{box.x, box.y, box.w, box.h};
        grab.pressPos = pointer;
    }

    // A move that starts on a window in Hyprland's own layout (Super+Ctrl+G) takes it out: it floats at its size from before, under the
    // pointer at the same place of its titlebar, as the two above. False when Hyprland refused: nothing moves.
    bool refloatUnderPointer(SPointerGrab& grab, const PHLWINDOW& w, const SP<Layout::ITarget>& target, const Vector2D& pointer) {
        const CBox placed = w->geometricBox(Desktop::View::IGeometric::GEOMETRIC_GOAL);
        if (!gf::tiler::refloat(w))
            return false;
        const CBox restored = target->position();
        const auto box = tb::unzoomedDragBox(tb::Rect{placed.x, placed.y, placed.w, placed.h}, restored.w, restored.h, grab.pressPos.x, grab.pressPos.y, pointer.x, pointer.y);
        grab.startBox  = CBox{box.x, box.y, box.w, box.h};
        grab.pressPos  = pointer;
        grab.refloat   = false;
        return true;
    }

    // Hyprland's general:snap:enabled, read at each step (a configuration reload may change it).
    bool snapEnabled() {
        const CConfigValue<Config::INTEGER> enabled("general:snap:enabled");
        return enabled.good() && *enabled != 0;
    }

    // Hyprland's misc:animate_mouse_windowdragging (false in the session, config/hypr/grassfield/looknfeel.lua), read at each
    // step: whether a window dragged with the pointer moves through the windowsMove animation or sits under the pointer at once.
    // Bound once (Hyprland's own idiom: the value follows reloads through CConfigValueBase's registry, and its destructor, run
    // when this library is unloaded, takes it out of the registry), so a drag step does no lookup by name.
    bool animateWindowDragging() {
        static const CConfigValue<Config::INTEGER> animate("misc:animate_mouse_windowdragging");
        return animate.good() && *animate != 0;
    }

    // Interactive move driven by the plugin: the window follows the pointer from the press point.
    // S2 history: with CLayoutManager::beginDragTarget and CKeybindManager::changeMouseBindMode the window
    // jumped by (window middle - press point). The cause was most likely Config::Actions::focus() warping
    // the cursor to the window middle before the drag started (found afterwards, now avoided in
    // focusAndRaise). Away from a tiling place the window snaps as in Hyprland's own move (tiling.md TL19).
    // Nothing moves until the pointer has passed kDragThreshold: a click (or the first click of a
    // double-click) never writes the window geometry.
    // `at`: where the gesture's input is (a finger, CIO-06); the pointer when not given.
    void updateMove(SPointerGrab& grab, std::optional<Vector2D> at = std::nullopt) {
        const auto w = grab.window.lock();
        if (!w || !g_layoutManager || !g_pInputManager)
            return;
        const auto target = w->layoutTarget();
        if (!target || !gf::tiler::movable(w)) {
            // Closed or unmapped during the drag: no Desktop, no layout space (gate C1). The line is what tiling.sh's C1 cases
            // look for: the risky state was reached and nothing was moved.
            if (!std::exchange(grab.unmovable, true))
                gf::logRequest(Log::INFO, "titlebar drag: window {:x} closed or unmapped during the drag: not moved (gate C1)",
                               reinterpret_cast<uintptr_t>(w.get()));
            return;
        }
        const Vector2D pointer = at.value_or(g_pInputManager->getMouseCoordsInternal());
        if (!grab.moved && !tb::exceedsDragThreshold(pointer.x - grab.pressPos.x, pointer.y - grab.pressPos.y))
            return;
        grab.moved = true;
        if (grab.unzoom)
            unzoomUnderPointer(grab, w, target, pointer);
        else if (grab.untile)
            untileUnderPointer(grab, w, target, pointer);
        else if (grab.refloat && !refloatUnderPointer(grab, w, target, pointer))
            return;
        CBox box = grab.startBox;
        box.translate(pointer - grab.pressPos);
        // TL19: away from a tiling place the window snaps to the outputs' edges and to the other windows as Hyprland's own
        // move does (the public CLayoutManager::performSnap with the general:snap values), so every drag behaves alike. A Split
        // View member does not snap: it lands in a half at the release.
        if (!grab.member && !gf::tiler::snapFor(w, pointer) && snapEnabled()) {
            Vector2D pos  = box.pos();
            Vector2D size = box.size();
            g_layoutManager->performSnap(pos, size, target, MBIND_MOVE, -1, grab.startBox.size());
            box = CBox{pos.round(), size};
        }
        // The titlebar stops at the menu bar while the pointer goes on, and follows it again on the way down. A Split
        // View member is not held there: its half starts at the output's top edge, under the menu bar (no band, D73), and it
        // never goes above where it was (step 6e, D75).
        if (grab.member)
            box.y = std::max(box.y, grab.startBox.y);
        else
            box = gf::topClamp::heldMove(w, box, pointer);
        g_layoutManager->setTargetGeom(box, target);
        // Under the pointer at once, as Hyprland's own move with animate_mouse_windowdragging off (the step of its drag:
        // setTargetGeom, warpPositionSize; the shared edge's drag does the same). Owner report on 1.0.0-rc6 ("the gesture up to
        // fill the screen is very slow"): each motion restarted the 300 ms windowsMove animation, so the window trailed the
        // pointer on its way to the menu bar (nested capture: still mid-way 100 ms after a jump of the pointer). The release's
        // tile is set after this step and keeps its animation.
        if (!animateWindowDragging())
            target->warpPositionSize();
        if (!grab.member) // a Split View member shows no tiling place: it lands in a half (TL33, step 6b)
            gf::tiler::dragMotion(w, pointer); // the place under the pointer, shown after the preview delay (TL17)
    }

    // A gesture that ends without its release (another press, a pointer device or a finger gone, the lock, the unload): the
    // window stays where it is, no tile, no light activated; a Split View member goes back in its half.
    void dropGrab(SPointerGrab& grab) {
        if (grab.dragging)
            gf::tiler::dragDone(); // no preview, no tile
        if (grab.member) {
            gf::tiler::memberDrop(grab.window.lock(), std::nullopt); // back in its half
        } else {
            gf::tiler::endMove(grab.window.lock()); // a tiled window dragged away is Free
            if (grab.moved)
                gf::tiler::followOutput(grab.window.lock());
        }
        grab = {};
    }

    // The release of a gesture (a pointer button's, or a finger's up, CIO-06) at `at`, global layout coordinates: the window's
    // last step, the place shown tiles it, a drop on another output or on the Stages strip, a light released over itself acts.
    void finishGrab(SPointerGrab grab, const Vector2D& at) {
        if (grab.dragging)
            updateMove(grab, at); // final position at the release point (none for a click)
        // A Split View member (TL33, step 6b): over the other half the two swap halves, anywhere else it goes back in its half;
        // it never takes another output's Desktop nor a tiling place.
        if (grab.member) {
            gf::tiler::memberDrop(grab.window.lock(), grab.moved ? std::optional<Vector2D>{at} : std::nullopt); // a click: nothing to place (back in its half: where it is)
            return;
        }
        // Released over the place shown (after the preview delay, TL17): the window takes it (FR47); the preview goes.
        // Released elsewhere, or before the place showed, a tiled window dragged away is Free (tiling.md TL10).
        const auto snap  = grab.dragging && grab.moved ? gf::tiler::landingOf(grab.window.lock()) : std::nullopt;
        const bool unfit = grab.dragging && grab.moved && gf::tiler::dragUnfit(grab.window.lock());
        if (grab.dragging)
            gf::tiler::dragDone();
        if (snap) {
            if (const auto w = grab.window.lock())
                gf::tiler::drop(w, *snap, grab.plainPress ? std::optional{grab.pressBox} : std::nullopt);
        }
        gf::tiler::endMove(grab.window.lock()); // no-op unless the window is still Moving
        if (unfit)
            gf::tiler::tellUnfit();
        // Dropped on another output: the window takes that output's Desktop, as after Hyprland's own move (R13), and fits its
        // work area when it is larger (owner report on 1.0.0-rc6; a tile placed by the release is left alone).
        if (grab.dragging && grab.moved) {
            gf::tiler::followOutput(grab.window.lock());
            if (!snap)
                gf::tiler::fitAfterDrop(grab.window.lock(), grab.pressBox);
        }
        // Released on the Stages strip (a window dragged onto the strip becomes a stage of its own): the plugin does
        // what the shell's op move "new" does; the shell cannot see a titlebar drag (stages.md, Shell side work item 1).
        if (grab.dragging && grab.moved) {
            if (const auto w = grab.window.lock()) {
                const auto& p = grab.pressBox;
                gf::stager::dropOnStrip(w, at.x, at.y, snap.has_value(),
                                        grab.plainPress ? std::optional<gf::stages::Box>{gf::stages::Box{p.x, p.y, p.w, p.h}} : std::nullopt);
            }
        }

        if (grab.button)
            CGrassfieldTitlebar::releaseLight(isLive(grab.deco) ? grab.deco : nullptr, *grab.button, at);
    }

    std::vector<WP<IPointer>> pointerDevices() {
        std::vector<WP<IPointer>> devices;
        if (g_pInputManager) {
            for (const auto& device : g_pInputManager->m_pointers)
                devices.emplace_back(device);
        }
        return devices;
    }

    // Every pointer device present at the press still exists. Hyprland 0.56.2 does not release the
    // buttons of a pointer device that goes away (CInputManager::destroyPointer), so a vanished device
    // means the gesture's release may never arrive.
    bool devicesIntact(const std::vector<WP<IPointer>>& devices) {
        if (!g_pInputManager)
            return false;
        const auto& present = g_pInputManager->m_pointers;
        return std::ranges::all_of(devices, [&present](const WP<IPointer>& device) {
            const auto alive = device.lock();
            return alive && std::ranges::find(present, alive) != present.end();
        });
    }

    // Focus without Config::Actions::focus(): that action warps the cursor to the window middle when the
    // pointer is outside the client surface (measured in S2), which breaks clicks and drags on the bar.
    // Whether the window holds the keyboard decides, not whether Hyprland counts it active: after a session
    // unlock with the pointer off the windows, Hyprland still counts its last window active while the keyboard
    // is on no surface (tests/compositor/click_focus.sh).
    void focusAndRaise(const PHLWINDOW& w) {
        if (!gf::deferredFocus::windowHoldsKeyboard(w))
            gf::deferredFocus::focusWindow(w, Desktop::FOCUS_REASON_CLICK);
        logIfFailed("raise", Config::Actions::alterZOrder("top", w));
    }

    // A window drawn where it is, taking input: no overview or Stages transform, no input block. Only such a window
    // shows hover glyphs (a transformed window is drawn away from where the pointer hovers its real lights).
    bool drawnInPlace(const PHLWINDOW& w) {
        return w && !gf::compat::hasTransformers(w) && !w->isInputBlocked();
    }

    // The topmost window under `pos` and its titlebar, found once per pointer motion and shared by the glyph hover and the zoom
    // light's hover (CIO-07). Plain geometry over Hyprland's window list, walked from the top (the stacking order `hyprctl
    // clients` reports): the first mapped window on a visible workspace whose surface or titlebar contains the pointer decides.
    // A revealed full-screen titlebar is drawn over every window (P6) and decides first. Each window's titlebar is one lookup
    // (CGrassfieldTitlebar::of), no walk of the titlebars per window. Hyprland's hit tester is not used here: calling
    // CViewHitTester::windowAt from this motion listener cost Qt and GTK4 windows their keyboard enter on a titlebar click
    // (tests/compositor/click_focus.sh clients, 2026-10-22: 13/15 with it, 15/15 without).
    struct SUnderPointer {
        PHLWINDOW            window;            // the topmost window under the pointer (or the revealed bar's window)
        CGrassfieldTitlebar* deco     = nullptr; // its titlebar, when the pointer is on its bar
        bool                 revealed = false;   // that bar is a revealed full-screen (or Split View) one
    };

    SUnderPointer underPointer(const Vector2D& pos) {
        SUnderPointer under;
        for (auto* deco : gf::state().titlebars) {
            if (deco->revealed() && deco->barContains(pos)) {
                under.window   = deco->window();
                under.deco     = deco;
                under.revealed = true;
                return under;
            }
        }
        if (!Desktop::windowState())
            return under;
        const auto& windows = Desktop::windowState()->windows();
        for (auto it = windows.rbegin(); it != windows.rend(); ++it) {
            const auto& w = *it;
            if (!w || !gf::compat::mapped(w) || w->isHidden() || !w->m_workspace || !gf::compat::workspaceVisible(w->m_workspace))
                continue;
            auto*      deco  = CGrassfieldTitlebar::of(w);
            const bool onBar = deco && deco->barContains(pos);
            if (!onBar && !w->getWindowMainSurfaceBox().containsPoint(pos))
                continue; // not under the pointer: a window further down may be
            under.window = w;
            under.deco   = onBar ? deco : nullptr;
            return under;
        }
        return under;
    }

    // The titlebar whose lights are under the pointer, on the topmost window there.
    CGrassfieldTitlebar* titlebarHoveredAt(const SUnderPointer& under, const Vector2D& pos) {
        if (!under.deco)
            return nullptr;
        if (under.revealed)
            return under.deco->buttonGroupContains(pos) ? under.deco : nullptr;
        return drawnInPlace(under.window) && under.deco->buttonGroupContains(pos) ? under.deco : nullptr;
    }

    // The capsule's metrics for the side the shell pushed (config controlsSide, R-4.1.5).
    tb::Metrics barMetrics() {
        return tb::Metrics{.rightSide = gf::state().controlsRight};
    }

    uint64_t nowMs() {
        return static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now().time_since_epoch()).count());
    }

    uint64_t addressOf(const PHLWINDOW& w) {
        return reinterpret_cast<uintptr_t>(w.get());
    }

    // The window's menu at `at` (the compositor's layout): asked from the shell, which draws it.
    void requestMenu(const PHLWINDOW& w, const Vector2D& at) {
        gf::ipc::postEvent(gf::events::Key{.channel = gf::events::Channel::TitlebarMenu, .id = 0},
                           gf::gfc::titlebarMenuJson(std::format("{:x}", addressOf(w)), static_cast<int>(std::lround(at.x)), static_cast<int>(std::lround(at.y))));
    }

    // The topmost window under `pos` whose zoom light contains it (TL22, TL24), and that light: the window underPointer found
    // (a revealed full-screen bar is over every window). A window of fixed size (gf::tiler::fixedSize) is under the pointer,
    // but none of its lights opens the tiling popover: nothing in it can be tiled, and its zoom light is disabled, drawn so by a
    // Grassfield app and by the plugin's titlebar alike (core lightAvailable; ADR-0040 step 1b: About This Computer's grey zoom
    // light opened the popover, the nested pass of 85c2c10).
    std::optional<std::pair<PHLWINDOW, CBox>> zoomLightAt(const SUnderPointer& under, const Vector2D& pos) {
        const auto& w = under.window;
        if (!w || gf::tiler::fixedSize(w) || (!under.revealed && !drawnInPlace(w)))
            return std::nullopt;
        const auto light = CGrassfieldTitlebar::zoomLightOf(w);
        if (!light)
            return std::nullopt;
        return light->containsPoint(pos) ? std::optional{std::pair{w, *light}} : std::nullopt;
    }

    // Posts what the hover tracker decided (event channel TileHover: the latest state wins).
    void postHover(const gf::tiling::HoverChange& change, const PHLWINDOW& w, const CBox& light) {
        const gf::events::Key key{.channel = gf::events::Channel::TileHover, .id = 0};
        if (change.leave)
            gf::ipc::postEvent(key, gf::tiling::tileHoverJson(*change.leave, gf::tiling::HoverState::Leave));
        if (change.enter && w && gf::state().tilingLayouts) // off (TL32): Super+Ctrl+L and the Window menu still open it
            gf::ipc::postEvent(key, gf::tiling::tileHoverJson(*change.enter, gf::tiling::HoverState::Enter, gf::tiling::Rect{light.x, light.y, light.w, light.h},
                                                              gf::tiler::tileable(w), gf::tiler::splittable(w), gf::tiler::unfitZones(w), gf::tiler::unfitPlaces(w)));
    }

    void armZoomTimer(uint64_t ms);

    // A Top or Overlay layer surface, or a layer popup, is under `pos`: Hyprland's own pointer order puts it above every
    // window (CInputManager::mouseMoveUnified, as DesktopFocus's underCursor reads it), so a light there is covered.
    bool layerUnderPointer(const Vector2D& pos) {
        if (!Desktop::viewState() || !State::monitorState())
            return false;
        const auto mon = State::monitorState()->query().vec(pos).run();
        if (!mon)
            return false;
        Vector2D   local;
        PHLLS      layer;
        const auto tester = Desktop::viewState()->hitTest();
        if (tester.layerPopupSurfaceAt(pos, mon, &local, &layer))
            return true;
        for (const auto level : {ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY, ZWLR_LAYER_SHELL_V1_LAYER_TOP}) {
            if (tester.layerSurfaceAt(pos, &mon->m_layerSurfaceLayers[level], &local, &layer))
                return true;
        }
        return false;
    }

    // TL22, TL34 (integrator review of 4ead6fb): nothing of the hover over the lock, under a foreign Exclusive layer or under a
    // layer (core hoverCoverEffect). Read only: Hyprland's lists are never changed.
    gf::tiling::HoverCoverEffect zoomLightsCover(const Vector2D& pos) {
        gf::tiling::HoverCover cover{.locked = gf::deferredFocus::sessionLocked(), .exclusiveNamespaces = {}, .layerUnderPointer = false};
        if (g_pInputManager) {
            for (const auto& ref : gf::compat::exclusiveLayers()) {
                const auto ls = ref.lock();
                if (ls && gf::compat::layerMapped(ls))
                    cover.exclusiveNamespaces.push_back(ls->m_namespace);
            }
        }
        if (gf::tiling::hoverCoverEffect(cover) == gf::tiling::HoverCoverEffect::None)
            cover.layerUnderPointer = layerUnderPointer(pos); // the hit test only when nothing else covers the lights
        return gf::tiling::hoverCoverEffect(cover);
    }

    // TL22: the zoom light under the pointer now (pointer motion, the hover delay's timer, the unlock). No button may be held:
    // a press ends the hover until the pointer leaves the light (CHoverDwell::press). Covered lights (D24): the lock or a
    // foreign Exclusive layer ends the hover and forgets the light, so the hover starts over once the desktop is back; a layer
    // over the light counts as a press, so a popover the user closed over the light does not come back by itself, and the
    // popover's own layer never hands the hover to a light under it.
    // CIO-07: with no light under the pointer and none held by the tracker, nothing can change (an update with no light and a
    // press are both no-ops then): the cover check (the Exclusive layers' namespaces, three layer hit tests) is skipped, which
    // is every motion over the desktop, a window's content or a layer.
    gf::tiling::HoverChange zoomHoverUpdate(std::optional<uint64_t> window, uint64_t now) {
        auto& input            = pointerInput();
        input.zoomLightTracked = window.has_value();
        return input.zoomHover.update(window, now);
    }

    void updateZoomHover(const SUnderPointer* known = nullptr) {
        auto& input = pointerInput();
        if (!g_pInputManager)
            return;
        const Vector2D pos = g_pInputManager->getMouseCoordsInternal();
        const auto     now = nowMs();
        std::optional<std::pair<PHLWINDOW, CBox>> at;
        // No button may be held, except the press that began on the zoom button (the long press, CHoverDwell::hold).
        if (!g_pInputManager->hasHeldButtons() || input.zoomHolding)
            at = zoomLightAt(known ? *known : underPointer(pos), pos);
        if (!at && !input.zoomLightTracked)
            return;
        const auto covered = zoomLightsCover(pos);
        if (covered != gf::tiling::HoverCoverEffect::None) {
            postHover(covered == gf::tiling::HoverCoverEffect::Away ? zoomHoverUpdate(std::nullopt, now) : input.zoomHover.press(), nullptr, CBox{});
            if (input.zoomTimer)
                input.zoomTimer->updateTimeout(std::nullopt);
            return;
        }
        const auto w      = at ? at->first : nullptr;
        const auto change = zoomHoverUpdate(w ? std::optional{addressOf(w)} : std::nullopt, now);
        postHover(change, w, at ? at->second : CBox{});
        if (const auto wait = input.zoomHover.remaining(now))
            armZoomTimer(*wait);
    }

    void armZoomTimer(uint64_t ms) {
        auto& input = pointerInput();
        if (!g_pEventLoopManager)
            return;
        if (!input.zoomTimer) {
            input.zoomTimer = makeShared<CEventLoopTimer>(
                std::nullopt, [](const SP<CEventLoopTimer>& /*self*/, void* /*data*/) { gf::guarded("titlebar zoom hover", [] { updateZoomHover(); }); }, nullptr);
            g_pEventLoopManager->addTimer(input.zoomTimer);
        }
        input.zoomTimer->updateTimeout(std::chrono::milliseconds(ms));
    }

    // Pointer motion: the capsule's tint and the disc of the button under the pointer follow it. Only the titlebars that change
    // are damaged.
    void updateHover(const SUnderPointer& under) {
        auto&      input  = pointerInput();
        const auto pos    = g_pInputManager ? g_pInputManager->getMouseCoordsInternal() : Vector2D{};
        auto*      now    = g_pInputManager ? titlebarHoveredAt(under, pos) : nullptr;
        auto*      was    = input.hovered;
        const auto button = now ? now->buttonAt(pos) : std::nullopt;
        if (now == was && button == input.hoverButton)
            return;
        input.hovered     = now;
        input.hoverButton = button;
        if (isLive(was))
            was->damageEntire();
        if (now)
            now->damageEntire();
    }
} // namespace

CGrassfieldTitlebar::CGrassfieldTitlebar(const PHLWINDOW& window) : CDecorationBase(window), m_owner(window), m_ownerKey(window.get()) {
    gf::state().titlebars.push_back(this);
    gf::state().titlebarByWindow[m_ownerKey] = this;
    m_lastShown = shouldShow();
}

CGrassfieldTitlebar::~CGrassfieldTitlebar() {
    std::erase(gf::state().titlebars, this);
    if (const auto it = gf::state().titlebarByWindow.find(m_ownerKey); it != gf::state().titlebarByWindow.end() && it->second == this)
        gf::state().titlebarByWindow.erase(it);
    gf::forgetRegisteredDecoration(this);
    gf::guarded("titlebar destructor", [this] {
        auto& input = pointerInput();
        if (m_revealed)
            postReveals(); // closed while revealed: its output's menu bar no longer follows it
        if (input.hovered == this)
            input.hovered = nullptr;
        if (input.revealArmed == this) {
            input.revealArmed = nullptr;
            input.revealLight.reset();
        }
        if (input.touchGrab.deco == this) {
            // Its window is going: the finger's gesture goes (its remaining events stay the titlebars' until its up).
            if (input.touchGrab.dragging)
                gf::tiler::dragDone();
            if (input.touchGrab.member)
                gf::tiler::memberDragForget();
            input.touchGrab = {};
        }
        if (input.grab.deco == this) {
            // The window is going away: drop the gesture (and redraw where its tiling preview was). The press ownership
            // stays, so the release that will still arrive is not mistaken for a client's (another titlebar under the
            // pointer consumes it; elsewhere the seat drops it, as the client never saw the press).
            if (input.grab.dragging)
                gf::tiler::dragDone();
            if (input.grab.member)
                gf::tiler::memberDragForget(); // reconcile checks its record again (integrator PASS on 12e3dd3, NIT)
            input.grab = {};
            input.presses.dropGesture();
        }
    });
}

PHLWINDOW CGrassfieldTitlebar::window() const {
    return m_owner.lock();
}

CGrassfieldTitlebar* CGrassfieldTitlebar::of(const PHLWINDOW& w) {
    if (!w)
        return nullptr;
    const auto& byWindow = gf::state().titlebarByWindow;
    const auto  it       = byWindow.find(w.get());
    // A window freed and another made at the same address: the entry is the old window's until its titlebar goes.
    return it != byWindow.end() && it->second->window() == w ? it->second : nullptr;
}

bool CGrassfieldTitlebar::titlebarAllowed() const {
    const auto w = window();
    if (!w || !gf::compat::mapped(w) || w->isHidden())
        return false;
    if (gf::compat::x11Borderless(w))
        return false;
    if (w->m_ruleApplicator && !w->m_ruleApplicator->decorate().valueOrDefault())
        return false;
    return !gf::chrome::isClientChrome(w); // the app draws its own lights and toolbar (ADR-0015 P1)
}

bool CGrassfieldTitlebar::shouldShow() const {
    const auto w = window();
    if (!w || !titlebarAllowed()) // a window in Hyprland's own layout has its controls too (cahier des charges § 6.3; A3-10)
        return false;
    if (const auto& fs = Fullscreen::controller(); fs && fs->getFullscreenModes(w).internal == Fullscreen::FSMODE_FULLSCREEN)
        return false; // away; the pointer at the top edge reveals it (P6, revealable)
    return !gf::tiler::inSplit(w); // a Split View member's too, whatever its state: its half's top edge reveals it (TL33, D73)
}

bool CGrassfieldTitlebar::revealable() const {
    const auto w = window();
    if (!w || !w->m_workspace || !gf::compat::workspaceVisible(w->m_workspace))
        return false;
    const auto& fs = Fullscreen::controller();
    if (!fs || (fs->getFullscreenModes(w).internal != Fullscreen::FSMODE_FULLSCREEN && !gf::tiler::inSplit(w)))
        return false; // in full screen, or a Split View member (step 6e, D74)
    if (sessionLocked())
        return false; // every press is the lock screen's
    // The pointer belongs to the client (review of part B, major 2): a pointer it confines or locks (a game that scrolls at
    // the screen's edge: pushing up there and clicking the corner hit a working close light), a move or resize it started
    // (or a key binding's), a drag and drop.
    if (g_pInputManager && g_pInputManager->isConstrained())
        return false;
    if (g_layoutManager) {
        if (const auto& drag = g_layoutManager->dragController(); drag && drag->mode() != MBIND_INVALID)
            return false;
    }
    if (PROTO::data && PROTO::data->dndActive())
        return false;
    // A special workspace shown on the monitor is drawn above the full-screen window: the bar would be under its windows.
    if (const auto mon = w->m_monitor.lock(); mon && mon->m_activeSpecialWorkspace && mon->m_activeSpecialWorkspace != w->m_workspace)
        return false;
    return drawnInPlace(w) && titlebarAllowed();
}

bool CGrassfieldTitlebar::revealed() const {
    return m_revealed;
}

double CGrassfieldTitlebar::shownBarHeight(const PHLWINDOW& w) {
    const auto* deco = of(w); // one lookup per rim drawn (was a walk of every titlebar: O(N^2) per frame)
    if (!deco || !deco->shouldShow())
        return 0.0;
    const CBox bar = deco->layoutBox(); // what drawTitlebar draws: nothing until the positioner placed it
    return bar.w > 0 && bar.h > 0 ? bar.h : 0.0;
}

std::optional<CBox> CGrassfieldTitlebar::zoomLightOf(const PHLWINDOW& w) {
    if (!w)
        return std::nullopt;
    const auto* deco = of(w);
    if (deco && deco->barShown()) {
        const CBox bar   = deco->barBox();
        const auto light = tb::buttonRect(tb::Button::Zoom, bar.w, barMetrics());
        return CBox{bar.x + light.x, bar.y + light.y, light.w, light.h};
    }
    // TL24: a Grassfield app draws its capsule itself at the tokens' places (ADR-0015 WindowControls), not in full screen, on
    // the side the setting says.
    if (!gf::chrome::isClientChrome(w) || !gf::compat::appClass(w).starts_with("org.grassfield.") || fullscreenMode(w) == Fullscreen::FSMODE_FULLSCREEN)
        return std::nullopt;
    const auto  role    = gf::compat::xdgTag(w);
    const CBox  surface = w->getWindowMainSurfaceBox();
    const auto  light   = tb::appZoomButton(role && (*role == "info" || *role == "progress"), gf::state().controlsRight, surface.w);
    return CBox{surface.x + light.x, surface.y + light.y, light.w, light.h};
}

void CGrassfieldTitlebar::popoverRequest(std::string_view address) {
    const auto id = gf::minimize::parseAddress(address);
    if (!id || !Desktop::windowState()) {
        gf::logRequest(Log::WARN, "tile_popover: rejected: invalid window address");
        return;
    }
    PHLWINDOW w;
    for (const auto& candidate : Desktop::windowState()->windows()) {
        if (candidate && gf::compat::mapped(candidate) && addressOf(candidate) == *id)
            w = candidate;
    }
    if (!w) {
        gf::logRequest(Log::WARN, "tile_popover: no mapped window {:x}", *id);
        return;
    }
    // Its zoom light is disabled: nothing opens from it (ADR-0040 step 1b; Super+Ctrl+L included).
    if (gf::tiler::fixedSize(w)) {
        gf::logRequest(Log::INFO, "tile_popover: refused: window {:x} is of fixed size", *id);
        return;
    }
    // Without a known light: the top-left corner of the frame, where the lights of a third-party title bar usually are.
    const CBox surface = w->getWindowMainSurfaceBox();
    const double band  = gf::chrome::bandOf(w);
    const CBox light   = zoomLightOf(w).value_or(CBox{surface.x, surface.y - band, theme::kTitlebarHeight, theme::kTitlebarHeight});
    gf::ipc::postEvent(gf::events::Key{.channel = gf::events::Channel::TileHover, .id = 0},
                       gf::tiling::tileHoverJson(*id, gf::tiling::HoverState::Open, gf::tiling::Rect{light.x, light.y, light.w, light.h}, gf::tiler::tileable(w),
                                                 gf::tiler::splittable(w), gf::tiler::unfitZones(w), gf::tiler::unfitPlaces(w)));
}

SDecorationPositioningInfo CGrassfieldTitlebar::getPositioningInfo() {
    SDecorationPositioningInfo info;
    info.policy   = DECORATION_POSITION_STICKY;
    info.edges    = DECORATION_EDGE_TOP;
    info.priority = DECORATION_PRIORITY;
    info.reserved = true;
    gf::guarded("titlebar getPositioningInfo", [&] {
        m_lastShown         = shouldShow();
        info.desiredExtents = SBoxExtents{.topLeft = Vector2D{0.0, m_lastShown ? theme::kTitlebarHeight : 0.0}, .bottomRight = Vector2D{0.0, 0.0}};
    });
    return info;
}

void CGrassfieldTitlebar::onPositioningReply(const SDecorationPositioningReply& /*reply*/) {
    // The assigned box is read back from the positioner when needed (layoutBox()).
}

eDecorationType CGrassfieldTitlebar::getDecorationType() {
    return DECORATION_CUSTOM;
}

eDecorationLayer CGrassfieldTitlebar::getDecorationLayer() {
    // Under the window surface: the background also fills the surface's rounded top corners.
    return DECORATION_LAYER_UNDER;
}

uint64_t CGrassfieldTitlebar::getDecorationFlags() {
    return DECORATION_ALLOWS_MOUSE_INPUT | DECORATION_PART_OF_MAIN_WINDOW;
}

std::string CGrassfieldTitlebar::getDisplayName() {
    return "grassfield-titlebar";
}

void CGrassfieldTitlebar::updateWindow(PHLWINDOW /*window*/) {
    gf::guarded("titlebar updateWindow", [this] { refresh(); });
}

void CGrassfieldTitlebar::refresh() {
    const auto w = window();
    if (!w)
        return;
    if (m_revealed && !revealable()) {
        damageRevealed(); // the window left full screen (or its workspace): the revealed bar goes with it
        m_revealed = false;
        postReveals();
    }
    const bool show = shouldShow();
    if (show == m_lastShown)
        return;
    m_lastShown = show;
    if (g_pDecorationPositioner)
        g_pDecorationPositioner->repositionDeco(this);
    gf::compat::updateDecorations(w);
    if (g_pHyprRenderer)
        g_pHyprRenderer->damageWindow(w);
}

void CGrassfieldTitlebar::onTitleChanged() {
    if (m_title.text == (window() ? gf::compat::title(window()) : std::string{}))
        return;
    m_title.texture.reset(); // rebuilt lazily in draw()
    damageEntire();
}

CBox CGrassfieldTitlebar::layoutBox() const {
    if (!g_pDecorationPositioner)
        return {};
    // NOLINTNEXTLINE(cppcoreguidelines-pro-type-const-cast): the positioner API is not const-correct
    return g_pDecorationPositioner->getWindowDecorationBox(const_cast<CGrassfieldTitlebar*>(this));
}

CBox CGrassfieldTitlebar::revealBox() const {
    const auto w   = window();
    const auto mon = w ? w->m_monitor.lock() : nullptr;
    if (!w || !mon)
        return {};
    const CBox surface = w->getWindowMainSurfaceBox(); // the monitor's box in full screen, its half for a Split View member
    // A member dragged by this bar (D75), once it moves: the bar above the window (the window's content below it, as any
    // window dragged by its titlebar; the review of #99: 24 px of content showed above the bar).
    if (const auto& grab = pointerInput().grab; grab.revealed && grab.moved && grab.deco == this)
        return CBox{surface.x, surface.y + grab.barOffset, surface.w, theme::kTitlebarHeight};
    return CBox{surface.x, mon->m_position.y + menubarInset(mon), surface.w, theme::kTitlebarHeight};
}

void CGrassfieldTitlebar::endRevealedDrag(std::optional<Vector2D> at) {
    auto& input = pointerInput();
    if (!input.grab.revealed)
        return;
    auto* deco = isLive(input.grab.deco) ? input.grab.deco : nullptr;
    if (deco)
        deco->damageRevealed(); // where the bar hung above the window
    SPointerGrab grab = std::exchange(input.grab, {});
    gf::tiler::memberDrop(grab.window.lock(), at);
    if (deco)
        deco->damageRevealed(); // where it is again
}

void CGrassfieldTitlebar::refreshWindow(const PHLWINDOW& w) {
    gf::guarded("titlebar refreshWindow", [&w] {
        for (auto* deco : gf::state().titlebars) {
            if (w && deco->window() == w)
                deco->refresh();
        }
    });
}

CBox CGrassfieldTitlebar::barBox() const {
    return m_revealed ? revealBox() : layoutBox();
}

bool CGrassfieldTitlebar::barShown() const {
    return m_revealed || shouldShow();
}

bool CGrassfieldTitlebar::barContains(const Vector2D& pos) const {
    return barShown() && barBox().containsPoint(pos);
}

bool CGrassfieldTitlebar::buttonGroupContains(const Vector2D& pos) const {
    if (!barShown())
        return false;
    const CBox bar = barBox();
    return tb::overButtonGroup(pos.x - bar.x, pos.y - bar.y, bar.w, barMetrics());
}

std::optional<tb::Button> CGrassfieldTitlebar::buttonAt(const Vector2D& pos) const {
    if (!barShown())
        return std::nullopt;
    const CBox bar = barBox();
    return tb::buttonForHit(tb::hitTest(pos.x - bar.x, pos.y - bar.y, bar.w, barMetrics()));
}

void CGrassfieldTitlebar::damageRevealed() {
    if (!m_revealed || !g_pHyprRenderer)
        return;
    CBox box = revealBox();
    g_pHyprRenderer->damageBox(box.expand(2));
}

void CGrassfieldTitlebar::damageEntire() {
    gf::guarded("titlebar damageEntire", [this] {
        const auto w = window();
        if (!w || !g_pHyprRenderer)
            return;
        if (m_revealed) {
            damageRevealed();
            return;
        }
        CBox box = layoutBox();
        box.translate(gf::compat::floatingOffset(w));
        g_pHyprRenderer->damageBox(box.expand(2));
    });
}

void CGrassfieldTitlebar::drawGf(PHLMONITOR monitor, float alpha) {
    gf::guarded("titlebar draw", [&] {
        drawPreview(monitor, alpha);
        drawTitlebar(monitor, alpha);
    });
}

// A drag of this window over a tiling place: the place's frame under the window and over the windows behind it (this
// decoration is drawn under the window's surface, after the windows below it), as the blurred material (owner decision D-8):
// its edge, then a plate of Hyprland's blur of the windows behind under the appearance's tint.
// Cheap: one blurred element, only while a drag shows a place, damage limited to the frame (gf::tiler). Drawn for a window
// whose bar is hidden too: Hyprland's move of a client-chrome window shows the same preview (tiling.md TL16).
void CGrassfieldTitlebar::drawPreview(const PHLMONITOR& monitor, float alpha) {
    const auto w = window();
    if (!w || !monitor || !g_pHyprRenderer)
        return;
    if (const auto* zones = gf::tiler::zonesShownFor(w)) { // Shift: every zone of the active layout, the target among them (TL39)
        if (zones->monitor.lock() == monitor)
            drawZones(monitor, alpha, *zones);
        return;
    }
    if (m_zoneNumbers.used)
        m_zoneNumbers = {}; // the zones went: their textures too
    const auto snap = gf::tiler::previewOf(w);
    if (!snap || snap->monitor.lock() != monitor)
        return;
    if (snap->join) { // TL43: the Mist between the two windows
        drawBridge(monitor, *snap->join);
        return;
    }
    const float  scale    = monitor->m_scale;
    const double rounding = std::max(0.0, static_cast<double>(gf::compat::rounding(w)));
    const float  power    = gf::compat::roundingPower(w);
    const auto   palette  = theme::titlebarPalette(gf::state().appearance.current);
    const int    roundPx  = tb::windowCornerPx(static_cast<float>(rounding), scale); // the window's own corner, as Hyprland cuts it
    CBox preview = snap->frame;
    preview.translate(-monitor->m_position);
    addRect(preview.scale(scale).round(), toColor(palette.previewRim, alpha), roundPx, power);
    CBox inner = snap->frame;
    inner.translate(-monitor->m_position);
    inner.expand(-theme::kTilePreviewRim);
    addBlurredRect(inner.scale(scale).round(), toColor(palette.previewTint, alpha), std::max(0, roundPx - static_cast<int>(std::round(theme::kTilePreviewRim * scale))),
                   power, alpha);
}

void CGrassfieldTitlebar::drawBridge(const PHLMONITOR& monitor, const gf::tiling::Join& join) {
    const auto w = window();
    if (!gf::dropper::usableOn(monitor) || !w)
        return; // no bridge drawn: the release joins them all the same
    const auto shape = gf::tiling::bridgeAt(join.still, join.moved, join.side);
    if (shape.neckCount == 0)
        return;
    gf::dropper::add(gf::dropper::SDrop{.shape = shape, .window = shape.window.box, .picture = {}, .pictureBox = {}, .path = shape.bounds, .backdrop = {}, .bridge = true});
}

// A zone's number ("1" to "8"), at the size and weight of the Layout Editor's: the ink for a zone the window takes, the title's
// softer colour for the others. Nothing of a window is in it.
SP<Render::ITexture> CGrassfieldTitlebar::zoneNumber(size_t zone, bool lit, float scale) {
    const auto appearance = gf::state().appearance.current;
    if (!m_zoneNumbers.used || m_zoneNumbers.scale != scale || m_zoneNumbers.appearance != appearance) {
        m_zoneNumbers            = {};
        m_zoneNumbers.scale      = scale;
        m_zoneNumbers.appearance = appearance;
        m_zoneNumbers.used       = true;
    }
    auto& texture = m_zoneNumbers.textures.at(lit ? 1 : 0).at(zone);
    if (!texture) {
        const auto palette = theme::titlebarPalette(appearance);
        const int  size    = static_cast<int>(std::round(theme::kZoneNumberSize * scale));
        texture            = g_pHyprRenderer->renderText(std::to_string(zone + 1), toColor(lit ? palette.ink : palette.title), size, false, theme::kTitleFontFamily, 4 * size,
                                                         theme::kTitleFontWeight);
    }
    return texture;
}

// The zones of the active layout during a drag with Shift (docs/design-system.md section 12.24): each one the same blurred plate as
// the tiling preview, with its number in the middle; those the window takes are one plate, its future place, in the drop ring,
// and their numbers in the ink. A ring and the ink, never a colour alone (R-8.4).
void CGrassfieldTitlebar::drawZones(const PHLMONITOR& monitor, float alpha, const gf::tiler::ZonesShown& zones) {
    const auto   w       = window();
    const float  scale   = monitor->m_scale;
    const float  power   = gf::compat::roundingPower(w);
    const auto   palette = theme::titlebarPalette(gf::state().appearance.current);
    const int    roundPx = tb::windowCornerPx(static_cast<float>(std::max(0.0, static_cast<double>(gf::compat::rounding(w)))), scale);
    const int    rimPx   = static_cast<int>(std::round(theme::kTilePreviewRim * scale));
    const auto   plate   = [&](CBox frame) {
        frame.translate(-monitor->m_position);
        CBox inner = frame;
        inner.expand(-theme::kTilePreviewRim);
        addRect(frame.scale(scale).round(), toColor(palette.previewRim, alpha), roundPx, power);
        addBlurredRect(inner.scale(scale).round(), toColor(palette.previewTint, alpha), std::max(0, roundPx - rimPx), power, alpha);
    };
    const auto isLit = [&zones](size_t zone) { return (zones.lit & (1U << zone)) != 0; };
    for (size_t i = 0; i < zones.count; ++i) {
        if (!isLit(i))
            plate(zones.frames.at(i));
    }
    if (zones.lit != 0) {
        plate(zones.target);
        // The drop ring (docs/design-system.md 12.19): outside the plate, its corner concentric.
        CBox ring = zones.target;
        ring.translate(-monitor->m_position);
        ring.expand(theme::kZoneRingGap);
        const int gapPx = static_cast<int>(std::round(theme::kZoneRingGap * scale));
        CBorderPassElement::SBorderData data;
        data.box           = ring.scale(scale).round();
        data.grad1         = Config::CGradientValueData(toColor(gf::state().accent.accentLine));
        data.a             = alpha;
        data.round         = roundPx + gapPx;
        data.roundingPower = power;
        data.borderSize    = static_cast<int>(theme::kZoneRing);
        data.window        = w;
        gf::compat::addPassElement(makeUnique<CBorderPassElement>(data));
    }
    for (size_t i = 0; i < zones.count; ++i) {
        const auto tex = zoneNumber(i, isLit(i), scale);
        if (!tex || tex->m_size.x <= 0 || tex->m_size.y <= 0)
            continue;
        const double w2 = tex->m_size.x / scale, h2 = tex->m_size.y / scale;
        CBox         box = zones.frames.at(i);
        box.translate(-monitor->m_position);
        CTexPassElement::SRenderData data;
        data.tex = tex;
        data.box = CBox{box.x + ((box.w - w2) / 2), box.y + ((box.h - h2) / 2), w2, h2}.scale(scale).round();
        data.a   = alpha;
        gf::compat::addPassElement(makeUnique<CTexPassElement>(data));
    }
}

void CGrassfieldTitlebar::drawTitlebar(const PHLMONITOR& monitor, float alpha) {
    const auto w = window();
    if (!w || !monitor || !g_pHyprRenderer || !shouldShow())
        return;

    CBox bar = layoutBox();
    if (bar.w <= 0 || bar.h <= 0)
        return;

    // Follow the window during workspace slides and floating offsets, like Hyprland's own decorations.
    Vector2D offset = gf::compat::floatingOffset(w);
    if (w->m_workspace && !gf::compat::pinned(w))
        offset = offset + w->m_workspace->m_renderOffset->value();
    bar.translate(offset - monitor->m_position);

    const float  scale    = monitor->m_scale;
    const double rounding = std::max(0.0, static_cast<double>(gf::compat::rounding(w)));
    const float  power    = gf::compat::roundingPower(w);
    const auto   appearance = gf::state().appearance.current; // follows the shell (config "appearance", audit UX-06)
    const auto   palette    = theme::titlebarPalette(appearance);
    const auto   bgColor    = toColor(palette.background, alpha);

    // 1. The bar (a drag's tiling preview is drawn under it, drawPreview): background, lights and their glyphs, title
    //    (drawBar). The pointer is checked again here: the window may have moved or gone under a pointer that has not moved
    //    since.
    const bool hovered = pointerInput().hovered == this && g_pInputManager && drawnInPlace(w) && buttonGroupContains(g_pInputManager->getMouseCoordsInternal());
    drawBar(monitor, w, bar, scale, rounding, power, alpha, hovered, gf::tiler::inSplit(w)); // a member's lights are those of full screen (D56)

    // 2. The surface's rounded top corners, under the surface: Hyprland cuts them away with the window's rounding, so the
    //    bar colour fills them, then the content's own pixels are drawn there unrounded (bar and content are one
    //    shape, square where they meet). Where the content is transparent the bar colour stays. Below the bar: nothing
    //    drawBar draws overlaps them.
    if (rounding > 0) {
        CBox left{bar.x, bar.y + bar.h, rounding, rounding};
        CBox right{bar.x + bar.w - rounding, bar.y + bar.h, rounding, rounding};
        addRect(left.scale(scale).round(), bgColor, 0, power);
        addRect(right.scale(scale).round(), bgColor, 0, power);
        drawContentCorners(monitor, w, bar, rounding, scale, alpha);
    }
}

void CGrassfieldTitlebar::drawBar(const PHLMONITOR& monitor, const PHLWINDOW& w, const CBox& bar, float scale, double rounding, float power, float alpha, bool hovered,
                                  bool fullscreen) {
    const auto appearance = gf::state().appearance.current;
    const auto palette    = theme::titlebarPalette(appearance);
    const auto bgColor    = toColor(palette.background, alpha);
    // The window's own corner radius in device pixels, cut as Hyprland cuts the surface's and the border's (not rounded:
    // 32.5 px at 1.25 was a 33-px bar corner on a 32-px edge).
    const int  roundPx    = tb::windowCornerPx(static_cast<float>(rounding), scale);

    // Background with rounded top corners: a rounded rect taller than the bar, clipped to the bar, wherever the renderer draws it: the
    // overview, a Stages thumbnail, minimize and the sprout too (CClippedPass; audit of 2026-12-24, D5).
    CBox bgBox   = bar;
    bgBox.h     += 2.0 * rounding;
    CBox band    = bar;
    addRect(bgBox.scale(scale).round(), bgColor, roundPx, power, band.scale(scale).round());

    // No line under the bar: it is the window's own colour (ADR-0039 Q8, step 21) and runs into the content, one surface.

    const bool active = Desktop::focusState() && Desktop::focusState()->window() == w;
    const bool fixed  = gf::tiler::fixedSize(w);
    const bool sized  = fullscreenMode(w) != Fullscreen::FSMODE_NONE;
    const auto metrics = barMetrics();

    // No line along the top of the active window's bar: the horizon line of the key window was retired (owner decision Q-44,
    // cahier des charges R-4.1.8 as amended); the active window reads by its capsule (FR4c) and its shadow.

    // The capsule (cahier des charges R-4.1.1 to R-4.1.3, R-4.1.7; ui/Grassfield/Ui/WindowControls.qml draws the same): one
    // group, monochrome at rest, the accent under the pointer, the button under the pointer filled (Terre for close), its
    // symbols always shown. On a full-screen window minimize is unavailable, and so is the zoom button of a window of fixed
    // size that is neither zoomed nor in full screen (core lightAvailable). Drawn as two opaque rounded rects, the edge and the
    // fill inside it, their tints composited over the bar's opaque background (core capsuleLook).
    const auto&        input = pointerInput();
    tb::CapsuleState   capsuleState{.windowActive = active,
                                    .hovered      = hovered,
                                    .pressed      = input.grab.deco == this && input.grab.button.has_value(),
                                    .under        = hovered && input.hovered == this ? input.hoverButton : std::nullopt,
                                    .available    = {}};
    for (size_t i = 0; i < tb::kButtonOrder.size(); ++i)
        capsuleState.available[i] = gf::chrome::lightAvailable(tb::kButtonOrder[i], fullscreen, fixed, sized);
    const auto look = tb::capsuleLook(capsuleState, palette.background, palette.ink, gf::state().accent, appearance);
    {
        const auto r     = tb::capsuleRect(bar.w, metrics);
        CBox       outer{bar.x + r.x, bar.y + r.y, r.w, r.h};
        outer.scale(scale).round();
        addRect(outer, toColor(look.edge, alpha), static_cast<int>(std::round(outer.h / 2.0)), 2.F);
        const double edgePx = std::max(1.0, static_cast<double>(std::round(scale))); // one device pixel at least
        CBox         inner{outer.x + edgePx, outer.y + edgePx, outer.w - (2.0 * edgePx), outer.h - (2.0 * edgePx)};
        addRect(inner, toColor(look.fill, alpha), static_cast<int>(std::round(inner.h / 2.0)), 2.F);
    }
    for (size_t i = 0; i < tb::kButtonOrder.size(); ++i) {
        if (!look.disc[i])
            continue;
        const auto r = tb::buttonRect(tb::kButtonOrder[i], bar.w, metrics);
        CBox       box{bar.x + r.x, bar.y + r.y, r.w, r.h};
        box.scale(scale).round();
        addRect(box, toColor(look.discColor[i], alpha), static_cast<int>(std::round(box.w / 2.0)), 2.F);
    }
    drawGlyphs(bar, scale, alpha, fullscreen, look);

    // Title, centered on the bar, never over the buttons. None on a window hidden from captures while this display is
    // captured (SEC-01): the bar lies outside Hyprland's black box and the title is the window's own text, so the bar is
    // blank in the capture, and on screen meanwhile (core/CapturePrivacy.hpp).
    const int maxWidthPx = static_cast<int>(std::floor(tb::maxTitleWidth(bar.w, barMetrics()) * scale));
    if (gf::compat::title(w).empty() || maxWidthPx <= 0 || !gf::capturePrivacy::mayDrawContent(w, monitor))
        return;

    // The texture depends on the bar's width only through the elision, and a render (Pango layout, raster, upload) in the
    // draw path on every frame of an animated or interactive resize costs frames. So a new title is first rendered with
    // room to spare, which gives its whole width: while that width is under the room the bar gives, before and after a
    // change of width, the texture is the one a new render would give and is kept. A title that needs the elision is
    // rendered for each width, as before.
    constexpr int kTitleMeasureWidthPx = 4096; // above any title's room on the displays supported; else: as before
    const bool    stale                = !m_title.texture || m_title.text != gf::compat::title(w) || m_title.scale != scale || m_title.appearance != appearance;
    const bool    whole                = !stale && m_title.fullWidthPx >= 0 && m_title.fullWidthPx < m_title.maxWidthPx && m_title.fullWidthPx < maxWidthPx;
    if (stale || (m_title.maxWidthPx != maxWidthPx && !whole)) {
        if (stale)
            m_title.fullWidthPx = -1;
        // One call for both renders (the capture-privacy source scan pins this function's title render to one site): with room
        // to spare first for a new title, then for the bar's room when the title does not fit it whole.
        int widthPx = stale && maxWidthPx < kTitleMeasureWidthPx ? kTitleMeasureWidthPx : maxWidthPx;
        while (true) {
            m_title.texture = g_pHyprRenderer->renderText(gf::compat::title(w), toColor(palette.title), static_cast<int>(std::round(theme::kTitleFontSizePt * scale)), false,
                                                          theme::kTitleFontFamily, widthPx, theme::kTitleFontWeight);
            if (widthPx == maxWidthPx)
                break;
            if (m_title.texture && m_title.texture->m_size.x > 0) {
                m_title.fullWidthPx = static_cast<int>(std::ceil(m_title.texture->m_size.x));
                if (m_title.fullWidthPx < maxWidthPx)
                    break; // the whole title, as a render for the bar's room would give it
            }
            widthPx = maxWidthPx;
        }
        m_title.text       = gf::compat::title(w);
        m_title.scale      = scale;
        m_title.maxWidthPx = maxWidthPx;
        m_title.appearance = appearance;
    }

    const auto& tex = m_title.texture;
    if (!tex || tex->m_size.x <= 0 || tex->m_size.y <= 0)
        return;

    const double texW      = tex->m_size.x / scale;
    const double texH      = tex->m_size.y / scale;
    const auto   placement = tb::placeTitle(bar.w, texW, barMetrics());
    if (!placement.visible)
        return;

    CTexPassElement::SRenderData data;
    data.tex = tex;
    data.box = CBox{bar.x + placement.x, bar.y + ((bar.h - texH) / 2.0), std::min(texW, placement.maxWidth), texH}.scale(scale).round();
    data.a   = alpha;
    gf::compat::addPassElement(makeUnique<CTexPassElement>(data));
}

void CGrassfieldTitlebar::drawGlyphs(const CBox& bar, float scale, float alpha, bool fullscreen, const gf::titlebar::CapsuleLook& look) {
    const auto metrics = barMetrics();
    for (size_t i = 0; i < tb::kButtonOrder.size(); ++i) {
        const auto button = tb::kButtonOrder[i];
        const auto r      = tb::buttonRect(button, bar.w, metrics);
        CBox       box{bar.x + r.x, bar.y + r.y, r.w, r.h};
        box.scale(scale).round(); // the button exactly as drawn above
        const int sizePx = tb::glyphSizePx(static_cast<int>(std::lround(box.w)));
        if (sizePx <= 0)
            continue;

        auto&       glyph  = m_glyphs[i];
        const bool  arrows = button == tb::Button::Zoom && gf::chrome::zoomGlyphIsArrows(altHeld(), fullscreen);
        const auto& color  = look.glyph[i];
        const bool  sameColor = glyph.color.r == color.r && glyph.color.g == color.g && glyph.color.b == color.b && glyph.color.a == color.a;
        if (!glyph.texture || glyph.sizePx != sizePx || glyph.scale != scale || glyph.arrows != arrows || !sameColor) {
            glyph = {};
            auto pixels = tb::premultipliedBgra(tb::glyphMask(button, sizePx, theme::kGlyphStroke * scale, arrows), color);
            if (pixels.empty())
                continue;
            glyph.texture = g_pHyprRenderer->createTexture(DRM_FORMAT_ARGB8888, pixels.data(), static_cast<uint32_t>(sizePx) * 4U, Vector2D{static_cast<double>(sizePx), static_cast<double>(sizePx)});
            glyph.sizePx  = sizePx;
            glyph.scale   = scale;
            glyph.arrows  = arrows;
            glyph.color   = color;
        }
        if (!glyph.texture || !glyph.texture->ok())
            continue;

        // glyphSizePx keeps the button's parity: the symbol sits centred on whole pixels.
        CTexPassElement::SRenderData data;
        data.tex = glyph.texture;
        data.box = CBox{box.x + std::floor((box.w - sizePx) / 2.0), box.y + std::floor((box.h - sizePx) / 2.0), static_cast<double>(sizePx), static_cast<double>(sizePx)};
        data.a   = alpha;
        gf::compat::addPassElement(makeUnique<CTexPassElement>(data));
    }
}

void CGrassfieldTitlebar::drawContentCorners(const PHLMONITOR& monitor, const PHLWINDOW& w, const CBox& bar, double rounding, float scale, float alpha) {
    // Only where the surface's texture maps 1:1 onto its box: no buffer transform, no viewport crop. Elsewhere the bar
    // colour drawn before stays (the former look). A window in the overview or Stages too: its pass (this decoration and its
    // surface) is drawn at the window's place, then the transformer moves the result, and the squares' clip follows the
    // pass into its canvas (CClippedPass, GF-RQ-300). A window whose input is blocked too (a Stages strip window, an
    // overview miniature): blocking input changes nothing in how its texture maps. Not the content of a window hidden from
    // captures while this display is captured (SEC-01): Hyprland's black box rounds these corners away, so its pixels there
    // would be in the capture; the bar colour stays (core/CapturePrivacy.hpp).
    if (!gf::capturePrivacy::mayDrawContent(w, monitor))
        return;
    const auto view    = w->wlSurface();
    const auto surface = view ? view->resource() : nullptr;
    if (!surface)
        return;
    const auto& state = surface->m_current;
    if (!state.texture || !state.texture->ok() || state.transform != WL_OUTPUT_TRANSFORM_NORMAL || state.viewport.hasSource)
        return;
    // The window's box (right below the bar) is its xdg geometry; the texture starts at the surface's origin, the
    // geometry's offset up-left of it (client-side shadows). XWayland surfaces have no offset.
    Vector2D origin{0.0, 0.0};
    if (!gf::compat::isX11(w)) {
        const auto xdg = gf::compat::xdgSurface(w);
        if (!xdg)
            return;
        origin = xdg->m_current.geometry.pos();
    }
    const tb::Rect texture{.x = bar.x - origin.x, .y = bar.y + bar.h - origin.y, .w = state.size.x, .h = state.size.y};
    const auto     patch = tb::contentCornerPatch(tb::Rect{.x = bar.x, .y = bar.y, .w = bar.w, .h = bar.h}, rounding, texture);
    if (!patch.valid)
        return;

    CBox texBox{texture.x, texture.y, texture.w, texture.h};
    texBox.scale(scale).round();
    for (const auto& square : {patch.left, patch.right}) {
        CBox clip{square.x, square.y, square.w, square.h};
        CTexPassElement::SRenderData data;
        data.tex     = state.texture;
        data.box     = texBox;
        data.clipBox = clip.scale(scale).round(); // where the renderer draws it, when the pass renders (CClippedPass)
        data.a       = alpha;
        gf::compat::addPassElement(makeUnique<CClippedPass<CTexPassElement>>(std::move(data)));
    }
}

void CGrassfieldTitlebar::onActiveWindowChanged(const PHLWINDOW& window) {
    gf::guarded("titlebar onActiveWindowChanged", [&] {
        // Grey or coloured lights: the titlebars of the window that lost the focus and of the one that got it.
        auto&      input    = pointerInput();
        const auto previous = input.activeWindow.lock();
        input.activeWindow  = window;
        for (auto* deco : gf::state().titlebars) {
            const auto w = deco->window();
            if (w && (w == window || w == previous))
                deco->damageEntire();
        }
    });
}

void CGrassfieldTitlebar::onAppearanceChanged() {
    gf::guarded("titlebar onAppearanceChanged", [] {
        for (auto* deco : gf::state().titlebars) {
            deco->m_title.texture.reset(); // the title colour is in its texture: rebuilt on the next draw
            deco->damageEntire();
        }
    });
}

void CGrassfieldTitlebar::onKey() {
    gf::guarded("titlebar onKey", [] {
        // Only the lights under the pointer show glyphs; the frame drawn next reads Alt after Hyprland applied this key.
        if (auto* hovered = pointerInput().hovered; isLive(hovered))
            hovered->damageEntire();
    });
}

bool CGrassfieldTitlebar::onInputOnDeco(const eInputType type, const Vector2D& coords, std::any data) {
    bool consumed = false;
    gf::guarded("titlebar onInputOnDeco", [&] {
        if (type != INPUT_TYPE_BUTTON)
            return;
        const auto* e = std::any_cast<IPointer::SButtonEvent>(&data);
        if (!e)
            return;
        if (e->state == WL_POINTER_BUTTON_STATE_RELEASED) {
            // Only the release of a press a titlebar consumed (offered by onGlobalMouseButton). Hyprland
            // has already cleared its held button when it routes the release here. The release of a
            // press that went to a client is left to Hyprland, which sends it to that client.
            consumed = pointerInput().presses.takeTitlebarRelease(e->button);
            return;
        }
        if (shouldShow())
            consumed = onButtonPress(coords, *e);
    });
    return consumed;
}

bool CGrassfieldTitlebar::onButtonPress(const Vector2D& coords, const IPointer::SButtonEvent& e, bool touch) {
    const auto w = window();
    if (!w || (e.button != BTN_LEFT && e.button != BTN_RIGHT))
        return false;

    const CBox bar = layoutBox();
    const auto hit = tb::hitTest(coords.x - bar.x, coords.y - bar.y, bar.w, barMetrics());
    gf::logRequest(Log::DEBUG, "titlebar press at {:.1f},{:.1f} bar {:.1f},{:.1f} {:.0f}x{:.0f} -> {}", coords.x, coords.y, bar.x, bar.y, bar.w, bar.h, hitName(hit));
    if (hit == tb::HitTarget::None)
        return false;

    focusAndRaise(w);

    auto& input = pointerInput();
    // The other button, anywhere on the bar: the window's menu, which the shell opens at the pointer (docs/specs/compositor.md FR4d).
    if (e.button == BTN_RIGHT) {
        m_clicks.reset();
        input.presses.claim(e.button, false); // acts now; its release is still the titlebar's
        requestMenu(w, coords);
        return true;
    }

    // A finger's press (CIO-06) builds the same gesture in its own record and owns no pointer button.
    auto&      grab  = touch ? input.touchGrab : input.grab;
    const auto claim = [&](bool gesture) {
        if (!touch)
            input.presses.claim(e.button, gesture);
    };
    if (const auto button = tb::buttonForHit(hit)) {
        grab         = {};
        grab.deco    = this;
        grab.button  = button;
        grab.devices = pointerDevices();
        claim(true);
        m_clicks.reset();
        return true;
    }

    // A window of a Split View Desktop (tiling.md TL33): no double-click action. Its titlebar drag moves it at its size, and
    // its release over the other half swaps the two windows, anywhere else puts it back in its half (step 6b, ADR-0036 D59).
    // In full screen or zoomed a press focuses and raises it only.
    if (gf::tiler::inSplit(w)) {
        m_clicks.reset();
        const auto target = w->layoutTarget();
        if (!target || fullscreenMode(w) != Fullscreen::FSMODE_NONE) {
            claim(false);
            return true;
        }
        grab          = {};
        grab.deco     = this;
        grab.dragging = true;
        grab.member   = true;
        grab.window   = w;
        grab.pressPos = coords;
        grab.startBox = target->position();
        grab.pressBox = grab.startBox;
        grab.devices  = pointerDevices();
        claim(true);
        gf::tiler::memberDragBegin(w);
        return true;
    }

    // Drag area: a double-click does what Settings say (windows.titlebarDoubleClick, pushed by the shell with
    // hl.plugin.grassfield.config): Fill (tiling.md M40, the default since ADR-0036 D78) and Zoom are the zoom button's
    // toggle (Zoom is Fill: the window fills, a second double-click brings back its box from before), the
    // minimize button's path, or nothing (the press is then a single press). Otherwise the press starts an interactive move.
    if (m_clicks.press(e.timeMs, coords.x, coords.y)) {
        switch (gf::state().doubleClickAction) {
            case gf::gfc::DoubleClickAction::Fill:
            case gf::gfc::DoubleClickAction::Zoom:
                gf::logRequest(Log::DEBUG, "titlebar double-click -> {}", gf::state().doubleClickAction == gf::gfc::DoubleClickAction::Fill ? "fill" : "toggle zoom");
                toggleZoom(w);
                claim(false); // acts now; its release is still the titlebar's
                return true;
            case gf::gfc::DoubleClickAction::Minimize:
                gf::logRequest(Log::DEBUG, "titlebar double-click -> minimize");
                requestMinimize(w);
                claim(false);
                return true;
            case gf::gfc::DoubleClickAction::None: break;
        }
    }

    const auto mode = fullscreenMode(w);
    if (mode != Fullscreen::FSMODE_NONE && mode != Fullscreen::FSMODE_MAXIMIZED) {
        claim(false); // focus and raise only; the release is still the titlebar's
        return true;
    }

    const auto target = w->layoutTarget();
    if (target) {
        grab          = {};
        grab.deco     = this;
        grab.dragging = true;
        grab.unzoom   = mode == Fullscreen::FSMODE_MAXIMIZED;
        if (grab.unzoom)
            grab.zoomedSurface = w->geometricBox(Desktop::View::IGeometric::GEOMETRIC_GOAL);
        grab.untile   = !grab.unzoom && gf::tiler::isTiled(w);
        grab.window   = w;
        grab.pressPos = coords;
        grab.startBox = target->position();
        grab.pressBox   = grab.startBox;
        grab.refloat    = !grab.unzoom && !gf::compat::isFloating(w);
        grab.plainPress = !grab.unzoom && !grab.untile && !grab.refloat;
        grab.devices  = pointerDevices();
    }
    claim(target != nullptr);
    return true;
}

void CGrassfieldTitlebar::activate(tb::Button button) {
    const auto w = window();
    if (!w)
        return;

    switch (button) {
        case tb::Button::Close:
            gf::logRequest(Log::DEBUG, "titlebar close");
            logIfFailed("close", Config::Actions::closeWindow(w));
            break;
        case tb::Button::Zoom: gf::logRequest(Log::DEBUG, "titlebar zoom"); zoomLight(w); break;
        case tb::Button::Minimize: gf::logRequest(Log::DEBUG, "titlebar minimize"); requestMinimize(w); break;
    }
}

void CGrassfieldTitlebar::onGlobalMouseButton(const IPointer::SButtonEvent& e) {
    gf::guarded("titlebar onGlobalMouseButton", [&] {
        auto& input = pointerInput();
        if (e.state == WL_POINTER_BUTTON_STATE_PRESSED) {
            // TL22, R-4.1.3: a press on the zoom button the pointer rests on keeps the wait going (held that long, it opens the
            // layout menu); any other press ends the hover until the pointer leaves the button (its click zooms the window).
            const Vector2D pos    = g_pInputManager ? g_pInputManager->getMouseCoordsInternal() : Vector2D{};
            const auto     onZoom = g_pInputManager && e.button == BTN_LEFT ? zoomLightAt(underPointer(pos), pos) : std::nullopt;
            if (onZoom) {
                postHover(input.zoomHover.hold(addressOf(onZoom->first)), nullptr, CBox{});
                input.zoomHolding = true;
                if (const auto wait = input.zoomHover.remaining(nowMs()))
                    armZoomTimer(*wait);
            } else {
                postHover(input.zoomHover.press(), nullptr, CBox{});
                input.zoomHolding = false;
                if (input.zoomTimer)
                    input.zoomTimer->updateTimeout(std::nullopt);
            }
            // A press while a gesture is active: its release was lost (e.g. the pressing device went away)
            // or another button was pressed. End the gesture where it is; this press goes wherever
            // Hyprland sends it, and its release with it.
            if (input.presses.onPress(e.button)) {
                gf::logRequest(Log::DEBUG, "titlebar gesture cancelled by a new press (button {:#x})", e.button);
                if (input.grab.dragging)
                    gf::tiler::dragDone(); // no preview, no tile
                if (input.grab.member) {
                    gf::tiler::memberDrop(input.grab.window.lock(), std::nullopt); // back in its half
                } else {
                    gf::tiler::endMove(input.grab.window.lock()); // a tiled window dragged away is Free
                    if (input.grab.moved)
                        gf::tiler::followOutput(input.grab.window.lock());
                }
                input.grab = {};
            }
            // A press during a member's drag by its revealed bar (D75: its press was cancelled, `presses` never saw it): the
            // drag ends there, the window back in its half; this press goes on (to the revealed bar's listener next, or
            // wherever Hyprland sends it).
            if (input.grab.revealed) {
                gf::logRequest(Log::INFO, "revealed titlebar: a Split View window's drag ended by another press: back in its half");
                endRevealedDrag(std::nullopt);
            }
            return;
        }

        // The release is never cancelled. Hyprland 0.56.2 records every press as held, also one a titlebar
        // consumes (CInputManager::onMouseButton adds the button to m_currentlyHeldButtons before
        // processMouseDownNormal offers the press to the decorations), and while a button is held it keeps
        // pointer focus on the surface that has it. A cancelled release returns before the button is
        // removed: pointer focus then stayed on the dragged window, and the next click on another window
        // went to it. Processed normally, an owned release is consumed by a titlebar under the pointer
        // (onInputOnDeco); elsewhere it reaches the seat, which drops it for a client that never got the
        // press (CWLPointerResource::sendButton).
        // The long press on a zoom button ends: released before the layout menu opened, it was a click (R-4.1.3).
        if (input.zoomHolding) {
            input.zoomHolding = false;
            input.zoomHover.release();
        }
        const auto release = input.presses.onRelease(e.button);
        if (!release.owned || !release.endsGesture)
            return; // a client's press (or an immediate action): nothing to finish here

        finishGrab(std::exchange(input.grab, {}), g_pInputManager ? g_pInputManager->getMouseCoordsInternal() : Vector2D{});
    });
}

void CGrassfieldTitlebar::releaseLight(CGrassfieldTitlebar* deco, tb::Button button, const Vector2D& at) {
    if (!deco)
        return;
    // A long press on zoom opened the layout menu (R-4.1.3): its release zooms nothing.
    if (button == tb::Button::Zoom && pointerInput().zoomHover.openedByHold())
        return;
    const CBox bar = deco->layoutBox();
    if (tb::buttonForHit(tb::hitTest(at.x - bar.x, at.y - bar.y, bar.w, barMetrics())) == button)
        deco->activate(button);
}

namespace {
    // The global layout position of a touch at `normalized` (0..1 over the output), as CInputManager::onTouchDown places it.
    Vector2D touchAt(const PHLMONITOR& mon, const Vector2D& normalized) {
        return mon ? mon->m_position + (normalized * mon->m_size) : Vector2D{};
    }
} // namespace

bool CGrassfieldTitlebar::onTouchDown(const ITouch::SDownEvent& e) {
    bool consumed = false;
    gf::guarded("titlebar touch down", [&] {
        auto& input = pointerInput();
        // A new finger with the id the bar still holds: that touch never ended (its up or cancel was lost, the device went away
        // mid-touch). It is dropped, so the id never stays the bar's and a client's touch with it is not eaten.
        if (input.touchId && *input.touchId == e.touchID) {
            input.touchId.reset();
            dropGrab(input.touchGrab);
        }
        // One finger at a time, and none during a pointer's titlebar gesture (the tiling preview is one drag's); the lock
        // screen takes every touch.
        if (input.touchId || input.presses.gestureButton() || input.grab.revealed || sessionLocked() || !State::monitorState() || !Desktop::focusState())
            return;
        // The output the touch device maps to (its bound output, else the focused one), as Hyprland reads it.
        auto mon = (e.device && !e.device->m_boundOutput.empty()) ? State::monitorState()->query().name(e.device->m_boundOutput).run() : nullptr;
        if (!mon)
            mon = Desktop::focusState()->monitor();
        if (!mon)
            return;
        const Vector2D pos   = touchAt(mon, e.pos);
        const auto     under = underPointer(pos);
        // A shown bar only: a revealed full-screen bar is brought by the pointer at the top edge, which a finger has not.
        if (!under.deco || under.revealed || !under.deco->shouldShow() || !drawnInPlace(under.window))
            return;
        IPointer::SButtonEvent press;
        press.timeMs = e.timeMs;
        press.button = BTN_LEFT;
        press.state  = WL_POINTER_BUTTON_STATE_PRESSED;
        if (!under.deco->onButtonPress(pos, press, true))
            return;
        input.touchId      = e.touchID;
        input.touchMonitor = mon;
        input.touchPos     = pos;
        consumed           = true;
    });
    return consumed;
}

bool CGrassfieldTitlebar::onTouchMotion(const ITouch::SMotionEvent& e) {
    bool consumed = false;
    gf::guarded("titlebar touch motion", [&] {
        auto& input = pointerInput();
        if (!input.touchId || *input.touchId != e.touchID)
            return;
        consumed = true; // the finger is the titlebar's: no client saw its down
        const auto mon = input.touchMonitor.lock();
        if (!mon)
            return;
        input.touchPos = touchAt(mon, e.pos);
        if (input.touchGrab.dragging)
            updateMove(input.touchGrab, input.touchPos);
    });
    return consumed;
}

bool CGrassfieldTitlebar::onTouchUp(const ITouch::SUpEvent& e) {
    bool consumed = false;
    gf::guarded("titlebar touch up", [&] {
        auto& input = pointerInput();
        if (!input.touchId || *input.touchId != e.touchID)
            return;
        consumed      = true;
        input.touchId.reset();
        finishGrab(std::exchange(input.touchGrab, {}), input.touchPos);
    });
    return consumed;
}

bool CGrassfieldTitlebar::onTouchCancel(const ITouch::SCancelEvent& e) {
    bool consumed = false;
    gf::guarded("titlebar touch cancel", [&] {
        auto& input = pointerInput();
        if (!input.touchId || *input.touchId != e.touchID)
            return;
        consumed = true;
        input.touchId.reset();
        dropGrab(input.touchGrab);
    });
    return consumed;
}

void CGrassfieldTitlebar::onGlobalMouseMove() {
    gf::guarded("titlebar reveal", [] { updateReveal(); }); // before the hover: a bar just revealed shows its glyphs
    // The window under the pointer, found once for both hovers (CIO-07), after the reveal (a bar just revealed is over it).
    SUnderPointer under;
    gf::guarded("titlebar under pointer", [&] {
        if (g_pInputManager)
            under = underPointer(g_pInputManager->getMouseCoordsInternal());
    });
    gf::guarded("titlebar hover", [&] { updateHover(under); });
    gf::guarded("titlebar zoom hover", [&] { updateZoomHover(&under); });
    gf::guarded("titlebar onGlobalMouseMove", [] {
        auto& input = pointerInput();
        // A member's drag by its revealed bar (D75): its press and release are cancelled, so Hyprland holds no button for it;
        // it lasts while that release is owed. A pointer device gone may never send it: the drag ends, back in its half, and
        // the release is no longer waited for (one that still comes reaches Hyprland, which holds no such button).
        if (input.grab.revealed) {
            const bool intact = devicesIntact(input.grab.devices);
            if (!intact || !input.revealPresses.pressing()) {
                gf::logRequest(Log::INFO, "revealed titlebar: a Split View window's drag cancelled ({}): back in its half",
                               intact ? "its press is over" : "a pointer device went away");
                if (!intact)
                    input.revealPresses.reset();
                endRevealedDrag(std::nullopt);
                return;
            }
            auto* deco = isLive(input.grab.deco) ? input.grab.deco : nullptr;
            if (deco)
                deco->damageRevealed(); // where its bar was: the bar moves with the window
            updateMove(input.grab);
            if (deco)
                deco->damageRevealed();
            return;
        }
        if (!input.presses.gestureButton())
            return;
        // Hyprland's held-button state and the pointer devices tell whether the gesture's button can
        // still be down; if not, its release will never arrive and the gesture must not stick.
        const bool held = g_pInputManager && g_pInputManager->hasHeldButtons();
        if (input.presses.onMotion(held, devicesIntact(input.grab.devices))) {
            gf::logRequest(Log::DEBUG, "titlebar gesture cancelled: no button held or a pointer device went away");
            if (input.grab.dragging)
                gf::tiler::dragDone();
            if (input.grab.member) {
                gf::tiler::memberDrop(input.grab.window.lock(), std::nullopt); // back in its half
            } else {
                gf::tiler::endMove(input.grab.window.lock());
                if (input.grab.moved)
                    gf::tiler::followOutput(input.grab.window.lock());
            }
            input.grab = {};
            return;
        }
        if (input.grab.dragging)
            updateMove(input.grab);
    });
}

bool CGrassfieldTitlebar::pointerCovered(const Vector2D& pos) {
    return zoomLightsCover(pos) != gf::tiling::HoverCoverEffect::None;
}

void CGrassfieldTitlebar::onSessionLock(bool locked) {
    gf::guarded("titlebar session lock", [locked] {
        auto& input = pointerInput();
        // A member's drag by its revealed bar ends at the lock (D75): back in its half, nothing moves behind the lock screen.
        // Its release, still owed, is cancelled when it comes (revealPresses), as its press was.
        if (locked && input.grab.revealed)
            endRevealedDrag(std::nullopt);
        // An ordinary titlebar gesture ends at the lock too: the window stays where it is, nothing follows the pointer behind
        // the lock screen. The press stays owned (dropGesture), so its release, still owed, is the titlebars' and not a client's.
        if (locked && !input.grab.revealed && input.presses.gestureButton()) {
            if (input.grab.dragging)
                gf::tiler::dragDone(); // no preview, no tile
            if (input.grab.member) {
                gf::tiler::memberDrop(input.grab.window.lock(), std::nullopt); // back in its half
            } else {
                gf::tiler::endMove(input.grab.window.lock());
                if (input.grab.moved)
                    gf::tiler::followOutput(input.grab.window.lock());
            }
            input.grab = {};
            input.presses.dropGesture();
        }
        // A finger's gesture on a titlebar ends at the lock too (CIO-06). The finger stays the titlebars' until its up: Hyprland
        // never saw its down, and would send its motion and up to the surface of an earlier touch (its stale touch focus).
        if (locked && input.touchId)
            dropGrab(input.touchGrab);
        postHover(zoomHoverUpdate(std::nullopt, nowMs()), nullptr, CBox{});
        if (!locked)
            armZoomTimer(0);
        else if (input.zoomTimer)
            input.zoomTimer->updateTimeout(std::nullopt);
    });
}

void CGrassfieldTitlebar::cancelPointerGrab() {
    gf::guarded("titlebar cancelPointerGrab", [] {
        auto& input        = pointerInput();
        if (input.grab.dragging)
            gf::tiler::dragDone();
        if (input.grab.member)
            gf::tiler::memberDrop(input.grab.window.lock(), std::nullopt); // a Split View member: back in its half
        else
            gf::tiler::endMove(input.grab.window.lock());
        input.grab         = {};
        if (input.touchId) {
            input.touchId.reset();
            dropGrab(input.touchGrab);
        }
        input.hovered      = nullptr;
        input.activeWindow = {};
        input.presses.reset();
        // A release still owed reaches Hyprland, which has no such button held and returns (read from the binary).
        input.revealPresses.reset();
        input.heldButtons.reset();
        input.revealArmed = nullptr;
        input.revealLight.reset();
        input.zoomHover.reset(); // the shell drops the popover with the feature (unload) or on its own close rules
        input.zoomLightTracked = false;
        if (input.zoomTimer) {
            if (g_pEventLoopManager)
                g_pEventLoopManager->removeTimer(input.zoomTimer); // its callback is code of this library
            input.zoomTimer.reset();
        }
        for (auto* deco : gf::state().titlebars) {
            deco->damageRevealed();
            deco->m_revealed = false;
        }
        postReveals(); // the shell's menu bars no longer follow a revealed titlebar
    });
}

void CGrassfieldTitlebar::updateReveal() {
    if (!g_pInputManager)
        return;
    const Vector2D pos      = g_pInputManager->getMouseCoordsInternal();
    const bool     pressing = pointerInput().revealPresses.pressing();
    bool           changed  = false;
    // The monitors with a bar revealed before this motion: there the other half's bar comes across the band (D74).
    std::vector<PHLMONITOR> withBar;
    for (const auto* deco : gf::state().titlebars) {
        const auto w = deco->m_revealed ? deco->window() : nullptr;
        if (const auto mon = w ? w->m_monitor.lock() : nullptr)
            withBar.push_back(mon);
    }
    // The Split View members on visible Desktops, read once and only when a bar may change (not on every motion): their
    // halves (the pointer over the other half hands the bar over, D74) and which of them are zoomed or in full screen (they
    // cover the other member, whose bar then never comes).
    struct SMember {
        const CGrassfieldTitlebar*  deco = nullptr;
        PHLWORKSPACE                workspace;
        Fullscreen::eFullscreenMode mode  = Fullscreen::FSMODE_NONE;
        double                      left  = 0.0;
        double                      right = 0.0;
    };
    std::optional<std::vector<SMember>> members;
    const auto                          halves = [&members]() -> const std::vector<SMember>& {
        if (!members) {
            members.emplace();
            for (const auto* d : gf::state().titlebars) {
                const auto mw = d->window();
                if (!mw || !gf::compat::mapped(mw) || !mw->m_workspace || !gf::compat::workspaceVisible(mw->m_workspace) || !gf::tiler::inSplit(mw))
                    continue;
                const CBox surface = mw->getWindowMainSurfaceBox();
                members->push_back(SMember{.deco = d, .workspace = mw->m_workspace, .mode = fullscreenMode(mw), .left = surface.x, .right = surface.x + surface.w});
            }
        }
        return *members;
    };
    for (auto* deco : gf::state().titlebars) {
        gf::chrome::RevealInput in;
        const auto              w   = deco->window();
        const auto              mon = w ? w->m_monitor.lock() : nullptr;
        if (mon) {
            in.onMonitor = pos.x >= mon->m_position.x && pos.x < mon->m_position.x + mon->m_size.x && pos.y >= mon->m_position.y && pos.y < mon->m_position.y + mon->m_size.y;
            in.pointerY  = pos.y - mon->m_position.y;
            in.handOver  = !deco->m_revealed && std::ranges::find(withBar, mon) != withBar.end();
        }
        // The cheap test first, on every pointer motion: away and the pointer not at its monitor's top edge (nor in the band
        // of another bar revealed there), nothing changes.
        if (!deco->m_revealed && (!in.onMonitor || (in.pointerY > gf::chrome::kRevealEdge && !in.handOver)))
            continue;
        in.revealable = deco->revealable();
        if (!in.revealable && !deco->m_revealed)
            continue;
        // A Split View member's bar is its half's alone (D74), and stays across the gap until the pointer is over the other
        // half; a full-screen window's spans its monitor. A member covered by its other member (zoomed or in full screen)
        // shows none.
        if (const auto mode = w ? fullscreenMode(w) : Fullscreen::FSMODE_NONE; in.revealable && mode != Fullscreen::FSMODE_FULLSCREEN && gf::tiler::inSplit(w)) {
            const CBox surface = w->getWindowMainSurfaceBox();
            in.inSpan          = pos.x >= surface.x && pos.x < surface.x + surface.w;
            if (mode == Fullscreen::FSMODE_NONE) {
                for (const auto& other : halves()) {
                    if (other.deco == deco || other.workspace != w->m_workspace)
                        continue;
                    if (other.mode != Fullscreen::FSMODE_NONE)
                        in.revealable = false;
                    else if (pos.x >= other.left && pos.x < other.right)
                        in.overOther = true;
                }
            }
        }
        in.barTop       = menubarInset(mon);
        in.pressing     = pressing;
        const bool next = gf::chrome::nextRevealed(deco->m_revealed, in);
        if (next == deco->m_revealed)
            continue;
        deco->damageRevealed(); // where it was
        deco->m_revealed = next;
        deco->damageRevealed(); // where it is
        changed = true;
        if (!sessionLocked()) {
            // Which half's bar, numbered (tests/compositor/tiling.sh split-titles waits for a number past the one it read in
            // Hyprland's in-memory log before the motion: the log file is buffered, the review of #99).
            static uint64_t splitReveals = 0;
            if (gf::tiler::inSplit(w))
                gf::logRequest(Log::DEBUG, "titlebar of Split View window {:x} {} (reveal {})", addressOf(w), next ? "revealed" : "away", ++splitReveals);
            else
                gf::logRequest(Log::DEBUG, "titlebar of a full-screen window {}", next ? "revealed" : "away");
        }
    }
    if (changed)
        postReveals();
}

void CGrassfieldTitlebar::drawRevealed() {
    gf::guarded("titlebar drawRevealed", [] {
        if (!g_pHyprRenderer)
            return;
        const auto mon = gf::compat::renderMonitor();
        if (!mon)
            return;
        for (auto* deco : gf::state().titlebars) {
            if (!deco->m_revealed)
                continue;
            const auto w = deco->window();
            if (!w || w->m_monitor.lock() != mon || !deco->revealable())
                continue;
            CBox bar = deco->revealBox();
            if (bar.w <= 0 || bar.h <= 0)
                continue;
            bar.translate(-mon->m_position);
            const bool hovered = pointerInput().hovered == deco && g_pInputManager && deco->buttonGroupContains(g_pInputManager->getMouseCoordsInternal());
            deco->drawBar(mon, w, bar, mon->m_scale, 0.0, gf::compat::roundingPower(w), 1.F, hovered, true); // square: it spans the monitor
        }
    });
}

bool CGrassfieldTitlebar::onRevealedBarButton(const IPointer::SButtonEvent& e) {
    bool cancel = false;
    gf::guarded("titlebar revealed bar button", [&] {
        auto&      input  = pointerInput();
        const bool locked = sessionLocked();
        if (locked) {
            // A light armed before the lock never acts (review of part B, 2026-10-24).
            input.revealArmed = nullptr;
            input.revealLight.reset();
        }
        if (e.state == WL_POINTER_BUTTON_STATE_RELEASED) {
            if (!input.revealPresses.takeRelease(e.button))
                return; // a release Hyprland expects
            cancel           = true;
            auto*      armed = std::exchange(input.revealArmed, nullptr);
            const auto light = std::exchange(input.revealLight, std::nullopt);
            if (e.button == BTN_LEFT && light && isLive(armed) && armed->m_revealed && armed->revealable() && g_pInputManager) {
                const auto pos    = g_pInputManager->getMouseCoordsInternal();
                const CBox bar    = armed->revealBox();
                const bool overIt = tb::buttonForHit(tb::hitTest(pos.x - bar.x, pos.y - bar.y, bar.w, barMetrics())) == light;
                gf::logRequest(Log::INFO, "revealed titlebar: release {}", overIt ? "on the light: it acts" : "away from the light: nothing");
                if (overIt)
                    armed->activate(*light);
            } else if (light && !locked)
                gf::logRequest(Log::INFO, "revealed titlebar: release of an armed light with the bar gone: nothing");
            // A member's drag by this bar (D75) ends at the release of its button: over the other half the two swap halves
            // (memberDrop), anywhere else or without a move it goes back in its half.
            if (input.grab.revealed && e.button == BTN_LEFT) {
                if (isLive(input.grab.deco))
                    input.grab.deco->damageRevealed(); // where the bar was at the last motion
                updateMove(input.grab);                // its final place at the release point
                const bool moved = input.grab.moved;
                const auto at    = moved ? std::optional<Vector2D>{g_pInputManager ? g_pInputManager->getMouseCoordsInternal() : input.grab.pressPos} : std::nullopt;
                gf::logRequest(Log::INFO, "revealed titlebar: a Split View window's drag released {}", moved ? "after a move" : "without a move");
                endRevealedDrag(at);
            }
            updateReveal(); // the pointer may have left the bar during the press
            return;
        }
        if (!g_pInputManager)
            return;
        const auto           pos     = g_pInputManager->getMouseCoordsInternal();
        auto&                held    = input.heldButtons;
        const bool           none    = !g_pInputManager->hasHeldButtons();
        CGrassfieldTitlebar* deco    = nullptr;
        const char*          refused = nullptr;
        for (auto* d : gf::state().titlebars) {
            if (!d->m_revealed || !d->revealBox().containsPoint(pos))
                continue;
            const auto w = d->window();
            if (!w || !d->revealable())
                refused = "the window cannot show it now";
            else if (overlaySurfaceAt(pos, w->m_monitor.lock()))
                refused = "a layer popup or an Overlay layer is over it";
            // Hyprland's held buttons are per button and the bus event names no device (IPointer::SButtonEvent): a press of a
            // button another device already holds goes to Hyprland, so that the other device's release is never mistaken
            // for the bar's (review of part B: B holds LEFT, A presses LEFT on the bar); so does any press until the plugin
            // has seen Hyprland hold nothing (core CHeldButtons).
            else if (!held.mayTake(e.button, none))
                refused = held.known() ? "that button is already held" : "the held buttons are not known yet";
            else
                deco = d;
            break;
        }
        // One line per press over the revealed bar (never a key, never while locked, never a position): what it did and
        // why (tests/compositor/fullscreen_reveal.sh prints them).
        if (refused && !locked)
            gf::logRequest(Log::INFO, "revealed titlebar: a press left to Hyprland: {} (Hyprland {})", refused, none ? "holds no button" : "holds some button");
        if (deco)
            cancel = true; // first: whatever follows, the press never reaches Hyprland without its release owed
        input.revealPresses.onPress(e.button, deco != nullptr);
        if (!deco)
            return;
        input.revealArmed = nullptr;
        input.revealLight.reset();
        const auto w = deco->window();
        if (e.button == BTN_RIGHT && w) {
            focusAndRaise(w);
            requestMenu(w, pos);
            return;
        }
        if (e.button != BTN_LEFT || !w)
            return; // the middle button does nothing on the bar
        const CBox bar = deco->revealBox();
        const auto hit = tb::hitTest(pos.x - bar.x, pos.y - bar.y, bar.w, barMetrics());
        gf::logRequest(Log::INFO, "revealed titlebar: a press taken -> {}", hitName(hit));
        focusAndRaise(w);
        const auto target        = w->layoutTarget();
        const bool memberInPlace = target && gf::tiler::inSplit(w) && fullscreenMode(w) == Fullscreen::FSMODE_NONE;
        switch (gf::chrome::revealedPress(hit, memberInPlace)) {
            case gf::chrome::RevealedPress::ArmLight:
                input.revealArmed = deco;
                input.revealLight = tb::buttonForHit(hit);
                break;
            case gf::chrome::RevealedPress::MemberDrag: {
                // TL33, step 6e (D75, D59): the window follows the pointer with its bar until the release (or another press).
                // Once it moves, its surface hangs below the bar, which stays under the pointer where it was pressed: the
                // move starts from the box whose top is the bar's bottom (updateMove never takes it higher).
                input.grab           = {};
                input.grab.deco      = deco;
                input.grab.dragging  = true;
                input.grab.member    = true;
                input.grab.revealed  = true;
                input.grab.barOffset = -theme::kTitlebarHeight;
                input.grab.window    = w;
                input.grab.pressPos  = pos;
                input.grab.startBox  = target->position();
                input.grab.pressBox  = input.grab.startBox;
                input.grab.startBox.y = bar.y + theme::kTitlebarHeight;
                input.grab.devices   = pointerDevices();
                gf::tiler::memberDragBegin(w);
                gf::logRequest(Log::INFO, "revealed titlebar: a Split View window's drag begins");
                break;
            }
            case gf::chrome::RevealedPress::Nothing: break;
        }
    });
    // What Hyprland holds from here on: a press it processes adds its button, a release it processes removes it (its list
    // removes every entry of that button).
    gf::guarded("titlebar held buttons", [&] {
        if (!cancel)
            pointerInput().heldButtons.observe(e.button, e.state == WL_POINTER_BUTTON_STATE_PRESSED);
    });
    return cancel;
}
