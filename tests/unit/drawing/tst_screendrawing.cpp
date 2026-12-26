// The drawing of Draw on Screen (ui/drawing/screendrawing.h, ADR-0079 section 5): the editor's tools behind four names, one undo
// step a shape, and nothing left after clear(). The tools themselves are tested with the editor (tests/unit/screenshot).
#include "screendrawing.h"

#include <QGuiApplication>
#include <QSignalSpy>

#include <gtest/gtest.h>

namespace {

class DrawingTest : public ::testing::Test
{
protected:
    DrawingTest() { drawing.setColor(QColor(QStringLiteral("#ff0000"))); }

    void drag(QPointF from, QPointF to, bool constrain = false)
    {
        drawing.press(from.x(), from.y());
        drawing.move((from.x() + to.x()) / 2, (from.y() + to.y()) / 2, constrain);
        drawing.release(to.x(), to.y(), constrain);
    }
    QVariant role(int row, int role) { return drawing.layers()->data(drawing.layers()->index(row, 0), role); }

    ScreenDrawing drawing;
};

} // namespace

TEST_F(DrawingTest, OnlyTheFourToolsAreTaken)
{
    EXPECT_EQ(drawing.tool(), "pen");
    for (const QString &tool : ScreenDrawing::tools()) {
        drawing.setTool(tool);
        EXPECT_EQ(drawing.tool(), tool);
    }
    // The editor's others draw or edit a document: a picture's pixels, a text, a selection.
    for (const char *other : {"select", "text", "pixelate", "crop", "eraser", ""}) {
        drawing.setTool(other);
        EXPECT_EQ(drawing.tool(), "highlighter") << other;
    }
}

TEST_F(DrawingTest, EachToolDrawsItsShapeWithTheStyle)
{
    drawing.setStrokeWidth(3);
    drawing.setHighlighterFactor(4);
    drawing.setHighlighterOpacity(0.4);
    const QStringList kinds{"stroke", "arrow", "rect", "stroke"};
    for (const QString &tool : ScreenDrawing::tools()) {
        drawing.setTool(tool);
        drag({100, 100}, {220, 180});
    }
    ASSERT_EQ(drawing.layers()->rowCount(), 4);
    for (int i = 0; i < 4; ++i)
        EXPECT_EQ(role(i, LayerModel::KindRole).toString(), kinds[i]);
    EXPECT_EQ(role(0, LayerModel::StrokeRole).toReal(), 3);
    EXPECT_EQ(role(3, LayerModel::StrokeRole).toReal(), 12) << "the highlighter is wider";
    EXPECT_NEAR(role(3, LayerModel::ColorRole).value<QColor>().alphaF(), 0.4, 0.01) << "and lets what it marks through";
    EXPECT_EQ(role(2, LayerModel::BoxWRole).toReal(), 120);
}

TEST_F(DrawingTest, AStrokeShowsWhileItIsDrawnAndIsOneStep)
{
    drawing.press(10, 10);
    for (int i = 1; i <= 20; ++i)
        drawing.move(10 + i * 5, 10 + (i % 3) * 7, false);
    EXPECT_TRUE(drawing.empty()) << "a move does not wait for a preview";
    QSignalSpy spy(&drawing, &ScreenDrawing::drawingChanged);
    ASSERT_TRUE(spy.wait(1000));
    EXPECT_EQ(drawing.layers()->rowCount(), 1) << "shown a frame later, before the button is let go";
    EXPECT_FALSE(drawing.canUndo());
    drawing.release(120, 10, false);
    EXPECT_TRUE(drawing.canUndo());
    drawing.undo();
    EXPECT_TRUE(drawing.empty());
    EXPECT_FALSE(drawing.canUndo());
}

TEST_F(DrawingTest, AClickAndACancelDrawNothing)
{
    drawing.setTool("rectangle");
    drag({50, 50}, {51, 51});
    EXPECT_TRUE(drawing.empty());
    drawing.press(50, 50);
    drawing.move(150, 150, false);
    EXPECT_FALSE(drawing.empty());
    drawing.setTool("arrow"); // another tool gives the shape up
    EXPECT_TRUE(drawing.empty());
    drawing.release(150, 150, false);
    EXPECT_TRUE(drawing.empty());
    EXPECT_FALSE(drawing.canUndo());
}

TEST_F(DrawingTest, ShiftKeepsARectangleSquare)
{
    drawing.setTool("rectangle");
    drag({0, 0}, {100, 40}, true);
    ASSERT_EQ(drawing.layers()->rowCount(), 1);
    EXPECT_EQ(role(0, LayerModel::BoxWRole).toReal(), role(0, LayerModel::BoxHRole).toReal());
}

TEST_F(DrawingTest, ClearLeavesNothingToBringBack)
{
    drawing.setTool("arrow");
    drag({0, 0}, {100, 40});
    drag({0, 90}, {100, 40});
    drawing.press(5, 5);
    drawing.clear();
    EXPECT_TRUE(drawing.empty());
    EXPECT_FALSE(drawing.canUndo());
    drawing.undo();
    EXPECT_TRUE(drawing.empty());
    drawing.release(50, 50, false);
    EXPECT_TRUE(drawing.empty());
}

TEST_F(DrawingTest, NothingIsDrawnWithoutAColour)
{
    drawing.setColor(QColor());
    drag({0, 0}, {100, 40});
    EXPECT_TRUE(drawing.empty());
}

int main(int argc, char **argv)
{
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QGuiApplication app(argc, argv);
    ::testing::InitGoogleTest(&argc, argv);
    return RUN_ALL_TESTS();
}
