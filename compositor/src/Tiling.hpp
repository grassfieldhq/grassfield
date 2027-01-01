#pragma once

// Window tiling, Hyprland side (pure logic: core/Tiling.hpp; docs/specs/tiling.md TL1-TL21, ADR-0036). Every window stays
// floating: the plugin sets its box with CLayoutManager::setTargetGeom and keeps a tile record (core CTileBook) that
// follows Hyprland's events (full screen, Desktops, outputs, Hyprland's own resizes). Drags (TL16-TL20): the plugin's
// titlebar drag calls dragMotion() while it moves a window and tiles previewOf() at the release; Hyprland's own moves (an
// app's toolbar drag, Super+drag) are followed from the pointer listeners the same way and tiled once Hyprland ended them; a
// double-click on a window's resize border extends its sides. hl.plugin.grassfield.tile(address, place) calls
// tileRequest(), hl.plugin.grassfield.arrange(json) arrangeRequest(); `hyprctl grassfield-tiling` returns stateReply().
// Every change posts the bounded `tiling` notice (gfc/1). Compositor thread only, nothing blocks.

#include "core/DragLayouts.hpp"
#include "core/Join.hpp"
#include "core/Tiling.hpp"

#include <hyprland/src/desktop/DesktopTypes.hpp>
#include <hyprutils/math/Box.hpp>
#include <hyprutils/math/Vector2D.hpp>

#include <array>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace gf::tiler {

    using Hyprutils::Math::CBox;
    using Hyprutils::Math::Vector2D;

    // Registers the listeners that keep the tile records (window close, full screen, Desktop moves, output removal). False
    // if any failed: stop() undoes what was registered and tiling-arrange is not advertised (tile() and the titlebar drag
    // still work, records are then only checked against the windows' boxes; Hyprland's moves and edge double-clicks do not
    // tile).
    bool start();

    // Unload: listeners, the scheduled callback and the preview timer removed (their code is in this library), the preview
    // gone, every record forgotten, the notice {"reason":"unavailable"} posted while the event throttle still runs. Windows
    // keep their boxes; a drag of Hyprland's in progress goes on as Hyprland's own. Safe more than once.
    void stop();

    // start() succeeded and stop() has not run.
    bool ready();

    // A drag's pending place: where the window goes at the release, and the preview frame (titlebar included, layout
    // coordinates) on the monitor the pointer is on.
    struct Snap {
        tiling::Placement where; // a place, or zones of a layout (Shift, the Layout Strip)
        CBox              frame;
        PHLMONITORREF     monitor;
        std::optional<tiling::Join> join = std::nullopt; // beside another window (TL43): `frame` is the bridge between the two then
        bool              suggest = false; // chosen on the Layout Strip: the release offers the rest of its layout (TL28, TL40)
    };

    // The zones a drag with Shift shows under the window (TL39): the frames of the active layout's zones on the monitor under the
    // pointer; `lit` the ones the release takes (bit i: zone i; 0: the window fits none here), together in `target`.
    struct ZonesShown {
        PHLMONITORREF                        monitor;
        std::array<CBox, tiling::kMaxZones> frames;
        size_t                               count = 0;
        uint8_t                              lit   = 0;
        CBox                                 target;
    };

    // The place under the pointer for a drag of `w` with the pointer at `pointer`, honouring the drag options (state()): with Shift
    // the zones of the active layout (TL39), else the zone of the Layout Strip under the pointer while it is down (TL40), else the
    // edges, the menu bar and Alt (TL18); the frame is the one drop() gives at the release. Shown or not: see dragMotion().
    // `unfit`: set when the pointer is on a place the window does not fit.
    std::optional<Snap> snapFor(const PHLWINDOW& w, const Vector2D& pointer, bool* unfit = nullptr);

    // One drag at a time (one seat pointer): the plugin's titlebar drag or one of Hyprland's moves. The drag of `w` is at
    // `pointer`: the place under it shows once the pointer has rested on it for the preview delay, at once with Alt held
    // (TL17; a timer draws it when the pointer rests); the old and new preview frames are redrawn. Returns the place shown
    // now (a release tiles it).
    std::optional<Snap> dragMotion(const PHLWINDOW& w, const Vector2D& pointer);

    // The drag ended (released, cancelled, its window gone): no preview, no zones, no Layout Strip, no timer.
    void dragDone();

    // The zones shown for a drag of `w` with Shift held (its decoration draws them in place of the preview); nullptr when none.
    const ZonesShown* zonesShownFor(const PHLWINDOW& w);

    // The release of a drag of `w` over the place shown: tile() for a place, else its zones of its layout (TL39, TL40): the window
    // joins the windows tiled in that layout there unless one of them holds one of its zones (TL29), and a zone chosen on the
    // Layout Strip offers the rest (TL28). False when nothing was placed (TL9, D69).
    // `before`: as tile()'s.
    bool drop(const PHLWINDOW& w, const Snap& snap, const std::optional<CBox>& before = std::nullopt);

    // hl.plugin.grassfield.active_layouts(json): the active layout of the Desktop each output shows (core parseActiveLayouts).
    // hl.plugin.grassfield.layout_strip(json): where the shell drew the strip it was asked for (core parseStrip). Untrusted.
    void activeLayoutsRequest(std::string_view json);
    void layoutStripRequest(std::string_view json);

    // The place shown for a drag of `w` (its decoration draws the preview; a release tiles it); nullopt when none.
    std::optional<Snap> previewOf(const PHLWINDOW& w);

    // What a release of the drag of `w` now takes: the place shown, or the join the Mist already holds (TL43: not one it only reaches for).
    std::optional<Snap> landingOf(const PHLWINDOW& w);

    // From the plugin's key listener: Alt or Shift may have changed; the drag's place is read again once Hyprland applied the
    // key. True for the Esc that sends the Layout Strip back up, and for its release: the drag goes on and nothing else sees them.
    bool onKey(uint32_t keycode, bool pressed);

    // Tiles the floating window `w` into `place` on `monitor` (the output under its middle when null): the work area read
    // now (TL1), the grid (TL3), a half beside a tiled neighbour (TL7), the window's limits (TL8). The first time, its box
    // from before is kept for the drag-out and Return to Previous Size: `before` when given (where a drag that ends on a place began:
    // the window is under the pointer by then, A3-13), else its box now. False when the window cannot be tiled (TL9).
    bool tile(const PHLWINDOW& w, tiling::Place place, const PHLMONITOR& monitor = nullptr, const std::optional<CBox>& before = std::nullopt);

    // A drag is over a place the window does not fit (no preview shows, D69); read before dragDone(). `tellUnfit` posts the refusal the
    // shell shows (A3-37), for a drag released there.
    bool dragUnfit(const PHLWINDOW& w);
    void tellUnfit();

    // Takes a window out of Hyprland's own layout (Super+Ctrl+G): it floats again. False when it was not in it (A3-10).
    bool refloat(const PHLWINDOW& w);

    // Whether `w` is in its tile (its record is Tiled and its box is the one the plugin gave it).
    bool isTiled(const PHLWINDOW& w);

    // The plugin moved the floating window `w` (its titlebar drag, a tile): it now belongs to the Desktop shown on the
    // output under its middle, as after Hyprland's own move (CDragStateController::mouseMove assigns the target to that
    // output's active special or regular workspace). Hyprland never sees the plugin's drag (R13): without this a window
    // dragged to another output kept the old output's Desktop and monitor. Its box is kept exactly (assigning a target to
    // another space lets the floating algorithm fit it in the new work area, DefaultFloatingAlgorithm::movedTarget).
    void followOutput(const PHLWINDOW& w);

    // The end of the plugin's titlebar drag that took a Free window to another output than the one under the middle of
    // `pressBox` (its box at the press): when it is larger than that output's work area, it is made to fit it, its titlebar
    // below the menu bar (core fitIntoArea; owner report on 1.0.0-rc6). After followOutput, never for a tiled window.
    void fitAfterDrop(const PHLWINDOW& w, const CBox& pressBox);

    // The plugin may set `w`'s box (core movable: mapped, on a Desktop, its target in a layout space). A window that
    // closed or unmapped during a titlebar drag fails it: Hyprland would dereference null (gate C1).
    bool movable(const PHLWINDOW& w);

    // `w` can be tiled now (TL9), or once it left Hyprland's layout, which a request does first: what the tiling popover greys when not (the tile-hover event's "tileable").
    bool tileable(const PHLWINDOW& w);

    // Grassfield's Zoom (ADR-0036 D78, tiling.md TL35: Zoom is Fill), from the zoom light without Alt, a titlebar double-click
    // set to Zoom or Fill, Super+Alt+F (window_size("maximized")) and tile(address, "zoom") (Window > Zoom, the light under its
    // popover). Core zoomStep decides: Fill (tile(w, Fill), with the margins), Previous (back to its box from before, as Return
    // to Previous Size), UnzoomToFill (out of Hyprland's maximized mode, then Fill), Hyprland or Refused. The plugin applies the
    // first three; Hyprland's maximized mode is toggled here only when `toggleHyprland` (the titlebar and tile(address, "zoom")),
    // else left to the caller (window_size returns Hyprland's own dispatcher). A Fill that tile() refuses (TL9: a dialog, a
    // window on a special workspace, one whose minimum does not fit) falls back to Hyprland's maximized mode, as before.
    // Returns the step taken.
    tiling::ZoomStep zoom(const PHLWINDOW& w, bool toggleHyprland);

    // window_size("maximized") (Super+Alt+F): zoom() of the focused window, Hyprland's maximized mode left to the dispatcher
    // window_size returns. Hyprland with no focused window (its dispatcher then does nothing itself).
    tiling::ZoomStep zoomFocused();

    // `w` is of fixed size (core fixedSize: minimum = maximum on both axes): hovering its zoom light opens no tiling popover
    // and tile_popover is refused (a Grassfield app draws that light disabled: ADR-0040 step 1b's About This Computer, the
    // nested pass of 85c2c10); the reply's "fixed" lists it.
    bool fixedSize(const PHLWINDOW& w);

    // hl.plugin.grassfield.window_size(mode), the Full Screen and Zoom keys (core sizeKeyActs): whether Hyprland's own
    // fullscreen dispatcher in that mode may act on the focused window now. False for a window of fixed size that is not
    // in that mode (the Window menu greys Enter Full Screen and Zoom for it); true with no focused window (Hyprland's
    // dispatcher then does nothing itself).
    bool sizeKeyActs(tiling::SizeMode mode);

    // `w` can be tiled now and fits either half of its output's Split View (TL33, TL8): the tile-hover event's "splittable" (the
    // popover greys Left and Right of Screen otherwise; split refuses it).
    bool splittable(const PHLWINDOW& w);

    // The zones (core zoneName) `w` does not fit on its output's Desktop (core unfitZones, ADR-0036 D69): the tile-hover
    // event's "unfitZones" (the popover greys those places, arrangements and Layouts zones; tile, arrange and a drag's preview
    // refuse them). Empty for a window on no output.
    std::vector<std::string> unfitZones(const PHLWINDOW& w);

    // The places (core nameOf) `w` does not fit on its output's Desktop, each on the frame tile() would give it (core
    // unfitPlaces over placeStartFrame: a half beside a tiled neighbour is the rest beside it, TL7): the tile-hover event's
    // "unfitPlaces" (the popover and the Window menu grey those places). Empty for a window on no output.
    std::vector<std::string> unfitPlaces(const PHLWINDOW& w);

    // hl.plugin.grassfield.move_to(address, output) (TL23, TL26): `w` onto another output: a tiled window into the same place,
    // zone or sides there, any other at the same relative place (core moveToArea); it takes that output's Desktop. Untrusted:
    // the address and the output are compared with the live ones. Refused while locked (reason "locked") and for an
    // unknown output, the window's own output or a window that cannot move (reason "invalid").
    void moveToRequest(std::string_view address, std::string_view output);

    // hl.plugin.grassfield.group_front(address) (TL29): the members of the window's tile group on screen on its Desktop come
    // forward, in their stacking order (core groupRaiseOrder), above every other window, the window itself last when it is
    // on screen, zoomed or full screen included (the shell's activation may reach the compositor first, and changes nothing
    // for the focused window). A minimized or hidden window's restore raises it, before or after this request. Nothing for a
    // window without a group. Untrusted: the address is compared with the live
    // windows. Refused while locked (reason "locked") and for an unknown window (reason "invalid"); the tile records do not
    // change (no notice otherwise).
    void groupFrontRequest(std::string_view address);

    // A joined group (TL44). hl.plugin.grassfield.group_move(address): it follows the pointer until the button that is down now goes up,
    // inside its work area. hl.plugin.grassfield.group_form(address, form): "columns", "main" (that window the large one) or "grid", in the
    // box the group takes. Both refused for a window in no joined group, and while the session is locked.
    void groupMoveRequest(std::string_view address);
    void groupFormRequest(std::string_view address, std::string_view form);
    // hl.plugin.grassfield.group_join(text): a kept group opened again (core parseJoinPlaces): its windows, all on one Desktop that is shown,
    // each at its frame and in one joined group.
    void groupJoinRequest(std::string_view text);

    // hl.plugin.grassfield.split(address, side) (tiling.md TL33, ADR-0036 D41-D43): Full Screen › Left or Right of Screen. A new
    // Desktop with the next free id on the window's output, shown; the window, its first member, in that half of the whole
    // output (core splitArea) and the suggestion of the other half from the Desktop it came from (always: the Split View asks
    // for its second window; a pick is its second member); nothing to suggest, it fills the Desktop alone, and so it does once
    // the suggestion is over without a pick (D43). A refusal after the move puts the window back (ADR-0007). Untrusted: the address is compared with the live windows.
    // Refused while locked (reason "locked"); for a window that cannot be tiled now, one not on the Desktop its output shows,
    // one already in a Split View Desktop, a side other than left or right, or while Stages shows its strip (D47): "invalid".
    void splitRequest(std::string_view address, std::string_view side);

    // hl.plugin.grassfield.unsplit(address) (TL33, D44): Exit Full Screen of a member of a Split View Desktop. It goes back to
    // its home Desktop, shown: into its tile there from before the split when that zone is still free, else at its box from
    // before tiling; the other member fills the Split View Desktop alone, and one left without a member ends. Refused while
    // locked (reason "locked") and for a window that is no member of a Split View Desktop ("invalid").
    // Step 6d (ADR-0036 D71), `how` (core unsplitHow; empty is "desktop"): "fullscreen" (Make Window Full Screen) puts it in
    // full screen on that Desktop once there; "replace" (Replace Tiled Window) moves it there without showing it: the Split
    // View Desktop stays shown, its other member keeps its half and waits again, the suggestion offering the windows of that
    // Desktop but the one replaced (none: the other fills alone, D43); refused ("invalid") without a second member. Any other
    // `how`: "invalid".
    void unsplitRequest(std::string_view address, std::string_view how = {});

    // `w` is a member of a Split View Desktop (one of its two windows, whatever its state; another window there is none, D52):
    // its titlebar drag does nothing (D46; step 6b swaps the two), nor do the tiling keys, Arrange or an edge double-click,
    // and one of Hyprland's moves (Super+drag) puts it back in its half at the release.
    bool inSplit(const PHLWINDOW& w);

    // The titlebar drag of a member begins (TL33, step 6b, ADR-0036 D59): until memberDrop its record is kept although the
    // window leaves its box (reconcile would forget it).
    void memberDragBegin(const PHLWINDOW& w);

    // The titlebar that drove that drag is destroyed mid-drag (its window keeps its place): the exemption ends, nothing moves.
    void memberDragForget();

    // That drag ends (every end calls it, a click included): released at `at` over the other half the two members swap
    // halves; anywhere else, without a move or without a release (`at` nullopt: a cancelled drag) it goes back in its half.
    // Nothing swaps while the session is locked.
    void memberDrop(const PHLWINDOW& w, std::optional<Vector2D> at);

    // The zoom light of a member (with or without Alt): it leaves its Split View Desktop as unsplit does (the zoom
    // light of a window in Split View exits full screen; D49). False when `w` is no member or the session is locked (the
    // light then zooms as usual).
    bool leaveSplit(const PHLWINDOW& w);

    // The plugin's titlebar drag of a tiled window passed the threshold: Moving, with the box from before tiling (the
    // window takes that size under the pointer). nullopt when `w` is not tiled.
    std::optional<CBox> beginMove(const PHLWINDOW& w);

    // The titlebar drag ended without tiling (released elsewhere, cancelled): a Moving window becomes Free.
    void endMove(const PHLWINDOW& w);

    // The titlebar drag of a zoomed window takes it out of its zoom under the pointer: a tile record it kept while zoomed
    // ends (Free), so leaving the zoom does not put it back in its tile mid-drag.
    void leave(const PHLWINDOW& w);

    // hl.plugin.grassfield.tile(address, place): `place` is a core/Tiling.hpp name, "previous" (back to the box from before
    // tiling) or "zoom" (zoom() above, feature zoom-fill). Untrusted: the address is compared with the live windows, never
    // dereferenced. Refused while locked.
    void tileRequest(std::string_view address, std::string_view place);

    // hl.plugin.grassfield.arrange(json) (core parseArrange): a layout of the catalogue filled with the given windows, then
    // with the next tileable windows in stacking order (TL6) that fit their zone (D69: each zone takes the topmost one that
    // fits it). A given window that does not fit its zone is refused. Untrusted; a refused request posts reason "invalid"
    // (or "locked") and changes nothing.
    void arrangeRequest(std::string_view json);

    // hl.plugin.grassfield.layouts(json) (core parseLayouts, TL36): the person's own layouts, the whole set each time. The same
    // set again changes nothing. Windows tiled in a layout that changed are placed again in their zones, as after a margins
    // change; those of a layout or a zone that is gone stay where they are, Free. Untrusted; a refused set posts reason
    // "invalid" and keeps the one in use.
    void layoutsRequest(std::string_view json);

    // The margins setting changed: every tiled window is placed again from its zone (TL2).
    void marginsChanged();

    // hl.plugin.grassfield.tiles_follow(): the person changed where the Dock or the menu bar is (the shell says so with the change).
    // The tiled windows follow the work area that comes with it, on each output where it changes (TL42).
    void followArea();

    // "Suggest windows to fill the rest of a layout" turned off (TL32): the suggestion pending in the state reply ends; it
    // never comes back when the switch turns on again (integrator review of 1c08d6b).
    void suggestionsOff();

    // The reply of `hyprctl grassfield-tiling` (core stateJson). It moves no window: it only drops the records of closed
    // windows and of windows moved by other means.
    std::string stateReply();

    // From the plugin's pointer motion listener, before Hyprland applies the motion: one of Hyprland's resizes of a tiled
    // window began (Resizing); one of Hyprland's moves passed the drag threshold on a tiled window (TL16: Moving, its drag
    // ended and begun again from its size from before under the pointer) or goes on (dragMotion: the preview); no drag any
    // more ends a resize or a preview whose release was not seen. TL30: a drag of a shared edge's handle follows the
    // pointer; with no drag at all, the pointer resting on a handle shows its cursor.
    void beforePointerMotion();

    // From the plugin's first pointer button listener, after the top clamp's, before Hyprland handles the button: a press
    // records the grip; the release that ends one of Hyprland's moves tiles the place shown (TL16, the top clamp left out),
    // or makes a Moving window Free, once Hyprland ended the drag; the release that ends a resize ends Resizing then; two
    // left clicks on a window's resize border (Hyprland's border or the app's own, its resize begun and ended without
    // moving) extend its sides (TL20, with Alt the opposite ones) once Hyprland ended the second one. TL30: a plain left press
    // on a shared edge's handle (two windows of a tile group facing each other across the margin, the middle
    // tiling.handleLength of what they share; not under the lock, a foreign Exclusive layer or a layer) begins the plugin's
    // drag of that edge: every window along it is Resizing and follows the pointer, within every window's limits; the release
    // ends it (Tiled with the new boxes, one `resized` notice). True for that press and its release: the caller cancels them
    // on the bus (Hyprland's held-button state is left as it was, ADR-0015 P6), and no other listener acts on them.
    bool beforePointerButton(uint32_t button, bool pressed, uint32_t timeMs);

    // The app of `w` announced a least height larger than before (ClientChrome's commits): once Hyprland made the window that tall, its
    // titlebar is held below the menu bar (FR56, fitToOutput without a resize; a tile, a zoomed window or one in a drag is left alone).
    void holdGrown(const PHLWINDOW& w);

    // TL30: a drag of a shared edge's handle is in progress (DesktopFocus leaves its press alone).
    bool edgeOwnsPointer();

} // namespace gf::tiler
