#include "archivecontents.h"

#include "confine.h"
#include "filelogic.h"

#include <QCollator>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QLocale>
#include <QMimeDatabase>
#include <QProcess>

#include <algorithm>
#include <limits>
#include <utility>
#include <vector>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace confine = grassfield::apps::confine;

namespace preview::archive {

namespace {

// bsdtar writes what doesn't print, and the backslash, as C does.
QByteArray plain(QByteArrayView text)
{
    QByteArray out;
    out.reserve(text.size());
    for (qsizetype i = 0; i < text.size(); ++i) {
        const char c = text.at(i);
        if (c != '\\' || i + 1 >= text.size()) {
            out += c;
            continue;
        }
        const char next = text.at(++i);
        static constexpr char letters[] = "abfnrtv\\";
        static constexpr char bytes[] = "\a\b\f\n\r\t\v\\";
        if (const char *at = std::find(letters, letters + 8, next); at != letters + 8) {
            out += bytes[at - letters];
        } else if (next >= '0' && next <= '3' && i + 2 < text.size()) {
            out += char(((next - '0') << 6) | ((text.at(i + 1) - '0') << 3) | (text.at(i + 2) - '0'));
            i += 2;
        } else {
            out += next;
        }
    }
    return out;
}

struct Line {
    char type = '-';
    qint64 size = 0;
    QByteArray name;
};

// "-rw-r--r--  0 1000   1000       42 Dec 25 22:42 folder/name": the mode, the links, two numbers for the owner, the size (two numbers for a
// device), three words for the date, then the name.
bool readLine(QByteArrayView text, Line *line)
{
    qsizetype at = 0;
    const auto word = [&] {
        while (at < text.size() && text.at(at) == ' ')
            ++at;
        const qsizetype from = at;
        while (at < text.size() && text.at(at) != ' ')
            ++at;
        return text.sliced(from, at - from);
    };
    const QByteArrayView mode = word();
    if (mode.size() < 10)
        return false;
    line->type = mode.front();
    for (int i = 0; i < 3; ++i)
        word();
    const QByteArrayView size = word();
    if (size.endsWith(',')) // a device: "8, 1", or "8,1" as one word
        word();
    line->size = size.toLongLong();
    for (int i = 0; i < 3; ++i)
        word();
    if (at + 1 >= text.size())
        return false;
    QByteArrayView name = text.sliced(at + 1);
    // Where a link goes comes after its name.
    const auto until = [&name](QByteArrayView mark) {
        if (const qsizetype i = name.lastIndexOf(mark); i > 0)
            name = name.first(i);
    };
    if (line->type == 'l')
        until(" -> ");
    else if (line->type == 'h')
        until(" link to ");
    line->name = plain(name);
    return true;
}

struct Node {
    QString name;
    bool folder = false;
    qint64 size = 0;
    QHash<QString, int> held; // by name
};

} // namespace

Contents read(const QByteArray &listing)
{
    Contents out;
    std::vector<Node> nodes(1);
    nodes.front().folder = true;
    const auto inside = [&nodes](int folder, const QString &name) {
        if (const auto it = nodes[size_t(folder)].held.constFind(name); it != nodes[size_t(folder)].held.cend())
            return *it;
        const int made = int(nodes.size());
        nodes.push_back({name, false, 0, {}});
        nodes[size_t(folder)].held.insert(name, made);
        return made;
    };
    qsizetype from = 0;
    while (from < listing.size()) {
        const qsizetype to = listing.indexOf('\n', from);
        if (to < 0) { // cut: this line isn't whole
            out.whole = false;
            break;
        }
        Line line;
        const bool good = readLine(QByteArrayView(listing).sliced(from, to - from), &line);
        from = to + 1;
        if (!good)
            continue;
        if (int(nodes.size()) > kMaxItems) {
            out.whole = false;
            break;
        }
        QStringList parts = QString::fromUtf8(line.name).split(QLatin1Char('/'), Qt::SkipEmptyParts);
        parts.removeAll(QStringLiteral("."));
        if (parts.isEmpty())
            continue;
        if (parts.size() > kMaxDepth)
            parts = parts.first(kMaxDepth - 1) + QStringList{parts.mid(kMaxDepth - 1).join(QLatin1Char('/'))};
        int at = 0;
        for (qsizetype i = 0; i < parts.size(); ++i) {
            at = inside(at, parts.at(i));
            if (i + 1 < parts.size() || line.type == 'd')
                nodes[size_t(at)].folder = true; // an archive may leave its folders out
        }
        if (line.type != 'd')
            nodes[size_t(at)].size = qMax<qint64>(0, line.size);
    }
    for (size_t i = 1; i < nodes.size(); ++i) {
        ++(nodes[i].folder ? out.folders : out.files);
        if (!nodes[i].folder)
            out.bytes += qMin(nodes[i].size, std::numeric_limits<qint64>::max() - out.bytes);
    }
    QLocale locale;
    if (locale.language() == QLocale::C)
        locale = QLocale(QLocale::English, QLocale::UnitedStates);
    QCollator collator(locale);
    collator.setNumericMode(true);
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    const auto sorted = [&](int folder) {
        QList<int> held = nodes[size_t(folder)].held.values();
        std::sort(held.begin(), held.end(), [&](int a, int b) {
            const Node &x = nodes[size_t(a)], &y = nodes[size_t(b)];
            if (x.folder != y.folder)
                return x.folder;
            const int order = collator.compare(x.name, y.name);
            return order != 0 ? order < 0 : x.name < y.name;
        });
        return held;
    };
    // The rows from the top, without a call in a call: the next one is the last of `left`.
    QList<std::pair<int, int>> left;
    const auto put = [&](int folder, int depth) {
        const QList<int> held = sorted(folder);
        for (auto it = held.crbegin(); it != held.crend(); ++it)
            left.append({*it, depth});
    };
    put(0, 0);
    while (!left.isEmpty() && out.rows.size() < kMaxRows) {
        const auto [node, depth] = left.takeLast();
        const Node &n = nodes[size_t(node)];
        out.rows.append({n.name, depth, n.folder, n.size});
        if (n.folder)
            put(node, depth + 1);
    }
    return out;
}

QStringList command(int file, int calls)
{
    QStringList out = confine::bubblewrap(calls);
    out << QStringLiteral("--setenv") << QStringLiteral("LANG") << QStringLiteral("C.UTF-8");
    out << QStringLiteral("--ro-bind-fd") << QString::number(file) << QStringLiteral("/file");
    // Nowhere to write.
    out << QStringLiteral("--remount-ro") << QStringLiteral("/dev") << QStringLiteral("--remount-ro") << QStringLiteral("/") << QStringLiteral("--chdir") << QStringLiteral("/");
    return out << QStringLiteral("/usr/bin/bsdtar") << QStringLiteral("--numeric-owner") << QStringLiteral("-tvf") << QStringLiteral("/file");
}

} // namespace preview::archive

using namespace preview::archive;

ArchiveContents::ArchiveContents(QObject *parent)
    : ArchiveContents(Means(), parent)
{
}

ArchiveContents::ArchiveContents(Means means, QObject *parent)
    : QObject(parent)
    , m_means(std::move(means))
{
    m_pool.setMaxThreadCount(1);
    m_settle.setSingleShot(true);
    connect(&m_settle, &QTimer::timeout, this, &ArchiveContents::start);
    m_deadline.setSingleShot(true);
    connect(&m_deadline, &QTimer::timeout, this, [this] { end(false, true); });
}

ArchiveContents::~ArchiveContents()
{
    cancel();
    m_pool.clear();
    m_pool.waitForDone();
}

int ArchiveContents::request(const QString &path)
{
    cancel();
    m_waited = true;
    m_path = path;
    m_settle.start(m_means.settleMs);
    return m_request;
}

void ArchiveContents::cancel()
{
    ++m_request; // what a thread is putting in order says nothing
    m_waited = false;
    stop();
}

void ArchiveContents::stop()
{
    m_settle.stop();
    m_deadline.stop();
    if (QProcess *process = std::exchange(m_process, nullptr)) {
        process->disconnect(this);
        if (process->state() == QProcess::NotRunning) {
            process->deleteLater();
        } else {
            connect(process, &QProcess::finished, process, &QObject::deleteLater);
            process->kill(); // bubblewrap ends what it holds with it
        }
    }
}

void ArchiveContents::fail(const QString &error)
{
    stop();
    if (std::exchange(m_waited, false))
        emit done(m_request, {}, error);
}

void ArchiveContents::start()
{
    m_answer.clear();
    // The file as it is now: its name is never read again.
    const int file = ::open(QFile::encodeName(m_path).constData(), O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOCTTY);
    struct stat is{};
    if (file < 0 || ::fstat(file, &is) != 0 || !S_ISREG(is.st_mode)) {
        if (file >= 0)
            ::close(file);
        fail(tr("This file cannot be read."));
        return;
    }
    const int calls = confine::inMemory("calls", confine::refusedCalls());
    const QStringList command = m_means.command ? m_means.command(file, calls) : preview::archive::command(file, calls);
    // Nothing is read outside the sandbox.
    if (calls < 0 || confine::refusedCalls().isEmpty() || !QFileInfo(command.constFirst()).isExecutable()) {
        ::close(file);
        if (calls >= 0)
            ::close(calls);
        fail(tr("This archive can’t be read safely on this computer, so its content is not shown."));
        return;
    }
    auto *process = new QProcess(this);
    m_process = process;
    process->setStandardInputFile(QProcess::nullDevice());
    process->setStandardErrorFile(QProcess::nullDevice()); // what is wrong with a file received is not worth a line in the journal
    process->setChildProcessModifier([file, calls] { confine::caller({kDataBytes, kCpuSeconds}, {file, calls, -1}); });
    connect(process, &QProcess::readyReadStandardOutput, this, [this] {
        m_answer += m_process->readAllStandardOutput();
        if (m_answer.size() > m_means.answerBytes)
            end(false, true);
    });
    connect(process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            end(false, false);
    });
    connect(process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        m_answer += m_process->readAllStandardOutput();
        end(status == QProcess::NormalExit && code == 0, false);
    });
    m_deadline.start(m_means.deadlineMs);
    process->start(command.constFirst(), command.mid(1));
    ::close(file); // the child has its own
    ::close(calls);
}

void ArchiveContents::end(bool well, bool bounded)
{
    stop();
    if (!well && !m_answer.contains('\n')) {
        fail(bounded ? tr("This archive takes too long to read.") : tr("This archive can’t be read: it may be damaged, or protected by a password."));
        return;
    }
    const int request = m_request;
    m_pool.start([this, request, well, bounded, listing = std::exchange(m_answer, {})] {
        const Contents contents = preview::archive::read(listing);
        if (request != m_request)
            return;
        QVariantList rows;
        rows.reserve(contents.rows.size());
        const QMimeDatabase types;
        for (const Row &row : contents.rows) {
            const QMimeType type = row.folder ? QMimeType() : types.mimeTypeForFile(row.name, QMimeDatabase::MatchExtension);
            const QString icon = row.folder ? QStringLiteral("folder") : type.iconName() + QLatin1Char('/') + type.genericIconName() + QStringLiteral("/text-x-generic");
            rows.append(QVariantMap{{QStringLiteral("name"), row.name},
                                    {QStringLiteral("depth"), row.depth},
                                    {QStringLiteral("folder"), row.folder},
                                    {QStringLiteral("size"), row.folder ? QString() : FileLogic::formatSize(row.size)},
                                    {QStringLiteral("icon"), QStringLiteral("image://typeicon/") + icon}});
        }
        const QVariantMap answer{{QStringLiteral("rows"), rows},
                                 {QStringLiteral("files"), contents.files},
                                 {QStringLiteral("folders"), contents.folders},
                                 {QStringLiteral("weight"), FileLogic::formatSize(contents.bytes)},
                                 // Read, and not in the rows.
                                 {QStringLiteral("more"), contents.files + contents.folders - rows.size()},
                                 // "": all of it was read; "more": it goes on; "broken": a part can't be read.
                                 {QStringLiteral("left"), well && contents.whole ? QString() : well || bounded ? QStringLiteral("more") : QStringLiteral("broken")}};
        QMetaObject::invokeMethod(this, [this, request, answer] {
            if (request != m_request || !std::exchange(m_waited, false))
                return;
            if (answer.value(QStringLiteral("rows")).toList().isEmpty())
                emit done(request, {}, answer.value(QStringLiteral("left")).toString().isEmpty() ? tr("This archive is empty.") : tr("This archive can’t be read: it may be damaged, or protected by a password."));
            else
                emit done(request, answer, {});
        }, Qt::QueuedConnection);
    });
}
