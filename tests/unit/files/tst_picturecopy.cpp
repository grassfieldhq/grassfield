// Copies of pictures and PDFs made from them (apps/files/src/picturecopy.h): what the child process does, called here in this one, and
// the names. Pictures and files made for the test.
#include "picturecopy.h"

#include <QBuffer>
#include <QColorSpace>
#include <QDir>
#include <QFile>
#include <QImage>
#include <QImageReader>
#include <QImageWriter>
#include <QRegularExpression>
#include <QTemporaryDir>

#include <gtest/gtest.h>

#include <sys/stat.h>

using namespace PictureCopy;

namespace
{
QImage halves(int width, int height)
{
    QImage image(width, height, QImage::Format_RGB32);
    image.fill(Qt::blue);
    for (int y = 0; y < height; ++y)
        for (int x = 0; x < width / 2; ++x)
            image.setPixelColor(x, y, Qt::red);
    return image;
}

class PictureCopies : public ::testing::Test
{
protected:
    QString d(const char *name) const { return m_dir.filePath(QString::fromLatin1(name)); }
    QByteArray made(const QImage &image, Format format)
    {
        QByteArray bytes;
        QBuffer buffer(&bytes);
        EXPECT_TRUE(buffer.open(QIODevice::WriteOnly));
        EXPECT_EQ(write(image, format, &buffer), Trouble::None);
        return bytes;
    }
    QTemporaryDir m_dir;
};
} // namespace

TEST_F(PictureCopies, WhatCanBeCopied)
{
    for (const char *type : {"image/jpeg", "image/png", "image/webp", "image/gif", "image/bmp", "image/tiff"})
        EXPECT_TRUE(reads(QString::fromLatin1(type))) << type;
    // A drawing may name other files; a document is no picture.
    for (const char *type : {"image/svg+xml", "image/svg+xml-compressed", "application/pdf", "text/plain", "video/mp4", ""})
        EXPECT_FALSE(reads(QString::fromLatin1(type))) << type;
}

TEST_F(PictureCopies, TheNameIsTheOriginalsAndNeverOneInUse)
{
    const QStringList there{QStringLiteral("Kribi.jpg"), QStringLiteral("Kribi 2.jpg"), QStringLiteral("a.b.png")};
    const auto exists = [&there](const QString &name) { return there.contains(name); };
    EXPECT_EQ(copyName(QStringLiteral("Kribi.heic"), Format::Png, exists), QStringLiteral("Kribi.png"));
    EXPECT_EQ(copyName(QStringLiteral("Kribi.heic"), Format::Jpeg, exists), QStringLiteral("Kribi 3.jpg"));
    EXPECT_EQ(copyName(QStringLiteral("a.b.png"), Format::Png, exists), QStringLiteral("a.b 2.png"));
    EXPECT_EQ(copyName(QStringLiteral("no extension"), Format::WebP, exists), QStringLiteral("no extension.webp"));
    EXPECT_EQ(copyName(QStringLiteral("Été.JPG"), Format::Pdf, exists), QStringLiteral("Été.pdf"));
}

TEST_F(PictureCopies, NamesOfFormats)
{
    for (const Format format : {Format::Jpeg, Format::Png, Format::WebP, Format::Pdf})
        EXPECT_EQ(formatNamed(nameOf(format)), format);
    EXPECT_EQ(formatNamed(QStringLiteral("exe")), Format::Jpeg);
}

TEST_F(PictureCopies, ReadUprightAndNoLongerThanAsked)
{
    ASSERT_TRUE(halves(400, 200).save(d("a.png")));
    Trouble trouble = Trouble::None;
    EXPECT_EQ(read(d("a.png"), 0, &trouble).size(), QSize(400, 200));
    EXPECT_EQ(read(d("a.png"), 100, &trouble).size(), QSize(100, 50));
    EXPECT_EQ(read(d("a.png"), 5000, &trouble).size(), QSize(400, 200)) << "never larger than the original";
    EXPECT_EQ(trouble, Trouble::None);
    // A very thin picture keeps one pixel of width.
    ASSERT_TRUE(halves(4000, 2).save(d("thin.png")));
    EXPECT_EQ(read(d("thin.png"), 100, &trouble).size(), QSize(100, 1));

    // A photo held on its side: the copy is upright, whatever reads it.
    QImageWriter writer(d("side.jpg"), "jpeg");
    writer.setTransformation(QImageIOHandler::TransformationRotate90);
    ASSERT_TRUE(writer.write(halves(400, 200)));
    const QImage side = read(d("side.jpg"), 100, &trouble);
    EXPECT_EQ(side.size(), QSize(50, 100));
    EXPECT_GT(side.pixelColor(25, 10).red(), 200) << "what was at the left is at the top";
    EXPECT_GT(side.pixelColor(25, 90).blue(), 200);
}

TEST_F(PictureCopies, WhatIsNoPictureIsSaid)
{
    Trouble trouble = Trouble::None;
    EXPECT_TRUE(read(d("gone.png"), 0, &trouble).isNull());
    EXPECT_EQ(trouble, Trouble::Unreadable);
    // A pipe named like a picture: nothing waits for it.
    ASSERT_EQ(::mkfifo(QFile::encodeName(d("pipe.png")).constData(), 0600), 0);
    EXPECT_TRUE(read(d("pipe.png"), 0, &trouble).isNull());
    EXPECT_EQ(trouble, Trouble::Unreadable);
    EXPECT_TRUE(read(m_dir.path(), 0, &trouble).isNull());
    // A drawing named like a picture, that would show another file.
    QFile drawing(d("drawing.png"));
    ASSERT_TRUE(drawing.open(QIODevice::WriteOnly));
    drawing.write("<?xml version=\"1.0\"?><svg xmlns=\"http://www.w3.org/2000/svg\" width=\"9\" height=\"9\"><rect width=\"9\" height=\"9\"/></svg>");
    drawing.close();
    EXPECT_TRUE(read(d("drawing.png"), 0, &trouble).isNull());
    EXPECT_EQ(trouble, Trouble::Unreadable);
    // Cut short.
    ASSERT_TRUE(halves(400, 200).save(d("whole.png")));
    QFile whole(d("whole.png"));
    ASSERT_TRUE(whole.open(QIODevice::ReadWrite));
    ASSERT_TRUE(whole.resize(60));
    whole.close();
    EXPECT_TRUE(read(d("whole.png"), 0, &trouble).isNull());
    EXPECT_EQ(trouble, Trouble::Unreadable);
}

TEST_F(PictureCopies, EveryFormatIsWrittenAsItsNameSays)
{
    for (const Format format : {Format::Jpeg, Format::Png, Format::WebP}) {
        QByteArray bytes = made(halves(60, 40), format);
        QBuffer buffer(&bytes);
        QImageReader reader(&buffer);
        EXPECT_EQ(reader.format(), nameOf(format).toLatin1());
        EXPECT_EQ(reader.read().size(), QSize(60, 40));
    }
}

TEST_F(PictureCopies, EightBitsForEachColour)
{
    QImage deep(20, 20, QImage::Format_RGBA64);
    deep.fill(QColor::fromRgba64(0xffff, 0x8000, 0, 0x8000));
    const QImage copy = QImage::fromData(made(deep, Format::Png));
    EXPECT_EQ(copy.depth(), 32);
    EXPECT_NEAR(copy.pixelColor(5, 5).green(), 0x80, 1);
    EXPECT_EQ(copy.pixelColor(5, 5).alpha(), 0x80);
    QImage grey(20, 20, QImage::Format_Grayscale16);
    grey.fill(Qt::gray);
    EXPECT_EQ(QImage::fromData(made(grey, Format::Png)).depth(), 8);
}

TEST_F(PictureCopies, TransparencyIsKeptOrWhite)
{
    QImage clear(20, 20, QImage::Format_ARGB32);
    clear.fill(Qt::transparent);
    EXPECT_EQ(QImage::fromData(made(clear, Format::Png)).pixelColor(5, 5).alpha(), 0);
    EXPECT_EQ(QImage::fromData(made(clear, Format::WebP)).pixelColor(5, 5).alpha(), 0);
    EXPECT_GT(QImage::fromData(made(clear, Format::Jpeg)).pixelColor(5, 5).lightness(), 250);
}

// Where and when a photo was taken stays with the original: a copy is often made to be sent.
TEST_F(PictureCopies, TheTextsOfTheFileAreNotCarried)
{
    QImage image = halves(60, 40);
    image.setText(QStringLiteral("Comment"), QStringLiteral("at home, 4.05 N"));
    ASSERT_TRUE(image.save(d("said.png")));
    QFile said(d("said.png"));
    ASSERT_TRUE(said.open(QIODevice::ReadOnly));
    ASSERT_TRUE(said.readAll().contains("4.05 N"));
    Trouble trouble = Trouble::None;
    const QImage read = PictureCopy::read(d("said.png"), 0, &trouble);
    EXPECT_TRUE(read.textKeys().isEmpty());
    EXPECT_EQ(read.convertToFormat(QImage::Format_RGB32), halves(60, 40));
    for (const Format format : {Format::Jpeg, Format::Png, Format::WebP})
        EXPECT_FALSE(made(read, format).contains("4.05 N")) << nameOf(format).toStdString();
}

// A phone's photo has more colours than most screens show: the copy says which, and shows them right.
TEST_F(PictureCopies, TheColoursAreTheOriginals)
{
    QImage wide = halves(60, 40);
    wide.setColorSpace(QColorSpace(QColorSpace::DisplayP3));
    const QColor meant = wide.convertedToColorSpace(QColorSpace(QColorSpace::SRgb)).pixelColor(50, 20);
    for (const Format format : {Format::Jpeg, Format::Png, Format::WebP}) {
        const QImage copy = QImage::fromData(made(wide, format));
        ASSERT_TRUE(copy.colorSpace().isValid()) << nameOf(format).toStdString();
        const QColor shown = copy.convertedToColorSpace(QColorSpace(QColorSpace::SRgb)).pixelColor(50, 20);
        EXPECT_NEAR(shown.red(), meant.red(), 4) << nameOf(format).toStdString();
        EXPECT_NEAR(shown.green(), meant.green(), 4) << nameOf(format).toStdString();
        EXPECT_NEAR(shown.blue(), meant.blue(), 4) << nameOf(format).toStdString();
    }
}

TEST_F(PictureCopies, AFullDiskIsSaid)
{
    for (const Format format : {Format::Jpeg, Format::Png, Format::WebP}) {
        QFile full(QStringLiteral("/dev/full"));
        ASSERT_TRUE(full.open(QIODevice::WriteOnly));
        EXPECT_EQ(write(halves(600, 400), format, &full), Trouble::Full) << nameOf(format).toStdString();
    }
    ASSERT_TRUE(halves(600, 400).save(d("a.png")));
    QFile full(QStringLiteral("/dev/full"));
    ASSERT_TRUE(full.open(QIODevice::WriteOnly));
    EXPECT_EQ(writePdf({d("a.png")}, QStringLiteral("a"), &full, [](int) {}), Trouble::Full);
}

TEST_F(PictureCopies, APageForEachPictureInItsShape)
{
    ASSERT_TRUE(halves(400, 200).save(d("wide.png")));
    ASSERT_TRUE(halves(300, 600).save(d("tall.png")));
    QByteArray bytes;
    QBuffer out(&bytes);
    ASSERT_TRUE(out.open(QIODevice::WriteOnly));
    QList<int> told;
    ASSERT_EQ(writePdf({d("wide.png"), d("tall.png"), d("wide.png")}, QStringLiteral("Trip"), &out, [&told](int done) { told.append(done); }), Trouble::None);
    EXPECT_EQ(told, (QList<int>{1, 2, 3}));
    EXPECT_TRUE(bytes.startsWith("%PDF-"));
    static const QRegularExpression box(QStringLiteral("/MediaBox \\[0 0 ([0-9.]+) ([0-9.]+)\\]"));
    QList<QSize> pages;
    auto found = box.globalMatch(QString::fromLatin1(bytes));
    while (found.hasNext()) {
        const auto one = found.next();
        pages.append(QSizeF(one.captured(1).toDouble(), one.captured(2).toDouble()).toSize());
    }
    // 297 mm are 842 points: a wide page, a tall one, a wide one.
    EXPECT_EQ(pages, (QList<QSize>{{842, 421}, {421, 842}, {842, 421}}));

    // One of them can't be read: no PDF that silently lacks a page.
    told.clear();
    QByteArray none;
    QBuffer lost(&none);
    ASSERT_TRUE(lost.open(QIODevice::WriteOnly));
    EXPECT_EQ(writePdf({d("wide.png"), d("gone.png"), d("tall.png")}, QStringLiteral("Trip"), &lost, [&told](int done) { told.append(done); }), Trouble::Unreadable);
    EXPECT_EQ(told, QList<int>{1});
}
