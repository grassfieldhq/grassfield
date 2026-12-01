#pragma once

// xdg_toplevel_drag_v1 (wayland-protocols staging): the pure state machine behind the plugin's server (ADR-0036 amendment
// 2026-11-08, docs/specs/compositor.md "Toplevel drag (xdg_toplevel_drag_v1)", URR-030). One CDrag per xdg_toplevel_drag_v1
// object: the phase of its wl_data_source's drag, the attached toplevel and where it goes under the pointer, the protocol
// errors the spec mandates. CSources keeps one live object per wl_data_source (invalid_source). No Hyprland or libwayland
// include: unit-tested (compositor/tests/ToplevelDragTest.cpp); the glue (ToplevelDrag.*) feeds it the requests, the drag
// events it observes on the wire and Hyprland's window events.

#include <cstdint>
#include <optional>
#include <unordered_map>

namespace gf::toplevelDrag {

    using Id = uint64_t; // an address (a toplevel, a source, an object), compared, never dereferenced

    struct Point {
        double x = 0.0;
        double y = 0.0;

        bool   operator==(const Point&) const = default;
    };

    // The protocol errors the plugin raises: invalid_source only, which rests on facts the plugin holds (the live objects of a
    // source, a set_selection request seen on the wire). The spec's toplevel_attached and ongoing_drag would rest on what the
    // plugin infers of a drag from the events it observes (Hyprland 0.56.2 ends some drags with dnd_finished alone, or with no
    // event at all), and a protocol error disconnects the whole client: every window of a browser closed when Chromium
    // destroyed its object after a dnd_finished the plugin did not count as an end (audit 2026-11-30, 1.2). Where the spec
    // would raise them, the plugin replaces the attachment or ends the drag instead (attach(), destroy()).
    enum class Error : uint8_t {
        None,
        InvalidSource, // xdg_toplevel_drag_manager_v1.error.invalid_source (0): the source has a live toplevel drag already
    };

    // The drag of the object's wl_data_source.
    enum class Phase : uint8_t {
        Waiting,  // created; wl_data_device.start_drag naming its source not seen yet
        Dragging, // start_drag seen; no end yet (the pointer may be released already: Hyprland 0.56.2 sends dnd_drop_performed
                  // only when the target finishes, see release())
        Ended,    // dropped, finished, cancelled, the source or Hyprland's drag gone, or the object destroyed by its client:
                  // nothing moves and no pointer motion is held back any more (a source makes one drag)
    };

    // How the drag ended, as observed.
    enum class EndKind : uint8_t {
        DropPerformed, // wl_data_source.dnd_drop_performed
        Cancelled,     // wl_data_source.cancelled
        SourceGone,    // the wl_data_source was destroyed (undefined by the spec while attached), or Hyprland's drag ended unseen
                       // (Hyprland 0.56.2 ends a drop onto an XWayland window with no event to the source, DataDevice.cpp
                       // dropDrag)
        Finished,      // wl_data_source.dnd_finished alone: Hyprland 0.56.2 sends only that when the target destroys its offer
                       // without wl_data_offer.finish (~CWLDataOfferResource) and for a drop onto an XWayland window (XWM.cpp,
                       // XdndFinished); Chromium destroys its object on it
        ClientEnded,   // the client destroyed the object while the drag runs here: for the client the drag is over (Chromium
                       // does so on dnd_finished, on cancelled, and when a window of the drag goes)
    };

    // What the end does to the attached window.
    enum class Outcome : uint8_t {
        Drop,   // "as if an xdg_toplevel.move ended": the tiling place shown takes it, else it stays where it is
        Cancel, // the preview goes, nothing moves (the client reverts)
    };

    // A drag that the pointer's release ended is a drop, also when Hyprland cancels it because no client accepted it (a
    // window released over the desktop), when the target cancels or finishes after the release, or when the client ends it
    // after the release; an end without that release (Escape, the client, the source gone, a lone dnd_finished) is not: the
    // window stays where it is and nothing tiles. dnd_drop_performed is a drop whatever came before.
    Outcome outcomeOf(EndKind kind, bool releaseSeen);

    // One step of the window following the pointer.
    struct Step {
        Point topLeft;       // where the window's top-left (its window geometry, Hyprland's window box) goes
        bool  first = false; // the first step since it follows: the glue may resize it (a tiled window takes back its size)
    };

    // The end of the window's part in a drag: at the release (always a drop), or at the drag's end when no release came first.
    struct End {
        Outcome           outcome = Outcome::Cancel;
        std::optional<Id> toplevel; // the toplevel that followed the pointer until then (attached and mapped), if any
    };

    class CDrag {
      public:
        Phase phase() const {
            return m_phase;
        }

        // The toplevel attached now (nullopt: none, or detached since).
        std::optional<Id> attached() const {
            return m_attached;
        }

        // xdg_toplevel_drag_v1.attach. `mapped`: the toplevel is mapped now. A toplevel mapped later is placed at the pointer
        // minus the client's offset; one mapped already keeps the point the pointer holds (holdAt at the attach, else measured
        // at its first step: it does not jump). Never a protocol error (Error above): while another toplevel is attached, the
        // new one replaces it and the one it replaced is returned (the glue detaches it, as at an unmap); the same toplevel
        // again changes nothing. nullopt when nothing was replaced.
        std::optional<Id> attach(Id toplevel, bool mapped, int32_t xOffset, int32_t yOffset);

        // xdg_toplevel_drag_v1.destroy. Never a protocol error (Error above): while the drag runs here, the client's destroy
        // ends it (EndKind::ClientEnded) and the End is returned as end() returns it; before start_drag or after the end,
        // nullopt. Either way the object goes.
        std::optional<End> destroy();

        // wl_data_device.start_drag named this object's source and Hyprland's drag runs. False (nothing changes) unless Waiting.
        bool start();

        // A pointer button was released during the drag: Hyprland 0.56.2 drops then (CWLDataDeviceProtocol::dropDrag, any
        // button), but keeps the drag's source until the target finishes (dnd_drop_performed comes from completeDrag, run by
        // wl_data_offer.finish), which may be late or never. So the window's drag ends here, as a drop: it follows no more and
        // takes no part in the target any more, whatever comes later. Dragging and not released yet: the release is kept until
        // the drag ends, and the End names the toplevel that followed (the window to place); otherwise nullopt.
        std::optional<End> release();

        // A release came during this drag (sticky until it ends).
        bool released() const {
            return m_released;
        }

        // Hyprland 0.56.2 sends wl_data_source.cancelled without dnd_drop_performed first for a drop nobody accepted, and for
        // one whose target finished without receiving (Chromium's tab drag); Chromium reads a cancel without a drop as Escape
        // and puts the tab back (wayland_window_drag_controller.cc HandleDragEnd, HandleDropAndResetState). It sends
        // dnd_finished alone for a target that destroyed its offer without finish and for a drop onto an XWayland window. The
        // core protocol sends dnd_drop_performed when the user performs the drop, then cancelled or dnd_finished. Called as
        // Hyprland's cancelled or dnd_finished for this source is being sent: true once when the drag was released and no
        // dnd_drop_performed went to the source yet; the glue then sends dnd_drop_performed first. Never for an end without a
        // release (Escape: a revert), nor after the drag ended here: a drop onto an XWayland window ends unseen at the release
        // (Hyprland 0.56.2 clears its drag with no event), and its late dnd_finished (XdndFinished) reaches the client alone,
        // which Chromium reads as a completed drop.
        bool dropBeforeEnd();

        // The drag ended. Dragging: Ended, with the outcome (outcomeOf with the release seen) and the toplevel that followed
        // the pointer, unless the release placed it already (it is detached). Waiting (a source cancelled before its drag
        // began): Ended, nullopt. Ended: nullopt. Afterwards nothing follows and nothing is excluded: the glue holds back no
        // pointer motion for this drag any more.
        std::optional<End> end(EndKind kind);

        // The attached toplevel mapped (another toplevel: nothing).
        void mapped(Id toplevel);

        // The toplevel unmapped: detached when it is the attached one (true then). A new attach is needed after it maps again.
        bool unmapped(Id toplevel);

        // The toplevel's role was destroyed: detached when it is the attached one (true then).
        bool gone(Id toplevel);

        // The drag moves the attached toplevel now: Dragging, not released, a toplevel attached and mapped.
        bool follows() const;

        // The attached toplevel takes no part in the selection of the drag target (the spec, until the drag ends): Dragging, a
        // toplevel attached and mapped, released or not. After the release Hyprland 0.56.2 keeps its drag until the target
        // finishes, and its own pointer-focus pass would send the window an enter for its own drag (counter-review of
        // 2dcae1f2): the glue keeps picking the target without it, without moving it.
        bool excludes() const;

        // Where the window goes with the pointer at `pointer`, the window's top-left being `topLeft` now; nullopt unless
        // follows(). The first step measures the grab of a window that was mapped when attached.
        std::optional<Step> step(Point pointer, Point topLeft);

        // The glue placed the window itself (a tiled window back at its size from before under the pointer): the grab is
        // measured again from there.
        void regrab(Point pointer, Point topLeft);

        // A toplevel attached while mapped: the point the pointer holds now (at the attach, which Chromium sends right after
        // the press, before start_drag), unless measured already. Nothing for a toplevel not mapped (its client's offset).
        void holdAt(Point pointer, Point topLeft);

      private:
        Phase                m_phase = Phase::Waiting;
        std::optional<Id>    m_attached;
        bool                 m_mapped  = false;
        bool                 m_stepped  = false; // a step happened since the toplevel follows
        bool                 m_released = false; // a pointer button was released during the drag
        bool                 m_dropSent = false; // the source got dnd_drop_performed (Hyprland's or the plugin's)
        std::optional<Point> m_grab;            // the pointer minus the window's top-left (nullopt: measured at the first step)
    };

    // A source used as a selection: invalid_source goes on the manager that made the object only while that manager lives
    // (`managerClient`, nullopt once it is destroyed: never an address that may be reused by another client's manager) and
    // belongs to the object's client, as does the source when it still exists (counter-review of 2dcae1f2: one client's misuse
    // must never disconnect another). Clients are compared by address.
    bool misuseRaisable(std::optional<Id> managerClient, Id objectClient, std::optional<Id> sourceClient);

    // While a window follows the pointer, something else may move it with no pointer motion (integrator nested run of
    // 1c576658: Chromium's torn window, mapped at the pointer, moved 116 px up to fit the work area when it changed its
    // window geometry right after its map, and stayed there until the next motion). The glue puts it back under the pointer
    // at its next commit, at most this many times between two motions: never a tug of war with whoever moved it.
    inline constexpr int kMaxCorrectionsBetweenMotions = 3;

    // Whether the window at `now` must be put back where the drag placed it (`placed`): it moved by more than half a
    // logical pixel, and fewer than kMaxCorrectionsBetweenMotions corrections were made since the last motion.
    bool needsCorrection(Point placed, Point now, int correctionsSinceMotion);

    // ---- the drag's target, in Hyprland 0.56.2's pointer-focus order ----

    // The eGetWindowProperties bits (Desktop::View, Window.hpp:63-74) of the target's window lookup; the glue checks them
    // against Hyprland's enum at compile time.
    // Unsigned throughout (bugprone-signed-bitwise: a uint16_t operand is promoted to int).
    inline constexpr unsigned kReservedExtents  = 0x1U;
    inline constexpr unsigned kInputExtents     = 0x2U;
    inline constexpr unsigned kAllowFloating    = 0x10U;
    inline constexpr unsigned kFollowMouseCheck = 0x100U;
    // What CInputManager::mouseMoveUnified's window hit test passes to CViewHitTester::windowAt (its helper at 0x6b96a0 loads
    // 0x113): floating windows count, and every Grassfield window floats. The first build passed FOCUS_PRIORITY alone, which
    // finds no floating window: the drag never entered the window under the pointer, only the wallpaper below it (integrator
    // nested run of 3ae753c2, T2, T3, T6).
    inline constexpr uint16_t kTargetWindowProperties = static_cast<uint16_t>(kReservedExtents | kInputExtents | kAllowFloating | kFollowMouseCheck);

    enum class TargetKind : uint8_t {
        None,         // nothing under the pointer
        LayerPopup,   // a popup of a layer surface
        Overlay,      // a layer surface of the Overlay layer
        Top,          // a layer surface of the Top layer
        Window,       // a window's surface (one of its popups or subsurfaces included)
        WindowBorder, // a window, but none of its surfaces there (its border or titlebar): no target, as Hyprland
        Bottom,       // a layer surface of the Bottom layer
        Background,   // a layer surface of the Background layer (the wallpaper)
    };

    // What lies under the pointer, asked of Hyprland's hit tester by the glue (a fake scene in the unit tests).
    class ITargetScene {
      public:
        ITargetScene()                               = default;
        ITargetScene(const ITargetScene&)            = delete;
        ITargetScene& operator=(const ITargetScene&) = delete;
        ITargetScene(ITargetScene&&)                 = delete;
        ITargetScene& operator=(ITargetScene&&)      = delete;
        virtual ~ITargetScene()                      = default;

        virtual bool layerPopup() = 0;
        // `level`: Overlay, Top, Bottom or Background.
        virtual bool layer(TargetKind level) = 0;
        // The topmost window under the pointer that `properties` admit, never `ignore`.
        virtual std::optional<Id> window(uint16_t properties, Id ignore) = 0;
        // `window` has a surface (or a popup, a subsurface) under the pointer.
        virtual bool windowSurface(Id window) = 0;
    };

    struct Target {
        TargetKind        kind = TargetKind::None;
        std::optional<Id> window; // Window, WindowBorder: the window

        bool              operator==(const Target&) const = default;
    };

    // The surface the drag targets: layer popups, the Overlay and Top layers, windows (kTargetWindowProperties, the dragged one
    // ignored), the Bottom and Background layers. The dragged window never takes part (the spec): a lookup that returns it
    // anyway (a path of windowAt that would not honour ignoreWindow) counts as no window, and the layers below are looked at.
    Target pickTarget(ITargetScene& scene, Id dragged);

    // One live toplevel-drag object per wl_data_source (invalid_source while it lives; a source whose object is destroyed may
    // get another one, as KWin allows). Facts, not inferences: the objects and the sources are the client's live resources.
    class CSources {
      public:
        // InvalidSource when `source` has a live object already (nothing changes then).
        Error add(Id source, Id object);

        // The object is destroyed: its source is free again.
        void removeObject(Id object);

        // The source is destroyed.
        void removeSource(Id source);

        std::optional<Id> objectOf(Id source) const;

        bool              empty() const {
            return m_bySource.empty();
        }

      private:
        std::unordered_map<Id, Id> m_bySource;
    };

} // namespace gf::toplevelDrag
