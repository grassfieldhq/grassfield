// Convert Images… (apps/files/src/imageconvert.h): what the converter child does with one picture, on bytes and through the real
// child (this binary answers "--convert-image" itself). Every picture is made here. The child is bounded: a program that never
// ends is stopped at its deadline, or when the user stops it.
#include "imageconvert.h"
#include "imagerotate.h"

#include <gtest/gtest.h>

#include <QBuffer>
#include <QColorSpace>
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QFile>
#include <QImageReader>
#include <QImageWriter>
#include <QTemporaryFile>

#include <unistd.h>

using namespace ImageConvert;

namespace
{
const int convertChildHook = [] {
    QFile cmdline(QStringLiteral("/proc/self/cmdline"));
    if (!cmdline.open(QIODevice::ReadOnly))
        return 0;
    QList<QByteArray> parts = cmdline.readAll().split('\0');
    if (!parts.isEmpty() && parts.last().isEmpty())
        parts.removeLast();
    std::vector<char *> argv;
    for (QByteArray &a : parts)
        argv.push_back(a.data());
    argv.push_back(nullptr);
    if (!isConvertChildInvocation(int(parts.size()), argv.data()))
        return 0;
    ::_exit(convertChildMain(int(parts.size()), argv.data()));
}();

// 40 by 20, its left half red and its right half blue.
QImage halves(QImage::Format format = QImage::Format_RGB32)
{
    QImage image(40, 20, format);
    image.fill(Qt::red);
    for (int y = 0; y < 20; ++y) {
        for (int x = 20; x < 40; ++x)
            image.setPixelColor(x, y, Qt::blue);
    }
    return image;
}

QByteArray encoded(const QImage &image, const char *format, int quality = -1)
{
    QByteArray bytes;
    QBuffer buffer(&bytes);
    buffer.open(QIODevice::WriteOnly);
    QImageWriter writer(&buffer, format);
    writer.setQuality(quality);
    EXPECT_TRUE(writer.write(image)) << format;
    return bytes;
}

QImage decoded(const QByteArray &bytes, const char *format)
{
    QByteArray copy = bytes;
    QBuffer buffer(&copy);
    buffer.open(QIODevice::ReadOnly);
    QImageReader reader(&buffer, format);
    reader.setAutoTransform(false);
    return reader.read();
}

// A little-endian TIFF block: the maker "GRASSCAM", the orientation, and a GPS pointer to a block with a latitude reference "N".
QByteArray cameraBlock(int orientation)
{
    QByteArray t;
    const auto u16 = [&t](int v) { t += char(v & 0xFF); t += char(v >> 8); };
    const auto u32 = [&t](quint32 v) { for (int i = 0; i < 4; ++i) t += char(v >> (8 * i)); };
    t += "II";
    u16(42);
    u32(8);
    u16(3); // IFD0 at 8: three entries, the next pointer at 46, then "GRASSCAM\0" at 50 and the GPS block at 60
    u16(0x010F); u16(2); u32(9); u32(50);
    u16(0x0112); u16(3); u32(1); u16(orientation); u16(0);
    u16(0x8825); u16(4); u32(1); u32(60);
    u32(0);
    t += QByteArray("GRASSCAM\0\0", 10);
    u16(1);
    u16(1); u16(2); u32(2); t += QByteArray("N\0\0\0", 4);
    u32(0);
    return t;
}

QByteArray photo(int orientation)
{
    QByteArray jpeg = encoded(halves(), "jpeg", 95);
    EXPECT_TRUE(writeExif(jpeg, Format::Jpeg, cameraBlock(orientation), false));
    // writeExif stands the picture upright; the photo of a camera held on its side is what these tests need.
    const ImageRotate::JpegOrientation at = ImageRotate::findOrientation(jpeg);
    EXPECT_GE(at.offset, 0);
    jpeg[at.offset] = char(orientation);
    return jpeg;
}

bool near(const QColor &a, const QColor &b)
{
    return qAbs(a.red() - b.red()) < 40 && qAbs(a.green() - b.green()) < 40 && qAbs(a.blue() - b.blue()) < 40;
}
} // namespace

TEST(ImageConvert, SizesAreNeverLarger)
{
    Options o;
    EXPECT_EQ(targetSize({4000, 3000}, o), QSize(4000, 3000));
    o.resize = Resize::Percent;
    o.amount = 50;
    EXPECT_EQ(targetSize({4000, 3000}, o), QSize(2000, 1500));
    EXPECT_EQ(targetSize({1, 3}, o), QSize(1, 2)) << "at least a pixel";
    o.amount = 300;
    EXPECT_EQ(targetSize({40, 30}, o), QSize(40, 30));
    o.resize = Resize::LongestSide;
    o.amount = 1000;
    EXPECT_EQ(targetSize({4000, 3000}, o), QSize(1000, 750));
    EXPECT_EQ(targetSize({3000, 4000}, o), QSize(750, 1000));
    EXPECT_EQ(targetSize({640, 480}, o), QSize(640, 480));
    EXPECT_EQ(targetSize({20000, 3}, o), QSize(1000, 1));
}

TEST(ImageConvert, WhatCanBeConverted)
{
    for (const char *type : {"image/jpeg", "image/png", "image/webp", "image/gif", "image/tiff", "image/bmp"})
        EXPECT_TRUE(convertible(type)) << type;
    for (const char *type : {"image/svg+xml", "image/heif", "application/pdf", "text/plain", ""})
        EXPECT_FALSE(convertible(type)) << type;
    QByteArray out;
    EXPECT_EQ(convert("%PDF-1.4 not a picture", {}, &out), Result::Unreadable) << "the content decides, not the name";
    EXPECT_EQ(convert(encoded(halves(), "png").left(60), {}, &out), Result::Unreadable) << "cut short";
    EXPECT_EQ(convert({}, {}, &out), Result::Unreadable);
}

TEST(ImageConvert, EveryFormatFromEveryFormat)
{
    const QImage image = halves();
    for (const char *from : {"png", "jpeg", "webp", "bmp", "tiff"}) {
        const QByteArray source = encoded(image, from, 95);
        for (const Format to : {Format::Png, Format::Jpeg, Format::WebP}) {
            Options o;
            o.format = to;
            o.resize = Resize::Percent;
            o.amount = 50;
            o.quality = 95;
            QByteArray out;
            ASSERT_EQ(convert(source, o, &out), Result::Ok) << from << " to " << int(to);
            const QImage back = decoded(out, to == Format::Png ? "png" : to == Format::Jpeg ? "jpeg" : "webp");
            ASSERT_EQ(back.size(), QSize(20, 10)) << from << " to " << int(to);
            EXPECT_TRUE(near(back.pixelColor(3, 5), Qt::red));
            EXPECT_TRUE(near(back.pixelColor(16, 5), Qt::blue));
        }
    }
}

TEST(ImageConvert, TransparencyIsKeptWhereItCanBeAndWhiteElsewhere)
{
    QImage image(20, 20, QImage::Format_ARGB32);
    image.fill(Qt::transparent);
    const QByteArray source = encoded(image, "png");
    Options o;
    QByteArray out;
    o.format = Format::WebP;
    ASSERT_EQ(convert(source, o, &out), Result::Ok);
    EXPECT_EQ(decoded(out, "webp").pixelColor(10, 10).alpha(), 0);
    o.format = Format::Jpeg;
    ASSERT_EQ(convert(source, o, &out), Result::Ok);
    EXPECT_TRUE(near(decoded(out, "jpeg").pixelColor(10, 10), Qt::white));
}

// R-6.14.6: the location and camera details are removed, wherever they are; the picture stands as it was seen, and its colours
// keep their profile.
TEST(ImageConvert, DetailsAreRemoved)
{
    const QByteArray source = photo(6); // a camera held upright: shown a quarter turn clockwise
    ASSERT_TRUE(source.contains("GRASSCAM"));
    for (const Format to : {Format::Png, Format::Jpeg, Format::WebP}) {
        Options o;
        o.format = to;
        o.quality = 95;
        QByteArray out;
        ASSERT_EQ(convert(source, o, &out), Result::Ok);
        EXPECT_FALSE(out.contains("GRASSCAM"));
        EXPECT_TRUE(exifBlock(out).isEmpty());
        const QImage back = decoded(out, to == Format::Png ? "png" : to == Format::Jpeg ? "jpeg" : "webp");
        ASSERT_EQ(back.size(), QSize(20, 40)) << "upright";
        EXPECT_TRUE(near(back.pixelColor(10, 5), Qt::red)) << "the left half is on top";
        EXPECT_TRUE(near(back.pixelColor(10, 35), Qt::blue));
    }
    // A PNG's texts (some programs put the whole EXIF block there).
    QImage told = halves();
    told.setText(QStringLiteral("Comment"), QStringLiteral("taken at 48.85 N 2.35 E"));
    told.setColorSpace(QColorSpace(QColorSpace::DisplayP3));
    const QByteArray png = encoded(told, "png");
    ASSERT_FALSE(decoded(png, "png").text(QStringLiteral("Comment")).isEmpty());
    Options o;
    o.format = Format::Png;
    QByteArray out;
    ASSERT_EQ(convert(png, o, &out), Result::Ok);
    const QImage back = decoded(out, "png");
    EXPECT_TRUE(back.textKeys().isEmpty()) << back.textKeys().join(QLatin1Char(' ')).toStdString();
    EXPECT_EQ(back.colorSpace().primaries(), QColorSpace::Primaries::DciP3D65);
    EXPECT_EQ(back.pixelColor(3, 3), halves().pixelColor(3, 3));
}

TEST(ImageConvert, DetailsAreKeptWhenAsked)
{
    const QByteArray source = photo(6);
    QByteArray upright = cameraBlock(1);
    for (const Format to : {Format::Png, Format::Jpeg, Format::WebP}) {
        Options o;
        o.format = to;
        o.keepDetails = true;
        QByteArray out;
        ASSERT_EQ(convert(source, o, &out), Result::Ok);
        EXPECT_EQ(exifBlock(out), upright) << "every detail, the orientation set to upright (" << int(to) << ")";
        const char *format = to == Format::Png ? "png" : to == Format::Jpeg ? "jpeg" : "webp";
        const QImage back = decoded(out, format);
        EXPECT_EQ(back.size(), QSize(20, 40)) << format << " still reads, and nothing turns it twice";
        EXPECT_TRUE(near(back.pixelColor(10, 5), Qt::red));
        // And from that format on.
        QByteArray again;
        ASSERT_EQ(convert(out, o, &again), Result::Ok);
        EXPECT_EQ(exifBlock(again), upright);
    }
    // The transparency of a WebP is said in its extended header.
    QImage clear(20, 20, QImage::Format_ARGB32);
    clear.fill(Qt::transparent);
    QByteArray png = encoded(clear, "png");
    ASSERT_TRUE(writeExif(png, Format::Png, upright, true));
    Options o;
    o.format = Format::WebP;
    o.keepDetails = true;
    QByteArray out;
    ASSERT_EQ(convert(png, o, &out), Result::Ok);
    EXPECT_EQ(exifBlock(out), upright);
    EXPECT_EQ(decoded(out, "webp").pixelColor(10, 10).alpha(), 0);
}

// Lengths that lie are followed nowhere.
TEST(ImageConvert, BrokenDetailsAreNoDetails)
{
    QByteArray jpeg = photo(1);
    const qsizetype at = jpeg.indexOf("Exif");
    ASSERT_GT(at, 0);
    QByteArray lying = jpeg;
    lying[at - 2] = char(0xFF);
    lying[at - 1] = char(0xFF);
    EXPECT_TRUE(exifBlock(lying).isEmpty());
    EXPECT_TRUE(exifBlock(jpeg.left(at + 3)).isEmpty());
    EXPECT_TRUE(exifBlock(QByteArray("\x89PNG\r\n\x1A\n\xFF\xFF\xFF\xFF" "eXIf0000", 20)).isEmpty());
    EXPECT_TRUE(exifBlock(QByteArray("RIFF\0\0\0\0WEBPEXIF\xFF\xFF\xFF\xFF", 20)).isEmpty());
    QByteArray picture = encoded(halves(), "jpeg");
    const QByteArray before = picture;
    EXPECT_FALSE(writeExif(picture, Format::Jpeg, "not a TIFF block", false));
    EXPECT_FALSE(writeExif(picture, Format::Jpeg, cameraBlock(1) + QByteArray(70000, '\0'), false)) << "too long for a JPEG segment";
    EXPECT_EQ(picture, before);
}

class ImageConvertChild : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(m_in.open());
        ASSERT_TRUE(m_out.open());
    }
    void TearDown() override { setChildForTests({}, 0); }
    void give(const QByteArray &bytes)
    {
        m_in.write(bytes);
        m_in.flush();
        ::lseek(m_in.handle(), 0, SEEK_SET);
    }
    QByteArray made()
    {
        QFile f(m_out.fileName());
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    }
    QTemporaryFile m_in;
    QTemporaryFile m_out;
};

TEST_F(ImageConvertChild, ConvertsInAProcessOfItsOwn)
{
    give(photo(1));
    Options o;
    o.format = Format::Png;
    o.resize = Resize::LongestSide;
    o.amount = 10;
    ASSERT_EQ(run(m_in.handle(), m_out.handle(), o), Result::Ok);
    EXPECT_EQ(decoded(made(), "png").size(), QSize(10, 5));
    give("not a picture");
    m_in.resize(13);
    ASSERT_EQ(run(m_in.handle(), m_out.handle(), o), Result::Unreadable);
}

// A small file can hold a huge picture: 225 megapixels are refused by their size, before a pixel is made.
TEST_F(ImageConvertChild, TooManyPixelsAreRefused)
{
    QImage image(15000, 15000, QImage::Format_Mono);
    image.fill(1);
    const QByteArray png = encoded(image, "png");
    ASSERT_LT(png.size(), 1024 * 1024);
    give(png);
    EXPECT_EQ(run(m_in.handle(), m_out.handle(), {}), Result::TooLarge);
}

TEST_F(ImageConvertChild, AChildThatNeverEndsIsStopped)
{
    setChildForTests({QStringLiteral("/bin/sh"), QStringLiteral("-c"), QStringLiteral("sleep 30")}, 300);
    QElapsedTimer clock;
    clock.start();
    EXPECT_EQ(run(m_in.handle(), m_out.handle(), {}), Result::Failed) << "at its deadline";
    EXPECT_LT(clock.elapsed(), 5000);
    setChildForTests({QStringLiteral("/bin/sh"), QStringLiteral("-c"), QStringLiteral("sleep 30")}, 60000);
    clock.restart();
    EXPECT_EQ(run(m_in.handle(), m_out.handle(), {}, [&clock] { return clock.elapsed() > 200; }), Result::Stopped) << "when the user stops it";
    EXPECT_LT(clock.elapsed(), 5000);
    setChildForTests({QStringLiteral("/bin/sh"), QStringLiteral("-c"), QStringLiteral("kill -SEGV $$")}, 5000);
    EXPECT_EQ(run(m_in.handle(), m_out.handle(), {}), Result::Failed) << "a decoder's crash is its own";
}
