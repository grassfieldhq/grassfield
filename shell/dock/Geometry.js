.pragma library
.import "DockModel.js" as DockModel

// Dock geometry (pure, unit-tested): the tile size (Settings > Desktop & Dock > Size) and what follows from it.
// `base` is the dock token set {iconSize, padding, indicatorSize, spacing, bottomMargin, separatorHeight, badgeSize,
// radiusIcon}; sizes are px. The tokens describe the default size (base.iconSize); everything that is proportional to
// the tile scales with it, the rest (padding, spacing, indicator, margin) stays.

// A stored size read as a tile size: a whole number of px inside [min, max], `fallback` for anything else.
function clampSize(value, min, max, fallback) {
    const n = Number(value);
    if (typeof value === "boolean" || value === null || value === "" || !isFinite(n))
        return fallback;
    return Math.round(Math.max(min, Math.min(max, n)));
}

// The metrics of a Dock whose tiles are `size` px (the shape DockModel.shelfHeight / reservedHeight take, plus the
// proportional parts). The icon corner radius and the separator follow the tile; the badge grows with it but never
// gets smaller than its token (it holds text).
function metrics(size, base) {
    const k = size / base.iconSize;
    return {
        iconSize: size,
        padding: base.padding,
        indicatorSize: base.indicatorSize,
        spacing: base.spacing,
        bottomMargin: base.bottomMargin,
        separatorHeight: Math.round(base.separatorHeight * k),
        iconRadius: base.radiusIcon * k,
        badgeScale: Math.max(1, k),
        badgeSize: Math.round(base.badgeSize * Math.max(1, k))
    };
}

// Whether a tile of `size` px is too small for a counter of `badge` px with its number: under half as large again.
function badgeCompact(size, badge) {
    return size < 1.5 * badge;
}

// Shrink to fit (requirement 26): when the icons no longer fit along the screen, the whole Dock gets smaller so the shelf
// stays on screen. The tile size to use for `requested` px tiles: the requested size while the shelf fits in `available` px
// along the Dock, else the largest whole size that does, never below `floor`. `tiles` icon tiles, `separators` separators of
// `separatorWidth` px, `spacing` between neighbours, `padding` at each end. Nothing grows beyond its tile (no magnification,
// R-4.2.1), so the shelf at rest is the whole length.
function fitSize(requested, tiles, separators, separatorWidth, spacing, padding, available, floor) {
    if (!(tiles > 0) || !(available > 0))
        return requested;
    const fixed = 2 * padding + separators * separatorWidth + Math.max(0, tiles + separators - 1) * spacing;
    const fit = Math.floor((available - fixed) / tiles);
    return Math.max(Math.min(requested, floor), Math.min(requested, fit));
}

// The tiles left out of a Dock that cannot shrink any further (requirement 26, A4-34): at `size` px (the floor) the row of `items` is
// longer than `room`, so tiles go until it fits, each kind from its last one: the recent apps and their divider, the apps kept in the Dock
// that do not run, the minimized windows, the running apps. Files, Apps, the folders, the separator and the Trash stay. An array beside
// `items`, true for a tile that is left out, or [] when every tile fits.
function leftOut(items, room, size, separatorWidth, spacing, padding) {
    const list = Array.from(items || []);
    const width = it => (it.kind === "separator" ? separatorWidth : size) + spacing;
    let used = 2 * padding - spacing;
    list.forEach(it => {
        used += width(it);
    });
    if (!(room > 0) || !(size > 0) || used <= room)
        return [];
    const out = list.map(() => false);
    const idle = it => it.kind === "app" && !(it.windows && it.windows.length > 0) && it.fixed !== true;
    const recent = it => idle(it) && it.recent === true;
    const kinds = [recent, idle, it => it.kind === "minimized", it => it.kind === "app" && it.fixed !== true];
    for (const goes of kinds) {
        for (let i = list.length - 1; i >= 0 && used > room; i--) {
            if (out[i] || !goes(list[i]))
                continue;
            out[i] = true;
            used -= width(list[i]);
            const divider = list.findIndex(it => it.kind === "separator" && it.divider);
            if (divider >= 0 && !out[divider] && !list.some((it, k) => recent(it) && !out[k])) {
                out[divider] = true;
                used -= width(list[divider]);
            }
        }
    }
    return out;
}

// centersFor over the tiles that are shown: a tile that is left out has no centre (NaN) and takes no room.
function centersShown(widths, out, spacing, left) {
    const shown = widths.filter((w, i) => out[i] !== true);
    const at = centersFor(shown, spacing, left);
    let k = 0;
    return widths.map((w, i) => out[i] === true ? NaN : at[k++]);
}

// Where tile `index` is along the Dock, or for one that is left out the last tile shown (the Trash).
function centreOf(centers, index) {
    if (isFinite(centers[index]))
        return centers[index];
    const shown = centers.filter(c => isFinite(c));
    return shown.length > 0 ? shown[shown.length - 1] : NaN;
}

// Centres of tiles with the given widths, laid out from `left` with `spacing` between them (the layout along the Dock).
function centersFor(widths, spacing, left) {
    const out = [];
    let x = left;
    for (let i = 0; i < widths.length; i++) {
        out.push(x + widths[i] / 2);
        x += widths[i] + spacing;
    }
    return out;
}

// Total length of tiles with the given widths and spacing.
function totalWidth(widths, spacing) {
    let w = 0;
    for (let i = 0; i < widths.length; i++)
        w += widths[i];
    return w + Math.max(0, widths.length - 1) * spacing;
}

// ---- Position on screen (Settings > Position on screen: Left / Bottom / Right) ----
//
// The Dock lives in a transparent layer window anchored to its screen edge. Everything is written along two axes:
//   main  = along the Dock (x for a Dock at the bottom, y for one on the left or right edge), first tile at 0
//   cross = away from the screen edge (0 at the edge, the shelf is `margin` px off it, icons grow to larger values)
// and `rect()` turns main/cross boxes into window coordinates, so the shelf, the hit area, a tile target and a tooltip
// are one formula for the three edges. AutoHide.js (state machine) works on a visible fraction: it is the same for every edge.

var EDGES = ["left", "bottom", "right"];

// A stored value read as an edge: anything that is not left/right is the default, bottom.
function normalizeEdge(value) {
    return value === "left" || value === "right" ? value : "bottom";
}

function isVertical(edge) {
    return edge === "left" || edge === "right";
}

// Unit vector away from the screen edge: where icons grow, bounce and where labels and menus go.
function outward(edge) {
    if (edge === "left")
        return {x: 1, y: 0};
    if (edge === "right")
        return {x: -1, y: 0};
    return {x: 0, y: -1};
}

// Extent of a window (w x h) along the main axis and across it.
function mainSize(edge, w, h) {
    return isVertical(edge) ? h : w;
}

function crossSize(edge, w, h) {
    return isVertical(edge) ? w : h;
}

// The room along the Dock (requirement 26): the display's size (screenW x screenH) along `edge` less `margin` at each end, and less the
// menu bar's height (`bar`) too on the side, where the Dock is centred on the screen. Of the display, not of the Dock's own window: the
// window takes its new shape a moment after the edge has changed, and measured in it the Dock shrank to its smallest size, took that place,
// then took its real one; the windows that follow its place could stop at the first (tiling.md TL42).
function fitRoom(edge, screenW, screenH, margin, bar) {
    return mainSize(edge, screenW, screenH) - 2 * (margin + (isVertical(edge) ? bar : 0));
}

// Coordinate along the main axis of a point (x, y) of the window.
function mainOf(edge, x, y) {
    return isVertical(edge) ? y : x;
}

// Distance from the screen edge of a point (x, y) of a w x h window.
function crossOf(edge, x, y, w, h) {
    if (edge === "left")
        return x;
    if (edge === "right")
        return w - x;
    return h - y;
}

// Box [main0, main0 + mainLen] x [cross0, cross0 + crossLen] (cross0: distance of its side nearest to the screen edge,
// may be negative: a shelf slid out of sight) as a rectangle {x, y, w, h} of a w x h window anchored on `edge`.
function rect(edge, w, h, main0, mainLen, cross0, crossLen) {
    if (edge === "left")
        return {x: cross0, y: main0, w: crossLen, h: mainLen};
    if (edge === "right")
        return {x: w - cross0 - crossLen, y: main0, w: crossLen, h: mainLen};
    return {x: main0, y: h - cross0 - crossLen, w: mainLen, h: crossLen};
}

// Top-left corner of the window in screen coordinates. A vertical window is anchored top and bottom and the compositor
// may leave a bar above it, so it is placed from the bottom of the screen (nothing reserves room there).
function windowOrigin(edge, screenW, screenH, w, h) {
    return {x: edge === "right" ? screenW - w : 0, y: screenH - h};
}

// Room the window keeps beside the shelf for a label or a dragged icon (px): the label above a Dock at the bottom needs
// its own height, the label beside a Dock on a side edge its width.
function room(edge, tooltipArea, tooltipSideArea, dragArea) {
    return Math.max(isVertical(edge) ? tooltipSideArea : tooltipArea, dragArea);
}

// Window extent across the Dock: shelf, margin and the room beside it.
function depth(thickness, margin, roomPx) {
    return thickness + margin + roomPx;
}

// Shelf box in the window: centred along the main axis, `margin` off the edge, slid toward the edge by `slide` px
// (autohide).
function shelfRect(edge, w, h, length, thickness, margin, slide) {
    return rect(edge, w, h, (mainSize(edge, w, h) - length) / 2, length, margin - slide, thickness);
}

// The input area of the window (mask): the whole strip of `zone` px along the edge while the Dock is away, otherwise the
// shelf's length and, across, the shelf (plus the room for labels while the pointer is on it, or the whole window while a
// tile is dragged). `s` = {revealed, dragging, pointerActive, shelfMain0, shelfLength, thickness, margin, room, zone}.
function hitRect(edge, w, h, s) {
    if (!s.revealed)
        return rect(edge, w, h, 0, mainSize(edge, w, h), 0, s.zone);
    const cross = s.dragging ? crossSize(edge, w, h) : s.pointerActive ? s.thickness + s.margin + s.room : s.thickness + s.margin;
    return rect(edge, w, h, s.shelfMain0, s.shelfLength, 0, cross);
}

// Where the icon of a tile sits in the tile's own box. The tile is iconSize along the Dock and iconSize + indicatorArea
// across: the line indicator on the screen-edge side, then the icon. Nothing is drawn beyond the tile (no magnification,
// R-4.2.1), so the tile's box is also what takes the pointer (press, hover, drag, drop, menu).
function iconOrigin(edge, indicatorArea) {
    return edge === "left" ? {x: indicatorArea, y: 0} : {x: 0, y: 0};
}

// The tile that owns the point (x, y): of the hit boxes holding it, the one drawn on top (highest `z`, equal z: the later
// tile, as Qt stacks siblings). `boxes`: one {x, y, w, h, z} per tile in a common space, null for a tile that cannot be
// pressed. -1 when no box holds the point. Boxes are half-open (x <= px < x + w), so two that touch share no point.
function hitOwner(boxes, x, y) {
    let best = -1;
    for (let i = 0; i < boxes.length; i++) {
        const b = boxes[i];
        if (!b || x < b.x || x >= b.x + b.w || y < b.y || y >= b.y + b.h)
            continue;
        if (best < 0 || (b.z || 0) >= (boxes[best].z || 0))
            best = i;
    }
    return best;
}

// A length rounded up to whole steps of `step` px (the blur region follows a moving shelf by steps, exact at rest).
function quantiseUp(length, step) {
    if (!(step > 0))
        return length;
    return Math.ceil(length / step - 1e-9) * step;
}

// The step of that blur region: an eighth of a tile pitch, never under one px.
function regionStep(pitch) {
    return Math.max(1, Math.round(pitch / 8));
}

// The label of a tile, in the tile's box: above the icon (bottom), beside it on the side away from the screen edge.
// `ttW` x `ttH` is the label (its tail included), `gap` the room between its tip and the shelf edge (the tip is beyond the
// shelf, not beside the icon). `padding` (the shelf padding, 0 when omitted) puts the shelf edge beyond the icon.
function tooltipOrigin(edge, tileW, tileH, iconSize, indicatorArea, gap, ttW, ttH, padding) {
    const reach = iconSize + (padding || 0);
    if (edge === "left")
        return {x: indicatorArea + reach + gap, y: (tileH - ttH) / 2};
    if (edge === "right")
        return {x: iconSize - reach - gap - ttW, y: (tileH - ttH) / 2};
    return {x: (tileW - ttW) / 2, y: tileH - indicatorArea - reach - gap - ttH};
}

// Which side of the label the tail is on: the one toward the tile.
function tooltipTailSide(edge) {
    return edge === "left" ? "left" : edge === "right" ? "right" : "bottom";
}

// Rectangle (window coordinates) of the icon of the tile centred at `mainCenter` on the main axis: the target
// of the minimize animation. `margin`/`padding` as in the metrics, `indicatorArea` = indicator + spacing.
function tileRect(edge, w, h, mainCenter, iconSize, margin, padding, indicatorArea) {
    return rect(edge, w, h, mainCenter - iconSize / 2, iconSize, margin + padding + indicatorArea, iconSize);
}

// The rectangle, in the output's own coordinates, of the icon of minimized slot `index` (0 = the first minimized
// tile, after the divider and the folder stacks): where a window minimized into the Dock lands (`adding`: the tile does not
// exist yet and is inserted before the Trash) or leaves from. Pure: it depends on the tiles, not on any window. `items` are
// the Dock items ({kind, divider}), `o` = {index, adding, iconSize, spacing, separatorWidth, edge, screenW, screenH, depth,
// margin, padding, indicatorArea}. null when there is no divider, the slot does not exist or the numbers are not usable.
function minimizedSlotRect(items, o) {
    const list = Array.from(items || []);
    const sep = list.findIndex(it => it.kind === "separator" && !it.divider);
    if (sep < 0 || !(o.index >= 0) || !(o.iconSize > 0) || !(o.screenW > 0) || !(o.screenH > 0))
        return null;
    const widths = list.map(it => it.kind === "separator" ? o.separatorWidth : o.iconSize);
    const first = sep + 1 + list.filter(it => it.kind === "folder").length;
    if (o.adding)
        widths.splice(first + o.index, 0, o.iconSize);
    const room = mainSize(o.edge, o.screenW, o.screenH);
    const slot = centersFor(widths, o.spacing, (room - totalWidth(widths, o.spacing)) / 2)[first + o.index];
    if (slot === undefined || !isFinite(slot))
        return null;
    const vertical = isVertical(o.edge);
    const winW = vertical ? o.depth : o.screenW;
    const winH = vertical ? o.screenH : o.depth;
    const r = tileRect(o.edge, winW, winH, slot, o.iconSize, o.margin, o.padding, o.indicatorArea);
    const origin = windowOrigin(o.edge, o.screenW, o.screenH, winW, winH);
    return clampInto({x: origin.x + r.x, y: origin.y + r.y, w: r.w, h: r.h}, {x: 0, y: 0, w: o.screenW, h: o.screenH});
}

// `rect` {x, y, w, h} moved (never resized) to lie inside `box` {x, y, w, h}; a rect larger than the box is left at the box's
// origin. The compositor plugin refuses a minimize target that is not wholly inside one output (no animation then), so the
// Dock never hands it a rectangle that sticks out, whatever size its window had when the question came.
function clampInto(rect, box) {
    const x = Math.max(box.x, Math.min(rect.x, box.x + box.w - rect.w));
    const y = Math.max(box.y, Math.min(rect.y, box.y + box.h - rect.h));
    return {x: x, y: y, w: rect.w, h: rect.h};
}

// Where the Dock menu of a tile opens (screen coordinates; `center` is the tile centre along the main axis in screen
// coordinates): above a Dock at the bottom (centred on the tile, its bottom edge at y), beside a Dock on a side edge
// (centred on the tile, its near edge at x), `gap` + `tailHeight` away from the shelf for the menu's tail.
// The alignment names are Popups.align values.
function menuAnchor(edge, screenW, screenH, center, thickness, margin, gap, tailHeight) {
    const off = margin + thickness + gap + tailHeight;
    if (edge === "left")
        return {x: off, y: center, align: "rightOf"};
    if (edge === "right")
        return {x: screenW - off, y: center, align: "leftOf"};
    return {x: center, y: screenH - off, align: "above"};
}

// Components of a drag offset (screen dx, dy): along the Dock, and away from the screen edge (positive = out).
function dragMain(edge, dx, dy) {
    return isVertical(edge) ? dy : dx;
}

function dragOutward(edge, dx, dy) {
    const o = outward(edge);
    return o.x * dx + o.y * dy;
}

// The drag offset (screen dx, dy) with `main` along the Dock and `cross` away from the screen edge.
function dragVector(edge, main, cross) {
    const o = outward(edge);
    return isVertical(edge) ? {x: o.x * cross, y: main} : {x: main, y: o.y * cross};
}

// Insets {left, right, bottom} the Dock takes from a screen (its exclusive zone, 0 while auto-hidden): what the desktop
// icon grid, the widgets, Overview and the Apps panel keep clear.
function footprint(edge, m, autohide) {
    const zone = DockModel.reservedHeight(m, autohide);
    return {left: edge === "left" ? zone : 0, right: edge === "right" ? zone : 0, bottom: edge === "bottom" ? zone : 0};
}

// ---- Resize by dragging the separator ----

// The tile size while the separator is dragged by (tx, ty) from where it was pressed (a Dock of `start` px tiles). Dragging
// away from the screen edge makes the Dock larger and toward it smaller; movement along the Dock does nothing. The
// separator sits in the middle of the shelf, which grows by the change of the tile on its outward side only, so the size
// changes by twice the pointer's distance to keep the separator under the pointer. Clamped to [min, max], whole px.
function resizeSize(start, edge, tx, ty, min, max) {
    return clampSize(start + 2 * dragOutward(edge, tx, ty), min, max, start);
}

// ---- One Dock across displays (dock.allDisplays off: the Dock is on the display where the pointer last reached its edge) ----

// The output the Dock starts on: the focused one. `preferred` is the dev override (the primary output named by
// GRASSFIELD_DESKTOP_SCREEN, which only a development session sets: a nested session has two outputs and which one is focused
// when the shell starts is a race); "" without a start output (nothing is focused yet).
function startScreen(names, focused, preferred) {
    if (preferred && names.indexOf(preferred) >= 0)
        return preferred;
    return names.indexOf(focused) >= 0 ? focused : "";
}

// The output the one Dock moves to when the active display changed to `active` (R-4.2.7, Q-21, Q-22), "" for none: not with a Dock on
// every display, not before it is settled, and not while the Dock is in use (the pointer on it, a drag, its menu, the keyboard): it
// then waits for the end of it.
function followScreen(allDisplays, settled, inUse, active, current, names) {
    if (allDisplays === true || settled !== true || inUse === true || !active || active === current || names.indexOf(active) < 0)
        return "";
    return active;
}

// The output that has the Dock: the chosen one while it still exists, else the start output, else the first.
function dockScreen(chosen, names, focused, preferred) {
    if (names.indexOf(chosen) >= 0)
        return chosen;
    const start = startScreen(names, focused, preferred);
    if (start !== "")
        return start;
    return names.length > 0 ? names[0] : "";
}

// The chosen output once the Dock has no choice yet: it starts on the start output (and stays there when focus moves on).
function latchScreen(chosen, names, focused, preferred) {
    return chosen === "" ? startScreen(names, focused, preferred) : chosen;
}

// latchScreen once the start output is final: `ready` is false until the settings are read and the main display is known
// (Settings.loaded and MainDisplay.ready), and nothing is latched before that, so the Dock never takes the fallback output
// that a stored main display would overrule a moment later (ADR-0044; the Dock was created before the settings loaded).
function latchScreenWhen(ready, chosen, names, focused, preferred) {
    return ready === true ? latchScreen(chosen, names, focused, preferred) : chosen;
}

// The main display changed to `main` (ADR-0044). Once the Dock is settled it moves there ({move: main}). Before that, whatever it
// had latched (a focus change latched a fallback output before Hyprland described the outputs) is dropped, so that the first
// layout latches on the new main display: {chosen: ""}. No main display (""): nothing changes.
function afterMainChange(settled, chosen, main) {
    if (!main)
        return {chosen: chosen, move: ""};
    return settled === true ? {chosen: chosen, move: main} : {chosen: "", move: ""};
}

// The output the Dock latches on at the first settled layout: the start output, else (no focused output was ever reported: a
// compositor without focus events, the fallback timer ran out) the output it is on, so that a focus event arriving later does
// not move a Dock that is already drawn.
function settleScreen(chosen, names, focused, preferred) {
    const latched = latchScreen(chosen, names, focused, preferred);
    return latched !== "" ? latched : dockScreen("", names, focused, preferred);
}

// Whether the Dock window of an output shows a Dock: every output does with "Show the Dock on all displays"
// (dock.allDisplays, the default), else only the one that has the Dock (`isDockScreen`) and the others stay away.
// An output with no name (a window being destroyed) never does.
function hasDock(allDisplays, isDockScreen, screenName) {
    if (!screenName)
        return false;
    return allDisplays === true || isDockScreen === true;
}

// Whether the output of a Dock window takes the Dock from the one that has it: an output without the Dock acts as an
// auto-hidden Dock that stays away, and its machine starting to reveal (AutoHide.js: the pointer rested on the edge
// strip for the reveal dwell) is the pointer having reached the Dock's edge there.
function movesDock(isDockScreen, previousState, nextState) {
    return !isDockScreen && previousState !== "revealing" && nextState === "revealing";
}

// ---- Startup: the Dock appears once, in its final place (the owner's report of 2026-10-29) ----

// Whether every input of the Dock's first layout is final: the settings file was read (edge, size, pinned
// apps), the apps model is ready (the icons of the pinned apps), and the output that has the Dock is known (with several
// outputs, the focused one; `start` is startScreen()). Until then the window stays unmapped, so nothing is drawn at a default
// edge or size and then moved. The settings file is always waited for (its read ends in `loaded` whatever the file is, and is
// bounded); `waited` (the fallback timer ran out) stands in for the other two, which a compositor without focus events or an
// empty apps model may never give. `inputs` is {settings, apps, screens, start, waited}.
function settledOn(inputs) {
    if (!inputs || inputs.settings !== true)
        return false;
    const n = inputs.screens ? inputs.screens.length : 0;
    if (n === 0)
        return false;
    if (inputs.waited === true)
        return true;
    return inputs.apps === true && (n === 1 || String(inputs.start || "") !== "");
}

// Whether a Dock surface has the shape of its edge: across the Dock `depth`, and along it longer than across (a side surface
// is as tall as the output less the menu bar's reserved strip, a bottom one as wide as the output: only the orientation is
// checked along). Until then an anchor change (the settled edge) has not been answered by the compositor and the Dock would
// be drawn in a surface of the old edge.
function placed(edge, width, height, depth) {
    if (!(depth > 0) || !(width > 0) || !(height > 0))
        return false;
    const near = (a, b) => Math.abs(a - b) < 1;
    return isVertical(edge) ? (near(width, depth) && height > width) : (near(height, depth) && width > height);
}
