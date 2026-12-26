#pragma once

#include <QByteArray>
#include <QImage>
#include <QSize>
#include <QString>
#include <QStringList>

#include <functional>

// Convert Images… (docs/specs/files.md "The Files tools of lot 9"; R-6.14.6, ADR-0079 section 3.1): one picture written again as
// PNG, JPEG or WebP, at a size and a quality, without its location and camera details unless they are asked for. A picture is
// what anyone may have sent, so it is decoded in a child process (this binary and "--convert-image"), never in the window's:
// run() hands it the picture on standard input and the new file on standard output, and bounds its memory, its processor time
// and its stay. Qt Core and Gui only; unit-tested in tests/unit/files/tst_imageconvert.cpp. ConvertJob makes a selection's.
namespace ImageConvert
{
enum class Format { Png = 0, Jpeg = 1, WebP = 2 };
enum class Resize { None = 0, Percent = 1, LongestSide = 2 };

struct Options {
    Format format = Format::Jpeg;
    Resize resize = Resize::None;
    // Per cent (1 to 100) or the longest side in pixels. A picture is never made larger than it is.
    int amount = 100;
    // 1 to 100, for JPEG and WebP (at 100 a WebP loses nothing); PNG has none.
    int quality = 85;
    // Keep the EXIF block (where and with what the picture was taken) and its texts.
    bool keepDetails = false;
};

// The most a picture may weigh and hold: it is read whole, then decoded. 768 MiB of pixels is a picture of 200 megapixels.
constexpr qint64 kMaxFileSize = 128 * 1024 * 1024;
constexpr int kMaxPixelsMiB = 768;
// What the child may use: its data (the pixels, a turned or resized copy, the encoder's), its processor time and its stay.
constexpr qint64 kChildDataBytes = qint64(3) << 30;
constexpr int kChildCpuSeconds = 120;
constexpr int kDeadlineMs = 150000;
// The largest side a WebP can have.
constexpr int kMaxWebpSide = 16383;

enum class Result {
    Ok = 0,
    Usage = 2,
    Unreadable = 3, // not a picture of the kinds below, or a broken one
    TooLarge = 4,   // over the limits above, or a side the new format can't hold
    Details = 5,    // its details can't be written into the new format
    NotWritten = 6, // the disk refused the new file
    // Said by run(), never by the child.
    Failed = 7,  // the child died: a limit reached, or a decoder's crash
    Stopped = 8, // run() was told to stop
};

// Whether a picture of this type (as the name gives it) can be converted: Qt's own formats, by their type.
bool convertible(const QByteArray &mimeType);
// The new file's extension, without the dot.
QString extension(Format format);
// The size a picture of `size` is written at, at least one pixel each way.
QSize targetSize(const QSize &size, const Options &options);

// The TIFF block of a picture's EXIF data ("" when there is none): a JPEG's APP1 segment, a PNG's eXIf chunk, a WebP's EXIF
// chunk. Every length is checked against the bytes there are.
QByteArray exifBlock(const QByteArray &picture);
// Writes the TIFF block `tiff` into the encoded picture `picture`, whose pixels stand upright: its orientation is set to 1.
// False, and the picture unchanged, when it can't be.
bool writeExif(QByteArray &picture, Format format, const QByteArray &tiff, bool alpha);

// The child's work, on bytes: the kind is the content's, whatever the name was.
Result convert(const QByteArray &picture, const Options &options, QByteArray *out);

// The child's side: "<binary> --convert-image <format> <resize> <amount> <quality> <keep details>".
bool isConvertChildInvocation(int argc, char **argv);
int convertChildMain(int argc, char **argv);

// Converts the picture behind `picture` into the file behind `out` (both from their start) in a child process; `stopped` ends
// it early. Blocking: on a worker thread only.
Result run(int picture, int out, const Options &options, const std::function<bool()> &stopped = {});
// Tests: another program in the child's place, and its deadline (an empty program and 0 restore both).
void setChildForTests(const QStringList &command, int deadlineMs);
} // namespace ImageConvert
