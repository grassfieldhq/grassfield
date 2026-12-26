#include "glancelink.h"

#include <QJsonDocument>
#include <QProcess>

#include <algorithm>

using grassfield::apps::glancewire::Items;
using grassfield::apps::glancewire::Report;
namespace wire = grassfield::apps::glancewire;

namespace {
// Items left on each side of the one shown before Files sends the next ones: the arrows never meet an end the window does not have.
constexpr int kReach = 20;

// A place of a list as it is sent: a path or a key; "" for an address nobody made one of these of.
QString sentPlace(const QUrl &place)
{
    const QString key = place.toString();
    return place.isLocalFile() ? place.toLocalFile() : wire::isKey(key) ? key : QString();
}
} // namespace

GlanceLink::GlanceLink(QObject *parent)
    : QObject(parent)
{
}

GlanceLink::~GlanceLink()
{
    if (m_process)
        m_process->disconnect(this);
}

Items GlanceLink::itemsOf(const QVariantMap &list)
{
    const auto places = list.value(QStringLiteral("places")).value<QList<QUrl>>();
    const int current = list.value(QStringLiteral("current")).toInt();
    Items items;
    items.around = !list.value(QStringLiteral("several")).toBool();
    for (int i = 0; i < places.size(); ++i) {
        const QString path = sentPlace(places.at(i));
        if (path.isEmpty())
            continue;
        if (i == current)
            items.look = path;
        items.paths.append(path);
    }
    // Several, and the one with the keyboard is elsewhere: the first of the others.
    if (items.look.isEmpty() && !items.around)
        items.look = items.paths.value(0);
    items.away = list.value(QStringLiteral("away")).value<QList<wire::Away>>();
    return items;
}

void GlanceLink::remember(const QVariantMap &list)
{
    const auto urls = list.value(QStringLiteral("urls")).value<QList<QUrl>>();
    const auto places = list.value(QStringLiteral("places")).value<QList<QUrl>>();
    m_urls.clear();
    for (int i = 0; i < qMin(urls.size(), places.size()); ++i)
        m_urls.insert(sentPlace(places.at(i)), urls.at(i));
}

void GlanceLink::show(const QStringList &command, const QVariantMap &list)
{
    const Items items = itemsOf(list);
    if (items.look.isEmpty() || command.isEmpty())
        return;
    if (m_process) {
        remember(list);
        send(items);
        return;
    }
    // The items are on the command line too: a Glance whose input does not reach it (a launcher that keeps its own) still shows them.
    QStringList args = command.mid(1);
    const auto away = std::find_if(items.away.cbegin(), items.away.cend(), [&items](const wire::Away &item) { return item.place() == items.look; });
    QStringList here = items.paths;
    here.removeIf(wire::isKey);
    if (away != items.away.cend() && away->path.isEmpty())
        args << QStringLiteral("--away") << QString::fromUtf8(QJsonDocument(wire::awayObject(*away)).toJson(QJsonDocument::Compact));
    else if (items.around)
        args << QStringLiteral("--") << items.look;
    else
        args << QStringLiteral("--start") << QString::number(here.indexOf(items.look)) << QStringLiteral("--") << here;
    auto *process = new QProcess(this);
    m_process = process;
    process->setProcessChannelMode(QProcess::ForwardedErrorChannel);
    connect(process, &QProcess::readyReadStandardOutput, this, &GlanceLink::read);
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return; // finished() follows
        process->deleteLater();
        m_process = nullptr;
        emit openChanged();
        emit failed(false);
    });
    connect(process, &QProcess::finished, this, [this, process](int, QProcess::ExitStatus status) {
        process->deleteLater();
        m_process = nullptr;
        emit openChanged();
        if (status == QProcess::CrashExit)
            emit failed(true);
    });
    m_heard.clear();
    m_sent = Items();
    m_lookSerial = 0;
    process->start(command.constFirst(), args);
    if (!m_process)
        return; // it failed at once, and said so
    remember(list);
    send(items);
    emit openChanged();
}

void GlanceLink::follow(const QVariantMap &list)
{
    Items items = itemsOf(list);
    if (!m_process || items.look.isEmpty())
        return; // nothing selected: the Glance keeps what it shows
    if (items.look == m_sent.look && items.around == m_sent.around) {
        if (items.paths == m_sent.paths)
            return;
        const int had = m_sent.paths.indexOf(items.look);
        const int has = items.paths.indexOf(items.look);
        const bool reaches = had >= kReach && had < m_sent.paths.size() - kReach;
        if (items.around && reaches && m_sent.paths.value(had - 1) == items.paths.value(has - 1) && m_sent.paths.value(had + 1) == items.paths.value(has + 1))
            return;
        remember(list);
        items.look.clear();
        send(items);
        return;
    }
    remember(list);
    send(items);
}

void GlanceLink::send(Items items)
{
    items.serial = m_sent.serial + 1;
    m_process->write(wire::itemsLine(items));
    if (items.look.isEmpty())
        items.look = m_sent.look;
    else
        m_lookSerial = items.serial;
    m_sent = items;
}

void GlanceLink::read()
{
    m_heard += m_process->readAllStandardOutput();
    for (qsizetype end = m_heard.indexOf('\n'); end >= 0; end = m_heard.indexOf('\n')) {
        Report report;
        const bool understood = wire::readReport(m_heard.left(end), &report);
        m_heard.remove(0, end + 1);
        // Files' own word is newer than a report sent before Glance read it. Only an item Files gave is taken.
        if (!understood || !m_urls.contains(report.path))
            continue;
        if (!report.ask.isEmpty()) {
            // A copy is got for the item shown, no other.
            if (report.ask != QLatin1String("get") || report.path == m_sent.look)
                emit asked(m_urls.value(report.path), report.ask);
            if (!m_process)
                return;
            continue;
        }
        if (report.serial < m_lookSerial || report.path == m_sent.look)
            continue;
        m_sent.look = report.path;
        emit moved(m_urls.value(report.path), !m_sent.around);
        if (!m_process)
            return;
    }
    if (m_heard.size() > wire::kMaxLine)
        m_heard.clear();
}

void GlanceLink::tell(const wire::Away &item, const QString &was)
{
    if (!m_process || !m_urls.contains(was))
        return;
    const QString now = item.place();
    if (now != was) {
        m_urls.insert(now, m_urls.value(was));
        if (const qsizetype at = m_sent.paths.indexOf(was); at >= 0)
            m_sent.paths.replace(at, now);
        if (m_sent.look == was)
            m_sent.look = now;
    }
    m_process->write(wire::awayLine({item}));
}

void GlanceLink::close()
{
    if (!m_process)
        return;
    QProcess *process = m_process;
    m_process = nullptr;
    process->disconnect(this);
    connect(process, &QProcess::finished, process, &QObject::deleteLater);
    process->closeWriteChannel();
    emit openChanged();
}
