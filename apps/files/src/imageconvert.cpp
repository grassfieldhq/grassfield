#include "imageconvert.h"

#include "imagerotate.h"

#include <QBuffer>
#include <QColorSpace>
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QImageReader>
#include <QImageWriter>
#include <QMutex>
#include <QPainter>
#include <QProcess>
#include <QProcessEnvironment>

#include <array>
#include <cerrno>
#include <csignal>
#include <cstring>
#include <fcntl.h>
#include <sys/prctl.h>
#include <sys/resource.h>
#include <unistd.h>

namespace ImageConvert
{
namespace
{
// (Functions: the tests' child runs before this file's own statics are made.)
const QByteArray &pngMagic()
{
    static const QByteArray magic("\x89PNG\r\n\x1A\n", 8);
    return magic;
}

const QByteArray &exifMark()
{
    static const QByteArray mark("Exif\0\0", 6);
    return mark;
}

quint32 big32(const QByteArray &b, qsizetype at)
{
    const auto u = [&](qsizetype i) { return quint32(quint8(b.at(i))); };
    return u(at) << 24 | u(at + 1) << 16 | u(at + 2) << 8 | u(at + 3);
}

quint32 little32(const QByteArray &b, qsizetype at)
{
    const auto u = [&](qsizetype i) { return quint32(quint8(b.at(i))); };
    return u(at + 3) << 24 | u(at + 2) << 16 | u(at + 1) << 8 | u(at);
}

QByteArray big(quint32 v)
{
    return QByteArray{} + char(v >> 24) + char(v >> 16) + char(v >> 8) + char(v);
}

QByteArray little(quint32 v)
{
    return QByteArray{} + char(v) + char(v >> 8) + char(v >> 16) + char(v >> 24);
}

// A PNG chunk's check value (ISO 3309, the polynomial of the PNG specification).
quint32 crc32(const QByteArray &data)
{
    static const auto table = [] {
        std::array<quint32, 256> t{};
        for (quint32 n = 0; n < 256; ++n) {
            quint32 c = n;
            for (int k = 0; k < 8; ++k)
                c = c & 1 ? 0xEDB88320U ^ (c >> 1) : c >> 1;
            t[n] = c;
        }
        return t;
    }();
    quint32 c = 0xFFFFFFFFU;
    for (const char byte : data)
        c = table[(c ^ quint8(byte)) & 0xFF] ^ (c >> 8);
    return c ^ 0xFFFFFFFFU;
}

// A TIFF block as an EXIF segment of a JPEG, "" when it is none or too long for one.
QByteArray exifSegmentOf(const QByteArray &tiff)
{
    const qsizetype length = 2 + exifMark().size() + tiff.size();
    if (length > 0xFFFF || !(tiff.startsWith(QByteArray("II\x2A\0", 4)) || tiff.startsWith(QByteArray("MM\0\x2A", 4))))
        return {};
    return QByteArray("\xFF\xE1") + char(length >> 8) + char(length & 0xFF) + exifMark() + tiff;
}

// The format of the bytes, "" for any other than Qt's own picture formats.
QByteArray formatOf(const QByteArray &b)
{
    if (b.startsWith("\xFF\xD8\xFF"))
        return "jpeg";
    if (b.startsWith(pngMagic()))
        return "png";
    if (b.size() >= 12 && b.startsWith("RIFF") && b.mid(8, 4) == "WEBP")
        return "webp";
    if (b.startsWith("GIF87a") || b.startsWith("GIF89a"))
        return "gif";
    if (b.startsWith(QByteArray("II\x2A\0", 4)) || b.startsWith(QByteArray("MM\0\x2A", 4)))
        return "tiff";
    if (b.startsWith("BM"))
        return "bmp";
    return {};
}

// The EXIF orientation that Qt's transformation stands for (a picture without an EXIF block of its own: TIFF).
int orientationOf(QImageIOHandler::Transformations t)
{
    switch (QImageIOHandler::Transformation(int(t))) {
    case QImageIOHandler::TransformationNone:
        return 1;
    case QImageIOHandler::TransformationMirror:
        return 2;
    case QImageIOHandler::TransformationRotate180:
        return 3;
    case QImageIOHandler::TransformationFlip:
        return 4;
    case QImageIOHandler::TransformationFlipAndRotate90:
        return 5;
    case QImageIOHandler::TransformationRotate90:
        return 6;
    case QImageIOHandler::TransformationMirrorAndRotate90:
        return 7;
    case QImageIOHandler::TransformationRotate270:
        return 8;
    }
    return 1;
}

// The picture without the texts it came with (a PNG's text chunks, a JPEG's comment: an author, a place, a whole EXIF block in
// hexadecimal), which Qt's writers write back.
QImage withoutTexts(const QImage &image)
{
    if (image.textKeys().isEmpty())
        return image;
    QImage bare = QImage(image.constBits(), image.width(), image.height(), image.bytesPerLine(), image.format());
    bare.setColorTable(image.colorTable());
    bare = bare.copy();
    bare.setColorSpace(image.colorSpace());
    return bare;
}

QMutex g_mutex;
QStringList g_command;
int g_deadlineMs = kDeadlineMs;
} // namespace

bool convertible(const QByteArray &mimeType)
{
    static const QList<QByteArray> types = {"image/jpeg", "image/png", "image/apng", "image/webp", "image/gif", "image/tiff", "image/bmp"};
    return types.contains(mimeType);
}

QString extension(Format format)
{
    switch (format) {
    case Format::Png:
        return QStringLiteral("png");
    case Format::Jpeg:
        return QStringLiteral("jpg");
    case Format::WebP:
        return QStringLiteral("webp");
    }
    return {};
}

QSize targetSize(const QSize &size, const Options &options)
{
    QSize target = size;
    const int longest = qMax(size.width(), size.height());
    if (options.resize == Resize::Percent && options.amount < 100)
        target = QSize(qRound(size.width() * options.amount / 100.0), qRound(size.height() * options.amount / 100.0));
    else if (options.resize == Resize::LongestSide && options.amount < longest)
        target = size.scaled(options.amount, options.amount, Qt::KeepAspectRatio);
    return target.expandedTo(QSize(1, 1));
}

QByteArray exifBlock(const QByteArray &b)
{
    const QByteArray format = formatOf(b);
    if (format == "jpeg") {
        qsizetype at = 2;
        while (at + 4 <= b.size() && quint8(b.at(at)) == 0xFF) {
            const quint8 marker = quint8(b.at(at + 1));
            if (marker == 0xFF) {
                ++at; // fill byte
                continue;
            }
            const qsizetype length = quint8(b.at(at + 2)) << 8 | quint8(b.at(at + 3));
            if (marker == 0xDA || marker == 0xD9 || length < 2 || at + 2 + length > b.size())
                break;
            if (marker == 0xE1 && b.mid(at + 4, exifMark().size()) == exifMark())
                return b.mid(at + 4 + exifMark().size(), length - 2 - exifMark().size());
            at += 2 + length;
        }
    } else if (format == "png") {
        qsizetype at = pngMagic().size();
        while (at + 12 <= b.size()) {
            const qsizetype length = big32(b, at);
            if (at + 12 + length > b.size())
                break;
            if (b.mid(at + 4, 4) == "eXIf")
                return b.mid(at + 8, length);
            at += 12 + length;
        }
    } else if (format == "webp") {
        qsizetype at = 12;
        while (at + 8 <= b.size()) {
            const qsizetype length = little32(b, at + 4);
            if (at + 8 + length > b.size())
                break;
            if (b.mid(at, 4) == "EXIF") {
                const QByteArray block = b.mid(at + 8, length);
                return block.startsWith(exifMark()) ? block.mid(exifMark().size()) : block; // some programs keep JPEG's mark
            }
            at += 8 + length + (length & 1);
        }
    }
    return {};
}

bool writeExif(QByteArray &picture, Format format, const QByteArray &tiff, bool alpha)
{
    // The orientation is found and set by the code that turns a JPEG (ImageRotate), in the block as a JPEG would hold it.
    QByteArray segment = exifSegmentOf(tiff);
    if (segment.isEmpty())
        return false;
    const ImageRotate::JpegOrientation where = ImageRotate::findOrientation(QByteArray("\xFF\xD8") + segment);
    if (where.offset >= 0) {
        segment[where.offset - 2] = where.bigEndian ? 0 : 1;
        segment[where.offset - 1] = where.bigEndian ? 1 : 0;
    }
    const QByteArray upright = segment.mid(4 + exifMark().size());
    switch (format) {
    case Format::Jpeg: {
        const ImageRotate::JpegOrientation own = ImageRotate::findOrientation(picture);
        if (!own.valid || own.exif)
            return false;
        picture.insert(own.insertAt, segment);
        return true;
    }
    case Format::Png: {
        // Right after the header chunk, before the pixels.
        constexpr qsizetype afterHeader = 8 + 12 + 13;
        if (picture.size() < afterHeader || picture.mid(12, 4) != "IHDR")
            return false;
        const QByteArray chunk = QByteArray("eXIf") + upright;
        picture.insert(afterHeader, big(quint32(upright.size())) + chunk + big(crc32(chunk)));
        return true;
    }
    case Format::WebP: {
        if (picture.size() < 20 || formatOf(picture) != "webp")
            return false;
        constexpr char kExifFlag = 0x08;
        constexpr char kAlphaFlag = 0x10;
        if (picture.mid(12, 4) == "VP8X") {
            picture[20] = char(picture.at(20) | kExifFlag);
        } else {
            // The plain form holds the pixels alone: the extended header, with their size, comes before them.
            QBuffer buffer(&picture);
            buffer.open(QIODevice::ReadOnly);
            QImageReader reader(&buffer, "webp");
            const QSize size = reader.size();
            if (size.isEmpty())
                return false;
            buffer.close();
            const QByteArray width = little(quint32(size.width() - 1)).left(3);
            const QByteArray height = little(quint32(size.height() - 1)).left(3);
            picture.insert(12, QByteArray("VP8X") + little(10) + char(kExifFlag | (alpha ? kAlphaFlag : 0)) + QByteArray(3, '\0') + width + height);
        }
        picture += QByteArray("EXIF") + little(quint32(upright.size())) + upright;
        if (upright.size() & 1)
            picture += '\0';
        picture.replace(4, 4, little(quint32(picture.size() - 8)));
        return true;
    }
    }
    return false;
}

Result convert(const QByteArray &picture, const Options &options, QByteArray *out)
{
    const QByteArray kind = formatOf(picture);
    if (kind.isEmpty())
        return Result::Unreadable;
    QByteArray source = picture; // QBuffer needs a non-const array; the bytes are shared
    QBuffer in(&source);
    in.open(QIODevice::ReadOnly);
    // The format is the content's and every detection is off: the bytes reach that one image plugin and no other.
    QImageReader reader(&in, kind);
    reader.setAutoDetectImageFormat(false);
    reader.setDecideFormatFromContent(false);
    reader.setAutoTransform(false);
    QImageReader::setAllocationLimit(kMaxPixelsMiB);
    const QSize size = reader.size();
    if (size.isValid() && qint64(size.width()) * size.height() * 4 > qint64(kMaxPixelsMiB) * 1024 * 1024)
        return Result::TooLarge;
    const QByteArray exif = exifBlock(picture);
    const int orientation = exif.isEmpty() ? orientationOf(reader.transformation()) : ImageRotate::findOrientation(QByteArray("\xFF\xD8") + exifSegmentOf(exif)).value;
    // A moving picture gives its first frame.
    QImage image = reader.read();
    if (image.isNull())
        return Result::Unreadable;
    image = ImageRotate::upright(image, orientation);
    const QSize target = targetSize(image.size(), options);
    if (options.format == Format::WebP && qMax(target.width(), target.height()) > kMaxWebpSide)
        return Result::TooLarge;
    if (target != image.size())
        image = image.scaled(target, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    if (!options.keepDetails)
        image = withoutTexts(image);
    // Print inks: only a JPEG holds them, and the screens it is made for don't.
    if (image.pixelFormat().colorModel() == QPixelFormat::CMYK) {
        image = image.colorSpace().isValid() ? image.convertedToColorSpace(QColorSpace(QColorSpace::SRgb), QImage::Format_RGB32) : image.convertToFormat(QImage::Format_RGB32);
        if (image.isNull())
            return Result::Unreadable;
    }
    const bool alpha = image.hasAlphaChannel();
    if (alpha && options.format == Format::Jpeg) {
        // A JPEG has no transparency: what shows through is white, as on paper.
        QImage flat(image.size(), QImage::Format_RGB32);
        flat.fill(Qt::white);
        flat.setColorSpace(image.colorSpace());
        QPainter painter(&flat);
        painter.drawImage(0, 0, image);
        painter.end();
        for (const QString &key : image.textKeys())
            flat.setText(key, image.text(key));
        image = flat;
    }
    out->clear();
    QBuffer buffer(out);
    buffer.open(QIODevice::WriteOnly);
    static const QByteArray names[] = {"png", "jpeg", "webp"};
    QImageWriter writer(&buffer, names[int(options.format)]);
    if (options.format != Format::Png)
        writer.setQuality(options.quality);
    if (!writer.write(image))
        return Result::Unreadable;
    buffer.close();
    if (options.keepDetails && !exif.isEmpty() && !writeExif(*out, options.format, exif, alpha))
        return Result::Details;
    return Result::Ok;
}

bool isConvertChildInvocation(int argc, char **argv)
{
    return argc >= 7 && std::strcmp(argv[1], "--convert-image") == 0;
}

int convertChildMain(int argc, char **argv)
{
    // No window, no bus, no settings: Qt Core and the image plugins.
    QCoreApplication app(argc, argv);
    int values[5];
    for (int i = 0; i < 5; ++i) {
        bool ok = false;
        values[i] = QByteArray(argv[2 + i]).toInt(&ok);
        if (!ok)
            return int(Result::Usage);
    }
    if (values[0] < 0 || values[0] > int(Format::WebP) || values[1] < 0 || values[1] > int(Resize::LongestSide) || values[2] < 1 || values[3] < 1 || values[3] > 100)
        return int(Result::Usage);
    const Options options{Format(values[0]), Resize(values[1]), values[2], values[3], values[4] == 1};
    QByteArray picture;
    char chunk[65536];
    for (;;) {
        const ssize_t n = ::read(STDIN_FILENO, chunk, sizeof chunk);
        if (n < 0 && errno == EINTR)
            continue;
        if (n < 0)
            return int(Result::Unreadable);
        if (n == 0)
            break;
        picture.append(chunk, n);
        if (picture.size() > kMaxFileSize)
            return int(Result::TooLarge);
    }
    QByteArray out;
    const Result result = convert(picture, options, &out);
    if (result != Result::Ok)
        return int(result);
    qsizetype written = 0;
    while (written < out.size()) {
        const ssize_t n = ::write(STDOUT_FILENO, out.constData() + written, size_t(out.size() - written));
        if (n < 0 && errno == EINTR)
            continue;
        if (n <= 0)
            return int(Result::NotWritten);
        written += n;
    }
    return ::fsync(STDOUT_FILENO) == 0 || errno == EINVAL ? 0 : int(Result::NotWritten);
}

void setChildForTests(const QStringList &command, int deadlineMs)
{
    QMutexLocker lock(&g_mutex);
    g_command = command;
    g_deadlineMs = deadlineMs > 0 ? deadlineMs : kDeadlineMs;
}

Result run(int picture, int out, const Options &options, const std::function<bool()> &stopped)
{
    QStringList command;
    int deadline = 0;
    {
        QMutexLocker lock(&g_mutex);
        command = g_command.isEmpty() ? QStringList{QCoreApplication::applicationFilePath(), QStringLiteral("--convert-image")} : g_command;
        deadline = g_deadlineMs;
    }
    command << QString::number(int(options.format)) << QString::number(int(options.resize)) << QString::number(options.amount) << QString::number(options.quality)
            << QString::number(options.keepDetails ? 1 : 0);
    // An environment holding only LC_ALL=C (an empty QProcessEnvironment would mean "inherit"): nothing of the session's.
    QProcessEnvironment env;
    env.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
    QProcess child;
    child.setProcessEnvironment(env);
    child.setProgram(command.first());
    child.setArguments(command.mid(1));
    // The two files as they were opened by the caller (Qt opens them again here by descriptor and hands them to the child).
    child.setStandardInputFile(QStringLiteral("/proc/self/fd/%1").arg(picture));
    child.setStandardOutputFile(QStringLiteral("/proc/self/fd/%1").arg(out));
    child.setStandardErrorFile(QProcess::nullDevice());
    child.setWorkingDirectory(QStringLiteral("/"));
    child.setUnixProcessParameters(QProcess::UnixProcessFlag::CloseFileDescriptors | QProcess::UnixProcessFlag::ResetSignalHandlers);
    // In the forked child before exec (async-signal-safe calls only): no terminal and no new privilege, no core file, limits on
    // its data and its processor time, the last served and the first to go when memory runs out, and it dies with Files.
    child.setChildProcessModifier([] {
        ::setsid();
        ::prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0);
#ifndef __SANITIZE_ADDRESS__ // a sanitizer build maps terabytes of shadow memory
        const rlimit data{rlim_t(kChildDataBytes), rlim_t(kChildDataBytes)};
        ::setrlimit(RLIMIT_DATA, &data);
#endif
        const rlimit cpu{rlim_t(kChildCpuSeconds), rlim_t(kChildCpuSeconds)};
        ::setrlimit(RLIMIT_CPU, &cpu);
        const rlimit core{0, 0};
        ::setrlimit(RLIMIT_CORE, &core);
        ::setpriority(PRIO_PROCESS, 0, 10);
        const int oom = ::open("/proc/self/oom_score_adj", O_WRONLY | O_CLOEXEC);
        if (oom >= 0) {
            const ssize_t written = ::write(oom, "1000", 4);
            (void)written;
            ::close(oom);
        }
        ::prctl(PR_SET_PDEATHSIG, SIGKILL);
    });
    child.start(QIODevice::ReadOnly);
    if (!child.waitForStarted(5000))
        return Result::Failed;
    QElapsedTimer clock;
    clock.start();
    while (!child.waitForFinished(50)) {
        if (child.state() == QProcess::NotRunning)
            break;
        const bool stop = stopped && stopped();
        if (!stop && clock.elapsed() < deadline)
            continue;
        child.kill();
        child.waitForFinished(1000);
        return stop ? Result::Stopped : Result::Failed;
    }
    if (child.exitStatus() != QProcess::NormalExit)
        return Result::Failed;
    const int code = child.exitCode();
    return code == 0 || (code >= int(Result::Usage) && code <= int(Result::NotWritten)) ? Result(code) : Result::Failed;
}
} // namespace ImageConvert
