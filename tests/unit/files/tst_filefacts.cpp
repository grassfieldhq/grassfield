// Unit tests for apps/files/src/filefacts.{h,cpp} (gtest): what a file says of itself (ADR-0087, docs/specs/files.md "What a file says
// of itself"): the camera of a photo in each of its containers, in both byte orders, a damaged file that says nothing and is never read
// past its bounds, the answers of the two programs, the sandbox they run in, and the words. Built and run by scripts/dev/test.sh.
#include "filefacts.h"

#include <QBuffer>
#include <QLocale>

#include <gtest/gtest.h>

using namespace FileFacts;

namespace
{
QByteArray whole(quint32 value, int size, bool big)
{
    QByteArray out;
    for (int i = 0; i < size; ++i)
        out.append(char(value >> 8 * (big ? size - 1 - i : i)));
    return out;
}

// An Exif block as a camera writes one.
QByteArray exif(bool big, const QByteArray &make = "Canon", const QByteArray &model = "Canon EOS R6")
{
    struct Entry {
        int tag;
        int type;
        quint32 count;
        QByteArray value;
    };
    const auto text = [](int tag, const QByteArray &t) { return Entry{tag, 2, quint32(t.size() + 1), t + '\0'}; };
    const auto ratio = [big](int tag, quint32 a, quint32 b) { return Entry{tag, 5, 1, whole(a, 4, big) + whole(b, 4, big)}; };
    const auto table = [big](const QList<Entry> &entries, quint32 at) {
        QByteArray head = whole(quint32(entries.size()), 2, big), rest;
        const quint32 after = at + 2 + quint32(entries.size()) * 12 + 4;
        for (const Entry &e : entries) {
            head += whole(quint32(e.tag), 2, big) + whole(quint32(e.type), 2, big) + whole(e.count, 4, big);
            if (e.value.size() <= 4) {
                head += e.value.leftJustified(4, '\0');
            } else {
                head += whole(after + quint32(rest.size()), 4, big);
                rest += e.value;
            }
        }
        return head + whole(0, 4, big) + rest;
    };
    const auto first = [&](quint32 inner) { return table({text(0x010F, make), text(0x0110, model), {0x8769, 4, 1, whole(inner, 4, big)}}, 8); };
    const quint32 inner = 8 + quint32(first(0).size());
    return (big ? QByteArray("MM") : QByteArray("II")) + whole(42, 2, big) + whole(8, 4, big) + first(inner)
        + table({ratio(0x829A, 1, 250), ratio(0x829D, 28, 10), {0x8827, 3, 1, whole(400, 2, big)}, text(0x9003, "2026:07:14 18:05:09"), ratio(0x920A, 50, 1), text(0xA434, "RF50mm F1.8 STM")}, inner);
}

QByteArray jpeg(const QByteArray &block)
{
    const QByteArray jfif = QByteArray("\xFF\xE0", 2) + whole(16, 2, true) + QByteArray(14, '\1');
    return QByteArray("\xFF\xD8", 2) + jfif + QByteArray("\xFF\xE1", 2) + whole(quint32(block.size()) + 8, 2, true) + QByteArray("Exif\0\0", 6) + block + QByteArray("\xFF\xDA\0\2", 4);
}

QByteArray png(const QByteArray &block)
{
    const auto chunk = [](const QByteArray &type, const QByteArray &data) { return whole(quint32(data.size()), 4, true) + type + data + QByteArray(4, '\0'); };
    return QByteArray("\x89PNG\r\n\x1a\n") + chunk("IHDR", QByteArray(13, '\1')) + chunk("IDAT", "pixels") + chunk("eXIf", block) + chunk("IEND", {});
}

QByteArray webp(const QByteArray &block)
{
    const auto chunk = [](const QByteArray &type, const QByteArray &data) { return type + whole(quint32(data.size()), 4, false) + data + QByteArray(data.size() % 2, '\0'); };
    const QByteArray rest = "WEBP" + chunk("VP8X", QByteArray(10, '\0')) + chunk("VP8 ", "odd") + chunk("EXIF", block);
    return "RIFF" + whole(quint32(rest.size()), 4, false) + rest;
}

QByteArray heif(const QByteArray &block)
{
    const auto box = [](const QByteArray &type, const QByteArray &data) { return whole(quint32(data.size()) + 8, 4, true) + type + data; };
    const auto item = [&box](int id, const QByteArray &type) { return box("infe", whole(2 << 24, 4, true) + whole(quint32(id), 2, true) + whole(0, 2, true) + type + '\0'); };
    const QByteArray names = box("iinf", whole(0, 4, true) + whole(2, 2, true) + item(1, "hvc1") + item(2, "Exif"));
    const QByteArray data = whole(6, 4, true) + QByteArray("Exif\0\0", 6) + block;
    const auto file = [&](quint32 at) {
        const auto place = [](int id, quint32 where, quint32 size) { return whole(quint32(id), 2, true) + whole(0, 2, true) + whole(1, 2, true) + whole(where, 4, true) + whole(size, 4, true); };
        const QByteArray places = box("iloc", whole(0, 4, true) + QByteArray("\x44\x00", 2) + whole(2, 2, true) + place(1, 0, 1) + place(2, at, quint32(data.size())));
        return box("ftyp", "heic" + whole(0, 4, true) + "mif1") + box("meta", whole(0, 4, true) + box("hdlr", QByteArray(20, '\0')) + names + places);
    };
    return file(quint32(file(0).size()) + 8) + box("mdat", data);
}

Facts read(const QByteArray &bytes)
{
    QByteArray copy = bytes;
    QBuffer file(&copy);
    file.open(QIODevice::ReadOnly);
    return ofPicture(&file);
}

QString shownAs(const Facts &facts, const char *key, const QLocale &locale = QLocale::c())
{
    const QVariantList rows = shown(facts, locale, QDateTime(QDate(2026, 12, 25), QTime(12, 0)));
    for (const QVariant &row : rows) {
        if (row.toMap().value(QStringLiteral("key")).toString() == QLatin1String(key))
            return row.toMap().value(QStringLiteral("value")).toString();
    }
    return {};
}
} // namespace

TEST(FileFacts, APhotoSaysItsCameraInEveryContainer)
{
    int i = 0;
    for (const QByteArray &file : {jpeg(exif(true)), jpeg(exif(false)), png(exif(true)), webp(exif(false)), heif(exif(true)), exif(false)}) {
        SCOPED_TRACE(i++);
        const Facts f = read(file);
        EXPECT_EQ(f.camera, QStringLiteral("Canon EOS R6"));
        EXPECT_EQ(f.lens, QStringLiteral("RF50mm F1.8 STM"));
        EXPECT_DOUBLE_EQ(f.exposure, 0.004);
        EXPECT_DOUBLE_EQ(f.aperture, 2.8);
        EXPECT_DOUBLE_EQ(f.focal, 50);
        EXPECT_EQ(f.iso, 400);
        EXPECT_EQ(f.taken, QDateTime(QDate(2026, 7, 14), QTime(18, 5, 9)));
        EXPECT_EQ(shownAs(f, "exposure"), QStringLiteral("1/250\u00a0s · f/2.8 · ISO\u00a0400 · 50\u00a0mm"));
        EXPECT_EQ(shownAs(f, "exposure", QLocale(QLocale::French)), QStringLiteral("1/250\u00a0s · f/2,8 · ISO\u00a0400 · 50\u00a0mm"));
    }
}

TEST(FileFacts, TheMakeIsSaidOnce)
{
    EXPECT_EQ(read(exif(true, "NIKON CORPORATION", "NIKON Z 6_2")).camera, QStringLiteral("NIKON Z 6_2"));
    EXPECT_EQ(read(exif(true, "FUJIFILM", "X-T4")).camera, QStringLiteral("FUJIFILM X-T4"));
    EXPECT_EQ(read(exif(true, "Pentax", "")).camera, QStringLiteral("Pentax"));
}

// What a file received writes there is a text of one line, whatever it holds.
TEST(FileFacts, ATextOfTheFileIsOneShortLine)
{
    const QString camera = read(exif(true, "", "A\nB\tC\x1b[31m  " + QByteArray(900, 'x'))).camera;
    EXPECT_TRUE(camera.startsWith(QStringLiteral("A B C [31m x"))) << camera.toStdString();
    EXPECT_EQ(camera.size(), 200);
}

TEST(FileFacts, APictureWithoutFactsSaysNothing)
{
    for (const QByteArray &file : {QByteArray(), QByteArray("\xFF\xD8"), QByteArray("not a picture at all"), png({}), QByteArray("II*\0", 4), jpeg({})}) {
        const Facts f = read(file);
        EXPECT_TRUE(shown(f, QLocale::c(), QDateTime::currentDateTime()).isEmpty());
    }
}

// Every byte of the file is a stranger's: cut anywhere, or with any of its bytes changed, it is read within its bounds.
TEST(FileFacts, ADamagedPictureIsReadWithinItsBounds)
{
    class Counted : public QBuffer
    {
    public:
        using QBuffer::QBuffer;
        qint64 asked = 0;

    protected:
        qint64 readData(char *data, qint64 count) override
        {
            asked += count;
            return QBuffer::readData(data, count);
        }
    };
    quint32 seed = 1;
    const auto any = [&seed] { return seed = seed * 1664525 + 1013904223; };
    for (const QByteArray &good : {jpeg(exif(true)), png(exif(false)), webp(exif(true)), heif(exif(false)), exif(true)}) {
        for (qsizetype cut = 0; cut < good.size(); cut += 3)
            read(good.left(cut));
        for (int i = 0; i < 4000; ++i) {
            QByteArray bad = good;
            for (int n = 1 + int(any() >> 16) % 4; n > 0; --n)
                bad[qsizetype((any() >> 8) % quint32(bad.size()))] = (any() >> 20) % 3 == 0 ? '\xFF' : char(any() >> 16);
            Counted file(&bad);
            file.open(QIODevice::ReadOnly | QIODevice::Unbuffered);
            ofPicture(&file);
            ASSERT_LE(file.asked, kPictureBudget);
        }
    }
}

TEST(FileFacts, AFilmAndASongSayTheirLength)
{
    const Facts film = ofMedia(R"({"streams":[{"codec_type":"video","width":1920,"height":1080,"side_data_list":[{"side_data_type":"Display Matrix","rotation":-90}]},
        {"codec_type":"audio"}],"format":{"duration":"3725.4","tags":{"title":"Kribi"}}})");
    EXPECT_EQ(film.frame, QSize(1080, 1920)) << "as it is shown";
    EXPECT_EQ(shownAs(film, "dimensions"), QStringLiteral("1080 × 1920"));
    EXPECT_EQ(shownAs(film, "duration"), QStringLiteral("1:02:05"));
    EXPECT_EQ(film.title, QStringLiteral("Kribi"));
    // Ogg keeps the words with the sound; a cover is no film.
    const Facts song = ofMedia(R"({"streams":[{"codec_type":"audio","duration":"65.02","tags":{"TITLE":"Soul Makossa","ARTIST":"Manu\nDibango","ALBUM":"Soul"}},
        {"codec_type":"video","width":500,"height":500,"disposition":{"attached_pic":1}}],"format":{}})");
    EXPECT_TRUE(song.frame.isEmpty());
    EXPECT_EQ(shownAs(song, "duration"), QStringLiteral("1:05"));
    EXPECT_EQ(shownAs(song, "title"), QStringLiteral("Soul Makossa"));
    EXPECT_EQ(shownAs(song, "artist"), QStringLiteral("Manu Dibango"));
    EXPECT_EQ(shownAs(song, "album"), QStringLiteral("Soul"));
    for (const QByteArray &odd : {QByteArray(), QByteArray("[]"), QByteArray("{\"format\":{\"duration\":\"N/A\"}}"), QByteArray("{\"format\":{\"duration\":\"-4\"}}"), QByteArray("{\"format\":{\"duration\":\"inf\"}}")})
        EXPECT_TRUE(shown(ofMedia(odd), QLocale::c(), QDateTime::currentDateTime()).isEmpty()) << odd.constData();
}

TEST(FileFacts, APdfSaysItsPages)
{
    const Facts f = ofPdf("{\"pages\":1204,\"title\":\"Le rapport\",\"author\":\"A. Mbarga\"}");
    EXPECT_EQ(shownAs(f, "pages", QLocale(QLocale::English)), QStringLiteral("1,204"));
    EXPECT_EQ(shownAs(f, "title"), QStringLiteral("Le rapport"));
    const QVariantList rows = shown(f, QLocale::c(), QDateTime::currentDateTime());
    ASSERT_EQ(rows.size(), 3);
    EXPECT_FALSE(rows.at(0).toMap().value(QStringLiteral("more")).toBool());
    EXPECT_TRUE(rows.at(1).toMap().value(QStringLiteral("more")).toBool()) << "often the name of a template: for Show More";
    EXPECT_EQ(rows.at(2).toMap().value(QStringLiteral("label")).toString(), QStringLiteral("Author"));
    EXPECT_TRUE(shown(ofPdf("{\"pages\":-3}"), QLocale::c(), QDateTime::currentDateTime()).isEmpty());
}

TEST(FileFacts, WhatReadsAFile)
{
    EXPECT_EQ(readerFor(QStringLiteral("image/jpeg")), Reader::Picture);
    EXPECT_EQ(readerFor(QStringLiteral("image/x-canon-cr2")), Reader::Picture);
    EXPECT_EQ(readerFor(QStringLiteral("video/x-matroska")), Reader::Media);
    EXPECT_EQ(readerFor(QStringLiteral("audio/flac")), Reader::Media);
    EXPECT_EQ(readerFor(QStringLiteral("application/pdf")), Reader::Pdf);
    // A list names other files, or addresses of the network: nothing follows it.
    for (const char *none : {"audio/x-mpegurl", "application/vnd.apple.mpegurl", "audio/x-scpls", "audio/midi", "image/svg+xml", "text/plain", "application/zip", "inode/directory"})
        EXPECT_EQ(readerFor(QString::fromLatin1(none)), Reader::None) << none;
}

TEST(FileFacts, TheProgramsSeeTheFileAlone)
{
    const auto after = [](const QStringList &c, const QString &name) {
        QStringList out;
        for (qsizetype i = 0; i + 1 < c.size(); ++i) {
            if (c.at(i) == name)
                out << c.at(i + 1);
        }
        return out;
    };
    const QString installed = QStringLiteral("/usr/lib/grassfield/grassfield-pdf-facts");
    for (const Reader reader : {Reader::Media, Reader::Pdf}) {
        const QStringList c = command(reader, 11, 12, installed);
        EXPECT_EQ(c.constFirst(), QStringLiteral("/usr/bin/bwrap"));
        for (const char *needed : {"--unshare-user", "--unshare-net", "--unshare-pid", "--unshare-ipc", "--disable-userns", "--die-with-parent", "--new-session", "--clearenv"})
            EXPECT_TRUE(c.contains(QLatin1String(needed))) << needed;
        for (const char *weak : {"--unshare-all", "--share-net", "--unshare-user-try", "--bind", "--dev-bind", "--bind-try", "--bind-fd", "--tmpfs", "--dir"})
            EXPECT_FALSE(c.contains(QLatin1String(weak))) << weak;
        EXPECT_EQ(after(c, QStringLiteral("--ro-bind")), QStringList{QStringLiteral("/usr")});
        EXPECT_EQ(after(c, QStringLiteral("--ro-bind-try")), QStringList{QStringLiteral("/etc/ld.so.cache")});
        EXPECT_EQ(after(c, QStringLiteral("--ro-bind-fd")), QStringList{QStringLiteral("11")});
        EXPECT_EQ(after(c, QStringLiteral("--seccomp")), QStringList{QStringLiteral("12")});
        EXPECT_EQ(after(c, QStringLiteral("--remount-ro")), (QStringList{QStringLiteral("/dev"), QStringLiteral("/")}));
        EXPECT_EQ(c.constLast(), QStringLiteral("/file"));
    }
    EXPECT_EQ(after(command(Reader::Pdf, 3, 4, QStringLiteral("/home/me/build/grassfield-pdf-facts")), QStringLiteral("--ro-bind")).size(), 2) << "a development build's own";
    const QStringList media = command(Reader::Media, 3, 4, {});
    EXPECT_EQ(after(media, QStringLiteral("-protocol_whitelist")), QStringList{QStringLiteral("file")});
    const QStringList containers = after(media, QStringLiteral("-format_whitelist")).value(0).split(QLatin1Char(','));
    for (const char *list : {"hls", "dash", "concat", "image2", "sdp", "lavfi"})
        EXPECT_FALSE(containers.contains(QLatin1String(list))) << list;
    EXPECT_TRUE(command(Reader::Picture, 3, 4, installed).isEmpty());
}
