// One weight per role whatever the script (docs/design-system.md section 5; the audit of 2026-12-24, A12-03): apps/textrender.h keeps
// FreeType from darkening the stems of CFF fonts, which wrote the ideograms of Noto Sans CJK bold beside a regular Inter at 13 px.
// Skipped where no CJK font in the CFF format is installed.
#include "textrender.h"

#include <QFont>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QImage>
#include <QPainter>

#include <gtest/gtest.h>

#include <thread>

namespace
{
// How much ink these ideograms take, in whole black pixels per pixel of the font's size.
double ink(int size)
{
    QImage image(size * 12, size * 3, QImage::Format_Grayscale8);
    image.fill(255);
    QPainter painter(&image);
    QFont font(QStringLiteral("Noto Sans CJK SC"));
    font.setPixelSize(size);
    painter.setFont(font);
    painter.drawText(size, size * 2, QString::fromUtf8("北京旅行计划"));
    painter.end();
    double sum = 0;
    for (int y = 0; y < image.height(); ++y) {
        for (int x = 0; x < image.width(); ++x)
            sum += 255 - image.constScanLine(y)[x];
    }
    return sum / 255 / (size * size);
}
} // namespace

TEST(TextRender, IdeogramsKeepTheirWeightAtTextSizes)
{
    if (!qGuiApp || !QFontDatabase::families().contains(QStringLiteral("Noto Sans CJK SC")))
        GTEST_SKIP() << "no application, or Noto Sans CJK is not installed";
    ASSERT_TRUE(grassfield::apps::keepStemsEven()) << "Qt exports qt_getFreetype no more: the ideograms are bold again at text sizes";
    // The same outlines at 13 px as at 52, where nothing is ever darkened: as much ink for their size (it was a third more).
    EXPECT_LT(ink(13) / ink(52), 1.1);
    // Each thread has its own FreeType: a window's text is made in the thread that draws the window (EvenStemsInWindows).
    double before = 0, after = 0;
    std::thread([&] { before = ink(13) / ink(52); }).join();
    std::thread([&] {
        grassfield::apps::keepStemsEven();
        after = ink(13) / ink(52);
    }).join();
    EXPECT_GT(before, 1.2) << "a thread that did not ask has no darkened stems any more: is all this still needed?";
    EXPECT_LT(after, 1.1);
}
