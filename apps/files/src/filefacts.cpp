#include "filefacts.h"

#include "confine.h"
#include "filelogic.h"

#include <QCoreApplication>
#include <QIODevice>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

#include <cmath>
#include <optional>

namespace FileFacts
{
namespace
{
// A text of the file for one line of the interface: no control character, no blank at its ends, not longer than a line can say.
QString oneLine(const QString &text)
{
    QString out;
    for (const QChar c : text.left(1000)) {
        if (c.isNull())
            break;
        out += c.category() == QChar::Other_Control || c.isSpace() ? QLatin1Char(' ') : c;
    }
    return out.simplified().left(200);
}

// Part of a file, read where its own tables point, never past its end nor past the budget all parts share.
class Part
{
public:
    Part(QIODevice *file, qint64 begin, qint64 size, qint64 *budget)
        : m_file(file)
        , m_begin(begin)
        , m_size(qMin(size, file->size() - begin))
        , m_budget(budget)
    {
    }
    qint64 size() const { return m_size; }
    // `count` bytes at `at`; nothing when they are not all there.
    QByteArray read(qint64 at, qint64 count) const
    {
        if (at < 0 || count <= 0 || at > m_size || count > m_size - at || count > *m_budget)
            return {};
        *m_budget -= count;
        if (!m_file->seek(m_begin + at))
            return {};
        const QByteArray bytes = m_file->read(count);
        return bytes.size() == count ? bytes : QByteArray();
    }
    Part inside(qint64 at, qint64 count) const { return at >= 0 && at <= m_size ? Part(m_file, m_begin + at, qMin(count, m_size - at), m_budget) : Part(m_file, m_begin, 0, m_budget); }

private:
    QIODevice *m_file;
    qint64 m_begin;
    qint64 m_size;
    qint64 *m_budget;
};

quint64 number(const QByteArray &bytes, bool bigEndian)
{
    quint64 out = 0;
    for (qsizetype i = 0; i < bytes.size(); ++i)
        out = (out << 8) | quint8(bytes.at(bigEndian ? i : bytes.size() - 1 - i));
    return out;
}

// The tables of an Exif block (TIFF): entries of twelve bytes, a value where it does not fit in four.
struct Tiff {
    Part part;
    bool bigEndian = false;

    static constexpr int kMaxEntries = 512;

    struct Entry {
        int tag = 0;
        int type = 0;
        quint32 count = 0;
        QByteArray value; // the four bytes of the entry
    };

    std::optional<quint32> start()
    {
        const QByteArray head = part.read(0, 8);
        if (head.size() != 8 || (head.left(2) != "II" && head.left(2) != "MM"))
            return std::nullopt;
        bigEndian = head.startsWith("MM");
        if (number(head.mid(2, 2), bigEndian) != 42)
            return std::nullopt;
        return quint32(number(head.mid(4, 4), bigEndian));
    }

    QList<Entry> table(quint32 at) const
    {
        const QByteArray count = part.read(at, 2);
        const int entries = qMin(int(number(count, bigEndian)), kMaxEntries);
        const QByteArray bytes = count.isEmpty() ? QByteArray() : part.read(qint64(at) + 2, qint64(entries) * 12);
        QList<Entry> out;
        for (qsizetype i = 0; i + 12 <= bytes.size(); i += 12)
            out.append({int(number(bytes.mid(i, 2), bigEndian)), int(number(bytes.mid(i + 2, 2), bigEndian)), quint32(number(bytes.mid(i + 4, 4), bigEndian)), bytes.mid(i + 8, 4)});
        return out;
    }

    QString text(const Entry &e) const
    {
        if (e.type != 2 || e.count == 0)
            return {};
        const qint64 count = qMin<qint64>(e.count, 1000);
        const QByteArray bytes = e.count <= 4 ? e.value.left(count) : part.read(qint64(number(e.value, bigEndian)), count);
        const QByteArray words = bytes.left(bytes.indexOf('\0') < 0 ? bytes.size() : bytes.indexOf('\0'));
        return oneLine(QString::fromUtf8(words));
    }

    quint32 whole(const Entry &e) const
    {
        if (e.count == 0)
            return 0;
        if (e.type == 3)
            return e.count <= 2 ? quint32(number(e.value.left(2), bigEndian)) : quint32(number(part.read(qint64(number(e.value, bigEndian)), 2), bigEndian));
        return e.type == 4 && e.count == 1 ? quint32(number(e.value, bigEndian)) : 0;
    }

    double ratio(const Entry &e) const
    {
        if (e.type != 5 || e.count == 0)
            return 0;
        const QByteArray bytes = part.read(qint64(number(e.value, bigEndian)), 8);
        const quint64 below = number(bytes.mid(4, 4), bigEndian);
        return bytes.size() == 8 && below != 0 ? double(number(bytes.left(4), bigEndian)) / double(below) : 0;
    }
};

QDateTime cameraTime(const QString &text)
{
    const QDateTime when = QDateTime::fromString(text, QStringLiteral("yyyy:MM:dd HH:mm:ss"));
    return when.isValid() && when.date().year() > 1900 ? when : QDateTime();
}

double within(double value, double least, double most)
{
    return value >= least && value <= most ? value : 0;
}

Facts ofTiff(const Part &part)
{
    Facts f;
    Tiff tiff{part};
    const auto first = tiff.start();
    if (!first)
        return f;
    QString make, model;
    QDateTime changed;
    quint32 exif = 0;
    for (const Tiff::Entry &e : tiff.table(*first)) {
        switch (e.tag) {
        case 0x010F:
            make = tiff.text(e);
            break;
        case 0x0110:
            model = tiff.text(e);
            break;
        case 0x8769:
            exif = tiff.whole(e);
            break;
        }
    }
    // "Canon" and "Canon EOS R6": the make is said once.
    const QString brand = make.section(QLatin1Char(' '), 0, 0);
    f.camera = model.isEmpty() || (!brand.isEmpty() && model.startsWith(brand, Qt::CaseInsensitive)) ? (model.isEmpty() ? make : model) : oneLine(make + QLatin1Char(' ') + model);
    if (exif == 0)
        return f;
    for (const Tiff::Entry &e : tiff.table(exif)) {
        switch (e.tag) {
        case 0x829A:
            f.exposure = within(tiff.ratio(e), 1e-7, 1e6);
            break;
        case 0x829D:
            f.aperture = within(tiff.ratio(e), 0.1, 1000);
            break;
        case 0x8827:
            f.iso = int(qMin<quint32>(tiff.whole(e), 100000000));
            break;
        case 0x9003:
            f.taken = cameraTime(tiff.text(e));
            break;
        case 0x920A:
            f.focal = within(tiff.ratio(e), 0.1, 100000);
            break;
        case 0xA434:
            f.lens = tiff.text(e);
            break;
        }
    }
    return f;
}

// An Exif block, with its six letters before the tables or without.
Facts ofBlock(const Part &part)
{
    return ofTiff(part.read(0, 6) == QByteArray("Exif\0\0", 6) ? part.inside(6, part.size()) : part);
}

Facts ofJpeg(const Part &whole)
{
    qint64 at = 2;
    for (int i = 0; i < 64; ++i) {
        const QByteArray head = whole.read(at, 4);
        if (head.size() != 4 || quint8(head.at(0)) != 0xFF)
            return {};
        const int marker = quint8(head.at(1));
        const qint64 size = qint64(number(head.mid(2, 2), true));
        if (marker == 0xDA || marker == 0xD9 || size < 2) // the picture itself, or its end
            return {};
        if (marker == 0xE1 && whole.read(at + 4, 6) == QByteArray("Exif\0\0", 6))
            return ofTiff(whole.inside(at + 10, size - 8));
        at += 2 + size;
    }
    return {};
}

Facts ofPng(const Part &whole)
{
    qint64 at = 8;
    for (int i = 0; i < 4096; ++i) {
        const QByteArray head = whole.read(at, 8);
        if (head.size() != 8 || head.endsWith("IEND"))
            return {};
        const qint64 size = qint64(number(head.left(4), true));
        if (head.endsWith("eXIf"))
            return ofBlock(whole.inside(at + 8, size));
        at += 12 + size;
    }
    return {};
}

Facts ofWebp(const Part &whole)
{
    qint64 at = 12;
    for (int i = 0; i < 4096; ++i) {
        const QByteArray head = whole.read(at, 8);
        if (head.size() != 8)
            return {};
        const qint64 size = qint64(number(head.mid(4, 4), false));
        if (head.startsWith("EXIF"))
            return ofBlock(whole.inside(at + 8, size));
        at += 8 + size + (size & 1);
    }
    return {};
}

// HEIF and AVIF keep a picture's Exif as an item: "iinf" gives its number, "iloc" its place in the file.
struct Boxes {
    Part part;
    // The box `type` directly in this part from `at` on: what it holds.
    std::optional<Part> find(const char *type, qint64 at = 0) const
    {
        for (int i = 0; i < 1024; ++i) {
            const QByteArray head = part.read(at, 8);
            if (head.size() != 8)
                return std::nullopt;
            qint64 size = qint64(number(head.left(4), true));
            qint64 skip = 8;
            if (size == 1) {
                size = qint64(number(part.read(at + 8, 8), true) & 0x7FFFFFFFFFFFFFFF);
                skip = 16;
            } else if (size == 0) {
                size = part.size() - at;
            }
            if (size < skip || size > part.size() - at)
                return std::nullopt;
            if (head.mid(4) == type)
                return part.inside(at + skip, size - skip);
            at += size;
        }
        return std::nullopt;
    }
};

Facts ofHeif(const Part &whole)
{
    const auto meta = Boxes{whole}.find("meta");
    if (!meta)
        return {};
    const auto names = Boxes{*meta}.find("iinf", 4);
    const auto places = Boxes{*meta}.find("iloc", 4);
    if (!names || !places)
        return {};
    // The Exif item's number.
    const bool wide = number(names->read(0, 1), true) != 0;
    qint64 at = wide ? 8 : 6;
    qint64 item = -1;
    for (int i = 0; i < 1024 && item < 0; ++i) {
        const QByteArray head = names->read(at, 8);
        const qint64 size = qint64(number(head.left(4), true));
        if (head.size() != 8 || size < 20)
            break;
        const int version = int(number(names->read(at + 8, 1), true));
        const int digits = version == 3 ? 4 : 2;
        if (head.endsWith("infe") && version >= 2 && names->read(at + 12 + digits + 2, 4) == "Exif")
            item = qint64(number(names->read(at + 12, digits), true));
        at += size;
    }
    if (item < 0)
        return {};
    // Its place: numbers of 0, 4 or 8 bytes each, as the box says.
    const int version = int(number(places->read(0, 1), true));
    const int sizes = int(number(places->read(4, 2), true));
    const int offsetSize = sizes >> 12 & 15, lengthSize = sizes >> 8 & 15, baseSize = sizes >> 4 & 15, indexSize = version == 1 || version == 2 ? sizes & 15 : 0;
    for (const int size : {offsetSize, lengthSize, baseSize, indexSize}) {
        if (size != 0 && size != 4 && size != 8)
            return {};
    }
    const int digits = version == 2 ? 4 : 2;
    qint64 items = qint64(number(places->read(6, digits), true));
    at = 6 + digits;
    const auto next = [&](int size) {
        const quint64 value = size > 0 ? number(places->read(at, size), true) : 0;
        at += size;
        return qint64(value & 0x7FFFFFFFFFFFFFFF);
    };
    for (; items > 0 && at < places->size(); --items) {
        const qint64 id = next(digits);
        const int method = version == 1 || version == 2 ? int(next(2)) & 15 : 0;
        const qint64 elsewhere = next(2);
        const qint64 base = next(baseSize);
        const qint64 extents = next(2);
        if (id != item) {
            at += extents * (indexSize + offsetSize + lengthSize);
            continue;
        }
        if (method != 0 || elsewhere != 0 || extents != 1)
            return {}; // not in one piece in this file
        next(indexSize);
        const qint64 offset = next(offsetSize);
        const qint64 length = next(lengthSize);
        if (base > whole.size() || offset > whole.size())
            return {};
        const Part block = whole.inside(base + offset, length > 0 ? length : whole.size());
        // Four bytes say where the tables start after them.
        const QByteArray skip = block.read(0, 4);
        return skip.isEmpty() ? Facts() : ofBlock(block.inside(4 + qint64(number(skip, true)), block.size()));
    }
    return {};
}

QString tagOf(const QJsonObject &tags, const char *name)
{
    // Vorbis comments write them in capitals, others not.
    for (auto it = tags.constBegin(); it != tags.constEnd(); ++it) {
        if (it.key().compare(QLatin1String(name), Qt::CaseInsensitive) == 0)
            return oneLine(it.value().toString());
    }
    return {};
}

QString tr(const char *text)
{
    return QCoreApplication::translate("FileFacts", text);
}
} // namespace

Reader readerFor(const QString &mimeType)
{
    // Lists of addresses, and notes without a length of their own: ffprobe would follow the first and cannot read the second.
    static const QStringList lists = {
        QStringLiteral("audio/x-mpegurl"), QStringLiteral("audio/mpegurl"),  QStringLiteral("application/vnd.apple.mpegurl"), QStringLiteral("audio/x-scpls"),
        QStringLiteral("audio/x-ms-asx"),  QStringLiteral("audio/midi"),     QStringLiteral("audio/x-pn-realaudio-plugin"),   QStringLiteral("video/vnd.mpegurl"),
    };
    if (mimeType == QLatin1String("application/pdf"))
        return Reader::Pdf;
    if (lists.contains(mimeType))
        return Reader::None;
    if (mimeType.startsWith(QLatin1String("audio/")) || mimeType.startsWith(QLatin1String("video/")) || mimeType == QLatin1String("application/ogg"))
        return Reader::Media;
    return mimeType.startsWith(QLatin1String("image/")) && !mimeType.startsWith(QLatin1String("image/svg")) ? Reader::Picture : Reader::None;
}

Facts ofPicture(QIODevice *file)
{
    qint64 budget = kPictureBudget;
    const Part whole(file, 0, file->size(), &budget);
    const QByteArray start = whole.read(0, 12);
    if (start.startsWith("\xFF\xD8"))
        return ofJpeg(whole);
    if (start.startsWith("\x89PNG\r\n"))
        return ofPng(whole);
    if (start.startsWith("RIFF") && start.endsWith("WEBP"))
        return ofWebp(whole);
    if (start.mid(4, 4) == "ftyp")
        return ofHeif(whole);
    return ofTiff(whole);
}

Facts ofMedia(const QByteArray &json)
{
    Facts f;
    const QJsonObject root = QJsonDocument::fromJson(json).object();
    const QJsonObject format = root.value(QStringLiteral("format")).toObject();
    const auto seconds = [](const QJsonObject &from) {
        const double value = from.value(QStringLiteral("duration")).toString().toDouble();
        return std::isfinite(value) ? within(value, 0.001, 1e9) : 0;
    };
    f.seconds = seconds(format);
    QList<QJsonObject> tags{format.value(QStringLiteral("tags")).toObject()};
    const QJsonArray streams = root.value(QStringLiteral("streams")).toArray();
    for (const QJsonValue &value : streams) {
        const QJsonObject stream = value.toObject();
        const QString type = stream.value(QStringLiteral("codec_type")).toString();
        if (f.seconds == 0)
            f.seconds = seconds(stream);
        // A song's cover is a "video" too.
        const bool cover = stream.value(QStringLiteral("disposition")).toObject().value(QStringLiteral("attached_pic")).toInt() != 0;
        if (type == QLatin1String("video") && !cover && f.frame.isEmpty()) {
            f.frame = QSize(stream.value(QStringLiteral("width")).toInt(), stream.value(QStringLiteral("height")).toInt());
            const QJsonArray sides = stream.value(QStringLiteral("side_data_list")).toArray();
            for (const QJsonValue &side : sides) {
                if (qAbs(side.toObject().value(QStringLiteral("rotation")).toInt()) % 180 == 90)
                    f.frame.transpose();
            }
        }
        // Ogg keeps them with the sound.
        if (type == QLatin1String("audio"))
            tags.append(stream.value(QStringLiteral("tags")).toObject());
    }
    if (f.frame.width() < 1 || f.frame.height() < 1)
        f.frame = QSize();
    for (const QJsonObject &from : std::as_const(tags)) {
        for (const auto &[field, name] : {std::pair(&f.title, "title"), std::pair(&f.artist, "artist"), std::pair(&f.album, "album")}) {
            if (field->isEmpty())
                *field = tagOf(from, name);
        }
    }
    return f;
}

Facts ofPdf(const QByteArray &json)
{
    Facts f;
    const QJsonObject root = QJsonDocument::fromJson(json).object();
    f.pages = qMax(0, root.value(QStringLiteral("pages")).toInt());
    f.title = oneLine(root.value(QStringLiteral("title")).toString());
    f.artist = oneLine(root.value(QStringLiteral("author")).toString());
    return f;
}

QStringList command(Reader reader, int file, int calls, const QString &pdf)
{
    if (reader != Reader::Media && reader != Reader::Pdf)
        return {};
    QStringList out = grassfield::apps::confine::bubblewrap(calls);
    out << QStringLiteral("--setenv") << QStringLiteral("LANG") << QStringLiteral("C.UTF-8");
    // A development build's own program; the installed one is with the system's.
    if (reader == Reader::Pdf && !pdf.startsWith(QLatin1String("/usr/")))
        out << QStringLiteral("--ro-bind") << pdf << pdf;
    out << QStringLiteral("--ro-bind-fd") << QString::number(file) << QStringLiteral("/file");
    // Nowhere to write: no folder in memory, and bubblewrap's own two are closed once they are made.
    out << QStringLiteral("--remount-ro") << QStringLiteral("/dev") << QStringLiteral("--remount-ro") << QStringLiteral("/") << QStringLiteral("--chdir") << QStringLiteral("/");
    // The most processes, in the sandbox's own user namespace: outside, the user's whole session would count.
    out << QStringLiteral("/usr/bin/sh") << QStringLiteral("-c") << QStringLiteral("ulimit -u \"$1\" && shift && exec \"$@\"") << QStringLiteral("facts") << QString::number(kProcesses);
    if (reader == Reader::Pdf)
        return out << pdf << QStringLiteral("/file");
    // The containers read, by their names: never a list of other files or addresses (hls, dash, concat).
    static const QString kContainers = QStringLiteral(
        "aac,ac3,aiff,amr,ape,asf,au,avi,caf,dts,eac3,flac,flv,matroska,webm,mov,mp4,m4a,3gp,3g2,mj2,mp3,mpc,mpc8,mpeg,mpegts,mpegvideo,h264,hevc,m4v,mxf,nut,ogg,oma,rm,tak,tta,voc,w64,wav,wv,dv,gif,ivf");
    return out << QStringLiteral("/usr/bin/ffprobe") << QStringLiteral("-v") << QStringLiteral("error") << QStringLiteral("-protocol_whitelist") << QStringLiteral("file")
               << QStringLiteral("-format_whitelist") << kContainers << QStringLiteral("-print_format") << QStringLiteral("json") << QStringLiteral("-show_format")
               << QStringLiteral("-show_streams") << QStringLiteral("-i") << QStringLiteral("/file");
}

QVariantList shown(const Facts &f, const QLocale &locale, const QDateTime &now)
{
    QVariantList out;
    const auto put = [&out](const char *key, const QString &label, const QString &value, bool more = false) {
        if (!value.isEmpty())
            out.append(QVariantMap{{QStringLiteral("key"), QLatin1String(key)}, {QStringLiteral("label"), label}, {QStringLiteral("value"), value}, {QStringLiteral("more"), more}});
    };
    // As many digits as say something: 2.8 and 8, not 8.0.
    const auto digits = [&locale](double value) { return locale.toString(value, 'g', value < 100 ? 3 : 6); };
    if (f.frame.isValid())
        put("dimensions", tr("Dimensions"), tr("%1 × %2").arg(f.frame.width()).arg(f.frame.height()));
    if (f.seconds > 0) {
        const qint64 whole = qMax<qint64>(1, qRound64(f.seconds));
        const QString minutes = whole >= 3600 ? QStringLiteral("%1:%2").arg(whole / 3600).arg(whole / 60 % 60, 2, 10, QLatin1Char('0')) : QString::number(whole / 60);
        put("duration", tr("Duration"), QStringLiteral("%1:%2").arg(minutes).arg(whole % 60, 2, 10, QLatin1Char('0')));
    }
    const bool document = f.pages > 0;
    if (document)
        put("pages", tr("Pages"), locale.toString(f.pages));
    if (f.taken.isValid())
        put("taken", tr("Taken"), FileLogic::formatDate(f.taken, now, locale));
    put("camera", tr("Camera"), f.camera);
    put("lens", tr("Lens"), f.lens, true);
    QStringList exposure;
    if (f.exposure > 0)
        exposure << (f.exposure < 0.3 ? tr("1/%1 s").arg(locale.toString(qRound64(1 / f.exposure))) : tr("%1 s").arg(digits(f.exposure)));
    if (f.aperture > 0)
        exposure << tr("f/%1").arg(digits(f.aperture));
    if (f.iso > 0)
        exposure << tr("ISO %1").arg(f.iso);
    if (f.focal > 0)
        exposure << tr("%1 mm").arg(digits(f.focal));
    // A line may break between two settings, never between a number and its unit.
    exposure.replaceInStrings(QStringLiteral(" "), QString(QChar::Nbsp));
    put("exposure", tr("Exposure"), exposure.join(QStringLiteral(" · ")), true);
    put("title", tr("Title"), f.title, document);
    put("artist", document ? tr("Author") : tr("Artist"), f.artist, document);
    put("album", tr("Album"), f.album);
    return out;
}
} // namespace FileFacts
