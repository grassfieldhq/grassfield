.pragma library

// The visual alert's rule (cahier des charges section 11 and section 13, Q-27; docs/specs/osd.md § Visual alert). Pure, so it is
// tested without a shell (tests/unit/tst_visualalert.qml).

// WCAG 2.3.1 (Three Flashes or Below Threshold): never more than three flashes in any one second.
var MAX_PER_SECOND = 3;

// Whether an alert may flash at `nowMs` (a monotonic clock): only with the setting on (`enabled`, an exact true), and not
// within `minIntervalMs` (Tokens.osdAlertMinIntervalMs) of the last start (`lastMs`, -1 for none), never under a third of a
// second. A clock that went back never blocks for good.
function allowed(enabled, lastMs, nowMs, minIntervalMs) {
    if (enabled !== true)
        return false;
    if (typeof lastMs !== "number" || lastMs < 0 || nowMs < lastMs)
        return true;
    const least = Math.max(typeof minIntervalMs === "number" && isFinite(minIntervalMs) ? minIntervalMs : 0, Math.ceil(1000 / MAX_PER_SECOND));
    return nowMs - lastMs >= least;
}
