#include "session.h"

#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QImage>
#include <QPointer>
#include <QThread>
#include <QUrl>
#include <cerrno>
#include <csignal>
#include <cstring>
#include <poll.h>
#include <sys/eventfd.h>
#include <sys/wait.h>
#include <thread>
#include <unistd.h>
#include <vector>

#ifndef GRASSFIELD_VERSION
#define GRASSFIELD_VERSION "unknown"
#endif

namespace terminal {

namespace {

constexpr int kChunk = 128 * 1024;             // parsed under one hold of the lock: about a millisecond
constexpr int kHoldMs = 1000;                  // a program may keep its frame this long
constexpr int kDrainMs = 250;                  // what a program left in the pipe is read this long after its end
constexpr int kEarlyMs = 1000;                 // a program that fails within this time keeps its pane (not a shell that showed its prompt)
constexpr int kAskedMs = 2000;                 // one that was asked to end may be the first to know that the session does: its pane waits
constexpr int kProgressMs = 15000;             // a progress nobody updates goes away (a shell without marks)
constexpr int kSearchMs = 4;                   // of one step of a search
constexpr int kSearchAgainMs = 250;            // output while a search is open: looked at again this often at most
constexpr int kIdleMs = 3000;                  // the history is compressed when nothing was printed for this long
constexpr qsizetype kClipboardMax = 1024 * 1024;
constexpr qsizetype kRepliesMax = 1024 * 1024; // that wait for the program to read them
constexpr quint64 kImagesMax = 256ull << 20;   // of decoded pixels, for one screen of one pane
constexpr size_t kHistoryBytesMax = 512u << 20;

Session *self(void *u)
{
    return static_cast<Session *>(u);
}

QString text(const GhosttyString &s)
{
    return QString::fromUtf8(reinterpret_cast<const char *>(s.ptr), qsizetype(s.len));
}

GhosttyString borrowed(const QByteArray &b)
{
    return {reinterpret_cast<const uint8_t *>(b.constData()), size_t(b.size())};
}

GhosttyColorRgb rgb(const QColor &c)
{
    return {uint8_t(c.red()), uint8_t(c.green()), uint8_t(c.blue())};
}

// The engine has no PNG decoder of its own; Qt's does the work. The allocator bounds what one image may take.
bool decodePng(void *, const GhosttyAllocator *allocator, const uint8_t *data, size_t length, GhosttySysImage *out)
{
    QImage image = QImage::fromData(data, int(qMin(length, size_t(INT_MAX))), "PNG");
    if (image.isNull())
        return false;
    image = image.convertToFormat(QImage::Format_RGBA8888);
    const size_t line = size_t(image.width()) * 4, bytes = line * size_t(image.height());
    uint8_t *pixels = ghostty_alloc(allocator, bytes);
    if (!pixels || image.isNull())
        return false;
    for (int y = 0; y < image.height(); ++y)
        std::memcpy(pixels + size_t(y) * line, image.constScanLine(y), line);
    out->width = uint32_t(image.width());
    out->height = uint32_t(image.height());
    out->data = pixels;
    out->data_len = bytes;
    return true;
}

QByteArray thisHost()
{
    char name[256] = {};
    ::gethostname(name, sizeof name - 1);
    return name;
}

} // namespace

QString Session::cleanText(const QString &in, int max)
{
    QString out;
    out.reserve(qMin(qsizetype(max), in.size()));
    bool space = false;
    for (const QChar c : in) {
        const char16_t u = c.unicode();
        // Marks that turn the direction of the text around them could make a name read as another.
        const bool direction = (u >= 0x202a && u <= 0x202e) || (u >= 0x2066 && u <= 0x2069) || u == 0x200e || u == 0x200f || u == 0x061c;
        if (c.isSpace() || c.category() == QChar::Other_Control || direction) {
            space = !out.isEmpty();
            continue;
        }
        if (space)
            out += QLatin1Char(' ');
        space = false;
        out += c;
        if (out.size() > max)
            break;
    }
    if (out.size() <= max)
        return out;
    qsizetype cut = max - 1;
    if (cut > 0 && out.at(cut - 1).isHighSurrogate())
        --cut;
    return out.left(cut).trimmed() + QChar(0x2026);
}

QString Session::reportedDirectory(const QByteArray &report, const QByteArray &host)
{
    QByteArray path = report;
    const qsizetype scheme = report.indexOf("://");
    if (scheme > 0) {
        const QByteArray name = report.left(scheme).toLower();
        if (name != "file" && name != "kitty-shell-cwd")
            return {};
        const QByteArray rest = report.mid(scheme + 3);
        const qsizetype slash = rest.indexOf('/');
        if (slash < 0)
            return {};
        const QByteArray from = rest.left(slash).toLower();
        if (!from.isEmpty() && from != "localhost" && from != host.toLower())
            return {};
        path = rest.mid(slash);
        if (name == "file") // the other scheme carries the path as it is
            path = QByteArray::fromPercentEncoding(path);
    }
    if (!path.startsWith('/') || path.contains('\0'))
        return {};
    return QDir::cleanPath(QFile::decodeName(path));
}

Session::Session(const Request &request, QObject *parent)
    : QObject(parent)
    , m_request(request)
{
    // Process-wide and not thread-safe: before the first terminal exists.
    static const bool once = [] {
        ghostty_sys_set(GHOSTTY_SYS_OPT_DECODE_PNG, reinterpret_cast<const void *>(&decodePng));
        return true;
    }();
    Q_UNUSED(once)
    ghostty_terminal_new(nullptr, &m_engine, uint16_t(m_size.columns), uint16_t(m_size.rows));
    ghostty_render_state_new(nullptr, &m_frame);
    const GhosttyRenderStateOverscan below{0, 1}; // the row that shows while the view stands between two
    ghostty_render_state_set(m_frame, GHOSTTY_RENDER_STATE_OPT_OVERSCAN, &below);
    ghostty_search_new(nullptr, &m_search, m_engine);
    m_directory = QFile::decodeName(request.directory);
    // A family or a flag is one character, two cells wide, as Unicode counts it.
    GhosttyTerminalModeConfig clusters{};
    clusters.mode = GHOSTTY_MODE_GRAPHEME_CLUSTER;
    clusters.value = true;
    ghostty_terminal_set(m_engine, GHOSTTY_TERMINAL_OPT_MODE_DEFAULT, &clusters);
    ghostty_terminal_set(m_engine, GHOSTTY_TERMINAL_OPT_MODE, &clusters);
    setCallbacks();
    setHistory(10000);

    m_holdTimer.setSingleShot(true);
    connect(&m_holdTimer, &QTimer::timeout, this, &Session::output);
    m_progressTimer.setSingleShot(true);
    m_progressTimer.setInterval(kProgressMs);
    connect(&m_progressTimer, &QTimer::timeout, this, [this] {
        m_progressState = 0;
        m_progress = -1;
        emit progressChanged();
    });
    m_searchTimer.setSingleShot(true);
    connect(&m_searchTimer, &QTimer::timeout, this, &Session::searchSome);
    m_idleTimer.setSingleShot(true);
    connect(&m_idleTimer, &QTimer::timeout, this, &Session::compressSome);
}

Session::~Session()
{
    stopReader();
    if (m_process.master >= 0)
        ::close(m_process.master); // the kernel hangs the program up
    for (const int fd : {m_process.process, m_process.failure, m_process.go}) {
        if (fd >= 0)
            ::close(fd);
    }
    if (m_process.pid > 0) {
        const pid_t pid = m_process.pid;
        ::kill(-pid, SIGHUP);
        // Collected when it ends, which a program may take its time to do; this thread waits for nothing.
        if (::waitpid(pid, nullptr, WNOHANG) == 0)
            std::thread([pid] { ::waitpid(pid, nullptr, 0); }).detach();
    }
    ghostty_search_free(m_search);
    ghostty_render_state_free(m_frame);
    ghostty_terminal_free(m_engine);
}

void Session::setCallbacks()
{
    const auto set = [this](GhosttyTerminalOption option, const void *value) { ghostty_terminal_set(m_engine, option, value); };
    set(GHOSTTY_TERMINAL_OPT_USERDATA, this);
    set(GHOSTTY_TERMINAL_OPT_WRITE_PTY, reinterpret_cast<const void *>(+[](GhosttyTerminal, void *u, const uint8_t *data, size_t n) {
        Session *s = self(u);
        const QByteArray bytes(reinterpret_cast<const char *>(data), qsizetype(n));
        if (s->m_catchReply && bytes.startsWith("\x1b]52;")) {
            s->m_caughtReply = true;
            return;
        }
        s->write(bytes, s->m_reader && QThread::currentThread() == s->m_reader.get());
    }));
    set(GHOSTTY_TERMINAL_OPT_BELL, reinterpret_cast<const void *>(+[](GhosttyTerminal, void *u) { ++self(u)->m_news.bells; }));
    set(GHOSTTY_TERMINAL_OPT_TITLE_CHANGED, reinterpret_cast<const void *>(+[](GhosttyTerminal t, void *u) {
        GhosttyString s{};
        ghostty_terminal_get(t, GHOSTTY_TERMINAL_DATA_TITLE, &s);
        self(u)->m_news.title = true;
        self(u)->m_news.titleText = text(s);
    }));
    set(GHOSTTY_TERMINAL_OPT_PWD_CHANGED, reinterpret_cast<const void *>(+[](GhosttyTerminal t, void *u) {
        static const QByteArray host = thisHost();
        GhosttyString s{};
        ghostty_terminal_get(t, GHOSTTY_TERMINAL_DATA_PWD, &s);
        self(u)->m_news.directory = true;
        self(u)->m_news.directoryText = reportedDirectory(QByteArray(reinterpret_cast<const char *>(s.ptr), qsizetype(s.len)), host);
    }));
    set(GHOSTTY_TERMINAL_OPT_PROGRESS_REPORT, reinterpret_cast<const void *>(+[](GhosttyTerminal, void *u, const GhosttyTerminalProgressReport *r) {
        News &n = self(u)->m_news;
        n.progress = true;
        n.progressState = int(r->state);
        n.progressValue = r->progress;
    }));
    set(GHOSTTY_TERMINAL_OPT_DESKTOP_NOTIFICATION, reinterpret_cast<const void *>(+[](GhosttyTerminal, void *u, const GhosttyTerminalDesktopNotification *n) {
        News &news = self(u)->m_news;
        if (news.notices.size() < 4)
            news.notices << Notice{text(n->title), text(n->body)};
    }));
    set(GHOSTTY_TERMINAL_OPT_SEMANTIC_PROMPT, reinterpret_cast<const void *>(+[](GhosttyTerminal, void *u, const GhosttyTerminalSemanticPrompt *e) {
        Session *s = self(u);
        News &n = s->m_news;
        if (e->kind == GHOSTTY_SEMANTIC_PROMPT_OUTPUT_START) {
            // Reading it off the screen takes a while: once for each time the lock is held, or a file full of this mark would keep the
            // interface waiting.
            const QString told = text(e->command);
            const bool look = told.isEmpty() && !std::exchange(s->m_looked, true);
            s->m_commandRuns = Session::cleanText(look ? s->typedCommand() : told, 512);
            s->m_commandClock.start();
            n.command = true;
            n.commandText = s->m_commandRuns;
        } else if (e->kind == GHOSTTY_SEMANTIC_PROMPT_COMMAND_END) {
            if (s->m_commandClock.isValid() && n.finished.size() < 8)
                n.finished << Finished{s->m_commandRuns, e->has_exit_code ? e->exit_code : -1, s->m_commandClock.elapsed()};
            s->m_commandClock.invalidate();
        } else if (e->kind == GHOSTTY_SEMANTIC_PROMPT_PROMPT_START && e->prompt_kind == GHOSTTY_SEMANTIC_PROMPT_PROMPT_PRIMARY) {
            // Back at the prompt: a title or a progress the last command left behind is not the shell's. What the prompt
            // itself sets comes after this mark.
            n.command = true;
            n.commandText.clear();
            n.title = true;
            n.titleText.clear();
            n.progress = true;
            n.progressState = 0;
            n.progressValue = -1;
        }
    }));
    set(GHOSTTY_TERMINAL_OPT_RESET, reinterpret_cast<const void *>(+[](GhosttyTerminal, void *u) {
        News &n = self(u)->m_news;
        n.title = true;
        n.titleText.clear();
    }));
    set(GHOSTTY_TERMINAL_OPT_RENDER_HOLD, reinterpret_cast<const void *>(+[](GhosttyTerminal t, void *u, bool held) {
        Session *s = self(u);
        if (held) {
            // This moment is the frame the program wants on screen until it lets go.
            const QMutexLocker frame(&s->m_frameLock);
            ghostty_render_state_update(s->m_frame, t);
            s->m_heldSince.start();
        }
        s->m_held = held;
    }));
    set(GHOSTTY_TERMINAL_OPT_CLIPBOARD_WRITE, reinterpret_cast<const void *>(+[](GhosttyTerminal, void *u, const GhosttyClipboardWrite *w) {
        Session *s = self(u);
        GhosttyClipboardWriteReply reply = GHOSTTY_INIT_SIZED(GhosttyClipboardWriteReply);
        reply.result = GHOSTTY_CLIPBOARD_WRITE_RESULT_DENIED;
        QString value;
        bool usable = w->contents_len == 0; // nothing: the program clears it
        for (size_t i = 0; i < w->contents_len && !usable; ++i) {
            const GhosttyClipboardContent &c = w->contents[i];
            if (text(c.mime).startsWith(QLatin1String("text/plain")) && c.data.len <= size_t(kClipboardMax)) {
                value = text(c.data);
                usable = true;
            }
        }
        if (usable && s->m_keyboard) {
            s->m_news.clipboard = true;
            s->m_news.clipboardPrimary = w->location != GHOSTTY_CLIPBOARD_LOCATION_STANDARD;
            s->m_news.clipboardText = value;
            reply.result = GHOSTTY_CLIPBOARD_WRITE_RESULT_SUCCESS;
        }
        w->reply(w, &reply);
    }));
    set(GHOSTTY_TERMINAL_OPT_CLIPBOARD_READ, reinterpret_cast<const void *>(+[](GhosttyTerminal, void *u, const GhosttyClipboardRead *r) {
        Session *s = self(u);
        GhosttyClipboardReadReply reply = GHOSTTY_INIT_SIZED(GhosttyClipboardReadReply);
        reply.result = GHOSTTY_CLIPBOARD_READ_RESULT_DENIED;
        static const QByteArray plain("text/plain");
        const GhosttyString mime = borrowed(plain);
        const GhosttyClipboardContent content{mime, borrowed(s->m_pasting)};
        if (r->granted) {
            // The person has just pasted, and the program asked to fetch the paste itself.
            reply.result = GHOSTTY_CLIPBOARD_READ_RESULT_SUCCESS;
            reply.contents = &content;
            reply.contents_len = 1;
            if (r->list) { // the list as well
                reply.available = &mime;
                reply.available_len = 1;
            }
            r->reply(r, &reply);
            return;
        }
        // Refused. When the person chose to be asked, the empty answer to an OSC 52 read is kept back: theirs comes later.
        s->m_caughtReply = false;
        s->m_catchReply = s->m_readAsks && s->m_keyboard;
        r->reply(r, &reply);
        s->m_catchReply = false;
        if (s->m_caughtReply)
            s->m_news.clipboardAsked = true;
    }));
    set(GHOSTTY_TERMINAL_OPT_SIZE, reinterpret_cast<const void *>(+[](GhosttyTerminal, void *u, GhosttySizeReportSize *out) -> bool {
        const Session *s = self(u);
        out->rows = uint16_t(s->m_size.rows);
        out->columns = uint16_t(s->m_size.columns);
        out->cell_width = uint32_t(s->m_cellWidth);
        out->cell_height = uint32_t(s->m_cellHeight);
        return true;
    }));
    set(GHOSTTY_TERMINAL_OPT_COLOR_SCHEME, reinterpret_cast<const void *>(+[](GhosttyTerminal, void *u, GhosttyColorScheme *out) -> bool {
        *out = self(u)->m_dark ? GHOSTTY_COLOR_SCHEME_DARK : GHOSTTY_COLOR_SCHEME_LIGHT;
        return true;
    }));
    set(GHOSTTY_TERMINAL_OPT_XTVERSION, reinterpret_cast<const void *>(+[](GhosttyTerminal, void *) -> GhosttyString {
        static const QByteArray name("grassfield-terminal " GRASSFIELD_VERSION);
        return borrowed(name);
    }));
    const size_t clipboardMax = size_t(kClipboardMax);
    set(GHOSTTY_TERMINAL_OPT_CLIPBOARD_WRITE_MAX_BYTES, &clipboardMax);
    // Images: in the sequence, or in a temporary file made for it. No other path may be read, and no shared memory: it is told by a name
    // that may be another program's, and reading it removes it (ADR-0078 section 7).
    set(GHOSTTY_TERMINAL_OPT_KITTY_IMAGE_STORAGE_LIMIT, &kImagesMax);
    const QByteArray temporary = QFile::encodeName(QDir::tempPath());
    const GhosttyString temporaryPath = borrowed(temporary);
    set(GHOSTTY_TERMINAL_OPT_KITTY_IMAGE_MEDIUM_TEMP_FILE, &temporaryPath);
    const bool no = false;
    set(GHOSTTY_TERMINAL_OPT_KITTY_IMAGE_MEDIUM_SHARED_MEM, &no);
    set(GHOSTTY_TERMINAL_OPT_KITTY_IMAGE_MEDIUM_FILE, &no);
}

// --- the program ---------------------------------------------------------------------------------------------------------

void Session::start()
{
    if (m_running || m_process.started())
        return;
    static const bool ownTerminfo = [] {
        const QStringList roots{QStringLiteral("/usr/share/terminfo"), QStringLiteral("/usr/lib/terminfo"), QStringLiteral("/etc/terminfo"), QDir::homePath() + QStringLiteral("/.terminfo")};
        for (const QString &root : roots) {
            if (QFileInfo::exists(root + QStringLiteral("/x/xterm-ghostty")))
                return true;
        }
        return false;
    }();
    ShellRequest r;
    r.command = m_request.command;
    r.shell = loginShell(m_request.environment);
    r.environment = m_request.environment;
    r.version = GRASSFIELD_VERSION;
    r.integration = m_request.integration;
    r.ownTerminfo = ownTerminfo;
    r.readable = [](const QByteArray &path) { return ::access(path.constData(), R_OK) == 0; };
    const ShellCommand command = prepareShell(r);
    const QByteArray term = environmentValue(command.environment, "TERM");
    const GhosttyString termName = borrowed(term);
    {
        Hold hold(this);
        ghostty_terminal_set(m_engine, GHOSTTY_TERMINAL_OPT_TERMINFO_NAME, &termName);
        m_news = News();
    }
    m_end = PtyEnd();
    m_endText.clear();
    m_lingers = false;
    PtySize size = m_size;
    size.width = m_size.columns * m_cellWidth;
    size.height = m_size.rows * m_cellHeight;
    if (m_wake < 0)
        m_wake = ::eventfd(0, EFD_CLOEXEC | EFD_NONBLOCK);
    if (m_wake < 0) { // no descriptor left: nothing could stop the reader
        PtyEnd end;
        end.startError = errno;
        ended(end);
        return;
    }
    m_process = startOnPty(command, m_request.directory, size, bool(m_request.adopt));
    m_sinceStart.start();
    if (!m_process.started()) {
        PtyEnd end;
        end.startError = m_process.error;
        ended(end);
        return;
    }
    if (m_request.adopt) {
        const pid_t pid = m_process.pid;
        m_request.adopt(pid, [guard = QPointer<Session>(this), pid] {
            if (guard && guard->m_process.pid == pid)
                letGo(guard->m_process);
        });
    }
    m_stop = false;
    m_running = true;
    m_reader.reset(QThread::create([this] { readLoop(); }));
    m_reader->setObjectName(QStringLiteral("terminal-reader"));
    m_reader->start();
    emit runningChanged();
}

void Session::restart()
{
    if (m_running)
        return;
    stopReader();
    if (m_process.master >= 0)
        ::close(m_process.master);
    m_process = PtyProcess();
    {
        Hold hold(this);
        ghostty_terminal_reset(m_engine);
    }
    m_out.clear(); // what the last program did not read is not for the next one
    start();
    emit output();
}

void Session::stopReader()
{
    if (m_reader) {
        m_stop = true;
        const uint64_t one = 1;
        [[maybe_unused]] const ssize_t n = ::write(m_wake, &one, sizeof one);
        m_reader->wait();
        m_reader.reset();
    }
    if (m_wake >= 0)
        ::close(m_wake);
    m_wake = -1;
}

void Session::write(const QByteArray &data, bool reply)
{
    if (data.isEmpty())
        return;
    QMutexLocker lock(&m_outLock);
    if (m_process.master < 0 || !m_running)
        return;
    if (reply && m_out.size() > kRepliesMax)
        return; // a program that asks and never reads
    qsizetype done = 0;
    if (m_out.isEmpty()) { // nothing waits before it: most writes end here
        const ssize_t n = ::write(m_process.master, data.constData(), size_t(data.size()));
        done = qMax(ssize_t(0), n);
    }
    if (done < data.size()) {
        m_out += data.mid(done);
        const uint64_t one = 1;
        [[maybe_unused]] const ssize_t n = ::write(m_wake, &one, sizeof one);
    }
}

void Session::readLoop()
{
    std::vector<uint8_t> buffer(kChunk);
    pollfd p[3] = {{m_process.master, POLLIN, 0}, {m_wake, POLLIN, 0}, {m_process.process, POLLIN, 0}};
    QElapsedTimer sinceEnd;
    while (!m_stop) {
        {
            QMutexLocker lock(&m_outLock);
            p[0].events = short(POLLIN | (m_out.isEmpty() ? 0 : POLLOUT));
        }
        const bool over = p[0].fd < 0 && p[2].fd < 0; // nothing left to say that it ended
        if (::poll(p, 3, sinceEnd.isValid() || over ? 0 : -1) < 0) {
            if (errno == EINTR)
                continue;
            break;
        }
        if (p[1].revents) {
            uint64_t count = 0;
            [[maybe_unused]] const ssize_t n = ::read(m_wake, &count, sizeof count);
        }
        if (p[0].fd >= 0 && (p[0].revents & POLLOUT)) {
            QMutexLocker lock(&m_outLock);
            const ssize_t n = ::write(p[0].fd, m_out.constData(), size_t(m_out.size()));
            if (n > 0)
                m_out.remove(0, n);
            else if (n < 0 && errno != EAGAIN && errno != EINTR)
                m_out.clear();
        }
        if ((p[2].revents || over) && !sinceEnd.isValid())
            sinceEnd.start();
        size_t have = 0;
        while (p[0].fd >= 0 && have + 4096 <= buffer.size()) {
            const ssize_t n = ::read(p[0].fd, buffer.data() + have, buffer.size() - have);
            if (n > 0) {
                have += size_t(n);
                continue;
            }
            if (n < 0 && errno == EINTR)
                continue;
            if (n == 0 || errno != EAGAIN)
                p[0].fd = -1; // nobody holds the other side any more; the program itself may go on
            break;
        }
        if (have) {
            while (m_wanted.load(std::memory_order_relaxed) > 0 && !m_stop) // a frame or a key waits: it goes first
                QThread::usleep(20);
            m_lock.lock();
            m_looked = false;
            ghostty_terminal_vt_write(m_engine, buffer.data(), have);
            m_lock.unlock();
            tell();
        }
        // What the program printed last is read before its end is told; something it left behind could print for ever.
        if (sinceEnd.isValid() && (have == 0 || sinceEnd.elapsed() > kDrainMs)) {
            // Without a pidfd (no descriptor left) the end is looked for. The interface collects the process: until then its
            // number belongs to nobody else.
            siginfo_t info = {};
            while (m_process.process < 0 && !m_stop && ::waitid(P_PID, id_t(m_process.pid), &info, WEXITED | WNOWAIT | WNOHANG) == 0 && info.si_pid == 0)
                QThread::msleep(50);
            if (m_stop)
                break;
            m_lock.lock();
            m_news.ended = true;
            m_lock.unlock();
            tell();
            break;
        }
    }
}

void Session::tell()
{
    if (!m_told.exchange(true))
        QMetaObject::invokeMethod(this, &Session::take, Qt::QueuedConnection);
}

void Session::take()
{
    m_told = false;
    News n;
    bool held = false;
    GhosttyMouseShape shape = GHOSTTY_MOUSE_SHAPE_TEXT;
    {
        Hold hold(this);
        std::swap(n, m_news);
        held = m_held;
        ghostty_terminal_get(m_engine, GHOSTTY_TERMINAL_DATA_MOUSE_SHAPE, &shape);
    }
    bool titles = false;
    if (n.directory && n.directoryText != m_directory) {
        m_directory = n.directoryText;
        titles = true;
    }
    if (n.title) {
        const QString own = cleanText(n.titleText, 256);
        titles = titles || own != m_ownTitle;
        m_ownTitle = own;
    }
    if (n.command) {
        titles = titles || n.commandText != m_command || !m_marked;
        m_command = n.commandText;
        m_marked = true;
    }
    if (titles)
        emit titleChanged();
    if (n.progress && (n.progressState != m_progressState || n.progressValue != m_progress)) {
        m_progressState = n.progressState;
        m_progress = n.progressState == 0 ? -1 : n.progressValue;
        emit progressChanged();
    }
    if (n.progress && m_progressState != 0 && !m_marked)
        m_progressTimer.start();
    else if (m_progressState == 0)
        m_progressTimer.stop();
    if (n.bells > 0) {
        if (!m_seen) {
            m_bells = qMin(m_bells + n.bells, 999);
            emit bellsChanged();
        }
        emit bell();
    }
    for (const Notice &notice : std::as_const(n.notices))
        emit notified(cleanText(notice.title, 128), cleanText(notice.body, 512));
    for (const Finished &f : std::as_const(n.finished))
        emit commandFinished(f.command, f.exitCode, f.milliseconds);
    if (n.clipboard)
        emit clipboardWritten(n.clipboardText, n.clipboardPrimary);
    if (n.clipboardAsked)
        emit clipboardReadAsked();
    if (int(shape) != m_pointerShape) {
        m_pointerShape = int(shape);
        emit pointerShapeChanged();
    }
    updateSelection();
    if (m_searching && !m_searchTimer.isActive())
        m_searchTimer.start(kSearchAgainMs);
    if (held && !m_holdTimer.isActive())
        m_holdTimer.start(kHoldMs); // a program that never lets go is drawn all the same
    m_idleTimer.start(kIdleMs);
    emit output();
    if (n.ended)
        ended(endOf(m_process));
}

void Session::ended(const PtyEnd &end)
{
    m_end = end;
    m_running = false;
    const QString name = QFileInfo(QFile::decodeName(m_request.command.isEmpty() ? loginShell(m_request.environment) : m_request.command.constFirst())).fileName();
    const bool asked = end.signal == SIGHUP || end.signal == SIGTERM || end.signal == SIGINT;
    if (end.startError == ENOENT || end.startError == ENOTDIR)
        m_endText = tr("“%1” wasn’t found.").arg(name);
    else if (end.startError == EACCES || end.startError == ENOEXEC || end.startError == EPERM)
        m_endText = tr("“%1” can’t be opened: it isn’t a program, or you don’t have permission to run it.").arg(name);
    else if (end.startError != 0)
        m_endText = tr("“%1” couldn’t start. There may not be enough memory or processes left.").arg(name);
    else if (end.signal == SIGKILL)
        m_endText = tr("“%1” was forced to quit.").arg(name);
    else if (end.signal != 0 && !asked)
        m_endText = tr("“%1” quit unexpectedly.").arg(name);
    else if (end.exitCode != 0 && end.signal == 0)
        m_endText = tr("“%1” ended with an error (%2).").arg(name).arg(end.exitCode);
    else
        m_endText = tr("“%1” has ended.").arg(name);
    m_lingers = m_request.hold || end.startError != 0 || (end.signal != 0 && !asked) || (end.exitCode != 0 && !asked && !m_marked && m_sinceStart.elapsed() < kEarlyMs);
    if (m_progressState != 0) {
        m_progressState = 0;
        m_progress = -1;
        emit progressChanged();
    }
    if (!m_command.isEmpty()) {
        m_command.clear();
        emit titleChanged();
    }
    emit runningChanged();
    if (m_lingers)
        return;
    if (asked)
        QTimer::singleShot(kAskedMs, this, [this] {
            if (!m_running)
                emit finished(exitCode());
        });
    else
        emit finished(exitCode());
}

QString Session::frontProgram() const
{
    const pid_t group = m_running ? foregroundGroup(m_process.master) : 0;
    return group > 0 ? processName(group) : QString();
}

QString Session::busyProgram() const
{
    if (!m_running || ownCommand())
        return {};
    const pid_t group = foregroundGroup(m_process.master);
    if (group == 0 || group == m_process.pid)
        return {};
    const QString name = processName(group);
    return name.isEmpty() ? cleanText(m_command.section(QLatin1Char(' '), 0, 0), 64) : cleanText(name, 64);
}

// --- what it says of itself ----------------------------------------------------------------------------------------------

QString Session::title() const
{
    if (!m_ownTitle.isEmpty())
        return m_ownTitle;
    if (!m_command.isEmpty())
        return m_command;
    if (ownCommand())
        return cleanText(QFileInfo(QFile::decodeName(m_request.command.constFirst())).fileName(), 256);
    const QString folder = QFileInfo(m_directory).fileName();
    return folder.isEmpty() ? (m_directory.isEmpty() ? tr("Terminal") : m_directory) : cleanText(folder, 256);
}

QString Session::currentDirectory() const
{
    if (!m_directory.isEmpty() && QFileInfo(m_directory).isDir())
        return m_directory;
    const pid_t group = foregroundGroup(m_process.master);
    const QString there = processDirectory(group > 0 ? group : m_process.pid);
    return there.isEmpty() ? QDir::homePath() : there;
}

void Session::setSeen(bool seen)
{
    if (seen == m_seen)
        return;
    m_seen = seen;
    emit seenChanged();
    if (m_seen && m_bells != 0) {
        m_bells = 0;
        emit bellsChanged();
    }
}

void Session::setTextSteps(int steps)
{
    if (steps == m_textSteps)
        return;
    m_textSteps = steps;
    emit textStepsChanged();
}

// The command a person has just run, from the cells the shell marked as typed: the last prompt stands above the cursor.
QString Session::typedCommand() const
{
    uint16_t y = 0, columns = 0;
    ghostty_terminal_get(m_engine, GHOSTTY_TERMINAL_DATA_CURSOR_Y, &y);
    ghostty_terminal_get(m_engine, GHOSTTY_TERMINAL_DATA_COLS, &columns);
    QString out;
    for (int row = y, seen = 0; row >= 0 && seen < 40; --row, ++seen) {
        QString line;
        GhosttyRowSemanticPrompt mark = GHOSTTY_ROW_SEMANTIC_NONE;
        bool wraps = false; // the line goes on in the next row
        for (uint16_t x = 0; x < columns; ++x) {
            GhosttyPoint point{};
            point.tag = GHOSTTY_POINT_TAG_ACTIVE;
            point.value.coordinate.x = x;
            point.value.coordinate.y = uint32_t(row);
            GhosttyGridRef ref{};
            if (ghostty_terminal_grid_ref(m_engine, point, &ref) != GHOSTTY_SUCCESS)
                break;
            if (x == 0) {
                GhosttyRow raw{};
                ghostty_grid_ref_row(&ref, &raw);
                ghostty_row_get(raw, GHOSTTY_ROW_DATA_SEMANTIC_PROMPT, &mark);
                ghostty_row_get(raw, GHOSTTY_ROW_DATA_WRAP, &wraps);
            }
            GhosttyCell cell{};
            GhosttyCellSemanticContent content = GHOSTTY_CELL_SEMANTIC_OUTPUT;
            ghostty_grid_ref_cell(&ref, &cell);
            ghostty_cell_get(cell, GHOSTTY_CELL_DATA_SEMANTIC_CONTENT, &content);
            if (content != GHOSTTY_CELL_SEMANTIC_INPUT)
                continue;
            uint32_t codepoints[16];
            size_t n = 0;
            if (ghostty_grid_ref_graphemes(&ref, codepoints, 16, &n) == GHOSTTY_SUCCESS && n > 0)
                line += QString::fromUcs4(reinterpret_cast<const char32_t *>(codepoints), qsizetype(n));
            else
                line += QLatin1Char(' ');
        }
        while (!wraps && line.endsWith(QLatin1Char(' ')))
            line.chop(1);
        if (!line.isEmpty())
            out = out.isEmpty() || wraps ? line + out : line + QLatin1Char(' ') + out;
        if (mark == GHOSTTY_ROW_SEMANTIC_PROMPT)
            break;
    }
    return out;
}

// --- the screen ----------------------------------------------------------------------------------------------------------

void Session::resize(int columns, int rows, int cellWidth, int cellHeight)
{
    PtySize size;
    size.columns = qBound(2, columns, 2000);
    size.rows = qBound(1, rows, 1000);
    size.width = size.columns * cellWidth;
    size.height = size.rows * cellHeight;
    const bool changed = size.columns != m_size.columns || size.rows != m_size.rows || cellWidth != m_cellWidth || cellHeight != m_cellHeight;
    if (changed) {
        Hold hold(this);
        m_size = size;
        m_cellWidth = cellWidth;
        m_cellHeight = cellHeight;
        ghostty_terminal_resize(m_engine, uint16_t(size.columns), uint16_t(size.rows), uint32_t(cellWidth), uint32_t(cellHeight));
        resizePty(m_process.master, size);
    }
    if (!m_running && !m_process.started() && m_end.startError == 0 && !m_sinceStart.isValid())
        start();
}

Session::Frame::Frame(Session *session)
    : m_session(session)
{
    Session *s = m_session;
    s->lock();
    if (s->m_held && s->m_heldSince.elapsed() >= kHoldMs) {
        GhosttyTerminalModeConfig mode{};
        mode.mode = GHOSTTY_MODE_SYNCHRONIZED_OUTPUT;
        ghostty_terminal_set(s->m_engine, GHOSTTY_TERMINAL_OPT_MODE, &mode);
        s->m_held = false;
    }
    s->m_frameLock.lock();
    if (!s->m_held)
        ghostty_render_state_begin_update(s->m_frame, s->m_engine);
}

void Session::Frame::ready()
{
    if (!m_holds)
        return;
    m_holds = false;
    m_session->unlock();
    ghostty_render_state_end_update(m_session->m_frame);
}

Session::Frame::~Frame()
{
    ready();
    m_session->m_frameLock.unlock();
}

void Session::setColors(const SessionColors &c)
{
    GhosttyColorRgb palette[256];
    ghostty_color_palette_default(palette);
    for (qsizetype i = 0; i < qMin(c.ansi.size(), qsizetype(256)); ++i)
        palette[i] = rgb(c.ansi.at(i));
    const GhosttyColorRgb foreground = rgb(c.foreground), background = rgb(c.background), cursor = rgb(c.cursor);
    const bool turned = m_dark != c.dark;
    m_dark = c.dark;
    {
        Hold hold(this);
        ghostty_terminal_set(m_engine, GHOSTTY_TERMINAL_OPT_COLOR_PALETTE, palette);
        ghostty_terminal_set(m_engine, GHOSTTY_TERMINAL_OPT_COLOR_FOREGROUND, &foreground);
        ghostty_terminal_set(m_engine, GHOSTTY_TERMINAL_OPT_COLOR_BACKGROUND, &background);
        ghostty_terminal_set(m_engine, GHOSTTY_TERMINAL_OPT_COLOR_CURSOR, &cursor);
    }
    if (turned && mode(GHOSTTY_MODE_REPORT_COLOR_SCHEME)) // the program asked to be told
        write(c.dark ? "\x1b[?997;1n" : "\x1b[?997;2n");
    emit output();
}

void Session::setHistory(int lines)
{
    Hold hold(this);
    const size_t bytes = lines <= 0 ? 0 : kHistoryBytesMax, kept = size_t(qMax(0, lines));
    ghostty_terminal_set(m_engine, GHOSTTY_TERMINAL_OPT_SCROLLBACK_MAX_BYTES, &bytes);
    ghostty_terminal_set(m_engine, GHOSTTY_TERMINAL_OPT_SCROLLBACK_MAX_LINES, &kept);
}

void Session::setCursor(int style, bool blinks)
{
    Hold hold(this);
    const GhosttyCursorStyle s = style == 0 ? GHOSTTY_CURSOR_STYLE_BAR : style == 2 ? GHOSTTY_CURSOR_STYLE_UNDERLINE : GHOSTTY_CURSOR_STYLE_BLOCK;
    ghostty_terminal_set(m_engine, GHOSTTY_TERMINAL_OPT_DEFAULT_CURSOR_STYLE, &s);
    ghostty_terminal_set(m_engine, GHOSTTY_TERMINAL_OPT_DEFAULT_CURSOR_BLINK, &blinks);
}

void Session::setKeyboard(bool has)
{
    if (m_keyboard == has)
        return;
    m_keyboard = has;
    if (!mode(GHOSTTY_MODE_FOCUS_EVENT))
        return;
    write(has ? "\x1b[I" : "\x1b[O");
}

bool Session::mode(GhosttyMode which) const
{
    Hold hold(this);
    GhosttyTerminalModeConfig config{};
    config.mode = which;
    return ghostty_terminal_get(m_engine, GHOSTTY_TERMINAL_DATA_MODE, &config) == GHOSTTY_SUCCESS && config.value;
}

void Session::clear()
{
    bool prompt = false;
    {
        Hold hold(this);
        GhosttyTerminalScreen screen = GHOSTTY_TERMINAL_SCREEN_PRIMARY;
        ghostty_terminal_get(m_engine, GHOSTTY_TERMINAL_DATA_ACTIVE_SCREEN, &screen);
        if (screen != GHOSTTY_TERMINAL_SCREEN_PRIMARY)
            return; // a full-screen program draws its own
        prompt = foregroundGroup(m_process.master) == m_process.pid;
    }
    feed("\x1b[H\x1b[2J\x1b[3J");
    if (prompt)
        write("\f"); // the shell draws its prompt again
}

void Session::feed(const QByteArray &bytes)
{
    {
        Hold hold(this);
        m_looked = false;
        ghostty_terminal_vt_write(m_engine, reinterpret_cast<const uint8_t *>(bytes.constData()), size_t(bytes.size()));
    }
    take();
}

void Session::compressSome()
{
    GhosttyTerminalCompressionResult left = GHOSTTY_TERMINAL_COMPRESSION_RESULT_COMPLETE;
    Hold hold(this);
    if (ghostty_terminal_compress(m_engine, GHOSTTY_TERMINAL_COMPRESSION_MODE_INCREMENTAL, &left) == GHOSTTY_SUCCESS && left == GHOSTTY_TERMINAL_COMPRESSION_RESULT_PENDING)
        m_idleTimer.start(30);
}

QByteArray Session::format(GhosttyFormatterFormat format, const GhosttySelection *selection, bool unwrap) const
{
    GhosttyFormatter f = nullptr;
    if (ghostty_formatter_terminal_new(nullptr, &f, m_engine) != GHOSTTY_SUCCESS)
        return {};
    const bool yes = true;
    ghostty_formatter_set(f, GHOSTTY_FORMATTER_OPT_EMIT, &format);
    ghostty_formatter_set(f, GHOSTTY_FORMATTER_OPT_UNWRAP, &unwrap);
    ghostty_formatter_set(f, GHOSTTY_FORMATTER_OPT_TRIM, &yes);
    if (selection)
        ghostty_formatter_set(f, GHOSTTY_FORMATTER_OPT_SELECTION, selection);
    if (format == GHOSTTY_FORMATTER_FORMAT_VT) {
        const GhosttyFormatterExtras none = GHOSTTY_FORMATTER_EXTRAS_NONE;
        ghostty_formatter_set(f, GHOSTTY_FORMATTER_OPT_EXTRAS, &none);
    }
    uint8_t *buffer = nullptr;
    size_t n = 0;
    QByteArray out;
    if (ghostty_formatter_format_alloc(f, nullptr, &buffer, &n) == GHOSTTY_SUCCESS) {
        out = QByteArray(reinterpret_cast<const char *>(buffer), qsizetype(n));
        ghostty_free(nullptr, buffer, n);
    }
    ghostty_formatter_free(f);
    return out;
}

QByteArray Session::styledText(qsizetype limit) const
{
    Hold hold(this);
    QByteArray all = format(GHOSTTY_FORMATTER_FORMAT_VT, nullptr, true);
    if (all.size() > limit) { // the end is what a person comes back for; cut where a line starts
        const qsizetype line = all.indexOf('\n', all.size() - limit);
        all = line < 0 ? QByteArray() : all.mid(line + 1);
    }
    return all;
}

QString Session::plainText() const
{
    Hold hold(this);
    return QString::fromUtf8(format(GHOSTTY_FORMATTER_FORMAT_PLAIN, nullptr, true));
}

QString Session::screenText(int *caret) const
{
    Hold hold(this);
    const auto refAt = [this](uint16_t x, uint32_t y, GhosttyGridRef *ref) {
        GhosttyPoint point{};
        point.tag = GHOSTTY_POINT_TAG_VIEWPORT;
        point.value.coordinate = {x, y};
        return ghostty_terminal_grid_ref(m_engine, point, ref) == GHOSTTY_SUCCESS;
    };
    if (caret)
        *caret = -1;
    GhosttySelection all{};
    if (!refAt(0, 0, &all.start) || !refAt(uint16_t(m_size.columns - 1), uint32_t(m_size.rows - 1), &all.end))
        return {};
    const QString text = QString::fromUtf8(format(GHOSTTY_FORMATTER_FORMAT_PLAIN, &all, false));
    uint16_t x = 0, y = 0;
    bool following = false;
    ghostty_terminal_get(m_engine, GHOSTTY_TERMINAL_DATA_VIEWPORT_ACTIVE, &following);
    ghostty_terminal_get(m_engine, GHOSTTY_TERMINAL_DATA_CURSOR_X, &x);
    ghostty_terminal_get(m_engine, GHOSTTY_TERMINAL_DATA_CURSOR_Y, &y);
    if (caret && following) {
        qsizetype at = 0;
        for (int row = 0; row < y && at >= 0; ++row)
            at = text.indexOf(QLatin1Char('\n'), at) + 1 > 0 ? text.indexOf(QLatin1Char('\n'), at) + 1 : -1;
        GhosttySelection before{};
        if (at >= 0 && x > 0 && refAt(0, y, &before.start) && refAt(uint16_t(x - 1), y, &before.end)) {
            const qsizetype line = text.indexOf(QLatin1Char('\n'), at);
            at = qMin(at + QString::fromUtf8(format(GHOSTTY_FORMATTER_FORMAT_PLAIN, &before, false)).size(), line < 0 ? text.size() : line);
        }
        *caret = int(at < 0 ? text.size() : at);
    }
    return text;
}

// --- paste, selection, clipboard -----------------------------------------------------------------------------------------

Session::Paste Session::paste(const QString &pasted, bool sure)
{
    if (pasted.isEmpty() || !m_running)
        return Paste::Nothing;
    Hold hold(this);
    m_pasting = pasted.toUtf8();
    static const QByteArray plain("text/plain");
    const GhosttyString mime = borrowed(plain);
    GhosttyPaste p = GHOSTTY_INIT_SIZED(GhosttyPaste);
    p.location = GHOSTTY_CLIPBOARD_LOCATION_STANDARD;
    p.source = GHOSTTY_PASTE_SOURCE_CLIPBOARD;
    p.mimes = &mime;
    p.mimes_len = 1;
    p.reader.read = [](void *u, GhosttyString, GhosttyWriter writer) -> bool {
        const auto *bytes = static_cast<const QByteArray *>(u);
        return writer.write(writer.userdata, reinterpret_cast<const uint8_t *>(bytes->constData()), size_t(bytes->size()));
    };
    p.reader.userdata = &m_pasting;
    p.allow_unsafe = sure;
    bool wrote = false;
    const GhosttyResult result = ghostty_terminal_paste(m_engine, &p, &wrote);
    if (result == GHOSTTY_REJECTED)
        return Paste::Asks;
    return result == GHOSTTY_SUCCESS && wrote ? Paste::Sent : Paste::Nothing;
}

QString Session::selectedText() const
{
    Hold hold(this);
    GhosttySelection selection{};
    if (ghostty_terminal_get(m_engine, GHOSTTY_TERMINAL_DATA_SELECTION, &selection) != GHOSTTY_SUCCESS)
        return {};
    return QString::fromUtf8(format(GHOSTTY_FORMATTER_FORMAT_PLAIN, &selection, !selection.rectangle));
}

QString Session::selectedHtml() const
{
    Hold hold(this);
    GhosttySelection selection{};
    if (ghostty_terminal_get(m_engine, GHOSTTY_TERMINAL_DATA_SELECTION, &selection) != GHOSTTY_SUCCESS)
        return {};
    return QString::fromUtf8(format(GHOSTTY_FORMATTER_FORMAT_HTML, &selection, !selection.rectangle));
}

void Session::setSelection(const GhosttySelection *selection)
{
    {
        Hold hold(this);
        ghostty_terminal_set(m_engine, GHOSTTY_TERMINAL_OPT_SELECTION, selection);
    }
    updateSelection();
    emit output();
}

void Session::updateSelection()
{
    GhosttySelection selection{};
    bool has = false;
    {
        Hold hold(this);
        has = ghostty_terminal_get(m_engine, GHOSTTY_TERMINAL_DATA_SELECTION, &selection) == GHOSTTY_SUCCESS;
    }
    if (has != m_hasSelection) {
        m_hasSelection = has;
        emit selectionChanged();
    }
}

void Session::clearSelection()
{
    if (m_hasSelection)
        setSelection(nullptr);
}

bool Session::selectAll()
{
    Hold hold(this);
    GhosttySelection selection{};
    if (ghostty_terminal_select_all(m_engine, &selection) != GHOSTTY_SUCCESS)
        return false;
    setSelection(&selection);
    return true;
}

bool Session::selectOutput()
{
    Hold hold(this);
    GhosttyTerminalScrollbar bar{};
    bool following = true;
    ghostty_terminal_get(m_engine, GHOSTTY_TERMINAL_DATA_SCROLLBAR, &bar);
    ghostty_terminal_get(m_engine, GHOSTTY_TERMINAL_DATA_VIEWPORT_ACTIVE, &following);
    // Looking at the history: the first output from the top of the view down. At the end: the last one, from the bottom up.
    const qint64 step = following ? -1 : 1, total = qint64(bar.total);
    qint64 row = following ? total - 1 : qint64(bar.offset);
    for (int seen = 0; row >= 0 && row < total && seen < 100000; row += step, ++seen) {
        GhosttyPoint point{};
        point.tag = GHOSTTY_POINT_TAG_SCREEN;
        point.value.coordinate.y = uint32_t(row);
        GhosttyGridRef ref{};
        GhosttySelection selection{};
        GhosttyCell cell{};
        bool filled = false;
        if (ghostty_terminal_grid_ref(m_engine, point, &ref) != GHOSTTY_SUCCESS)
            continue;
        ghostty_grid_ref_cell(&ref, &cell);
        ghostty_cell_get(cell, GHOSTTY_CELL_DATA_HAS_TEXT, &filled);
        if (!filled || ghostty_terminal_select_output(m_engine, &ref, &selection) != GHOSTTY_SUCCESS)
            continue;
        setSelection(&selection);
        return true;
    }
    return false;
}

void Session::answerClipboardRead(const QString &value)
{
    write("\x1b]52;c;" + value.toUtf8().toBase64() + "\x1b\\");
}

// --- find ----------------------------------------------------------------------------------------------------------------

void Session::find(const QString &needle)
{
    const QByteArray bytes = needle.toUtf8();
    const GhosttyString s = borrowed(bytes);
    {
        Hold hold(this);
        ghostty_search_set(m_search, GHOSTTY_SEARCH_OPT_NEEDLE, bytes.isEmpty() ? nullptr : &s);
    }
    m_searching = !bytes.isEmpty();
    m_searchStep = 1; // to the most recent match, as soon as there is one
    m_matchCount = 0;
    m_matchIndex = -1;
    if (m_searching)
        m_searchTimer.start(0);
    else
        m_searchTimer.stop();
    emit matchesChanged();
    emit output();
}

void Session::searchSome()
{
    if (!m_searching)
        return;
    QElapsedTimer clock;
    clock.start();
    GhosttySearchStatus status = GHOSTTY_SEARCH_STATUS_FEED_REQUIRED;
    bool fed = false;
    do {
        if (status == GHOSTTY_SEARCH_STATUS_FEED_REQUIRED || !fed) {
            Hold hold(this);
            ghostty_search_feed(m_search);
            fed = true;
        }
        if (ghostty_search_tick(m_search, &status) != GHOSTTY_SUCCESS)
            break;
    } while (status != GHOSTTY_SEARCH_STATUS_COMPLETE && clock.elapsed() < kSearchMs);
    if (m_searchStep != 0) {
        Hold hold(this);
        const bool there = (m_searchStep > 0 ? ghostty_search_select_next : ghostty_search_select_prev)(m_search) == GHOSTTY_SUCCESS;
        if (there || status == GHOSTTY_SEARCH_STATUS_COMPLETE)
            m_searchStep = 0;
    }
    size_t total = 0, index = 0;
    ghostty_search_get(m_search, GHOSTTY_SEARCH_DATA_TOTAL_MATCHES, &total);
    const bool chosen = ghostty_search_get(m_search, GHOSTTY_SEARCH_DATA_SELECTED_INDEX, &index) == GHOSTTY_SUCCESS;
    const int count = int(qMin(total, size_t(INT_MAX))), at = chosen ? int(index) : -1;
    if (count != m_matchCount || at != m_matchIndex) {
        m_matchCount = count;
        m_matchIndex = at;
        emit matchesChanged();
        emit output();
    }
    if (status != GHOSTTY_SEARCH_STATUS_COMPLETE)
        m_searchTimer.start(0);
}

void Session::findNext(bool older)
{
    if (!m_searching)
        return;
    // Nothing found yet and the search still runs: the step is taken as soon as there is a match to go to.
    m_searchStep = older ? 1 : -1;
    searchSome();
    emit output();
}

QList<RowSpan> Session::visibleMatches() const
{
    QList<RowSpan> out;
    if (!m_searching)
        return out;
    Hold hold(this);
    ghostty_search_feed(m_search);
    GhosttySelectionBuffer buffer{};
    ghostty_search_get(m_search, GHOSTTY_SEARCH_DATA_VIEWPORT_MATCHES, &buffer);
    if (buffer.len == 0)
        return out;
    std::vector<GhosttySelection> found(buffer.len);
    buffer.ptr = found.data();
    buffer.cap = found.size();
    if (ghostty_search_get(m_search, GHOSTTY_SEARCH_DATA_VIEWPORT_MATCHES, &buffer) != GHOSTTY_SUCCESS)
        return out;
    GhosttySelection chosen{};
    const bool hasChosen = ghostty_search_get(m_search, GHOSTTY_SEARCH_DATA_SELECTED_MATCH, &chosen) == GHOSTTY_SUCCESS;
    for (size_t i = 0; i < qMin(buffer.len, found.size()); ++i) {
        GhosttyPointCoordinate a{}, b{};
        const bool from = ghostty_terminal_point_from_grid_ref(m_engine, &found[i].start, GHOSTTY_POINT_TAG_VIEWPORT, &a) == GHOSTTY_SUCCESS;
        const bool to = ghostty_terminal_point_from_grid_ref(m_engine, &found[i].end, GHOSTTY_POINT_TAG_VIEWPORT, &b) == GHOSTTY_SUCCESS;
        if (!from && !to)
            continue;
        if (!from) // it begins above the view
            a = {0, 0};
        if (!to) // and may end below it
            b = {uint16_t(m_size.columns - 1), uint32_t(m_size.rows - 1)};
        bool same = false;
        if (hasChosen)
            ghostty_terminal_selection_equal(m_engine, &found[i], &chosen, &same);
        for (int y = int(a.y); y <= int(b.y) && y < m_size.rows; ++y)
            out << RowSpan{y, y == int(a.y) ? int(a.x) : 0, y == int(b.y) ? int(b.x) : m_size.columns - 1, same};
    }
    return out;
}

} // namespace terminal
