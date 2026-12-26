#include "insertion.h"
#include "cliplogic.h"
#include "helper.h"

#include <QSocketNotifier>

#include <cerrno>

#include <dirent.h>
#include <fcntl.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>

struct Insertion::Writer {
    int fd = -1;
    QByteArray bytes;
    qsizetype written = 0;
    QSocketNotifier *notifier = nullptr;
    QTimer *deadline = nullptr;
};

Insertion::Insertion(QByteArray display, QString glyph, Output output, Quit quit, QObject *parent)
    : QObject(parent)
    , m_display(std::move(display))
    , m_glyph(std::move(glyph))
    , m_output(std::move(output))
    , m_quit(std::move(quit))
{
    for (QTimer *t : {&m_keepDeadline, &m_quiet, &m_unread})
        t->setSingleShot(true);
    connect(&m_keepDeadline, &QTimer::timeout, this, [this] {
        if (m_state == State::Keeping)
            take(); // with what was read in time
    });
    connect(&m_quiet, &QTimer::timeout, this, [this] { giveBack("DONE read"); });
    connect(&m_unread, &QTimer::timeout, this, [this] { giveBack(m_read ? "DONE read" : m_sent ? "DONE unread" : "DONE cancelled"); });
}

Insertion::~Insertion()
{
    readEnded(false);
    while (!m_writers.isEmpty())
        closeWriter(m_writers.first());
    if (m_wl)
        m_wl->release(m_offer);
}

int Insertion::start()
{
    QString error;
    const int fd = WaylandClipboard::connectSocket(m_display, &error);
    ucred peer {};
    socklen_t length = sizeof peer;
    if (fd >= 0 && ::getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &peer, &length) == 0)
        m_compositor = peer.pid;
    m_wl = new WaylandClipboard({
                                    {},
                                    [this](WaylandClipboard::Offer *offer, bool) { selection(offer); },
                                    [this](const QByteArray &mime, int out) { send(mime, out); },
                                    [this] { m_quit(0); }, // another copy took the clipboard: nothing to give back any more
                                    [this](const QString &) { m_quit(1); },
                                },
                                this);
    if (fd < 0 || !m_wl->start(fd, &error)) {
        m_output("ERROR " + error.toUtf8());
        return 1;
    }
    if (!m_wl->supported()) {
        m_output("UNSUPPORTED");
        return 3;
    }
    if (m_wl->compositorLocked()) {
        m_output("LOCKED");
        return 4;
    }
    m_keepDeadline.start(kKeepReadMs);
    m_wl->setCapturing(true); // the compositor answers with the selection as it is
    return 0;
}

void Insertion::command(const QByteArray &line)
{
    if (line == "CANCEL") {
        giveBack("DONE cancelled");
    } else if ((line == "SENT" || line.startsWith("SENT ")) && m_state == State::Lent) {
        m_sent = true;
        m_window = line.mid(5).toLongLong();
        m_unread.start(kUnreadMs);
    }
}

void Insertion::shellGone()
{
    m_output = [](const QByteArray &) {}; // nobody reads any more
    if (m_state != State::GivenBack)
        giveBack("");
}

// --- The former copy ----------------------------------------------------------------------------------------------------------

void Insertion::selection(WaylandClipboard::Offer *offer)
{
    const bool passing = offer && offer->types.contains(QByteArray(ClipLogic::kPassingType));
    if (m_state == State::Taking && passing) {
        m_wl->release(offer);
        m_state = State::Lent;
        m_unread.start(kKeysMs);
        m_output("READY");
        return;
    }
    if (m_state != State::Keeping) {
        m_wl->release(offer);
        return;
    }
    // The first selection, or one newer than the one being read: this one is the copy to give back.
    readEnded(false);
    m_wl->release(m_offer);
    m_offer = nullptr;
    m_kept.clear();
    m_keptBytes = 0;
    if (!offer) {
        take();
        return;
    }
    const ClipLogic::Plan plan = ClipLogic::plan(offer->types, offer->tooMany);
    if (plan.refusal == ClipLogic::Refusal::Secret) {
        m_wl->release(offer);
        // A password is never read, so it is not given back either. The glyph of the insertion before this one is marked the same way:
        // the copy it replaced comes back in a moment.
        if (!passing)
            take();
        return;
    }
    m_offer = offer;
    // The types the history reads come first, then the application's own ones, while there is time and room.
    m_toRead = plan.reads();
    for (const QByteArray &t : std::as_const(offer->types)) {
        if (!m_toRead.contains(t) && t != ClipLogic::kPassingType && t != ClipLogic::kMarkerType && t != "TARGETS" && t != "MULTIPLE" && t != "TIMESTAMP"
            && t != "SAVE_TARGETS" && t != "DELETE")
            m_toRead << t;
    }
    readNext();
}

void Insertion::readNext()
{
    while (!m_toRead.isEmpty()) {
        m_type = m_toRead.takeFirst();
        m_bytes.clear();
        m_fd = m_wl->receive(m_offer, m_type);
        if (m_fd < 0)
            continue;
        m_notifier = new QSocketNotifier(m_fd, QSocketNotifier::Read, this);
        connect(m_notifier, &QSocketNotifier::activated, this, [this] { readable(); });
        return;
    }
    take();
}

void Insertion::readable()
{
    char chunk[65536];
    for (;;) {
        const ssize_t n = ::read(m_fd, chunk, sizeof chunk);
        if (n > 0) {
            m_bytes.append(chunk, qsizetype(n));
            if (m_keptBytes + m_bytes.size() <= kKeepBytes)
                continue;
        } else if (n < 0 && errno == EINTR) {
            continue;
        } else if (n < 0 && errno == EAGAIN) {
            return;
        }
        readEnded(n == 0);
        readNext();
        return;
    }
}

// Ends the read that runs, if one does; `whole`: its type is kept.
void Insertion::readEnded(bool whole)
{
    if (m_fd < 0)
        return;
    delete m_notifier;
    m_notifier = nullptr;
    ::close(m_fd);
    m_fd = -1;
    if (whole && !m_bytes.isEmpty()) {
        m_kept << qMakePair(m_type, m_bytes);
        m_keptBytes += m_bytes.size();
    }
    m_bytes.clear();
}

// --- The glyph ----------------------------------------------------------------------------------------------------------------

void Insertion::take()
{
    m_keepDeadline.stop();
    readEnded(false);
    m_wl->release(m_offer);
    m_offer = nullptr;
    m_state = State::Taking;
    // UTF-8 only: a glyph has no Latin-1 form. Marked as a password is, so that no clipboard history keeps it (this one knows it by
    // kPassingType).
    if (!m_wl->setSelection({"text/plain;charset=utf-8", "UTF8_STRING", "text/plain", "x-kde-passwordManagerHint", ClipLogic::kPassingType}))
        m_quit(1);
}

void Insertion::send(const QByteArray &mime, int fd)
{
    QByteArray bytes;
    if (m_state == State::GivenBack) {
        for (const auto &part : std::as_const(m_kept)) {
            if (part.first == mime)
                bytes = part.second;
        }
    } else if (mime == "x-kde-passwordManagerHint") {
        bytes = "secret";
    } else if (mime != ClipLogic::kPassingType) {
        bytes = m_glyph.toUtf8();
        // A read before the keys is someone else's, not the window's, and so may be one after them: an input method or a clipboard
        // manager reads every new copy, a moment late on a busy computer.
        if (m_sent && askedByWindow(fd)) {
            m_read = true;
            m_quiet.start(kQuietMs);
        }
    }
    if (bytes.isEmpty()) {
        ::close(fd);
        return;
    }
    ::fcntl(fd, F_SETFL, ::fcntl(fd, F_GETFL) | O_NONBLOCK);
    ::fcntl(fd, F_SETFD, FD_CLOEXEC);
    auto *w = new Writer;
    w->fd = fd;
    w->bytes = bytes;
    w->notifier = new QSocketNotifier(fd, QSocketNotifier::Write, this);
    w->deadline = new QTimer(this);
    w->deadline->setSingleShot(true);
    m_writers << w;
    connect(w->deadline, &QTimer::timeout, this, [this, w] { closeWriter(w); }); // a reader that stopped reading
    connect(w->notifier, &QSocketNotifier::activated, this, [this, w] {
        while (w->written < w->bytes.size()) {
            const ssize_t n = ::write(w->fd, w->bytes.constData() + w->written, size_t(w->bytes.size() - w->written));
            if (n < 0 && errno == EINTR)
                continue;
            if (n < 0 && errno == EAGAIN) {
                w->deadline->start(int(ClipLogic::kWriterIdleMs));
                return;
            }
            if (n <= 0)
                break;
            w->written += n;
        }
        closeWriter(w);
    });
    w->deadline->start(int(ClipLogic::kWriterIdleMs));
}

bool Insertion::askedByWindow(int fd) const
{
    struct stat pipe {};
    if (m_window <= 1 || ::fstat(fd, &pipe) != 0 || !S_ISFIFO(pipe.st_mode))
        return true;
    const QByteArray name = "pipe:[" + QByteArray::number(qulonglong(pipe.st_ino)) + ']';
    for (const qint64 pid : {m_window, m_compositor}) {
        DIR *folder = pid > 1 ? ::opendir(("/proc/" + QByteArray::number(pid) + "/fd").constData()) : nullptr;
        if (!folder) {
            if (pid == m_window)
                return true; // it cannot be looked at (a sandbox, another user's): any read counts
            continue;
        }
        bool reads = false;
        while (const dirent *entry = reads ? nullptr : ::readdir(folder)) {
            char target[64];
            const ssize_t n = ::readlinkat(::dirfd(folder), entry->d_name, target, sizeof target);
            struct stat link {};
            // The end that reads: the compositor holds the other one for an instant, whoever asked.
            reads = n > 0 && QByteArrayView(target, n) == name && ::fstatat(::dirfd(folder), entry->d_name, &link, AT_SYMLINK_NOFOLLOW) == 0
                && (link.st_mode & S_IRUSR);
        }
        ::closedir(folder);
        if (reads)
            return true;
    }
    return false;
}

void Insertion::closeWriter(Writer *w)
{
    if (!m_writers.removeOne(w))
        return;
    w->notifier->setEnabled(false);
    w->notifier->deleteLater();
    w->deadline->deleteLater();
    ::close(w->fd);
    delete w;
}

// The end of the loan: the former copy goes back on the clipboard, and this process serves it until another one is made (as every
// application serves what was copied from it).
void Insertion::giveBack(const char *outcome)
{
    if (m_state == State::GivenBack)
        return;
    const bool lent = m_state == State::Lent || m_state == State::Taking;
    m_keepDeadline.stop();
    m_quiet.stop();
    m_unread.stop();
    m_state = State::GivenBack;
    m_output(outcome);
    if (!lent || m_kept.isEmpty()) {
        m_quit(0); // nothing was taken, or nothing was there: the clipboard is empty again as this process ends
        return;
    }
    QList<QByteArray> types;
    for (const auto &part : std::as_const(m_kept))
        types << part.first;
    types << ClipLogic::kPassingType;
    if (!m_wl->setSelection(types)) {
        m_quit(1);
        return;
    }
    QTimer::singleShot(Helper::kKeepMs, this, [this] { m_quit(0); });
}
