#include "Transfers.h"

#include "Log.h"
#include "Timers.h"

#include <QDBusConnectionInterface>
#include <QLocale>

namespace gf::connect {

    namespace {
        const QString kRootPath = QStringLiteral("/JobViewServer");
        const QString kUiServer = QStringLiteral("org.kde.kuiserver");
        const QString kServer   = QStringLiteral("org.kde.JobViewServerV2");
        const QString kView     = QStringLiteral("org.kde.JobViewV3");
        constexpr int kMaxKeys  = 32;
    }

    Transfers::Transfers(const QDBusConnection& bus, Engine& engine, Activities& activities, QObject* parent)
        : QDBusVirtualObject(parent), m_bus(bus), m_engine(engine), m_activities(activities) {
        // Its transfers went with it.
        connect(&m_engine, &Engine::changed, this, [this] {
            if (m_engine.running())
                return;
            for (const int number : m_views.keys())
                end(number);
        });
    }

    bool Transfers::serve() {
        QDBusConnectionInterface* names = m_bus.interface();
        for (const char* name : {"org.kde.kuiserver", "org.kde.JobViewServer"}) {
            if (names->isServiceRegistered(QLatin1String(name)).value())
                return false;
        }
        return m_bus.registerVirtualObject(kRootPath, this, QDBusConnection::SubPath) && m_bus.registerService(QStringLiteral("org.kde.JobViewServer"))
            && m_bus.registerService(kUiServer);
    }

    QString Transfers::introspect(const QString& path) const {
        if (path != kRootPath)
            return QStringLiteral("<interface name=\"org.kde.JobViewV3\">"
                                  "<method name=\"terminate\"><arg type=\"u\" direction=\"in\"/><arg type=\"s\" direction=\"in\"/><arg type=\"a{sv}\" direction=\"in\"/></method>"
                                  "<method name=\"update\"><arg type=\"a{sv}\" direction=\"in\"/></method>"
                                  "<signal name=\"cancelRequested\"/></interface>");
        return QStringLiteral("<interface name=\"org.kde.kuiserver\"><method name=\"requiresJobTracker\"><arg type=\"b\" direction=\"out\"/></method>"
                              "<signal name=\"requiresJobTrackerChanged\"><arg type=\"b\"/></signal></interface>"
                              "<interface name=\"org.kde.JobViewServerV2\"><method name=\"requestView\"><arg type=\"s\" direction=\"in\"/><arg type=\"i\" direction=\"in\"/>"
                              "<arg type=\"a{sv}\" direction=\"in\"/><arg type=\"o\" direction=\"out\"/></method></interface>");
    }

    bool Transfers::handleMessage(const QDBusMessage& message, const QDBusConnection& connection) {
        const bool fromEngine = !m_engine.owner().isEmpty() && message.service() == m_engine.owner();
        if (message.path() == kRootPath && message.interface() == kUiServer && message.member() == QLatin1String("requiresJobTracker")) {
            connection.send(message.createReply(!fromEngine));
            return true;
        }
        if (message.path() == kRootPath && message.interface() == kServer && message.member() == QLatin1String("requestView")) {
            if (!fromEngine || m_views.size() >= kMaxViews) {
                connection.send(message.createErrorReply(QDBusError::AccessDenied, QStringLiteral("only the transfers of Connect are shown here")));
                return true;
            }
            const int number = ++m_next;
            View&     view   = m_views[number];
            view.state       = qdbus_cast<QVariantMap>(message.arguments().value(2));
            view.timer = new QTimer(this);
            view.timer->setSingleShot(true);
            connect(view.timer, &QTimer::timeout, this, [this, number] { show(number); });
            view.timer->start(kShowAfterMs);
            connection.send(message.createReply(QVariant::fromValue(QDBusObjectPath(kRootPath + QStringLiteral("/%1").arg(number)))));
            return true;
        }
        const int number = message.path().mid(kRootPath.size() + 1).toInt();
        if (message.interface() != kView || !fromEngine || !m_views.contains(number))
            return false;
        if (message.member() == QLatin1String("update")) {
            const QVariantMap changes = qdbus_cast<QVariantMap>(message.arguments().value(0));
            View&             view    = m_views[number];
            for (auto it = changes.cbegin(); it != changes.cend() && view.state.size() < kMaxKeys; ++it)
                view.state.insert(it.key(), it.value());
            show(number);
        } else if (message.member() == QLatin1String("terminate")) {
            end(number);
        } else {
            return false;
        }
        return true;
    }

    QString Transfers::amounts(int files, qint64 done, qint64 total) {
        const QLocale locale;
        const QString size = [&] {
            if (total <= 0)
                return QString();
            return tr("%1 of %2").arg(locale.formattedDataSize(qMin(done, total), 1, QLocale::DataSizeSIFormat), locale.formattedDataSize(total, 1, QLocale::DataSizeSIFormat));
        }();
        if (files < 2)
            return size;
        const QString count = tr("%n files", nullptr, files);
        return size.isEmpty() ? count : tr("%1, %2", "a number of files, then the amount sent").arg(count, size);
    }

    void Transfers::show(int number) {
        const View& view = m_views[number];
        if (view.timer->isActive())
            return;
        const auto value = [&view](const char* name) { return view.state.value(QLatin1String(name)); };
        // Only what arrives has a destination folder. The engine names the device in a sentence in its own language: looked for
        // among the devices, never shown as it is.
        const bool incoming = !value("destUrl").toString().isEmpty();
        QString    device;
        for (const Device& known : m_engine.devices()) {
            const bool named = incoming ? value("descriptionValue1").toString() == known.name : value("title").toString().contains(known.name);
            if (known.pairing == Pairing::Paired && named && known.name.size() > device.size())
                device = known.name;
        }
        const qint64 total = value("totalBytes").toLongLong(), done = value("processedBytes").toLongLong();
        Activity     activity;
        activity.kind = QStringLiteral("transfer");
        if (device.isEmpty())
            activity.title = incoming ? tr("Receiving files") : tr("Sending files");
        else
            activity.title = (incoming ? tr("Receiving from “%1”") : tr("Sending to “%1”")).arg(device);
        activity.subtitle = amounts(value("totalFiles").toInt(), done, total);
        if (total > 0)
            activity.progress = double(qBound<qint64>(0, done, total)) / double(total);
        activity.actions = {{QStringLiteral("stop"), tr("Stop")}};
        m_activities.set(key(number), activity);
    }

    void Transfers::end(int number) {
        const View view = m_views.take(number);
        retire(view.timer);
        m_activities.end(key(number));
        if (view.state.value(QStringLiteral("destUrl")).toString().isEmpty())
            emit sent();
    }

    void Transfers::stop(const QString& wanted) {
        for (auto it = m_views.cbegin(); it != m_views.cend(); ++it) {
            if (key(it.key()) != wanted)
                continue;
            QDBusMessage message = QDBusMessage::createTargetedSignal(m_engine.owner(), kRootPath + QStringLiteral("/%1").arg(it.key()), kView, QStringLiteral("cancelRequested"));
            m_bus.send(message);
            return;
        }
    }

    bool Transfers::sending() const {
        return std::any_of(m_views.cbegin(), m_views.cend(), [](const View& v) { return v.state.value(QStringLiteral("destUrl")).toString().isEmpty(); });
    }

    bool Transfers::receiving() const {
        return std::any_of(m_views.cbegin(), m_views.cend(), [](const View& v) { return !v.state.value(QStringLiteral("destUrl")).toString().isEmpty(); });
    }

} // namespace gf::connect
