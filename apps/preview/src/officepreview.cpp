#include "officepreview.h"

#include "runmode.h"

#include <QDebug>
#include <QDir>
#include <QFileInfo>
#include <QLocale>
#include <QMimeDatabase>
#include <QProcess>
#include <QStandardPaths>

#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

using namespace preview::office;

namespace {

// Documents whose pages are kept for the way back.
constexpr int kKept = 4;

// The user's systemd answers here: it can bound the memory of the whole.
bool hasScopes()
{
    return QFileInfo::exists(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/systemd/private"));
}

// `bytes` as a descriptor to read, in memory.
int inMemory(const char *name, const QByteArray &bytes)
{
    const int fd = ::memfd_create(name, MFD_CLOEXEC);
    if (fd < 0)
        return -1;
    if (::write(fd, bytes.constData(), size_t(bytes.size())) != ssize_t(bytes.size()) || ::lseek(fd, 0, SEEK_SET) != 0) {
        ::close(fd);
        return -1;
    }
    return fd;
}

} // namespace

OfficePreview::OfficePreview(QObject *parent)
    : OfficePreview(Means(), parent)
{
}

OfficePreview::OfficePreview(Means means, QObject *parent)
    : QObject(parent)
    , m_means(std::move(means))
{
    m_settle.setSingleShot(true);
    connect(&m_settle, &QTimer::timeout, this, &OfficePreview::start);
    m_deadline.setSingleShot(true);
    connect(&m_deadline, &QTimer::timeout, this, [this] { end({}, tr("This document takes too long to show.")); });
}

OfficePreview::~OfficePreview()
{
    m_waited = false;
    stop();
}

QString OfficePreview::missing()
{
    if (!QFileInfo(QStringLiteral("/usr/bin/soffice")).isExecutable())
        return tr("LibreOffice shows the content of these documents. It is not installed.");
    const bool confined = QFileInfo(QStringLiteral("/usr/bin/bwrap")).isExecutable() && !refusedCalls().isEmpty() && (hasScopes() || grassfield::apps::runmode::dev());
    return confined ? QString() : tr("This document can’t be read safely on this computer, so its content is not shown.");
}

QString OfficePreview::folder()
{
    if (!m_folder || !m_folder->isValid()) {
        const QString runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
        m_folder = std::make_unique<QTemporaryDir>((runtime.isEmpty() ? QDir::tempPath() : runtime) + QStringLiteral("/grassfield-preview-XXXXXX"));
    }
    return m_folder->isValid() ? m_folder->path() : QString();
}

int OfficePreview::request(const QString &path)
{
    cancel();
    m_waited = true;
    const QFileInfo info(path);
    m_current = {path, info.lastModified(), info.size(), {}};
    m_settle.start(m_means.settleMs);
    return ++m_request;
}

void OfficePreview::cancel()
{
    m_waited = false;
    stop();
}

void OfficePreview::stop()
{
    m_settle.stop();
    m_deadline.stop();
    if (QProcess *process = std::exchange(m_process, nullptr)) {
        process->disconnect(this);
        connect(process, &QProcess::finished, process, &QObject::deleteLater);
        process->kill(); // bubblewrap ends everything it holds with it
    }
    if (m_out && m_current.pages.isEmpty())
        m_out->remove();
    m_out.reset();
}

void OfficePreview::end(const QString &pages, const QString &error)
{
    m_current.pages = pages;
    stop();
    if (std::exchange(m_waited, false))
        emit done(m_request, pages, error);
}

void OfficePreview::start()
{
    for (qsizetype i = 0; i < m_made.size(); ++i) {
        const Made made = m_made.at(i);
        if (made.path == m_current.path && made.changed == m_current.changed && made.size == m_current.size && QFileInfo::exists(made.pages)) {
            m_made.move(i, 0);
            end(made.pages, {});
            return;
        }
    }
    const QString broken = tr("This document can’t be shown. It may be damaged, or protected by a password.");
    // The document as it is now: its name is never read again.
    Descriptors fds;
    fds.document = ::open(QFile::encodeName(m_current.path).constData(), O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOCTTY);
    struct stat is{};
    const bool readable = fds.document >= 0 && ::fstat(fds.document, &is) == 0 && S_ISREG(is.st_mode) && is.st_size <= kMaxDocumentBytes;
    QByteArray first(kStartBytes, '\0');
    first.resize(readable ? qMax<ssize_t>(0, ::pread(fds.document, first.data(), size_t(first.size()), 0)) : 0);
    const auto format = formatOf(QMimeDatabase().mimeTypeForFile(m_current.path, QMimeDatabase::MatchDefault).name(), first);
    fds.settings = inMemory("settings", settings());
    fds.calls = inMemory("calls", refusedCalls());
    const auto close = [&fds] {
        for (const int fd : {fds.document, fds.settings, fds.calls}) {
            if (fd >= 0)
                ::close(fd);
        }
    };
    const QString into = folder();
    if (!readable || fds.settings < 0 || fds.calls < 0 || into.isEmpty()) {
        close();
        end({}, readable ? tr("This document can’t be read safely on this computer, so its content is not shown.") : tr("This file cannot be read."));
        return;
    }
    if (!format) {
        close();
        end({}, broken);
        return;
    }
    m_out = std::make_unique<QFile>(into + QStringLiteral("/%1.pdf").arg(++m_count));
    if (!m_out->open(QIODevice::ReadWrite | QIODevice::NewOnly, QFileDevice::ReadOwner | QFileDevice::WriteOwner)) {
        close();
        end({}, tr("This document can’t be read safely on this computer, so its content is not shown."));
        return;
    }
    const QStringList command = m_means.command ? m_means.command(*format, fds)
                                                : preview::office::command(*format, fds, hasScopes(),
                                                                           QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/fonts"),
                                                                           qEnvironmentVariable("LANG"));
    auto *process = new QProcess(this);
    m_process = process;
    process->setProcessChannelMode(QProcess::ForwardedErrorChannel); // what bubblewrap could not do goes to the journal
    process->setStandardInputFile(QProcess::nullDevice());
    process->setChildProcessModifier([fds] { confineCaller(fds); });
    connect(process, &QProcess::readyReadStandardOutput, this, &OfficePreview::read);
    connect(process, &QProcess::errorOccurred, this, [this, broken](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            end({}, broken);
    });
    connect(process, &QProcess::finished, this, [this, broken](int code, QProcess::ExitStatus status) {
        read();
        if (!m_process)
            return; // too much of it: said already
        const bool written = m_out->flush() && m_out->seek(0) && m_out->read(5) == "%PDF-";
        if (status != QProcess::NormalExit || code != 0 || !written) {
            qWarning().noquote() << "preview: LibreOffice gave no pages, code" << code;
            end({}, broken);
            return;
        }
        m_current.pages = m_out->fileName();
        m_made.prepend(m_current);
        while (m_made.size() > kKept)
            QFile::remove(m_made.takeLast().pages);
        end(m_current.pages, {});
    });
    m_deadline.start(m_means.deadlineMs);
    process->start(command.constFirst(), command.mid(1));
    close(); // the child has its own
}

void OfficePreview::read()
{
    if (!m_process || !m_out)
        return;
    const QByteArray bytes = m_process->readAllStandardOutput();
    if (m_out->size() + bytes.size() > m_means.maxBytes || m_out->write(bytes) != bytes.size())
        end({}, tr("This document is too large to show here."));
}
