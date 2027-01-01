// The fold, Grassfield's minimize effect (cahier des charges R-4.3.1; docs/design-system.md section 8, Motion: Fold,
// Restore), and the minimize effect setting (core/Minimize.hpp).

#include "core/Minimize.hpp"
#include "core/ThemeTokens.hpp"

#include <gtest/gtest.h>

#include <cmath>
#include <limits>
#include <string_view>

using namespace gf::minimize;

namespace {
    constexpr double NaN = std::numeric_limits<double>::quiet_NaN();
    constexpr double EPS = 1e-9;

    // GF-REF (1920x1080 at (1440,0) in the nested layout): a 702x530 foot window and its Dock tile at the bottom (the
    // fold's target in the glue: the tile itself).
    constexpr Box WINDOW{2050, 236, 702, 530};
    constexpr Box TILE{2300, 1010, 52, 52};

    // The minimize's whole timeline (fold, then travel).
    constexpr double MINIMIZE_MS = kFoldDurationMs + kFoldTravelMs;

    void expectBox(const Box& actual, const Box& expected, double eps = EPS) {
        EXPECT_NEAR(actual.x, expected.x, eps);
        EXPECT_NEAR(actual.y, expected.y, eps);
        EXPECT_NEAR(actual.w, expected.w, eps);
        EXPECT_NEAR(actual.h, expected.h, eps);
    }

    double middle(const Box& b) {
        return b.y + (b.h / 2.0);
    }
} // namespace

TEST(FoldTiming, DurationsComeFromTheMotionTokens) {
    EXPECT_DOUBLE_EQ(kFoldDurationMs, gf::theme::tokens::kMotionFoldDuration); // motion.foldDuration
    EXPECT_DOUBLE_EQ(kFoldTravelMs, gf::theme::tokens::kMotionFoldTravel);     // motion.foldTravel
    EXPECT_DOUBLE_EQ(kFoldRestoreMs, gf::theme::tokens::kMotionRestoreDuration); // motion.restoreDuration
    // R-4.3.1: 220 ms fold, 330 ms travel, 450 ms restore.
    EXPECT_DOUBLE_EQ(kFoldDurationMs, 220.0);
    EXPECT_DOUBLE_EQ(kFoldTravelMs, 330.0);
    EXPECT_DOUBLE_EQ(kFoldRestoreMs, 450.0);
    EXPECT_DOUBLE_EQ(foldDurationMs(Kind::Minimize), 550.0);
    EXPECT_DOUBLE_EQ(foldDurationMs(Kind::Restore), 450.0);
}

TEST(FoldBand, KeepsTheWindowsXAndWidthAroundItsMiddleAtTheTargetsHeight) {
    const Box t    = TILE;
    const Box band = foldBand(WINDOW, t);
    EXPECT_DOUBLE_EQ(band.x, WINDOW.x);
    EXPECT_DOUBLE_EQ(band.w, WINDOW.w);
    EXPECT_DOUBLE_EQ(band.h, t.h);
    EXPECT_NEAR(middle(band), middle(WINDOW), EPS);
}

TEST(FoldBand, HeightClampedToTheWindowAndAtLeastOnePixel) {
    const Box tall = foldBand(Box{0, 0, 100, 40}, Box{500, 500, 52, 52});
    EXPECT_DOUBLE_EQ(tall.h, 40.0) << "never taller than the window";
    EXPECT_DOUBLE_EQ(tall.y, 0.0);
    const Box flat = foldBand(WINDOW, Box{2300, 1010, 52, 0});
    EXPECT_DOUBLE_EQ(flat.h, 1.0) << "at least 1";
    EXPECT_NEAR(middle(flat), middle(WINDOW), EPS);
    EXPECT_DOUBLE_EQ(foldBand(WINDOW, Box{2300, 1010, 52, -8}).h, 1.0);
    EXPECT_DOUBLE_EQ(foldBand(Box{0, 0, 100, 0.5}, Box{500, 500, 52, 52}).h, 1.0);
}

TEST(FoldMinimize, StartsExactlyAtTheWindow) {
    const Frame start = foldFrameAt(Kind::Minimize, WINDOW, TILE, 0);
    expectBox(start.box, WINDOW);
    EXPECT_FLOAT_EQ(start.alpha, 1.F);
    EXPECT_FALSE(start.done);
    expectBox(foldFrameAt(Kind::Minimize, WINDOW, TILE, -40).box, WINDOW); // clock skew: the start
    EXPECT_FALSE(foldFrameAt(Kind::Minimize, WINDOW, TILE, -40).done);
}

TEST(FoldMinimize, FoldsIntoTheBandAroundTheMiddleFirst) {
    const Box t    = TILE;
    const Box band = foldBand(WINDOW, t);
    double    previous = WINDOW.h;
    for (int i = 0; i <= 44; ++i) {
        const double ms = i * (kFoldDurationMs / 44.0);
        const Frame  f  = foldFrameAt(Kind::Minimize, WINDOW, t, ms);
        EXPECT_DOUBLE_EQ(f.box.x, WINDOW.x) << ms;
        EXPECT_DOUBLE_EQ(f.box.w, WINDOW.w) << ms;
        EXPECT_NEAR(middle(f.box), middle(WINDOW), 1e-6) << ms;
        EXPECT_LE(f.box.h, previous + EPS) << "the height only shrinks while folding, at " << ms;
        EXPECT_GE(f.box.h, band.h - EPS) << ms;
        EXPECT_FLOAT_EQ(f.alpha, 1.F) << "opaque while folding, at " << ms;
        EXPECT_FALSE(f.done) << ms;
        previous = f.box.h;
    }
    expectBox(foldFrameAt(Kind::Minimize, WINDOW, t, kFoldDurationMs).box, band);
    // The exit curve (ease-in): at half the fold, less than half of the height is gone.
    const Frame half = foldFrameAt(Kind::Minimize, WINDOW, t, kFoldDurationMs / 2.0);
    EXPECT_GT(half.box.h, (WINDOW.h + band.h) / 2.0);
    // No jump where the travel starts.
    expectBox(foldFrameAt(Kind::Minimize, WINDOW, t, kFoldDurationMs - 1e-6).box, band, 1e-3);
}

TEST(FoldMinimize, ThenTravelsToTheTileAndFadesOutAtTheEnd) {
    const Box t    = TILE;
    const Box band = foldBand(WINDOW, t);
    // Opaque until the last kFadeFraction of the travel.
    const double fadeStart = kFoldDurationMs + ((1.0 - kFadeFraction) * kFoldTravelMs);
    EXPECT_FLOAT_EQ(foldFrameAt(Kind::Minimize, WINDOW, t, fadeStart).alpha, 1.F);
    EXPECT_FLOAT_EQ(foldFrameAt(Kind::Minimize, WINDOW, t, kFoldDurationMs + (kFoldTravelMs / 2.0)).alpha, 1.F);
    EXPECT_NEAR(foldFrameAt(Kind::Minimize, WINDOW, t, kFoldDurationMs + ((1.0 - (kFadeFraction / 2.0)) * kFoldTravelMs)).alpha, 0.5F, 1e-5);
    float previousAlpha = 1.F;
    for (int i = 0; i <= 33; ++i) {
        const double ms = kFoldDurationMs + (i * (kFoldTravelMs / 33.0));
        const Frame  f  = foldFrameAt(Kind::Minimize, WINDOW, t, ms);
        EXPECT_LE(f.alpha, previousAlpha) << ms;
        previousAlpha = f.alpha;
        // Between the band and the tile (a box interpolated from one to the other).
        EXPECT_LE(f.box.w, band.w + EPS) << ms;
        EXPECT_GE(f.box.w, t.w - EPS) << ms;
        EXPECT_GE(f.box.y, band.y - EPS) << ms;
        EXPECT_LE(f.box.y, t.y + EPS) << ms;
    }
    const Frame end = foldFrameAt(Kind::Minimize, WINDOW, t, MINIMIZE_MS);
    expectBox(end.box, t);
    EXPECT_FLOAT_EQ(end.alpha, 0.F);
    EXPECT_TRUE(end.done);
    EXPECT_FALSE(foldFrameAt(Kind::Minimize, WINDOW, t, MINIMIZE_MS - 1.0).done);
    EXPECT_TRUE(foldFrameAt(Kind::Minimize, WINDOW, t, 5000).done);
    const Frame lost = foldFrameAt(Kind::Minimize, WINDOW, t, NaN); // a non-finite clock ends it
    EXPECT_TRUE(lost.done);
    expectBox(lost.box, t);
}

TEST(FoldRestore, RunsOnTheEnterCurve) {
    // docs/design-system.md section 8: Restore, 450 ms, enter curve (motion.curveEnter).
    const auto* c = gf::theme::tokens::kMotionCurveEnter;
    const auto enter = enterCurve();
    const CCubicBezier token{c[0], c[1], c[2], c[3]};
    for (int i = 0; i <= 20; ++i)
        EXPECT_DOUBLE_EQ(enter(i / 20.0), token(i / 20.0)) << i;
    // Decelerating: more than half the way back in the first half of the time.
    EXPECT_LT(foldProgress(Kind::Restore, kFoldRestoreMs / 2.0), 0.5);
    for (int i = 1; i <= 20; ++i)
        EXPECT_LT(foldProgress(Kind::Restore, i * (kFoldRestoreMs / 20.0)), foldProgress(Kind::Restore, (i - 1) * (kFoldRestoreMs / 20.0))) << i;
}

TEST(FoldRestore, IsTheMinimizePlayedBackwards) {
    const Box t = TILE;
    for (int i = 0; i <= 30; ++i) {
        const double e        = i * (kFoldRestoreMs / 30.0);
        const Frame  restored = foldFrameAt(Kind::Restore, t, WINDOW, e);
        const Frame  minimize = foldFrameAt(Kind::Minimize, WINDOW, t, (1.0 - enterCurve()(e / kFoldRestoreMs)) * MINIMIZE_MS);
        expectBox(restored.box, minimize.box, 1e-9);
        EXPECT_FLOAT_EQ(restored.alpha, minimize.alpha) << e;
        EXPECT_EQ(restored.done, i == 30) << e;
    }
    const Frame start = foldFrameAt(Kind::Restore, t, WINDOW, 0);
    expectBox(start.box, t);
    EXPECT_FLOAT_EQ(start.alpha, 0.F) << "it fades in at its start";
    EXPECT_NEAR(foldFrameAt(Kind::Restore, t, WINDOW, foldElapsedFor(Kind::Restore, 1.0 - ((kFadeFraction / 2.0) * kFoldTravelMs / MINIMIZE_MS))).alpha, 0.5F, 1e-5);
    // The band again, at the point of the restore where the minimize's fold ended.
    expectBox(foldFrameAt(Kind::Restore, t, WINDOW, foldElapsedFor(Kind::Restore, kFoldDurationMs / MINIMIZE_MS)).box, foldBand(WINDOW, t), 1e-6);
    const Frame end = foldFrameAt(Kind::Restore, t, WINDOW, kFoldRestoreMs);
    expectBox(end.box, WINDOW);
    EXPECT_FLOAT_EQ(end.alpha, 1.F);
    EXPECT_TRUE(end.done);
    const Frame lost = foldFrameAt(Kind::Restore, t, WINDOW, NaN);
    EXPECT_TRUE(lost.done);
    expectBox(lost.box, WINDOW);
}

// ---- a fold interrupted by the opposite one (WM-06) ----

TEST(FoldTakeover, ARestoreContinuesAFoldMinimizeFromItsPlace) {
    const Box t = TILE;
    for (const double m : {0.0, 60.0, 110.0, 220.0, 300.0, 500.0, 550.0}) {
        const double r = foldElapsedFor(Kind::Restore, foldProgress(Kind::Minimize, m));
        EXPECT_NEAR(foldProgress(Kind::Restore, r), m / MINIMIZE_MS, 1e-9) << m;
        const Frame before = foldFrameAt(Kind::Minimize, WINDOW, t, m);
        const Frame after  = foldFrameAt(Kind::Restore, t, WINDOW, r);
        expectBox(after.box, before.box, 1e-6); // no jump
        EXPECT_NEAR(after.alpha, before.alpha, 1e-6) << "no flash at " << m;
    }
}

TEST(FoldTakeover, AMinimizeContinuesAFoldRestoreFromItsPlace) {
    const Box t = TILE;
    for (const double r : {0.0, 30.0, 200.0, 360.0, 450.0}) {
        const double m = foldElapsedFor(Kind::Minimize, foldProgress(Kind::Restore, r));
        EXPECT_NEAR(m, (1.0 - enterCurve()(r / kFoldRestoreMs)) * MINIMIZE_MS, 1e-9) << r;
        expectBox(foldFrameAt(Kind::Minimize, WINDOW, t, m).box, foldFrameAt(Kind::Restore, t, WINDOW, r).box, 1e-6);
    }
}

TEST(FoldTakeover, ProgressIsClampedAndANonFiniteOneIsTheEnd) {
    EXPECT_DOUBLE_EQ(foldProgress(Kind::Minimize, -10), 0.0);
    EXPECT_DOUBLE_EQ(foldProgress(Kind::Minimize, 9000), 1.0);
    EXPECT_DOUBLE_EQ(foldProgress(Kind::Restore, 0), 1.0) << "a restore starts at the tile";
    EXPECT_DOUBLE_EQ(foldProgress(Kind::Restore, kFoldRestoreMs), 0.0);
    EXPECT_DOUBLE_EQ(foldProgress(Kind::Minimize, NaN), 1.0);
    EXPECT_DOUBLE_EQ(foldProgress(Kind::Restore, NaN), 0.0);
    EXPECT_DOUBLE_EQ(foldElapsedFor(Kind::Minimize, 2.0), MINIMIZE_MS);
    EXPECT_DOUBLE_EQ(foldElapsedFor(Kind::Restore, -1.0), kFoldRestoreMs);
    EXPECT_DOUBLE_EQ(foldElapsedFor(Kind::Minimize, NaN), MINIMIZE_MS);
    EXPECT_DOUBLE_EQ(foldElapsedFor(Kind::Restore, NaN), kFoldRestoreMs);
}

// The setting changed while a window was animating: the share of the way is handed over across the fold and the shrink.
TEST(FoldTakeover, AcrossTheShrinkTheShareOfTheWayIsHandedOver) {
    for (const double share : {0.0, 0.2, 0.5, 0.9, 1.0}) {
        // A fold restore after a shrink minimize that covered `share` of the way to the tile (its eased progress).
        EXPECT_NEAR(foldProgress(Kind::Restore, foldElapsedAfterShrink(Kind::Restore, share)), share, 1e-9);
        // A fold minimize after a shrink restore that covered `share` of the way back to the window.
        EXPECT_NEAR(foldProgress(Kind::Minimize, foldElapsedAfterShrink(Kind::Minimize, share)), 1.0 - share, 1e-9);
        // A shrink restore after a fold minimize at `share` of its timeline: as much of the way back is left.
        EXPECT_NEAR(easedProgress(Kind::Restore, shrinkElapsedAfterFold(Kind::Restore, share)), 1.0 - share, 1e-6);
        // A shrink minimize after a fold restore at `share` of the minimize's timeline.
        EXPECT_NEAR(easedProgress(Kind::Minimize, shrinkElapsedAfterFold(Kind::Minimize, share)), share, 1e-6);
    }
    EXPECT_DOUBLE_EQ(foldElapsedAfterShrink(Kind::Restore, NaN), 0.0) << "a fresh start";
    EXPECT_DOUBLE_EQ(shrinkElapsedAfterFold(Kind::Minimize, NaN), 0.0);
    EXPECT_DOUBLE_EQ(foldElapsedAfterShrink(Kind::Minimize, 3.0), 0.0) << "clamped: the shrink restore had arrived";
}

// ---- the setting (Settings windows.dockEffect) ----

TEST(MinimizeEffect, ConfigAllowlist) {
    EXPECT_EQ(kConfigMinimizeEffect, "minimizeEffect");
    EXPECT_EQ(Effect{}, Effect::Drop) << "the drop is the first effect, the default (Q-191, ADR-0126)";
    EXPECT_EQ(parseEffect("minimizeEffect", "drop"), Effect::Drop);
    EXPECT_EQ(parseEffect("minimizeEffect", "fold"), Effect::Fold);
    EXPECT_EQ(parseEffect("minimizeEffect", "shrink"), Effect::Scale);
    EXPECT_EQ(parseEffect("minimizeEffect", "fade"), Effect::Fade);
    EXPECT_EQ(parseEffect("minimizeEffect", "funnel"), Effect::Fold) << "the retired value of an older shell, for one release";
    EXPECT_FALSE(parseEffect("minimizeEffect", "genie"));
    EXPECT_FALSE(parseEffect("minimizeEffect", "scale"));
    EXPECT_FALSE(parseEffect("minimizeEffect", "Fold"));
    EXPECT_FALSE(parseEffect("minimizeEffect", "Drop"));
    EXPECT_FALSE(parseEffect("minimizeEffect", "fold "));
    EXPECT_FALSE(parseEffect("minimizeEffect", "Funnel"));
    EXPECT_FALSE(parseEffect("minimizeEffect", ""));
    EXPECT_FALSE(parseEffect("minimizeEffect", std::string_view("fold\0", 5)));
    EXPECT_FALSE(parseEffect("titlebarDoubleClick", "fold"));
    EXPECT_FALSE(parseEffect("", "shrink"));
}

TEST(MinimizeEffect, ReduceMotionFadesInPlace) {
    EXPECT_DOUBLE_EQ(kFadeDurationMs, gf::theme::tokens::kMotionReducedMax); // motion.reducedMax
    EXPECT_DOUBLE_EQ(kFadeDurationMs, 100.0);
    const Frame start = fadeFrameAt(Kind::Minimize, WINDOW, 0);
    EXPECT_EQ(start.box, WINDOW);
    EXPECT_FLOAT_EQ(start.alpha, 1.F);
    EXPECT_FALSE(start.done);
    const Frame half = fadeFrameAt(Kind::Minimize, WINDOW, 50);
    EXPECT_EQ(half.box, WINDOW); // no movement
    EXPECT_NEAR(half.alpha, 0.5F, 1e-6);
    const Frame end = fadeFrameAt(Kind::Minimize, WINDOW, 100);
    EXPECT_FLOAT_EQ(end.alpha, 0.F);
    EXPECT_TRUE(end.done);
    EXPECT_FLOAT_EQ(fadeFrameAt(Kind::Restore, WINDOW, 0).alpha, 0.F);
    EXPECT_NEAR(fadeFrameAt(Kind::Restore, WINDOW, 25).alpha, 0.25F, 1e-6);
    EXPECT_TRUE(fadeFrameAt(Kind::Restore, WINDOW, NaN).done);
}
