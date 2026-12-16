// The camera pointer of the capture toolbar's window pick (core/CapturePointer.hpp, docs/specs/capture-suite.md C2b).

#include "core/CapturePointer.hpp"

#include <gtest/gtest.h>

namespace cp = gf::capturepointer;

TEST(CapturePointer, ShowsOnlyWhileArmedWithAToolbarMapped) {
    EXPECT_EQ(cp::next(false, true, true), cp::Change::Show);
    EXPECT_EQ(cp::next(false, true, false), cp::Change::None); // armed, but no toolbar: never shown
    EXPECT_EQ(cp::next(false, false, true), cp::Change::None);
    EXPECT_EQ(cp::next(false, false, false), cp::Change::None);
}

TEST(CapturePointer, HidesWhenDisarmedOrTheToolbarGoes) {
    EXPECT_EQ(cp::next(true, false, true), cp::Change::Hide);
    EXPECT_EQ(cp::next(true, true, false), cp::Change::Hide); // the shell quit with the camera armed
    EXPECT_EQ(cp::next(true, false, false), cp::Change::Hide);
    EXPECT_EQ(cp::next(true, true, true), cp::Change::None);
}

TEST(CapturePointer, NamesTheThemeShapeAndTheToolbarLayer) {
    EXPECT_EQ(cp::kShape, "grassfield-camera");
    EXPECT_EQ(cp::kNamespace, "grassfield-capture");
}
