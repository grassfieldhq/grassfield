#pragma once

#include <QByteArray>
#include <QDateTime>
#include <QLocale>
#include <QSize>
#include <QString>
#include <QStringList>
#include <QVariantList>

class QIODevice;

// What a file says of itself (ADR-0087; docs/specs/files.md "What a file says of itself"): the camera of a photo, the length of a film
// or a song, the pages of a PDF. Pure: what is read from which bytes, which program reads the rest and how it is confined, and the
// words shown. factsreader.cpp does it. Unit tested (tst_filefacts.cpp).
//
// A file received is not trusted (R-6.13.6). A photo's facts are a table of numbers and short texts: they are read here, with bounds.
// A film, a song and a PDF are read by ffprobe and by QtPdf, inside bubblewrap.
namespace FileFacts
{
enum class Reader {
    None,
    Picture, // Exif, read here
    Media,   // ffprobe
    Pdf,     // grassfield-pdf-facts
};
// What reads a file of this type.
Reader readerFor(const QString &mimeType);

struct Facts {
    QSize frame; // of a picture or a film, as shown
    QString camera;
    QString lens;
    double exposure = 0; // seconds
    double aperture = 0; // f-number
    double focal = 0;    // millimetres
    int iso = 0;
    QDateTime taken; // the camera's clock
    double seconds = 0;
    QString title;
    QString artist; // a PDF's author too
    QString album;
    int pages = 0;
};

// A picture's Exif: JPEG, PNG, WebP, HEIF and AVIF, TIFF and the raw formats built on it (DNG, CR2, NEF, ARW…). At most kPictureBudget
// bytes are read, wherever the file says to look; the frame is not looked for here (ImageSize).
constexpr qint64 kPictureBudget = 4 * 1024 * 1024;
Facts ofPicture(QIODevice *file);
// What ffprobe and grassfield-pdf-facts answered; empty facts for anything else.
Facts ofMedia(const QByteArray &json);
Facts ofPdf(const QByteArray &json);

// The bounds of the two programs.
constexpr quint64 kDataBytes = 256ULL << 20;
constexpr quint64 kCpuSeconds = 5;
constexpr int kDeadlineMs = 8000;
constexpr int kProcesses = 4; // and threads: a gigabyte in all, at worst
constexpr qint64 kAnswerBytes = 1024 * 1024;
// The program that reads and its arguments, inside bubblewrap. `file`, `calls`: descriptors (confine.h). `pdf`: grassfield-pdf-facts.
QStringList command(Reader reader, int file, int calls, const QString &pdf);

// The facts in words, in the order they are read: {key, label, value, more}, only those that are there. `more`: what the preview pane
// keeps for Show More.
QVariantList shown(const Facts &facts, const QLocale &locale, const QDateTime &now);
} // namespace FileFacts
