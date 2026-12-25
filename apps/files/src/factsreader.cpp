#include "factsreader.h"

#include "confine.h"
#include "folderstylestore.h"
#include "imagesize.h"
#include "runmode.h"
#include "workers.h"

#include <QCoreApplication>
#include <QFile>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QProcess>

#include <utility>

#include <sys/stat.h>
#include <unistd.h>

namespace confine = grassfield::apps::confine;

namespace
{
// The program that reads a PDF: installed beside Grassfield's others; in a development session, the one built next to Files or named
// by GRASSFIELD_PDF_FACTS.
QString pdfProgram()
{
    const QString named = grassfield::apps::runmode::devValue("PDF_FACTS");
    if (!named.isEmpty())
        return named;
    const QString sibling = QCoreApplication::applicationDirPath() + QStringLiteral("/grassfield-pdf-facts");
    return grassfield::apps::runmode::dev() && QFileInfo(sibling).isExecutable() ? sibling : QStringLiteral("/usr/lib/grassfield/grassfield-pdf-facts");
}

// What the worker found: the facts, or the file open for the program that reads it.
struct Found {
    FileFacts::Reader reader = FileFacts::Reader::None;
    FileFacts::Facts facts;
    int fd = -1;
    ~Found()
    {
        if (fd >= 0)
            ::close(fd);
    }
};

void look(const QString &path, Found *found)
{
    const FolderStyleStore::Mounts mounts = FolderStyleStore::Mounts::system();
    struct stat checked{};
    QString resolved;
    if (ImageSize::check(path, mounts, &checked, &resolved) != ImageSize::Refusal::None)
        return;
    const int fd = ImageSize::openChecked(resolved, checked);
    if (fd < 0)
        return;
    // Its name says what it is, as in the window; its first bytes when the name says nothing.
    QMimeDatabase types;
    QMimeType type = types.mimeTypeForFile(path, QMimeDatabase::MatchExtension);
    if (type.isDefault()) {
        QByteArray start(4096, '\0');
        start.resize(qMax<ssize_t>(0, ::pread(fd, start.data(), size_t(start.size()), 0)));
        type = types.mimeTypeForData(start);
    }
    found->reader = FileFacts::readerFor(type.name());
    if (found->reader == FileFacts::Reader::Media || found->reader == FileFacts::Reader::Pdf) {
        found->fd = fd;
        return;
    }
    QFile file;
    if (found->reader == FileFacts::Reader::Picture && file.open(fd, QIODevice::ReadOnly)) {
        found->facts = FileFacts::ofPicture(&file);
        found->facts.frame = ImageSize::read(path, mounts);
    }
    file.close();
    ::close(fd);
}
} // namespace

FactsReader::FactsReader(QObject *parent)
    : FactsReader(Means(), parent)
{
}

FactsReader::FactsReader(Means means, QObject *parent)
    : QObject(parent)
    , m_means(std::move(means))
{
    m_settle.setSingleShot(true);
    connect(&m_settle, &QTimer::timeout, this, &FactsReader::next);
    m_deadline.setSingleShot(true);
    connect(&m_deadline, &QTimer::timeout, this, [this] { end({}); });
}

FactsReader::~FactsReader()
{
    for (const Waiting &w : std::as_const(m_waiting))
        ::close(w.fd);
    if (m_process) {
        m_process->disconnect(this);
        m_process->kill(); // bubblewrap ends what it holds with it
        m_process->waitForFinished(1000);
    }
}

QVariantList FactsReader::of(const QString &path, const QString &stamp)
{
    if (path.isEmpty())
        return {};
    const auto it = m_kept.constFind(path);
    if (it != m_kept.cend() && it->stamp == stamp)
        return it->shown;
    // Changed since: what it said stays in sight until it is read again.
    const QVariantList before = it != m_kept.cend() ? it->shown : QVariantList();
    if (m_kept.size() >= kMaxKept)
        m_kept.clear();
    m_kept.insert(path, {stamp, true, before});
    const auto found = std::make_shared<Found>();
    Workers::run(
        this, [path, found] { look(path, found.get()); },
        [this, path, stamp, found] {
            if (found->fd < 0) {
                keep(path, stamp, found->facts);
                return;
            }
            m_waiting.prepend({path, stamp, found->reader, std::exchange(found->fd, -1)});
            while (m_waiting.size() > kMaxWaiting) { // passed over long ago: read when it is shown again
                const Waiting w = m_waiting.takeLast();
                ::close(w.fd);
                m_kept.remove(w.path);
            }
            if (!m_process)
                m_settle.start(m_means.settleMs);
        });
    return before;
}

void FactsReader::keep(const QString &path, const QString &stamp, const FileFacts::Facts &facts)
{
    const auto it = m_kept.find(path);
    if (it == m_kept.end() || it->stamp != stamp)
        return; // changed meanwhile: another read is on its way
    it->pending = false;
    const QVariantList shown = FileFacts::shown(facts, QLocale(), QDateTime::currentDateTime());
    if (std::exchange(it->shown, shown) != shown)
        emit changed();
}

void FactsReader::next()
{
    if (m_process || m_waiting.isEmpty())
        return;
    m_current = m_waiting.takeFirst();
    m_answer.clear();
    const int calls = confine::inMemory("calls", confine::refusedCalls());
    const QStringList command = m_means.command ? m_means.command(m_current.reader, m_current.fd, calls) : FileFacts::command(m_current.reader, m_current.fd, calls, pdfProgram());
    // Nothing is read outside the sandbox: without bubblewrap, or on a processor no list of calls is written for, there are no facts.
    if (calls < 0 || confine::refusedCalls().isEmpty() || !QFileInfo(command.value(0)).isExecutable()) {
        if (calls >= 0)
            ::close(calls);
        end({});
        return;
    }
    auto *process = new QProcess(this);
    m_process = process;
    process->setStandardInputFile(QProcess::nullDevice());
    process->setStandardErrorFile(QProcess::nullDevice()); // what is wrong with a file received is not worth a line in the journal
    process->setChildProcessModifier([file = m_current.fd, calls] { confine::caller({FileFacts::kDataBytes, FileFacts::kCpuSeconds}, {file, calls, -1}); });
    const auto read = [this, process] {
        m_answer += process->readAllStandardOutput();
        return m_answer.size() <= FileFacts::kAnswerBytes;
    };
    connect(process, &QProcess::readyReadStandardOutput, this, [this, read] {
        if (!read())
            end({});
    });
    connect(process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            end({});
    });
    connect(process, &QProcess::finished, this, [this, read](int code, QProcess::ExitStatus status) {
        const bool well = read() && status == QProcess::NormalExit && code == 0;
        end(!well ? FileFacts::Facts() : m_current.reader == FileFacts::Reader::Pdf ? FileFacts::ofPdf(m_answer) : FileFacts::ofMedia(m_answer));
    });
    m_deadline.start(m_means.deadlineMs);
    process->start(command.constFirst(), command.mid(1));
    ::close(calls); // the child has its own
}

void FactsReader::end(const FileFacts::Facts &facts)
{
    m_deadline.stop();
    if (QProcess *process = m_process.data()) {
        m_process.clear();
        process->disconnect(this);
        if (process->state() == QProcess::NotRunning) {
            process->deleteLater();
        } else {
            connect(process, &QProcess::finished, process, &QObject::deleteLater);
            process->kill();
        }
    }
    if (m_current.fd >= 0)
        ::close(std::exchange(m_current.fd, -1));
    keep(m_current.path, m_current.stamp, facts);
    if (!m_waiting.isEmpty())
        m_settle.start(m_means.settleMs);
}
