#include "picturecopy.h"

#include "filelogic.h"

#include <QBuffer>
#include <QColorSpace>
#include <QFile>
#include <QGuiApplication>
#include <QImageReader>
#include <QImageWriter>
#include <QPageLayout>
#include <QPageSize>
#include <QPainter>
#include <QPdfWriter>
#include <QSet>

#include <algorithm>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace PictureCopy
{
namespace
{
constexpr const char *kChild = "--make-picture";
constexpr int kFirstPicture = 6;

// What a drawing or a document says it is, whatever its name.
bool refused(const QByteArray &format)
{
    return format.startsWith("svg") || format == "pdf";
}

Trouble troubleOf(const QFileDevice *file)
{
    return file && file->error() == QFileDevice::ResourceError ? Trouble::Full : Trouble::Unwritable;
}

// The pixels alone: a file's texts (a comment, an Exif block kept as text) are not carried into a copy that may be sent to someone.
QImage bare(const QImage &image)
{
    if (image.textKeys().isEmpty())
        return image;
    QImage out(image.constBits(), image.width(), image.height(), image.bytesPerLine(), image.format());
    out = out.copy();
    out.setColorTable(image.colorTable());
    out.setColorSpace(image.colorSpace());
    out.setDotsPerMeterX(image.dotsPerMeterX());
    out.setDotsPerMeterY(image.dotsPerMeterY());
    return out;
}

// Colours any reader shows right: a print's inks (CMYK) become screen colours. `always`: whatever the picture's own space is.
QImage forScreens(QImage image, bool always)
{
    const bool inks = image.pixelFormat().colorModel() == QPixelFormat::CMYK;
    if (!inks && !always)
        return image;
    const QColorSpace screen(QColorSpace::SRgb);
    if (image.colorSpace().isValid() && image.colorSpace() != screen)
        image.convertToColorSpace(screen, image.hasAlphaChannel() ? QImage::Format_ARGB32 : QImage::Format_RGB32);
    else if (inks)
        image = image.convertToFormat(QImage::Format_RGB32);
    return image;
}
// Eight bits for each colour, as JPEG and WebP have: a PNG of a phone's ten bits would weigh twice as much for nothing seen.
QImage inEightBits(const QImage &image)
{
    if (image.pixelFormat().redSize() <= 8)
        return image;
    return image.convertToFormat(image.format() == QImage::Format_Grayscale16 ? QImage::Format_Grayscale8 : image.hasAlphaChannel() ? QImage::Format_ARGB32 : QImage::Format_RGB32);
}
} // namespace

Format formatNamed(const QString &name)
{
    return name == QLatin1String("png") ? Format::Png : name == QLatin1String("webp") ? Format::WebP : name == QLatin1String("pdf") ? Format::Pdf : Format::Jpeg;
}

QString nameOf(Format format)
{
    switch (format) {
    case Format::Png:
        return QStringLiteral("png");
    case Format::WebP:
        return QStringLiteral("webp");
    case Format::Pdf:
        return QStringLiteral("pdf");
    case Format::Jpeg:
        break;
    }
    return QStringLiteral("jpeg");
}

bool reads(const QString &mimeType)
{
    static const QSet<QString> types = [] {
        QSet<QString> out;
        const auto supported = QImageReader::supportedMimeTypes();
        for (const QByteArray &type : supported) {
            if (type.startsWith("image/") && !type.startsWith("image/svg"))
                out.insert(QString::fromLatin1(type));
        }
        return out;
    }();
    return types.contains(mimeType);
}

QString copyName(const QString &original, Format format, const std::function<bool(const QString &)> &exists)
{
    const QString stem = original.left(FileLogic::baseNameLength(original, false));
    const QString extension = QLatin1Char('.') + (format == Format::Jpeg ? QStringLiteral("jpg") : nameOf(format));
    for (int n = 1;; ++n) {
        const QString candidate = (n == 1 ? stem : stem + QLatin1Char(' ') + QString::number(n)) + extension;
        if (!exists(candidate))
            return candidate;
    }
}

QImage read(const QString &path, int longest, Trouble *trouble)
{
    *trouble = Trouble::Unreadable;
    // A pipe or a device named like a picture is never waited for.
    const int fd = ::open(QFile::encodeName(path).constData(), O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOCTTY);
    struct stat st = {};
    QFile file;
    if (fd < 0)
        return {};
    if (::fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || !file.open(fd, QIODevice::ReadOnly, QFileDevice::AutoCloseHandle)) {
        ::close(fd);
        return {};
    }
    QImageReader reader(&file);
    reader.setAutoTransform(true);
    reader.setAllocationLimit(kAllocationMb);
    if (refused(reader.format()))
        return {};
    const QSize size = reader.size();
    const auto fits = [longest](const QSize &of) { return of.scaled(longest, longest, Qt::KeepAspectRatio).expandedTo(QSize(1, 1)); };
    if (longest > 0 && std::max(size.width(), size.height()) > longest)
        reader.setScaledSize(fits(size));
    QImage image = reader.read();
    if (image.isNull()) {
        if (qint64(size.width()) * size.height() * 4 > qint64(kAllocationMb) * 1024 * 1024)
            *trouble = Trouble::TooLarge;
        return {};
    }
    // A kind that does not tell its size before it is read.
    if (longest > 0 && std::max(image.width(), image.height()) > longest)
        image = image.scaled(fits(image.size()), Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    *trouble = Trouble::None;
    return bare(image);
}

Trouble write(QImage image, Format format, QIODevice *out)
{
    image = inEightBits(forScreens(image, false));
    if (format == Format::Jpeg && image.hasAlphaChannel()) {
        // JPEG has no transparency: what shows through is white, like the paper the copy would be printed on.
        QImage flat(image.size(), QImage::Format_RGB32);
        flat.fill(Qt::white); // literal-ok: a colour of the picture, not of the interface
        flat.setColorSpace(image.colorSpace());
        QPainter painter(&flat);
        painter.setCompositionMode(QPainter::CompositionMode_SourceOver);
        painter.drawImage(0, 0, image);
        painter.end();
        image = flat;
    }
    QImageWriter writer(out, nameOf(format).toLatin1());
    writer.setQuality(format == Format::Png ? kPngEffort : kQuality);
    const bool written = writer.write(image);
    auto *file = qobject_cast<QFileDevice *>(out);
    if ((file && !file->flush()) || !written)
        return troubleOf(file);
    return Trouble::None;
}

Trouble writePdf(const QStringList &pictures, const QString &title, QIODevice *out, const std::function<void(int)> &each)
{
    QPdfWriter writer(out);
    writer.setTitle(title);
    writer.setCreator(QStringLiteral("Grassfield"));
    QPainter painter;
    int done = 0;
    for (const QString &path : pictures) {
        Trouble trouble = Trouble::None;
        const QImage image = forScreens(read(path, 0, &trouble), true);
        if (trouble != Trouble::None)
            return trouble;
        const QSizeF page = QSizeF(image.size()).scaled(kPageMm, kPageMm, Qt::KeepAspectRatio);
        const bool wide = page.width() > page.height();
        // QPageSize is a sheet held upright; a wide picture turns it.
        writer.setPageLayout(QPageLayout(QPageSize(wide ? page.transposed() : page, QPageSize::Millimeter, QString(), QPageSize::ExactMatch),
                                         wide ? QPageLayout::Landscape : QPageLayout::Portrait, QMarginsF(0, 0, 0, 0)));
        if (done == 0 ? !painter.begin(&writer) : !writer.newPage())
            return troubleOf(qobject_cast<QFileDevice *>(out));
        painter.drawImage(QRect(0, 0, writer.width(), writer.height()), image);
        each(++done);
    }
    const bool ended = painter.end();
    auto *file = qobject_cast<QFileDevice *>(out);
    if (!ended || (file && (!file->flush() || file->error() != QFileDevice::NoError)))
        return troubleOf(file);
    return Trouble::None;
}

QStringList arguments(const Order &order, int out, const QString &title, const QStringList &pictures)
{
    return QStringList{QString::fromLatin1(kChild), nameOf(order.format), QString::number(order.longest), QString::number(out), title} + pictures;
}

bool isChildInvocation(int argc, char **argv)
{
    return argc > kFirstPicture && std::strcmp(argv[1], kChild) == 0;
}

int childMain(int argc, char **argv)
{
    // The words of the command before Qt takes its own out of them.
    QStringList words;
    for (int i = 0; i < argc; ++i)
        words.append(QFile::decodeName(argv[i]));
    int one = 1;
    QGuiApplication app(one, argv); // no window: the parent set QT_QPA_PLATFORM=offscreen
    const Order order{formatNamed(words.at(2)), std::max(0, words.at(3).toInt())};
    const QStringList pictures = words.mid(kFirstPicture);
    QFile out;
    if (!out.open(words.at(4).toInt(), QIODevice::WriteOnly, QFileDevice::AutoCloseHandle))
        return 2;
    const auto each = [](int done) {
        std::printf("%d\n", done);
        std::fflush(stdout);
    };
    Trouble trouble = Trouble::None;
    if (order.format == Format::Pdf) {
        trouble = writePdf(pictures, words.at(5), &out, each);
    } else {
        const QImage image = read(pictures.constFirst(), order.longest, &trouble);
        if (trouble == Trouble::None)
            trouble = write(image, order.format, &out);
        if (trouble == Trouble::None)
            each(1);
    }
    if (trouble == Trouble::None)
        return 0;
    std::printf("trouble %d\n", int(trouble));
    std::fflush(stdout);
    return 1;
}
} // namespace PictureCopy
