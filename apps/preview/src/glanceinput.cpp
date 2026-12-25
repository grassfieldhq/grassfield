#include "glanceinput.h"

#include <QSocketNotifier>

#include <cerrno>
#include <csignal>
#include <fcntl.h>
#include <unistd.h>

namespace wire = grassfield::apps::glancewire;

GlanceInput::GlanceInput(int in, int out, QObject *parent)
    : QObject(parent)
    , m_in(in)
    , m_out(out)
{
}

GlanceInput::~GlanceInput() = default;

void GlanceInput::start()
{
    // Files may go first: a report nobody reads must not end this process.
    std::signal(SIGPIPE, SIG_IGN);
    for (const int fd : {m_in, m_out})
        ::fcntl(fd, F_SETFL, ::fcntl(fd, F_GETFL) | O_NONBLOCK);
    m_notifier = std::make_unique<QSocketNotifier>(m_in, QSocketNotifier::Read);
    connect(m_notifier.get(), &QSocketNotifier::activated, this, &GlanceInput::read);
}

void GlanceInput::read()
{
    char chunk[16384];
    ssize_t got = 0;
    while ((got = ::read(m_in, chunk, sizeof chunk)) > 0)
        m_buffer.append(chunk, qsizetype(got));
    const bool ended = got == 0 || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR) || m_buffer.size() > wire::kMaxLine;
    // Only the last word counts: a selection that ran through ten items shows the tenth.
    wire::Items last;
    bool any = false;
    for (qsizetype end = m_buffer.indexOf('\n'); end >= 0; end = m_buffer.indexOf('\n')) {
        wire::Items next;
        if (wire::readItems(m_buffer.left(end), &next)) {
            // A list around the item shown, after one that named another: both hold.
            if (any && next.look.isEmpty())
                next.look = last.look;
            last = next;
            any = true;
        }
        m_buffer.remove(0, end + 1);
    }
    if (any) {
        m_heard = true;
        m_serial = last.serial;
        emit items(last);
    }
    if (ended) {
        m_notifier.reset();
        emit closed(m_heard);
    }
}

void GlanceInput::report(const QString &path)
{
    const QByteArray line = wire::reportLine({path, m_serial});
    // A pipe that is full drops the report: Files is not reading, and the next one says more.
    if (::write(m_out, line.constData(), size_t(line.size())) < 0)
        return;
}
