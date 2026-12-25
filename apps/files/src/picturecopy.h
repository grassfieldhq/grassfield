#pragma once

#include <QImage>
#include <QString>
#include <QStringList>

#include <functional>

class QIODevice;

// Pictures made from pictures (docs/specs/files.md "Quick actions"): a copy in another format or smaller, and a PDF with a page for each.
// The originals are only read. A picture received is not trusted (R-6.13.6): it is read and written by a child process of Files, bounded
// in memory and in time, whose loss costs no window (picturejob.cpp starts it). This file is what the child does, and the names. Unit
// tested (tst_picturecopy.cpp).
namespace PictureCopy
{
enum class Format { Jpeg, Png, WebP, Pdf };
Format formatNamed(const QString &name); // "jpeg", "png", "webp", "pdf"; Jpeg for anything else
QString nameOf(Format format);

// What is made: for a picture, no side longer than `longest` pixels (0: the size it has); never larger than the original.
struct Order {
    Format format = Format::Jpeg;
    int longest = 0;
};

// JPEG and WebP copies: hard to tell from the original, at a fraction of a lossless copy's size.
constexpr int kQuality = 90;
// PNG copies lose nothing whatever this is; it says how hard zlib works (Qt: 100 not at all, 0 its most). A photo of 48 million pixels took
// 36 seconds with Qt's own choice, and takes 5.5 with this one, for a file larger by an eighth.
constexpr int kPngEffort = 75;
// A page of the PDF has the shape of its picture, and its longest side is this: on A4 paper it prints without being cut.
constexpr double kPageMm = 297;

// The child's bounds. A phone's largest pictures (200 million pixels) take 800 MB to read, and making them smaller is what this is for.
constexpr int kAllocationMb = 1024;
constexpr quint64 kDataBytes = 3ULL << 30;
constexpr quint64 kCpuSecondsEach = 60;
constexpr int kDeadlineMs = 60000; // for each picture

// Whether a picture of this type can be read: what Qt's plugins read, but a drawing (SVG), which may name other files.
bool reads(const QString &mimeType);

// The copy's name: the original's with the format's extension, then "name 2", "name 3"…
QString copyName(const QString &original, Format format, const std::function<bool(const QString &)> &exists);

enum class Trouble { None, Unreadable, TooLarge, Full, Unwritable, TimedOut };

// The picture at `path`, upright, no side longer than `longest`, without the texts and the marks of its file (where and when a photo was
// taken). A null image and `trouble` when it can't be read. Only a regular file is opened.
QImage read(const QString &path, int longest, Trouble *trouble);
Trouble write(QImage image, Format format, QIODevice *out);
// One page for each picture. `each`: called with the number of pictures done.
Trouble writePdf(const QStringList &pictures, const QString &title, QIODevice *out, const std::function<void(int)> &each);

// "--make-picture <format> <longest> <descriptor to write> <title> <pictures…>". It says how many pictures are done, a line each, then
// "trouble <number>" when one could not be; 0 when all is made.
QStringList arguments(const Order &order, int out, const QString &title, const QStringList &pictures);
bool isChildInvocation(int argc, char **argv);
int childMain(int argc, char **argv);
} // namespace PictureCopy
