# ADR-0060: Shell surfaces animate by transforms; surfaces that come back are kept; regions update at rest or by steps
Status: Accepted (audit round 2, 2026-11-19) · Date: 2026-11-19 · Decider: integrator (audit fix brief 2) · Related: ADR-0039 (motion), ADR-0024 (glass), ADR-0056 (deferred surfaces), audit shell-ui-a A-05, A-06, A-08, A-11, design notes

## Context
The audit of shell/dock, overview, desktop, osd and launchpad found the same cost pattern in several surfaces: an animation that
changed item geometry (the Dock's magnified tiles laid out every frame; Overview's thumbnails resized with the zoom, re-allocating two
offscreen layers per window per frame), a compositor region that followed it (the Dock's input mask and blur region updated every
frame), a list model that rebuilt every delegate on any change (Overview's window items), a surface mapped again for each short
appearance (the OSD), and per-output copies of one heavy view (the Apps grid).

## Decision
1. A surface animates by transforms on items of fixed size. The Dock keeps its unmagnified layout and moves and scales tiles
   (`Magnify.shifts`, `Geometry.scaleOrigin`); Overview's thumbnails keep their content at a fixed size and scale it with the zoom.
   What is seen is unchanged (checked against the earlier layout in tests/shell/dock_transform.sh).
2. A heavy delegate loads only its kind's content (the Dock tile's per-kind Loader).
3. A compositor region (input mask, blur) is not updated per frame: it takes its widest extent for the duration of an interaction
   (the Dock's input region is the magnified shelf at its widest while hovered), or follows by whole steps and is exact at rest (the
   Dock's blur region, an eighth of a pitch).
4. A list of things with identities (windows, tiles) is a keyed model (ScriptModel with objectProp, or a diffed ListModel): a change
   creates or destroys only its own delegates, the others animate to their new places.
5. A captured image of something that does not change (a minimized window) is one frame, taken only by the surface that shows it.
6. A small surface that appears often stays mapped, empty and without input, where an idle mapped surface costs nothing; it is
   unmapped where it would (an overlay over a full-screen window would prevent direct scan-out). The OSD follows this.
7. One heavy view per surface, not per output: the Apps window moves to the display it opens on (it is unmapped while closed).
8. A long ambient fade (the wallpaper's 20 s phase fade) moves in steps a few times a second; a change during a fade retargets it
   without a jump (a third slot takes the new content over the fade in flight).

## Consequences
Per-frame work during the Dock's magnification is transforms and the shelf's length; Overview's zoom allocates its layers once;
window arrivals while Overview is open glide. The input region of a hovered Dock can be larger than the drawn shelf by up to half the
magnified growth at each end (input there goes to the Dock while the pointer is already on it). The phase fade redraws ~10 times a
second. Owner checks in a real session: frame pacing of the magnified Dock, the blur region's steps at the shelf's ends, the OSD over
full-screen video, the Apps window moving between displays.

## Amendment 2026-12-01 (stability audit of 2026-11-30, 4.1 and 4.3; fix lane, delegated; owner informed)

Item 6 is narrowed: "an idle mapped surface costs nothing" does not hold for memory. With Qt's threaded render loop every mapped
window holds a render thread, a graphics context, a swap chain and its own glyph and texture atlases (the audit measured 250 to 285
MB per output for five always-mapped windows on llvmpipe). A small surface that appears often stays mapped, empty and without input,
only while it is in use and for 30 s after (the OSD window is built on its first event and destroyed 30 s after the pill last hid,
ADR-0056 amendment 2); a full-screen surface is never kept mapped while closed (the Overview's chrome, unmapped since this audit).

## Amendment 2026-12-01, the render loop (stability audit of 2026-11-30, 4.1 and 4.2; fix lane, delegated; owner informed)

The UI process (`shell/shell.qml`, `//@ pragma Env QSG_RENDER_LOOP=basic`) renders with Qt's basic render loop: every window is
drawn on the GUI thread with one QRhi, one graphics context and one set of pipelines and atlases (Qt 6.12's basic loop shares its
QRhi between windows); its animations run on wall time. The threaded loop, Qt's default on Wayland, gave each window its own render
thread and context. The security process keeps Qt's default (its root is its own; RealTimer, ADR-0065, is unchanged).

Measured on the audit's bench (real shell, headless sway, llvmpipe, session mode, 30 to 45 s after start), with the Overview chrome
unmapped while closed and the on-demand surfaces of ADR-0056 amendment 2:
- RSS, three outputs: 970 MB threaded, 790 MB basic; one output 481 (threaded, same build) against 478 (basic, before the on-demand
  surfaces);
- an output plugged and unplugged three times, three outputs: threaded 970 -> 1075 -> 1103 -> 1121 MB (the memory of the removed
  windows stays in the jemalloc arenas of their exited render threads: an explicit `arena.<all>.purge` through gdb returned it all,
  786 -> 559 MB, so it is not leaked but never decayed, those arenas getting no more allocations); basic 790 -> 799 -> 801 -> 807 MB
  (flat after the first cycle: the GUI thread's arena keeps decaying);
- a new surface's first frame (the Overview chrome, median of 10): 76 ms threaded, 37.5 ms basic (no new context to create);
- frame cadence while the Overview opens and closes five times (QSG_RENDER_TIMING, intervals between frames of each window inside
  bursts, within 20 ms = 1.2 periods at 60 Hz): one output 76.1 % threaded / 82.5 % basic (p95 45 / 61 ms), three outputs 39.2 % /
  58.7 % (p95 135 / 83 ms, median 22 / 19 ms); Apps on three outputs 38.3 % / 65.0 %. llvmpipe draws on the CPU and the four CPUs
  were shared: these are relative figures, not gate P3.

Open until measured on real hardware: gate P3 (`just gate-frames --real all`) with the owner's displays. The risk is the one Qt
documents for the basic loop: the windows that animate together (the Overview on every output) are drawn one after the other on
the GUI thread. Reverting is the one pragma line.
